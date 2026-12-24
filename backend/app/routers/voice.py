import base64
import logging
import uuid
import re
from typing import List, Optional
from fastapi import APIRouter, File, Form, HTTPException, UploadFile
import httpx
from pydantic import BaseModel, Field

from app.config import settings
from app.models.schemas import HighlightItem, SignalItem, VerdictEnum
from app.services.fusion import predict_text_probability
from app.services.text_features import extract_text_highlights
from app.services.message_check import analyze_hindi_first_message, CREDENTIAL, SHARE, SAME_CLAUSE
from app.services.store import remember_scan

logger = logging.getLogger("phishguard.voice")

router = APIRouter(prefix="/analyze", tags=["Voice Analysis"])


class VoiceIntent(BaseModel):
    name: str
    detected: bool
    confidence: float
    evidence: str


class ManipulationRadar(BaseModel):
    urgency: float
    authority: float
    fear: float
    isolation: float
    financial_demand: float


class VoiceAnalyzeResponse(BaseModel):
    scan_id: str
    transcript: str
    verdict: VerdictEnum
    risk_score: float
    confidence: float
    detected_intents: List[VoiceIntent]
    signals: List[SignalItem]
    highlights: List[HighlightItem]
    explanation: str
    advice: List[str]
    manipulation_radar: ManipulationRadar
    scam_type: str
    message_check: dict = Field(default_factory=dict)


# Comprehensive real-world fraud playbooks (Digital Arrest, Utility Disconnection, AnyDesk, Job Task, Emergency)
VISHING_PLAYBOOKS = {
    "digital_arrest": {
        "title": "Digital Arrest / Legal Coercion Scam",
        "keywords": [
            "cbi", "cyber crime", "police station", "customs", "illegal package",
            "drugs found", "passport seized", "arrest warrant", "skype call",
            "video statement", "digital custody", "supreme court", "narcotics",
            "money laundering", "fir registered", "do not disconnect"
        ],
        "weight": 0.50,
        "advice": [
            "Hang up immediately! Indian law enforcement NEVER arrests anyone via video call or Skype.",
            "Never transfer any 'security deposit' or 'bail verification' funds.",
            "Report immediately to cybercrime.gov.in (Helpline: 1930)."
        ],
    },
    "otp_credential_theft": {
        "title": "OTP / Credential Extraction Scam",
        "keywords": [
            "otp", "one time password", "6 digit", "verification code", "share pin",
            "card expiry", "cvv", "atm pin", "read out the code", "sms code", "security code"
        ],
        "weight": 0.50,
        "advice": [
            "Do NOT read or share the OTP with anyone under any circumstances.",
            "Banks, couriers, and telecoms will NEVER call asking for your OTP or CVV.",
            "If shared, immediately lock your debit card via your mobile banking app."
        ],
    },
    "remote_access_takeover": {
        "title": "Remote Device Access / AnyDesk Trap",
        "keywords": [
            "anydesk", "teamviewer", "rustdesk", "quicksupport", "screen share",
            "install this app", "download support app", "share 9 digit id", "allow permission",
            "remote control", "mobile support apk"
        ],
        "weight": 0.50,
        "advice": [
            "Do NOT install any screen-sharing or remote management app.",
            "If already installed, turn off Wi-Fi/Mobile Data immediately and uninstall the app.",
            "A remote app gives scammers full access to your bank apps and incoming SMS."
        ],
    },
    "utility_disconnection": {
        "title": "Electricity / SIM Disconnection Fraud",
        "keywords": [
            "electricity power cut", "power disconnected", "9:30 pm", "unpaid bill",
            "electricity officer", "update electricity bill", "sim block", "trai disconnection",
            "kyc verification bill", "call this electricity officer"
        ],
        "weight": 0.40,
        "advice": [
            "Electricity boards never send personal mobile numbers for bill clearance.",
            "Check your official state electricity portal or mobile app directly.",
            "Never dial the mobile number provided by the caller."
        ],
    },
    "bank_kyc_expiry": {
        "title": "Bank Account Suspension / KYC Expiry",
        "keywords": [
            "sbi head office", "bank manager", "account blocked", "kyc expired",
            "pancard update", "rbi notice", "account frozen", "debit card block",
            "unblock account", "re-kyc"
        ],
        "weight": 0.40,
        "advice": [
            "Banks never threaten immediate same-day account freezes over unexpected phone calls.",
            "Visit your branch in person or use the official mobile banking app.",
            "Do not click any SMS link sent during the call."
        ],
    },
    "family_emergency_deepfake": {
        "title": "Family Emergency / Urgent Bail Trap",
        "keywords": [
            "son arrested", "accident in hospital", "urgent medical emergency",
            "send money for operation", "police custody bail", "in deep trouble",
            "daughter accident", "lawyer calling"
        ],
        "weight": 0.45,
        "advice": [
            "Stay calm. Contact your family member directly on their known regular phone number.",
            "Call another close friend or relative to cross-verify whereabouts.",
            "Never send UPI funds in panic before independent physical confirmation."
        ],
    },
    "lottery_task_cashback": {
        "title": "Lottery / Work-from-Home Commission Trap",
        "keywords": [
            "lottery winner", "kbc prize", "claim cashback", "youtube like task",
            "pre-paid commission", "earn 3000 daily", "part time job", "pay 1 rupee test",
            "telegram task group"
        ],
        "weight": 0.35,
        "advice": [
            "Unsolicited prizes and pre-paid high-return tasks are always financial scams.",
            "Legitimate job platforms do not communicate primarily via Telegram tasks.",
            "Never transfer 'handling charges' to receive a prize."
        ],
    },
}


def analyze_transcript_vishing(transcript: str) -> VoiceAnalyzeResponse:
    """Analyzes transcript for social engineering coercion, intimidation tactics, and intent patterns."""
    scan_id = f"voice_{uuid.uuid4().hex[:10]}"
    clauses = re.split(r"[.!?।\n]|\bbut\b|लेकिन|पण", transcript.lower())
    protective = re.compile(r"(?:never|do not|don't|does not).{0,30}(?:ask|share|disclose)|(?:शेयर|शेअर|साझा).{0,15}(?:न करें|मत करें|करू नका)")
    lower = " ".join(c for c in clauses if not protective.search(c))

    detected_intents: List[VoiceIntent] = []
    signals: List[SignalItem] = []
    scam_types_found: List[str] = []
    combined_advice: List[str] = []

    urgency_hits = 0
    authority_hits = 0
    fear_hits = 0
    isolation_hits = 0
    financial_hits = 0

    # Scan through playbooks
    for playbook_key, playbook in VISHING_PLAYBOOKS.items():
        matched = [kw for kw in playbook["keywords"] if kw in lower]
        if playbook_key == "otp_credential_theft" and not re.search(rf"(?:{SHARE}{SAME_CLAUSE}{CREDENTIAL}|{CREDENTIAL}{SAME_CLAUSE}{SHARE})", lower, re.I):
            matched = []
        if matched:
            confidence = min(0.99, 0.70 + len(matched) * 0.08)
            detected_intents.append(
                VoiceIntent(
                    name=playbook_key,
                    detected=True,
                    confidence=confidence,
                    evidence=f"Matched: {', '.join(matched[:3])}",
                )
            )
            signals.append(
                SignalItem(
                    name=playbook["title"],
                    weight=playbook["weight"],
                    detail=f"Audio matched {playbook['title']}: '{matched[0]}'",
                )
            )
            scam_types_found.append(playbook["title"])
            combined_advice.extend(playbook["advice"])

    # Score psychological pressure markers
    if any(k in lower for k in ["immediately", "right now", "10 minutes", "urgent", "tonight", "soon"]):
        urgency_hits += 1
    if any(k in lower for k in ["cbi", "police", "rbi", "court", "officer", "manager", "head office"]):
        authority_hits += 1
    if any(k in lower for k in ["arrest", "blocked", "jail", "illegal", "seized", "trouble", "frozen"]):
        fear_hits += 1
    if any(k in lower for k in ["do not disconnect", "keep confidential", "isolated", "dont tell"]):
        isolation_hits += 1
    if any(k in lower for k in ["otp", "transfer", "pay", "fee", "penalty", "deposit", "money"]):
        financial_hits += 1

    radar = ManipulationRadar(
        urgency=round(min(1.0, urgency_hits * 0.5 + (0.4 if len(detected_intents) > 0 else 0.0)), 2),
        authority=round(min(1.0, authority_hits * 0.5), 2),
        fear=round(min(1.0, fear_hits * 0.5), 2),
        isolation=round(min(1.0, isolation_hits * 0.8), 2),
        financial_demand=round(min(1.0, financial_hits * 0.45), 2),
    )

    # ML text probability as baseline
    ml_prob = predict_text_probability(transcript)
    highlights = extract_text_highlights(transcript)

    has_critical = any(
        i.name in ("digital_arrest", "otp_credential_theft", "remote_access_takeover")
        for i in detected_intents
    )

    if has_critical or len(detected_intents) >= 2:
        risk_score = max(0.88, ml_prob)
        verdict = VerdictEnum.DANGEROUS
        primary_scam = scam_types_found[0] if scam_types_found else "High-Risk Vishing Attack"
        explanation = (
            f"Dangerous Social Engineering Detected ({primary_scam}): The caller is applying intense psychological "
            f"coercion, false authority, or demanding credentials/remote access. Do not cooperate."
        )
    elif len(detected_intents) == 1:
        risk_score = max(0.68, ml_prob)
        verdict = VerdictEnum.SUSPICIOUS
        primary_scam = scam_types_found[0] if scam_types_found else "Suspicious Unsolicited Call"
        explanation = (
            f"Suspicious Call Pattern ({primary_scam}): Caller shows suspicious urgency or unverified claims. "
            f"Exercise extreme caution before sharing any details."
        )
    else:
        risk_score = min(0.18, ml_prob)
        verdict = VerdictEnum.SAFE
        primary_scam = "No Known Fraud Playbook"
        explanation = "No clear red flags found in the transcript. Caller identity and missing audio could not be verified."
        combined_advice = [
            "No immediate red flags detected.",
            "Continue exercising routine vigilance with unfamiliar numbers."
        ]

    # De-duplicate advice
    final_advice = list(dict.fromkeys(combined_advice))[:4]

    return VoiceAnalyzeResponse(
        scan_id=scan_id,
        transcript=transcript,
        verdict=verdict,
        risk_score=round(risk_score, 4),
        confidence=0.65,
        detected_intents=detected_intents,
        signals=signals,
        highlights=highlights,
        explanation=explanation,
        advice=final_advice,
        manipulation_radar=radar,
        scam_type=scam_types_found[0] if scam_types_found else "Standard Voice Query",
    )


async def transcribe_audio_with_gemini(audio_bytes: bytes, mime_type: str = "audio/mp3") -> Optional[str]:
    """Transcribes audio using Gemini multimodal API if key is present."""
    if not settings.GEMINI_API_KEY:
        return None
    try:
        b64_audio = base64.b64encode(audio_bytes).decode("utf-8")
        prompt = (
            "Listen to this audio call recording. Transcribe the spoken conversation accurately into English/Hindi text. "
            "Output ONLY the transcribed conversation text, nothing else."
        )
        payload = {
            "contents": [
                {
                    "parts": [
                        {"text": prompt},
                        {
                            "inlineData": {
                                "mimeType": mime_type,
                                "data": b64_audio,
                            }
                        },
                    ]
                }
            ]
        }
        gemini_url = (
            "https://generativelanguage.googleapis.com/v1beta/models/"
            f"{settings.GEMINI_MODEL}:generateContent"
        )
        async with httpx.AsyncClient(timeout=10.0) as client:
            resp = await client.post(gemini_url, headers={"x-goog-api-key": settings.GEMINI_API_KEY}, json=payload)
            if resp.status_code == 200:
                data = resp.json()
                text = data["candidates"][0]["content"]["parts"][0]["text"]
                return text.strip()
    except Exception as e:
        logger.warning("Gemini audio transcription unavailable: %s", type(e).__name__)
    return None


@router.post("/voice", response_model=VoiceAnalyzeResponse)
async def analyze_voice(
    file: Optional[UploadFile] = File(None),
    transcript: Optional[str] = Form(None),
    lang: str = Form("hi"),
):
    """Analyzes call recording audio file or live transcript for fraud intent, coercion, and vishing playbooks.
    Never fabricates a transcript when audio transcription is unavailable or input is missing.
    """
    # 1. Direct transcript provided (from live on-device speech-to-text or pasted text)
    if transcript and transcript.strip():
        if len(transcript) > settings.MAX_MESSAGE_CHARS:
            raise HTTPException(413, "Transcript is too long to check in full.")
        return await inspect_transcript(transcript.strip(), lang)

    # 2. Audio file uploaded (.mp3, .wav, .m4a)
    if file:
        content = await file.read(15 * 1024 * 1024 + 1)
        if len(content) > 15 * 1024 * 1024:
            raise HTTPException(413, "Audio is limited to 15 MB. Upload a shorter excerpt.")
        if not content:
            raise HTTPException(
                status_code=400,
                detail={
                    "status": "empty_audio",
                    "message": "Uploaded audio file is empty. Please upload a valid recording or paste the transcript.",
                },
            )
        mime_type = file.content_type or "audio/mpeg"
        if not mime_type.startswith("audio/"):
            raise HTTPException(415, "Choose an audio recording (MP3, WAV, M4A or OGG).")

        if settings.GEMINI_API_KEY:
            transcribed = await transcribe_audio_with_gemini(content, mime_type=mime_type)
            if transcribed and len(transcribed.strip()) > 3:
                if len(transcribed) > settings.MAX_MESSAGE_CHARS:
                    raise HTTPException(413, "Transcription is too long to check in full. Upload a shorter excerpt.")
                return await inspect_transcript(transcribed.strip(), lang)

        raise HTTPException(
            status_code=503,
            detail={
                "status": "transcription_unavailable",
                "message": "Audio transcription is currently unavailable. Please retry or type/paste what the caller said.",
            },
        )

    # 3. Missing input: reject honestly instead of returning a scripted verdict
    raise HTTPException(
        status_code=400,
        detail={
            "status": "missing_input",
            "message": "Provide either an audio file or a call transcript to analyze.",
        },
    )


async def inspect_transcript(transcript, lang):
    result = analyze_transcript_vishing(transcript)
    grounded = await analyze_hindi_first_message(transcript, lang=lang)
    # Keep proven voice-specific intent findings, without exposing a second conflicting verdict.
    if result.verdict == VerdictEnum.DANGEROUS and grounded["verdict"] != "dangerous":
        grounded["verdict"] = "dangerous"
        grounded["verdict_code"] = "high_risk"
        grounded["risk_score"] = max(grounded["risk_score"], result.risk_score)
        for code, label in {"en":"High risk — verify the caller independently", "hi":"खतरा — कॉल करने वाले की स्वतंत्र जाँच करें", "mr":"धोका — कॉल करणाऱ्याची स्वतंत्र पडताळणी करा"}.items():
            grounded[f"verdict_{code}"] = label
            grounded[f"observed_reason_{code}"] = label
            step = {"en":"Do not share credentials or send money. Verify the caller independently.",
                    "hi":"गुप्त जानकारी या पैसे न दें। कॉलर की स्वतंत्र जाँच करें।",
                    "mr":"गुप्त माहिती किंवा पैसे देऊ नका. कॉलरची स्वतंत्र पडताळणी करा."}[code]
            grounded[f"one_next_step_{code}"] = step
            grounded[f"family_summary_{code}"] = f"Satark\n{label}\n{step}"
            grounded[{"en":"spoken_english","hi":"spoken_hindi","mr":"spoken_marathi"}[code]] = f"{label}. {step}"
    result.verdict = VerdictEnum(grounded["verdict"])
    result.risk_score = grounded["risk_score"]
    result.message_check = grounded
    remember_scan(grounded["scan_id"], grounded["verdict"])
    result.scan_id = grounded["scan_id"]
    return result

