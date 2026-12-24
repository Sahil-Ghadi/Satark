import re
import urllib.parse
from typing import Any, Dict, List
import tldextract

# Lexical checks use the public suffix snapshot shipped with tldextract.
extract_domain_parts = tldextract.TLDExtract(cache_dir=None, suffix_list_urls=())

SHORTENER_DOMAINS = {
    "bit.ly", "tinyurl.com", "goo.gl", "t.co", "is.gd", "buff.ly",
    "ow.ly", "cutt.ly", "rebrand.ly", "tiny.cc", "qr.ae"
}


def registered_domain_of(url: str) -> str:
    """Extracts registered domain (e.g. sbi-kyc-pan-update.com)."""
    if not url:
        return ""
    try:
        extracted = extract_domain_parts(url)
        if extracted.suffix:
            return f"{extracted.domain}.{extracted.suffix}"
        parsed = urllib.parse.urlparse(url if "://" in url else "https://" + url)
        return parsed.hostname or extracted.domain
    except ValueError:
        return ""


def is_shortener_host(url: str) -> bool:
    """Checks if the host of the given URL is a known URL shortener."""
    try:
        parsed = urllib.parse.urlparse(url if "://" in url else "https://" + url)
        domain = registered_domain_of(url)
        return (parsed.hostname or "").lower() in SHORTENER_DOMAINS or domain in SHORTENER_DOMAINS
    except Exception:
        return False


def extract_nested_urls(url: str) -> List[str]:
    """Extracts nested/embedded URLs inside query parameters (e.g., redirect wrappers)."""
    found: List[str] = []

    # 1. Check query string values first (most reliable for redirect wrappers)
    try:
        parsed = urllib.parse.urlparse(url if "://" in url else "https://" + url)
        queries = urllib.parse.parse_qs(parsed.query)
        for values in queries.values():
            for val in values:
                val_unquoted = val
                for _ in range(3):
                    nxt = urllib.parse.unquote(val_unquoted)
                    if nxt == val_unquoted:
                        break
                    val_unquoted = nxt
                if val_unquoted.startswith(("http://", "https://")) and val_unquoted not in found:
                    found.append(val_unquoted)
    except Exception:
        pass

    # 2. Scan unquoted URL tail (after scheme/host) for any additional embedded URLs
    current = url
    for _ in range(3):
        unquoted = urllib.parse.unquote(current)
        if unquoted == current:
            break
        current = unquoted

    tail_start = current.find("://")
    search_slice = current[tail_start + 3 :] if tail_start != -1 else current
    for match in re.findall(r"https?://[^\s'\"<>]+", search_slice):
        if match != url and match != current and match not in found:
            found.append(match)

    return found


def redirect_host_mismatch(start_url: str, final_url: str) -> bool:
    """Checks if redirect chain crosses outside of the original registered domain."""
    orig_domain = registered_domain_of(start_url)
    dest_domain = registered_domain_of(final_url)
    if not orig_domain or not dest_domain:
        return False
    return orig_domain.lower() != dest_domain.lower()


def normalize_url(raw_url: str) -> Dict[str, Any]:
    """Cleans, normalizes, detects shorteners, and extracts nested URLs."""
    cleaned = raw_url.strip().strip("<>\"' ")
    if not cleaned.startswith(("http://", "https://")):
        cleaned = "https://" + cleaned

    nested = extract_nested_urls(cleaned)
    shortener = is_shortener_host(cleaned)

    return {
        "canonical": cleaned,
        "is_shortener": shortener,
        "nested_urls": nested,
        "has_nested_url": len(nested) > 0,
    }
