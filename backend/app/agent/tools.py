import logging
from typing import Any, Dict, List, Optional, Tuple
from urllib.parse import urlparse
from bs4 import BeautifulSoup
import httpx
import tldextract
from starlette.concurrency import run_in_threadpool

from app.config import settings
from app.services.blocklist import is_domain_blocklisted
from app.services.brand_check import check_brand_impersonation
from app.services.domain_intel import inspect_ssl, is_ssrf_risk, lookup_rdap_age_days, trace_redirects
from app.services.safe_browsing import check_safe_browsing

logger = logging.getLogger("phishguard.agent_tools")


async def tool_unshorten_and_trace(url: str) -> Tuple[List[str], str]:
    """Safely follows HTTP redirect chains up to MAX_REDIRECT_HOPS with SSRF checks on each hop."""
    return await trace_redirects(url, max_hops=settings.MAX_REDIRECT_HOPS)


def tool_ssl_inspect(hostname: str) -> Dict[str, Any]:
    """Inspects the SSL certificate for the given hostname."""
    return inspect_ssl(hostname)


async def tool_whois_lookup(domain: str) -> Dict[str, Any]:
    """Lookup domain registrar metadata via live RDAP."""
    extracted = tldextract.extract(domain)
    clean_domain = f"{extracted.domain}.{extracted.suffix}" if extracted.suffix else extracted.domain

    age = await lookup_rdap_age_days(clean_domain)

    return {
        "domain": clean_domain,
        "is_idn": "xn--" in clean_domain.lower(),
        "tld": extracted.suffix,
        "age_days": age,
        "estimated_age_days": age,
    }


async def tool_fetch_page_static(url: str) -> Dict[str, Any]:
    """Safely fetches static HTML (max 1MB, 5s timeout, no JS, SSRF guarded) and parses security indicators."""
    parsed = urlparse(url)
    if parsed.scheme not in ("http", "https") or parsed.username is not None:
        return {"error": "Invalid scheme; only HTTP/HTTPS allowed"}
    if not parsed.hostname or await run_in_threadpool(is_ssrf_risk, parsed.hostname):
        return {"error": "SSRF guard blocked destination"}

    try:
        async with httpx.AsyncClient(
            follow_redirects=False,
            timeout=httpx.Timeout(2.0, connect=1.0),
            headers={"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Satark-Investigator/1.0"},
        ) as client:
            async with client.stream("GET", url) as resp:
                resp.raise_for_status()
                chunks = []
                size = 0
                async for chunk in resp.aiter_bytes():
                    size += len(chunk)
                    if size > settings.STATIC_FETCH_MAX_SIZE_BYTES:
                        return {"error": "Page exceeds the inspection size limit"}
                    chunks.append(chunk)
                content = b"".join(chunks).decode("utf-8", errors="replace")

            soup = BeautifulSoup(content, "html.parser")
            title = soup.title.string.strip() if soup.title and soup.title.string else ""

            # Check for credential capture forms
            has_password_input = bool(soup.find("input", {"type": "password"}))
            has_credit_card_input = bool(
                soup.find("input", {"name": lambda n: n and any(k in n.lower() for k in ["card", "cvv", "pan", "otp"])})
            )

            # Analyze form action domains
            form_actions = []
            for form in soup.find_all("form"):
                action = form.get("action", "")
                if action and action.startswith("http"):
                    form_actions.append(action)

            return {
                "title": title,
                "has_password_input": has_password_input,
                "has_credit_card_input": has_credit_card_input,
                "form_action_count": len(form_actions),
                "form_actions": form_actions[:3],
                "page_text_preview": soup.get_text()[:400].strip(),
            }
    except Exception as e:
        logger.debug("Static fetch failed for %s: %s", url, e)
        return {
            "title": "",
            "has_password_input": False,
            "has_credit_card_input": False,
            "form_action_count": 0,
            "form_actions": [],
            "error": str(e),
        }


def tool_brand_match(url: str, page_text: str = "") -> Tuple[Optional[str], bool, Optional[str]]:
    """Determines if the landing page claims a brand identity that the domain does not own."""
    brand_name, is_imp, reason, _ = check_brand_impersonation(url)
    return brand_name, is_imp, reason


def tool_blocklist_lookup(domain: str) -> Tuple[bool, Optional[Dict[str, Any]]]:
    """Queries community threat blocklist."""
    return is_domain_blocklisted(domain)


async def tool_safe_browsing(url: str) -> Dict[str, Any]:
    """Queries Google Safe Browsing API."""
    return await check_safe_browsing(url)
