import ipaddress
import logging
import socket
import ssl
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional, Tuple
from urllib.parse import urljoin, urlparse
import httpx
import tldextract

from app.config import settings
from app.services.url_normalize import extract_domain_parts
from starlette.concurrency import run_in_threadpool

logger = logging.getLogger("phishguard.domain_intel")

_RDAP_CACHE: Dict[str, int] = {}
_RDAP_CACHE_MAX_SIZE = 512


def is_ssrf_risk(hostname: str) -> bool:
    """Checks if a hostname resolves to a private, loopback, or link-local IP address."""
    if not settings.SSRF_PROTECTION_ENABLED:
        return False
    try:
        # Resolve hostname to IP
        addr_info = socket.getaddrinfo(hostname, None)
        for family, _, _, _, sockaddr in addr_info:
            ip_str = sockaddr[0]
            ip_obj = ipaddress.ip_address(ip_str)
            if (
                ip_obj.is_private
                or ip_obj.is_loopback
                or ip_obj.is_link_local
                or ip_obj.is_reserved
                or ip_obj.is_multicast
            ):
                logger.warning("SSRF blocked for host %s resolving to %s", hostname, ip_str)
                return True
        return False
    except Exception as e:
        logger.debug("DNS resolution error for %s: %s", hostname, e)
        # If DNS fails or hostname is invalid, treat as potential risk
        return True


def inspect_ssl(hostname: str, port: int = 443) -> Dict[str, Any]:
    """Inspects the SSL certificate for the given hostname with a resilient connection timeout."""
    clean_host = hostname.strip().lower()
    if "://" in clean_host:
        clean_host = urlparse(clean_host).hostname or clean_host
    if ":" in clean_host and not clean_host.startswith("["):
        clean_host = clean_host.split(":")[0]

    if is_ssrf_risk(clean_host):
        return {"valid": None, "status": "could_not_verify", "reason": "Destination is unavailable or private"}

    context = ssl.create_default_context()
    context.check_hostname = True
    context.verify_mode = ssl.CERT_REQUIRED

    try:
        with socket.create_connection((clean_host, port), timeout=3.5) as sock:
            with context.wrap_socket(sock, server_hostname=clean_host) as ssock:
                cert = ssock.getpeercert()
                if not cert:
                    return {"valid": False, "reason": "No certificate found"}

                # Expiry check
                not_after_str = cert.get("notAfter")
                if not_after_str:
                    not_after = datetime.strptime(not_after_str, "%b %d %H:%M:%S %Y %Z").replace(tzinfo=timezone.utc)
                    if datetime.now(timezone.utc) > not_after:
                        return {"valid": False, "status": "flagged", "reason": "Certificate expired"}

                issuer = dict(x[0] for x in cert.get("issuer", ()))
                issuer_org = issuer.get("organizationName", "Unknown")

                return {
                    "valid": True,
                    "status": "completed",
                    "issuer": issuer_org,
                    "subject": dict(x[0] for x in cert.get("subject", ())),
                    "reason": "Certificate valid",
                }
    except ssl.SSLCertVerificationError as e:
        # A missing local trust anchor is unavailable verification, not proof of fraud.
        flagged = e.verify_code in (10, 62)
        return {"valid": False if flagged else None, "status": "flagged" if flagged else "could_not_verify", "reason": "Certificate validation could not be completed"}
    except Exception as e:
        logger.debug("SSL check failed for %s: %s", clean_host, e)
        return {"valid": None, "status": "could_not_verify", "reason": "Connection unavailable"}


class TraceResult(tuple):
    def __new__(cls, chain, final_url, checked=False):
        obj = super().__new__(cls, (chain, final_url))
        obj.checked = checked
        return obj


async def trace_redirects(start_url: str, max_hops: int = 8) -> Tuple[List[str], str]:
    """Safely follows HTTP redirect chains without executing JavaScript and with SSRF checks on each hop."""
    clean_url = start_url.strip()
    if not clean_url.startswith(("http://", "https://")):
        clean_url = "https://" + clean_url

    chain = [clean_url]
    current_url = clean_url
    visited = {clean_url}
    checked = False

    async with httpx.AsyncClient(
        follow_redirects=False,
        timeout=httpx.Timeout(4.5, connect=3.0),
        headers={
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36",
            "Accept": "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8",
        },
    ) as client:
        for _ in range(max_hops):
            parsed = urlparse(current_url)
            if parsed.scheme not in ("http", "https") or parsed.username is not None:
                break
            if not parsed.hostname or await run_in_threadpool(is_ssrf_risk, parsed.hostname):
                break

            try:
                # Try HEAD first; fallback to GET if blocked or method not allowed
                resp = await client.head(current_url)
                if resp.status_code in (400, 403, 405) or not resp.is_redirect:
                    # Read only response headers; a malicious server may ignore Range.
                    async with client.stream("GET", current_url, headers={"Range": "bytes=0-1024"}) as streamed:
                        resp = streamed

                if resp.is_redirect and "location" in resp.headers:
                    next_url = resp.headers["location"].strip()
                    # Resolve relative redirects reliably
                    next_url = urljoin(current_url, next_url)

                    if next_url in visited:
                        logger.debug("Redirect loop detected for %s", next_url)
                        break

                    visited.add(next_url)
                    chain.append(next_url)
                    current_url = next_url
                else:
                    checked = resp.status_code < 400
                    break
            except Exception as e:
                logger.debug("Redirect trace stopped on %s: %s", current_url, e)
                break

    return TraceResult(chain, current_url, checked)


def get_domain_info(url: str) -> Dict[str, Any]:
    """Extracts registered domain metadata."""
    extracted = extract_domain_parts(url)
    registered_domain = f"{extracted.domain}.{extracted.suffix}" if extracted.suffix else extracted.domain
    return {
        "domain": registered_domain,
        "subdomain": extracted.subdomain,
        "suffix": extracted.suffix,
        "is_idn": "xn--" in (extracted.domain or "").lower(),
    }


async def lookup_rdap_age_days(target_url: str) -> Optional[int]:
    """Queries RDAP to estimate domain age in days, using an in-memory cache."""
    try:
        domain_info = get_domain_info(target_url)
        domain = (domain_info.get("domain") or "").lower()
        if not domain:
            return None

        if domain in _RDAP_CACHE:
            return _RDAP_CACHE[domain]

        async with httpx.AsyncClient(timeout=1.5) as client:
            resp = await client.get(f"https://rdap.org/domain/{domain}")
            if resp.status_code != 200:
                return None
            data = resp.json()
            events = data.get("events", [])
            for event in events:
                if event.get("eventAction") in ("registration", "created"):
                    date_str = event.get("eventDate")
                    if date_str:
                        clean_date = date_str[:10]
                        reg_date = datetime.strptime(clean_date, "%Y-%m-%d").replace(tzinfo=timezone.utc)
                        delta = datetime.now(timezone.utc) - reg_date
                        age_days = max(0, delta.days)
                        if len(_RDAP_CACHE) >= _RDAP_CACHE_MAX_SIZE:
                            _RDAP_CACHE.clear()
                        _RDAP_CACHE[domain] = age_days
                        return age_days
    except Exception as e:
        logger.debug("RDAP lookup failed for %s: %s", target_url, e)
    return None

