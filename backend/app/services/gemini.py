import asyncio
import hashlib
import json
import logging
from typing import Any, Dict, List, Optional
import httpx

from app.config import settings
from app.models.schemas import CategoryEnum, SignalItem, VerdictEnum
from app.services.redact import redact_pii

logger = logging.getLogger("phishguard.gemini")

# Explanation cache by input_hash (bounded to avoid unbounded memory growth)
_EXPLANATION_CACHE: Dict[str, Dict[str, Any]] = {}
_EXPLANATION_CACHE_MAX_SIZE = 500


def _cache_explanation(key: str, value: Dict[str, Any]) -> None:
    if len(_EXPLANATION_CACHE) >= _EXPLANATION_CACHE_MAX_SIZE:
        _EXPLANATION_CACHE.clear()
    _EXPLANATION_CACHE[key] = value


def _gemini_rest_url() -> str:
    return (
        "https://generativelanguage.googleapis.com/v1beta/models/"
        f"{settings.GEMINI_MODEL}:generateContent"
    )


def get_cache_key(target: str, lang: str, verdict: str) -> str:
    key_str = f"{target.strip()}:{lang}:{verdict}"
    return hashlib.sha256(key_str.encode("utf-8")).hexdigest()


def generate_template_explanation(
    target: str,
    verdict: VerdictEnum,
    signals: List[SignalItem],
    brand_impersonated: Optional[str] = None,
    lang: str = "en",
) -> Dict[str, Any]:
    """Generates instant, deterministic explanation and actionable advice when Gemini is unavailable or timed out."""
    is_hindi = lang.startswith("hi")

    if verdict == VerdictEnum.SAFE:
        if is_hindi:
            explanation = "इस संदेश या लिंक में कोई स्पष्ट ठगी के लक्षण नहीं मिले। फिर भी, किसी भी अनजान अनुरोध पर कार्रवाई करने से पहले आधिकारिक ऐप या हेल्पलाइन से जाँच लें।"
            advice = [
                "कोई स्पष्ट खतरा नहीं मिला, फिर भी सावधानी रखें।",
                "OTP, PIN या बैंक विवरण कभी भी किसी लिंक या कॉल पर साझा न करें।",
            ]
        else:
            explanation = "No clear red flags were found in the analyzed text or link structure. External sender verification was not confirmed."
            advice = [
                "No clear red flags found, but verify independently if anything feels unexpected.",
                "Never share your OTP, PIN, or banking credentials.",
            ]
    elif verdict == VerdictEnum.DANGEROUS:
        signal_reasons = ", ".join(s.detail for s in signals[:2]) if signals else "deceptive domain characteristics"
        if is_hindi:
            explanation = f"चेतावनी! यह एक खतरनाक फ़िशिंग प्रयास है। {brand_impersonated or 'संस्था'} का रूप बनाकर आपके बैंक/खाते का डेटा चुराने का प्रयास किया जा रहा है ({signal_reasons})।"
            advice = [
                "अपना पासवर्ड, पिन या ओटीपी किसी के साथ साझा न करें।",
                "इस लिंक पर कोई भी जानकारी दर्ज न करें।",
                "आधिकारिक बैंक शाखा या उनके प्रमाणित मोबाइल ऐप से संपर्क करें।"
            ]
        else:
            brand_mention = f"pretending to be {brand_impersonated}" if brand_impersonated else "posing as an authorized service"
            explanation = f"Critical Risk: This link is a confirmed phishing threat {brand_mention}. Identified red flags: {signal_reasons}."
            advice = [
                "Do NOT enter your password, PIN, or OTP.",
                "Do NOT download any apps or attachments from this page.",
                "Verify directly through the company's verified app or helpline."
            ]
    else:  # SUSPICIOUS
        if is_hindi:
            explanation = "यह लिंक संदिग्ध है। इसमें कुछ असामान्य पैटर्न और नए डोमेन के लक्षण हैं जो फ़िशिंग में उपयोग किए जाते हैं।"
            advice = [
                "अतिरिक्त सावधानी बरतें और डीप स्कैन का उपयोग करें।",
                "अनपेक्षित लिंक पर संवेदनशील वित्तीय जानकारी न भरें।"
            ]
        else:
            explanation = "Caution advised: This link exhibits suspicious anomalies (e.g. unverified registrar or high-risk domain patterns)."
            advice = [
                "Perform Deep Scan before interacting with this site.",
                "Never provide payment details on unverified web pages."
            ]

    simple = generate_simple_copy(verdict, brand_impersonated, lang)

    return {
        "explanation": explanation,
        "advice": advice,
        "category": CategoryEnum.BANK_KYC if brand_impersonated else CategoryEnum.OTHER,
        "simple_reason": simple["simple_reason"],
        "simple_verdict": simple["simple_verdict"],
    }


def generate_simple_copy(
    verdict: VerdictEnum,
    brand_impersonated: Optional[str] = None,
    lang: str = "en",
    playbook: Optional[str] = None,
) -> Dict[str, str]:
    """One-sentence copy for Simple Mode (older users). Independent of Gemini."""
    is_hindi = lang.startswith("hi")
    brand = (brand_impersonated or "").split("(")[0].strip() or None

    if verdict == VerdictEnum.SAFE:
        if is_hindi:
            return {
                "simple_verdict": "कोई स्पष्ट खतरा नहीं मिला",
                "simple_reason": "इसमें सामान्य ठगी के लक्षण नहीं मिले। फिर भी अनजान होने पर परिवार या आधिकारिक ऐप से जाँच लें।",
            }
        return {
            "simple_verdict": "No clear red flags found",
            "simple_reason": "No obvious scam patterns were found. If unexpected, verify through the official app.",
        }

    if verdict == VerdictEnum.DANGEROUS:
        if is_hindi:
            if brand:
                reason = f"रुकें। यह {brand} नहीं है। यह लिंक न खोलें।"
            else:
                reason = "रुकें। यह एक ठगी वाला लिंक है। इसे न खोलें।"
            return {"simple_verdict": "मत खोलें", "simple_reason": reason}
        if brand:
            reason = f"Stop. This is not {brand}. Do not open this link."
        else:
            reason = "Stop. This is a scam link. Do not open it."
        return {"simple_verdict": "Do not open", "simple_reason": reason}

    # suspicious
    playbook_hint = {
        "pension": "This looks like a fake pension or PF message.",
        "utility_bill": "This looks like a fake electricity or bill payment page.",
        "kyc_update": "This looks like a fake KYC or bank update page.",
        "tech_support": "This looks like a fake computer support page.",
        "prize": "This looks like a fake prize or lottery page.",
        "courier": "This looks like a fake parcel or delivery page.",
    }
    if is_hindi:
        return {
            "simple_verdict": "सावधान रहें",
            "simple_reason": "यह लिंक संदिग्ध है। परिवार से पूछें, फिर खोलें।",
        }
    return {
        "simple_verdict": "Be careful",
        "simple_reason": playbook_hint.get(playbook or "", "This link looks unusual. Ask family before opening it."),
    }


async def explain_verdict(
    target: str,
    verdict: VerdictEnum,
    risk_score: float,
    signals: List[SignalItem],
    brand_impersonated: Optional[str] = None,
    lang: str = "en",
) -> Dict[str, Any]:
    """Provides plain-language explainability and advice via Gemini with strict PII redaction and timeout fallback."""
    # 1. Check local cache
    cache_key = get_cache_key(target, lang, verdict.value)
    if cache_key in _EXPLANATION_CACHE:
        logger.debug("Returning cached explanation for key %s", cache_key[:8])
        return _EXPLANATION_CACHE[cache_key]

    # 2. Redact all PII before sending to any external API
    redacted_target = redact_pii(target)

    # 3. If no API key configured, use template fallback immediately
    if not settings.GEMINI_API_KEY:
        fallback = generate_template_explanation(redacted_target, verdict, signals, brand_impersonated, lang)
        _cache_explanation(cache_key, fallback)
        return fallback

    # 4. Build prompt
    signals_summary = [f"{s.name}: {s.detail}" for s in signals]
    prompt = f"""
You are Satark, a cybersecurity defense assistant. Explain why this input received the following verdict in a calm, concise, and non-alarmist manner.
Language requested: {lang} (if 'hi', respond in clear Hindi; if 'en', respond in concise English).

Verdict: {verdict.value} (Risk Score: {risk_score:.2f})
Target (Redacted): {redacted_target}
Brand Impersonation Flag: {brand_impersonated or 'None'}
Detected Technical Signals:
{json.dumps(signals_summary, indent=2)}

Respond with JSON adhering to this schema:
{{
  "explanation": "2-3 sentences explaining concretely why it is safe, suspicious, or dangerous.",
  "advice": ["Actionable step 1", "Actionable step 2"],
  "category": "bank_kyc | upi_collect | delivery | prize | job | tech_support | other"
}}
"""

    # 5. Gemini REST call via httpx async — fully non-blocking with proper timeout
    async def _call_gemini_async() -> Dict[str, Any]:
        payload = {
            "contents": [{"parts": [{"text": prompt}]}],
            "generationConfig": {"responseMimeType": "application/json"},
        }
        async with httpx.AsyncClient(timeout=settings.GEMINI_TIMEOUT_SECONDS) as client:
            resp = await client.post(
                _gemini_rest_url(),
                headers={"x-goog-api-key": settings.GEMINI_API_KEY},
                json=payload,
            )
            resp.raise_for_status()
            data = resp.json()
            text = data["candidates"][0]["content"]["parts"][0]["text"]
            return json.loads(text)

    try:
        result = await asyncio.wait_for(
            _call_gemini_async(),
            timeout=settings.GEMINI_TIMEOUT_SECONDS + 1.0,
        )
        parsed_category = CategoryEnum.OTHER
        try:
            parsed_category = CategoryEnum(result.get("category", "other"))
        except ValueError:
            pass

        simple = generate_simple_copy(verdict, brand_impersonated, lang)
        output = {
            "explanation": result.get("explanation", ""),
            "advice": result.get("advice", []),
            "category": parsed_category,
            "simple_reason": simple["simple_reason"],
            "simple_verdict": simple["simple_verdict"],
        }
        _cache_explanation(cache_key, output)
        return output
    except Exception as e:
        logger.warning("Gemini explanation failed or timed out: %s. Using template fallback.", type(e).__name__)
        fallback = generate_template_explanation(redacted_target, verdict, signals, brand_impersonated, lang)
        _cache_explanation(cache_key, fallback)
        return fallback
