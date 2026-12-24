import math
import re
from typing import Any, Dict, Optional, Union
from urllib.parse import urlparse
import numpy as np

from app.services.brand_check import check_brand_impersonation
from app.services.url_normalize import extract_domain_parts, is_shortener_host

# Suspicious keywords frequently observed in phishing attacks
SUSPICIOUS_KEYWORDS = [
    "login", "verify", "kyc", "secure", "update", "banking",
    "account", "password", "signin", "confirm", "otp", "wallet",
    "claim", "bonus", "free", "support", "billing", "service",
    "alert", "auth", "validation", "recover", "reward", "prize"
]

# High-risk / spam top-level domains
HIGH_RISK_TLDS = {
    "xyz", "top", "buzz", "club", "work", "loan", "tk", "ml",
    "ga", "cf", "gq", "icu", "site", "vip", "fit", "cfd", "online"
}

# Regex to detect raw IPv4 address in hostname
IPV4_REGEX = re.compile(r"^(?:(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)\.){3}(?:25[0-5]|2[0-4][0-9]|[01]?[0-9][0-9]?)$")


def calculate_entropy(text: str) -> float:
    """Calculates the Shannon entropy of a string."""
    if not text:
        return 0.0
    prob = [float(text.count(c)) / len(text) for c in set(text)]
    return -sum(p * math.log2(p) for p in prob if p > 0)


def extract_url_features(url: str) -> Dict[str, Union[float, int, bool]]:
    """Extracts lexical, structural, and semantic features from a URL."""
    clean_url = url.strip()
    if not clean_url.startswith(("http://", "https://")):
        clean_url = "http://" + clean_url

    parsed = urlparse(clean_url)
    extracted = extract_domain_parts(clean_url)

    hostname = parsed.hostname or ""
    path = parsed.path or ""
    query = parsed.query or ""
    subdomain = extracted.subdomain
    registered_domain = f"{extracted.domain}.{extracted.suffix}" if extracted.suffix else extracted.domain

    # Lexical features
    url_len = len(clean_url)
    domain_len = len(registered_domain)
    path_len = len(path)
    
    # Counts & Ratios
    digits = sum(c.isdigit() for c in clean_url)
    digit_ratio = digits / url_len if url_len > 0 else 0.0

    special_chars = sum(c in "-_?=%&/.:@+#" for c in clean_url)
    special_char_ratio = special_chars / url_len if url_len > 0 else 0.0

    # Subdomain analysis
    subdomains_parts = subdomain.split(".") if subdomain else []
    subdomain_count = len([s for s in subdomains_parts if s])

    # Indicators
    has_ip = 1 if IPV4_REGEX.match(hostname) else 0
    has_at_symbol = 1 if "@" in clean_url else 0
    is_punycode = 1 if "xn--" in hostname.lower() else 0
    is_https = 1 if parsed.scheme == "https" else 0
    
    # TLD Risk
    tld = extracted.suffix.lower().split(".")[-1] if extracted.suffix else ""
    tld_risk = 1 if tld in HIGH_RISK_TLDS else 0

    # Entropy
    entropy = calculate_entropy(clean_url)

    # Suspicious keywords
    url_lower = clean_url.lower()
    keyword_count = sum(1 for kw in SUSPICIOUS_KEYWORDS if kw in url_lower)

    # Brand check
    _, is_impersonating, _, _ = check_brand_impersonation(clean_url)
    brand_impersonation_flag = 1 if is_impersonating else 0

    return {
        "url_length": url_len,
        "domain_length": domain_len,
        "path_length": path_len,
        "digit_count": digits,
        "digit_ratio": float(digit_ratio),
        "special_char_count": special_chars,
        "special_char_ratio": float(special_char_ratio),
        "subdomain_count": subdomain_count,
        "has_ip": has_ip,
        "has_at_symbol": has_at_symbol,
        "is_punycode": is_punycode,
        "is_https": is_https,
        "tld_risk": tld_risk,
        "entropy": float(entropy),
        "suspicious_keyword_count": keyword_count,
        "brand_impersonation": brand_impersonation_flag,
        "is_shortener": 1 if is_shortener_host(clean_url) else 0,
    }


FEATURE_COLUMNS = [
    "url_length",
    "domain_length",
    "path_length",
    "digit_count",
    "digit_ratio",
    "special_char_count",
    "special_char_ratio",
    "subdomain_count",
    "has_ip",
    "has_at_symbol",
    "is_punycode",
    "is_https",
    "tld_risk",
    "entropy",
    "suspicious_keyword_count",
    "brand_impersonation",
]


def features_to_vector(features: Dict[str, Any]) -> np.ndarray:
    """Converts feature dictionary to ordered numpy vector for model inference."""
    return np.array([[features[col] for col in FEATURE_COLUMNS]], dtype=float)


def has_unicode_confusable(text: str) -> bool:
    """Checks for mixed script / homoglyph confusables like Cyrillic in Latin domains."""
    for char in text:
        if ord(char) > 127:
            return True
    return False


def detect_scam_playbook(url: str, text: str = "") -> Optional[str]:
    """Detects scam category playbook (e.g., pension, banking, lottery, kyc, electricity) based on keywords."""
    combined = f"{url} {text}".lower()
    if any(k in combined for k in ["epfo", "pf-balance", "pension", "provident-fund"]):
        return "pension"
    if any(k in combined for k in ["kyc", "pan", "aadhaar", "update-kyc"]):
        return "kyc"
    if any(k in combined for k in ["electricity", "power-cut", "bill-due", "light-bill"]):
        return "utility"
    if any(k in combined for k in ["lottery", "prize", "winner", "reward", "cashback"]):
        return "lottery"
    if any(k in combined for k in ["bank", "sbi", "hdfc", "icici", "netbanking", "otp", "debit"]):
        return "banking"
    return None

