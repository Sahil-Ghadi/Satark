from fastapi import APIRouter, HTTPException
from app.models.schemas import AnalyzeResponse, LinkAnalyzeRequest, QRAnalyzeRequest, TextAnalyzeRequest
from app.routers.link import analyze_link
from app.routers.text import analyze_text

router = APIRouter(prefix="/analyze", tags=["QR Analysis"])


@router.post("/qr", response_model=AnalyzeResponse)
async def analyze_qr(payload: QRAnalyzeRequest):
    """Analyzes a QR code payload (quishing prevention) before opening or redirecting."""
    raw = payload.payload.strip()
    if not raw:
        raise HTTPException(status_code=400, detail="QR payload cannot be empty")

    is_url = raw.startswith(("http://", "https://")) or (
        "." in raw and not " " in raw and len(raw) < 200
    )

    if is_url:
        return await analyze_link(
            LinkAnalyzeRequest(
                url=raw,
                source="qr",
                lang=payload.lang,
            )
        )
    else:
        return await analyze_text(
            TextAnalyzeRequest(
                text=raw,
                lang=payload.lang,
            )
        )
