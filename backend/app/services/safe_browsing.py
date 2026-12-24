import logging
from typing import Any, Dict
import httpx

from app.config import settings

logger = logging.getLogger("phishguard.safe_browsing")

SAFE_BROWSING_URL = "https://safebrowsing.googleapis.com/v4/threatMatches:find"


async def check_safe_browsing(url: str) -> Dict[str, Any]:
    """Queries Google Safe Browsing API v4 for known threats (malware, social engineering, unwanted software).
    Falls back gracefully if API key is not configured or network error occurs.
    """
    api_key = settings.SAFE_BROWSING_API_KEY
    if not api_key:
        return {"hit": False, "threats": [], "checked": False}

    payload = {
        "client": {
            "clientId": "phishguard-app",
            "clientVersion": settings.APP_VERSION,
        },
        "threatInfo": {
            "threatTypes": [
                "MALWARE",
                "SOCIAL_ENGINEERING",
                "UNWANTED_SOFTWARE",
                "POTENTIALLY_HARMFUL_APPLICATION",
            ],
            "platformTypes": ["ANY_PLATFORM"],
            "threatEntryTypes": ["URL"],
            "threatEntries": [{"url": url}],
        },
    }

    try:
        async with httpx.AsyncClient(timeout=settings.STATIC_FETCH_TIMEOUT_SECONDS) as client:
            resp = await client.post(f"{SAFE_BROWSING_URL}?key={api_key}", json=payload)
            if resp.status_code == 200:
                data = resp.json()
                matches = data.get("matches", [])
                threat_types = [m.get("threatType") for m in matches if "threatType" in m]
                return {
                    "hit": len(matches) > 0,
                    "threats": threat_types,
                    "checked": True,
                }
            else:
                logger.warning("Safe Browsing API returned status %d", resp.status_code)
                return {"hit": False, "threats": [], "checked": False}
    except Exception as e:
        logger.debug("Safe Browsing lookup failed: %s", e)
        return {"hit": False, "threats": [], "checked": False}
