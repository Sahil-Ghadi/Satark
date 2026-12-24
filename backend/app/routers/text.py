"""Compatibility adapter over Satark's single grounded message policy."""
from fastapi import APIRouter, HTTPException
from app.models.schemas import AnalyzeResponse, TextAnalyzeRequest, SignalItem
from app.services.message_check import analyze_hindi_first_message
from app.services.store import remember_scan
from app.services.text_features import extract_urls_from_text, extract_text_highlights
from app.services.url_normalize import registered_domain_of

router = APIRouter(prefix="/analyze", tags=["Analysis"])


@router.post("/text", response_model=AnalyzeResponse)
async def analyze_text(payload: TextAnalyzeRequest):
    if not payload.text.strip():
        raise HTTPException(400, "Text cannot be empty")
    data = await analyze_hindi_first_message(payload.text, payload.sender, payload.lang)
    lang = payload.lang if payload.lang in ("hi", "mr", "en") else "en"
    urls = extract_urls_from_text(payload.text)
    remember_scan(data["scan_id"], data["verdict"], urls[0] if urls else None)
    return AnalyzeResponse(
        scan_id=data["scan_id"], verdict=data["verdict"], risk_score=data["risk_score"],
        confidence=0.65, category="other", explanation=data[f"observed_reason_{lang}"],
        advice=[data[f"one_next_step_{lang}"]], highlights=extract_text_highlights(payload.text),
        signals=[SignalItem(name=x["tag"],weight=0,detail=x[f"label_{lang}"]) for x in data["text_evidence"]],
        redirect_chain=urls, deep_scan_available=bool(urls),
        registered_domain=registered_domain_of(urls[0]) if urls else None,
        final_url=urls[0] if urls else None, simple_reason=data[f"observed_reason_{lang}"],
        simple_verdict=data[f"verdict_{lang}"],
    )
