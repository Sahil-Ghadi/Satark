from typing import Dict, List, Optional, Tuple
from urllib.parse import urlparse
from app.services.url_normalize import extract_domain_parts

# Canonical brand directory: name -> primary legitimate domains
TRUSTED_BRANDS: Dict[str, List[str]] = {
    # Major Indian Banks & Financial Services
    "State Bank of India (SBI)": ["sbi.co.in", "onlinesbi.sbi", "onlinesbi.com", "statebankofindia.com"],
    "HDFC Bank": ["hdfcbank.com", "hdfc.com"],
    "ICICI Bank": ["icicibank.com", "icicidirect.com"],
    "Axis Bank": ["axisbank.com"],
    "Kotak Mahindra Bank": ["kotak.com"],
    "Punjab National Bank": ["pnbindia.in"],
    "Bank of Baroda": ["bankofbaroda.in"],
    "Reserve Bank of India": ["rbi.org.in"],
    "Income Tax India": ["incometax.gov.in", "incometaxindia.gov.in"],
    "UIDAI (Aadhaar)": ["uidai.gov.in"],
    "EPFO": ["epfindia.gov.in", "epfo.gov.in"],
    
    # UPI & Payment Gateways
    "Paytm": ["paytm.com", "paytmbank.com"],
    "PhonePe": ["phonepe.com"],
    "Google Pay": ["pay.google.com"],
    "PayPal": ["paypal.com", "paypal.me"],
    "Razorpay": ["razorpay.com"],
    "CRED": ["cred.club"],
    
    # Global Tech & Social Media
    "Google": ["google.com", "accounts.google.com", "gmail.com"],
    "Microsoft": ["microsoft.com", "live.com", "login.microsoftonline.com", "office.com", "outlook.com"],
    "Apple": ["apple.com", "icloud.com"],
    "Amazon": ["amazon.com", "amazon.in"],
    "Netflix": ["netflix.com"],
    "Meta / Facebook": ["facebook.com", "fb.com", "meta.com"],
    "Instagram": ["instagram.com"],
    "WhatsApp": ["whatsapp.com", "wa.me"],
    "Telegram": ["telegram.org", "t.me"],
    "Twitter / X": ["x.com", "twitter.com"],
    "LinkedIn": ["linkedin.com"],
    "Dropbox": ["dropbox.com"],
    "Adobe": ["adobe.com"],
    "Spotify": ["spotify.com"],
    "Steam": ["steampowered.com", "steamcommunity.com"],
    "Flipkart": ["flipkart.com"],
}

# Homoglyph character substitution map
HOMOGLYPH_MAP = {
    '0': 'o', '1': 'l', '3': 'e', '4': 'a', '5': 's',
    '7': 't', '8': 'b', '@': 'a', '$': 's', 'v': 'u',
}


def normalize_homoglyphs(text: str) -> str:
    """Normalize common visual character substitutions (leetspeak/homoglyphs)."""
    normalized = []
    text_lower = text.lower()
    i = 0
    while i < len(text_lower):
        # check two chars like 'vv' -> 'w'
        if i < len(text_lower) - 1 and text_lower[i:i+2] == 'vv':
            normalized.append('w')
            i += 2
            continue
        c = text_lower[i]
        normalized.append(HOMOGLYPH_MAP.get(c, c))
        i += 1
    return "".join(normalized)


def levenshtein_distance(s1: str, s2: str) -> int:
    """Compute Levenshtein distance between two strings."""
    if len(s1) < len(s2):
        return levenshtein_distance(s2, s1)
    if len(s2) == 0:
        return len(s1)

    previous_row = range(len(s2) + 1)
    for i, c1 in enumerate(s1):
        current_row = [i + 1]
        for j, c2 in enumerate(s2):
            insertions = previous_row[j + 1] + 1
            deletions = current_row[j] + 1
            substitutions = previous_row[j] + (c1 != c2)
            current_row.append(min(insertions, deletions, substitutions))
        previous_row = current_row
    return previous_row[-1]


def check_brand_impersonation(url_or_domain: str) -> Tuple[Optional[str], bool, Optional[str], Optional[str]]:
    """Analyzes a URL or domain to detect brand typosquatting, homoglyphs, or unauthorized brand keyword usage.
    Returns:
        (brand_name, is_impersonating, reason, official_domain)
    """
    # Clean up input
    target = url_or_domain.lower().strip()
    if not target.startswith(("http://", "https://")):
        target = "https://" + target

    extracted = extract_domain_parts(target)
    domain_part = extracted.domain.lower()
    subdomain_part = extracted.subdomain.lower()
    full_registered_domain = f"{extracted.domain}.{extracted.suffix}".lower()

    if not domain_part:
        return None, False, None, None

    normalized_domain = normalize_homoglyphs(domain_part)

    # Check each registered brand
    for brand_name, official_domains in TRUSTED_BRANDS.items():
        # Check if actual domain or registered domain matches any official domain
        is_official = False
        for off_d in official_domains:
            off_extracted = extract_domain_parts("https://" + off_d)
            off_reg_domain = f"{off_extracted.domain}.{off_extracted.suffix}".lower()
            if full_registered_domain == off_reg_domain:
                is_official = True
                break
            if target.startswith("http"):
                parsed_host = urlparse(target).hostname or ""
                if parsed_host == off_d or parsed_host.endswith("." + off_d):
                    is_official = True
                    break

        if is_official:
            return brand_name, False, "Official brand domain", official_domains[0]

        # Extract brand tokens from all official domains
        primary_domain = official_domains[0]
        brand_keys = []
        for off_d in official_domains:
            key = extract_domain_parts("https://" + off_d).domain.lower()
            if key and key not in brand_keys:
                brand_keys.append(key)

        for brand_key in brand_keys:
            # 1. Exact brand keyword in registered domain but with fake suffix or hyphen
            # Require len >= 3 to prevent 1-2 char keys (e.g., "x", "fb", "wa") from false-matching
            if len(brand_key) >= 3 and (brand_key in domain_part or brand_key in normalized_domain):
                return (
                    brand_name,
                    True,
                    f"Domain '{full_registered_domain}' uses '{brand_key}' brand name in unauthorized domain",
                    primary_domain,
                )

            # 2. Typosquat / Homoglyph check: edit distance <= 2 for domain of similar length
            if len(brand_key) >= 4:
                dist = levenshtein_distance(domain_part, brand_key)
                normalized_dist = levenshtein_distance(normalized_domain, brand_key)
                min_dist = min(dist, normalized_dist)

                if 0 < min_dist <= 2:
                    return (
                        brand_name,
                        True,
                        f"Typosquatting/Homoglyph detected mimicking {brand_name} (similarity distance {min_dist})",
                        primary_domain,
                    )

            # 3. Subdomain deception: e.g., paypal.com.evil-attacker.xyz
            subdomain_tokens = subdomain_part.split(".")
            if len(brand_key) >= 3 and any(tok == brand_key for tok in subdomain_tokens):
                if full_registered_domain not in official_domains:
                    return (
                        brand_name,
                        True,
                        f"Subdomain deception: '{subdomain_part}' attempts to impersonate {brand_name}",
                        primary_domain,
                    )

    return None, False, None, None
