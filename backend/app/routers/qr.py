from fastapi import APIRouter, HTTPException
from app.models.schemas import AnalyzeResponse, LinkAnalyzeRequest, QRAnalyzeRequest, TextAnalyzeRequest
from app.routers.link import analyze_link
from app.routers.text import analyze_text
from app.services.payments import inspect_payment
from app.services.store import remember_scan
from urllib.parse import urlsplit
import uuid

router = APIRouter(prefix="/analyze", tags=["QR Analysis"])


@router.post("/qr")
async def analyze_qr(payload: QRAnalyzeRequest):
    """Analyzes a QR code payload (quishing prevention) before opening or redirecting."""
    raw = payload.payload.strip()
    if not raw:
        raise HTTPException(status_code=400, detail="QR payload cannot be empty")

    try:
        scheme = urlsplit(raw).scheme.lower()
    except ValueError:
        raise HTTPException(422, "Malformed QR website address.") from None
    if scheme == "upi":
        try:
            payment = inspect_payment(raw)
        except ValueError as error:
            raise HTTPException(422, str(error)) from None
        scan_id = f"pay_{uuid.uuid4().hex[:12]}"
        remember_scan(scan_id, payment["risk_level"])
        return {"scan_id":scan_id,"kind":"payment","payment":payment,
                "explanation":"Payment preview only. Recipient identity is not verified. Satark does not authorise or block bank transfers."}
    if scheme and scheme not in ("http", "https") and ("://" in raw or scheme in ("javascript","data","file","wifi","mailto","tel","sms","geo","begin")):
        raise HTTPException(422, "This QR type cannot be analyzed. Only text, websites and UPI payment links are supported.")

    is_url = raw.lower().startswith(("http://", "https://")) or (
        "." in raw and not any(c.isspace() for c in raw) and len(raw) < 200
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
