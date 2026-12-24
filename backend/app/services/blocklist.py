import hashlib
import time
from typing import Any, Dict, Optional, Tuple
from app.config import settings
from app.services.url_normalize import extract_domain_parts, registered_domain_of
from app.services.store import read_blocklist, save_blocklist

# In-memory fast cache of blocklisted domains
# key: domain_hash, value: dict
_BLOCKLIST_CACHE: Dict[str, Dict[str, Any]] = {}

# Pre-populate known high-profile malicious test domains for immediate validation
INITIAL_KNOWN_MALICIOUS = [
    "sbi-kyc-verification.top",
    "hdfc-netbanking-alert.xyz",
    "paypa1-security-update.com",
    "icici-rewards-claim.buzz",
    "secure-login-account-update.xyz",
    "free-netflix-subscription.club",
    "whatsapp-gold-download.site",
]


def hash_domain(domain: str) -> str:
    """Generate SHA256 hash of normalized domain name."""
    clean_domain = domain.strip().lower()
    return hashlib.sha256(clean_domain.encode("utf-8")).hexdigest()


def extract_domain(url_or_domain: str) -> str:
    """Extract registered domain or hostname."""
    clean = url_or_domain.strip().lower()
    if not clean.startswith(("http://", "https://")):
        clean = "https://" + clean
    extracted = extract_domain_parts(clean)
    if extracted.domain and extracted.suffix:
        return f"{extracted.domain}.{extracted.suffix}".lower()
    return registered_domain_of(clean).lower()


def init_blocklist() -> None:
    """Initialize initial blocklist entries."""
    now = time.time()
    for d in INITIAL_KNOWN_MALICIOUS:
        d_hash = hash_domain(d)
        _BLOCKLIST_CACHE[d_hash] = {
            "domain": d,
            "domain_hash": d_hash,
            "report_count": 10,
            "first_seen": now - 86400,
            "last_seen": now,
            "source": "threat_intel",
            "is_active": True,
        }


# Initialize on module load
init_blocklist()


def is_domain_blocklisted(url_or_domain: str) -> Tuple[bool, Optional[Dict[str, Any]]]:
    """Fast check whether domain exists in the active blocklist cache."""
    domain = extract_domain(url_or_domain)
    d_hash = hash_domain(domain)
    entry = _BLOCKLIST_CACHE.get(d_hash) or read_blocklist(domain)
    if entry and entry.get("is_active", False):
        return True, entry
    return False, None


def add_or_update_blocklist(
    domain: str,
    source: str = "community",
    increment_report: bool = True,
    model_score: float = 0.0,
) -> Tuple[bool, Dict[str, Any]]:
    """Records a report or high-confidence detection.
    Promotes to active blocklist if report_count >= 3 or model_score > 0.9.
    """
    clean_domain = extract_domain(domain)
    d_hash = hash_domain(clean_domain)
    now = time.time()

    persisted = read_blocklist(clean_domain)
    if d_hash not in _BLOCKLIST_CACHE and persisted:
        _BLOCKLIST_CACHE[d_hash] = persisted
    if d_hash in _BLOCKLIST_CACHE:
        entry = _BLOCKLIST_CACHE[d_hash]
        if increment_report:
            entry["report_count"] += 1
        entry["last_seen"] = now
        entry["is_active"] = (
            entry["report_count"] >= settings.BLOCKLIST_PROMOTION_REPORTS
            or model_score >= settings.MODEL_BLOCKLIST_THRESHOLD
        )
    else:
        initial_count = 1 if increment_report else 0
        is_active = (
            initial_count >= settings.BLOCKLIST_PROMOTION_REPORTS
            or model_score >= settings.MODEL_BLOCKLIST_THRESHOLD
        )
        entry = {
            "domain": clean_domain,
            "domain_hash": d_hash,
            "report_count": initial_count,
            "first_seen": now,
            "last_seen": now,
            "source": source,
            "is_active": is_active,
        }
        _BLOCKLIST_CACHE[d_hash] = entry

    save_blocklist(clean_domain, entry)
    return entry.get("is_active", False), entry


def get_all_blocklisted_domains() -> Dict[str, Dict[str, Any]]:
    """Returns copy of active blocklist entries."""
    return {k: v for k, v in _BLOCKLIST_CACHE.items() if v.get("is_active", False)}
