import re
from typing import Tuple

# Regex patterns for sensitive PII (India-focused + global)
CARD_PATTERN = re.compile(r"\b(?:\d{4}[ -]?){3}\d{4}\b")
AADHAAR_PATTERN = re.compile(r"\b[2-9]\d{3}[\s-]?\d{4}[\s-]?\d{4}\b")
PAN_PATTERN = re.compile(r"\b[A-Z]{5}\d{4}[A-Z]\b", re.IGNORECASE)
CODE_LABEL = r"(?:\b(?:otp|one[\s-]?time[\s-]?password|code|pin|cvv|mpin|password|passcode)\b|ओटीपी|पिन|कोड)"
CODE_AFTER_LABEL = re.compile(
    rf"({CODE_LABEL}\s*(?:(?:is|है|आहे)\s*)?[:=–-]?\s*)\b\d{{3,8}}\b",
    re.IGNORECASE,
)
CODE_BEFORE_LABEL = re.compile(
    rf"\b\d{{3,8}}\b(\s+(?:is\s+)?(?:(?:your|the|sign[ -]?in|login|verification|security|for|का|आपका|तुमचा|आपला)\s+){{0,5}}{CODE_LABEL})",
    re.IGNORECASE,
)
UPI_VPA_PATTERN = re.compile(
    r"\b[A-Za-z0-9._-]{2,}@(?:upi|okhdfcbank|okaxis|okicici|oksbi|ybl|ibl|axl|paytm|apl|fbl|sbi|hdfcbank|icici)\b",
    re.IGNORECASE,
)
PHONE_PATTERN = re.compile(r"(?:\+?91[-.\s]?)?\b[6-9]\d{9}\b|(?:\+?\d{1,3}[-.\s]?)?\(?\d{3}\)?[-.\s]?\d{3}[-.\s]?\d{4}\b")
EMAIL_PATTERN = re.compile(r"\b[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Z|a-z]{2,}\b")
ACCOUNT_PATTERN = re.compile(r"\b(?:a/c|acct|account)\s*(?:no\.?|number|#)?\s*[:\s]*(\d{9,18})\b", re.IGNORECASE)
URL_DEFANG_PATTERN = re.compile(r"(https?://)([^\s]+)", re.IGNORECASE)


def redact_pii(text: str) -> str:
    """Mask Aadhaar, PAN, payment cards, bank accounts, OTPs, UPI IDs, phone numbers, and emails.
    Recognizes common formats for these fields.
    """
    if not text:
        return text

    redacted = text

    # Redact Payment Cards (16 digits) before Aadhaar (12 digits)
    redacted = CARD_PATTERN.sub("[CARD_MASKED]", redacted)

    # Redact Bank Account Numbers
    redacted = ACCOUNT_PATTERN.sub("account [ACCT_MASKED]", redacted)

    # Redact Aadhaar Numbers (12 digits)
    redacted = AADHAAR_PATTERN.sub("[AADHAAR_MASKED]", redacted)

    # Redact PAN Numbers
    redacted = PAN_PATTERN.sub("[PAN_MASKED]", redacted)

    # Redact explicit OTP/PIN phrases
    redacted = CODE_AFTER_LABEL.sub(r"\1[OTP_MASKED]", redacted)
    redacted = CODE_BEFORE_LABEL.sub(r"[OTP_MASKED]\1", redacted)

    # Redact UPI VPAs before generic emails
    redacted = UPI_VPA_PATTERN.sub("[UPI_MASKED]", redacted)

    # Redact Emails
    redacted = EMAIL_PATTERN.sub("[EMAIL_MASKED]", redacted)

    # Redact Phone Numbers
    redacted = PHONE_PATTERN.sub("[PHONE_MASKED]", redacted)

    return redacted


def defang_urls(text: str) -> str:
    """Renders URLs non-clickable (e.g. hxxp://example[.]com) for safe family sharing."""
    if not text:
        return text

    def _replace(match: re.Match) -> str:
        proto = match.group(1).lower().replace("http", "hxxp")
        rest = match.group(2).replace(".", "[.]")
        return f"{proto}{rest}"

    return URL_DEFANG_PATTERN.sub(_replace, text)


def redact_and_extract_spans(text: str) -> Tuple[str, bool]:
    """Redacts PII and returns whether any sensitive info was found and masked."""
    redacted = redact_pii(text)
    had_pii = redacted != text
    return redacted, had_pii
