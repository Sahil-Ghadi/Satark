import re
from typing import List
from app.models.schemas import HighlightItem

# Red-flag indicators for smishing/phishing texts in English and Hinglish
URGENCY_PATTERNS = [
    (re.compile(r"\b(?:urgent|immediately|within\s+\d+\s*(?:hours|hrs|mins|minutes)|expires\s+today|act\s+now|last\s+chance|account\s+will\s+be\s+blocked|suspended|deactivated)\b", re.IGNORECASE), "Urgency & pressure tactic"),
    (re.compile(r"\b(?:kyc\s+suspended|pan\s+update|kyc\s+incomplete|link\s+aadhaar|aadhaar\s+suspended)\b", re.IGNORECASE), "Bank/KYC suspension threat"),
    (re.compile(r"\b(?:otp|one\s*time\s*password|pin|cvv|secret\s*code|share\s*otp)\b", re.IGNORECASE), "Request for credential or OTP"),
    (re.compile(r"\b(?:won|lottery|prize|reward\s*points|cashback|credited\s*rs|claim\s*now|congratulations)\b", re.IGNORECASE), "Fake reward / prize lure"),
    (re.compile(r"\b(?:electricity\s+bill|power\s+cut|connection\s+disconnected|bill\s+due)\b", re.IGNORECASE), "Electricity / utility bill scam"),
    (re.compile(r"\b(?:apk|install\s*app|anydesk|teamviewer|rustdesk|quicksupport)\b", re.IGNORECASE), "Malicious app / remote access request"),
    (re.compile(r"\b(?:aapka\s+account\s+band|turant\s+update\s+kare|paisa\s+jeeta|inaam)\b", re.IGNORECASE), "Hinglish scam keyword"),
]

# URL extraction regex
URL_REGEX = re.compile(
    r"(?:https?://[^\s]+|www\.[^\s]+|(?:[a-zA-Z0-9-]+\.)+(?:com|in|org|net|xyz|top|site|buzz|online|top|club|co|io|gov|edu)[^\s]*)",
    re.IGNORECASE
)


def extract_urls_from_text(text: str) -> List[str]:
    """Finds all URL patterns in a message or SMS."""
    matches = URL_REGEX.findall(text)
    clean_urls = []
    for m in matches:
        cleaned = m.rstrip(".,;!?'\")")
        if not cleaned.startswith(("http://", "https://")):
            cleaned = "https://" + cleaned
        clean_urls.append(cleaned)
    return clean_urls


def extract_text_highlights(text: str) -> List[HighlightItem]:
    """Finds spans of suspicious phrases in the text with start/end character offsets."""
    highlights: List[HighlightItem] = []
    seen_spans = set()

    for pattern, reason in URGENCY_PATTERNS:
        for match in pattern.finditer(text):
            start, end = match.span()
            # Prevent overlapping duplicate spans
            if any(s <= start and end <= e for s, e in seen_spans):
                continue
            seen_spans.add((start, end))
            highlights.append(HighlightItem(start=start, end=end, reason=reason))

    # Also highlight links embedded in SMS
    for match in URL_REGEX.finditer(text):
        start, end = match.span()
        if not any(s <= start and end <= e for s, e in seen_spans):
            seen_spans.add((start, end))
            highlights.append(HighlightItem(start=start, end=end, reason="Embedded link in message"))

    # Sort by start offset
    highlights.sort(key=lambda x: x.start)
    return highlights
