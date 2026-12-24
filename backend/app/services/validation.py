import ipaddress
import re
from urllib.parse import urlsplit, urlunsplit


def web_url(raw: str) -> str:
    """Validate syntax before parsing, DNS, fetching or opening an HTTP(S) target."""
    value = raw.strip()
    if not value or len(value) > 2048 or re.search(r"[\s\x00-\x1f\x7f]", value):
        raise ValueError("Enter a valid website address (maximum 2048 characters).")
    if "://" not in value:
        if re.match(r"^[a-zA-Z][a-zA-Z0-9+.-]*:", value) and not re.match(r"^[^/:]+:\d+(?:/|$)", value):
            raise ValueError("Only HTTP and HTTPS addresses are supported.")
        value = "https://" + value
    try:
        parsed = urlsplit(value)
        if parsed.scheme.lower() not in ("http", "https") or not parsed.hostname:
            raise ValueError()
        host = parsed.hostname.encode("idna").decode("ascii")
        try:
            ipaddress.ip_address(host)
        except ValueError:
            if not re.fullmatch(r"[a-zA-Z0-9](?:[a-zA-Z0-9.-]*[a-zA-Z0-9])?", host) or ".." in host:
                raise ValueError()
        _ = parsed.port
        return urlunsplit((parsed.scheme.lower(), parsed.netloc, parsed.path, parsed.query, parsed.fragment))
    except (ValueError, UnicodeError):
        raise ValueError("Enter a valid HTTP or HTTPS website address.") from None
