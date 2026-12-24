import io
import logging
from typing import Any, Dict, Optional
from fastapi import APIRouter, HTTPException, Query
from fastapi.responses import StreamingResponse
from gtts import gTTS
from pydantic import BaseModel, Field
from starlette.concurrency import run_in_threadpool

from app.agent.copilot import generate_vernacular_voice_verdict, process_copilot_command

logger = logging.getLogger("phishguard.copilot_router")

router = APIRouter(prefix="/copilot", tags=["AI Copilot Agent"])


class VoiceVerdict(BaseModel):
    hindi: str = Field(..., description="Vernacular spoken warning in conversational Hindi / Hinglish for elderly & family")
    hindi_devanagari: Optional[str] = Field(default=None, description="Native Devanagari script for authentic native Hindi TTS synthesis")
    marathi: Optional[str] = None
    english: str = Field(..., description="Vernacular spoken warning in conversational English without technical jargon")
    threat_level: str = Field(..., description="'dangerous' | 'suspicious' | 'safe' | 'info'")
    summary_spoken: str = Field(..., description="Spoken warning string matching the active language preference")
    title: str = Field(default="Voice Verdict")
    detected_brand: Optional[str] = None
    action_advice: Optional[str] = None


class CopilotRequest(BaseModel):
    query: str = Field(..., min_length=1, max_length=4000, description="User query or voice transcribed command")
    last_sms_body: Optional[str] = Field(default=None, max_length=4000, description="Explicitly selected SMS, if supplied")
    last_sms_sender: Optional[str] = Field(default=None, description="Sender of most recent device SMS if available")
    recent_sms_list: Optional[list] = Field(default=None, max_length=0, description="Bulk inbox upload is disabled; select one message instead")
    lang: Optional[str] = Field(default="en", description="Preferred spoken vernacular language: 'en' (English) or 'hi' (Hindi/Hinglish)")


class CopilotResponse(BaseModel):
    query: str
    response: str
    tool_used: Optional[str] = None
    tool_output: Optional[Dict[str, Any]] = None
    model_used: Optional[str] = None
    voice_verdict: Optional[VoiceVerdict] = None


class TtsRequest(BaseModel):
    text: str = Field(..., max_length=1000, description="Text or vernacular verdict to read aloud")
    lang: str = Field(default="en", description="Language: 'en' for English, 'hi' for Hindi / Hinglish")


@router.post("/chat", response_model=CopilotResponse)
async def chat_with_copilot(payload: CopilotRequest):
    """Executes the autonomous LLM security copilot agent with tool calling and vernacular voice warnings."""
    context = {}
    if payload.last_sms_body:
        context["last_sms_body"] = payload.last_sms_body
    if payload.last_sms_sender:
        context["last_sms_sender"] = payload.last_sms_sender
    if payload.recent_sms_list:
        context["recent_sms_list"] = payload.recent_sms_list

    preferred_lang = payload.lang or "en"
    result = await process_copilot_command(payload.query, device_context=context, preferred_lang=preferred_lang)

    voice_verdict_obj = None
    if "voice_verdict" in result and result["voice_verdict"]:
        vv = result["voice_verdict"]
        voice_verdict_obj = VoiceVerdict(
            hindi=vv.get("hindi", ""),
            hindi_devanagari=vv.get("hindi_devanagari"),
            marathi=vv.get("marathi"),
            english=vv.get("english", ""),
            threat_level=vv.get("threat_level", "info"),
            summary_spoken=vv.get("summary_spoken", ""),
            title=vv.get("title", "Voice Verdict"),
            detected_brand=vv.get("detected_brand"),
            action_advice=vv.get("action_advice"),
        )

    return CopilotResponse(
        query=result.get("query", payload.query),
        response=result.get("response", ""),
        tool_used=result.get("tool_used"),
        tool_output=result.get("tool_output"),
        model_used=result.get("model_used"),
        voice_verdict=voice_verdict_obj,
    )


@router.get("/tts")
async def stream_vernacular_tts(
    text: str = Query(..., max_length=1000, description="The vernacular warning text to vocalize"),
    lang: str = Query("hi", description="Spoken language: 'hi' (Hindi), 'mr' (Marathi), or 'en' (English)"),
):
    """Streams natural, high-fidelity spoken vernacular audio (MP3) for elderly and family defense."""
    clean_text = text.strip()
    if not clean_text:
        clean_text = "Savdhaan! Satark Security Alert."

    lang_lower = lang.lower()
    if lang_lower.startswith("mr"):
        valid_lang = "mr"
    elif lang_lower.startswith("hi"):
        valid_lang = "hi"
    else:
        valid_lang = "en"

    try:
        fp = io.BytesIO()
        tts = gTTS(text=clean_text, lang=valid_lang, slow=False, timeout=(2, 3))
        await run_in_threadpool(tts.write_to_fp, fp)
        fp.seek(0)
        return StreamingResponse(
            fp,
            media_type="audio/mpeg",
            headers={
                "Content-Disposition": f'inline; filename="voice_verdict_{valid_lang}.mp3"',
                "Cache-Control": "no-store",
            },
        )
    except Exception as e:
        logger.warning("TTS generation unavailable (%s)", type(e).__name__)
        raise HTTPException(status_code=503, detail="Server read-aloud is unavailable.") from e


@router.post("/tts")
async def post_vernacular_tts(payload: TtsRequest):
    """POST wrapper for streaming natural spoken vernacular audio."""
    return await stream_vernacular_tts(text=payload.text, lang=payload.lang)


@router.post("/vernacular-verdict", response_model=VoiceVerdict)
async def generate_standalone_verdict(
    text: str = Query(..., description="Message, SMS, or link to generate voice verdict for"),
    lang: str = Query("hi", description="Preferred language ('hi' or 'en')"),
):
    """Generates a standalone Vernacular Voice Verdict without full conversational history."""
    vv = generate_vernacular_voice_verdict(
        query=text,
        response_text=text,
        device_context={"last_sms_body": text},
        preferred_lang=lang,
    )
    return VoiceVerdict(
        hindi=vv["hindi"],
        hindi_devanagari=vv.get("hindi_devanagari"),
        marathi=vv.get("marathi"),
        english=vv["english"],
        threat_level=vv["threat_level"],
        summary_spoken=vv["summary_spoken"],
        title=vv["title"],
        detected_brand=vv.get("detected_brand"),
        action_advice=vv.get("action_advice"),
    )
