from fastapi import APIRouter
from app.models.schemas import GuardCheckRequest, GuardCheckResponse, VerdictEnum
from app.services.store import get_scan
from fastapi import HTTPException

router = APIRouter(prefix="/guard", tags=["Transaction Guard"])


@router.post("/check", response_model=GuardCheckResponse)
async def check_payment_guard(payload: GuardCheckRequest):
    """Advisory pause based on actual recent checks; recipient identity is unverified."""
    scans = [get_scan(scan_id) for scan_id in payload.recent_scan_ids]
    if any(scan is None for scan in scans):
        raise HTTPException(400, "A referenced scan is unknown or expired. Check it again.")
    if any(scan["verdict"] in ("suspicious", "dangerous") for scan in scans):
        # A recent suspicious link click was registered in this active session
        return GuardCheckResponse(
            allowed=False,
            risk_level=VerdictEnum.SUSPICIOUS,
            cooling_off_seconds=60,  # 60 second cooling-off period
            warning_title="Pause and verify this payment",
            reason="A recent check found risk. Wait 60 seconds and verify the recipient. Satark does not control your banking app.",
        )

    # Safe to proceed
    return GuardCheckResponse(
        allowed=True,
        risk_level=VerdictEnum.SAFE,
        cooling_off_seconds=0,
        reason="No correlated warning was found. Recipient identity is not verified; check the name and amount in your UPI app.",
    )
