from fastapi import APIRouter
from app.models.schemas import GuardCheckRequest, GuardCheckResponse, VerdictEnum
from app.services.blocklist import is_domain_blocklisted

router = APIRouter(prefix="/guard", tags=["Transaction Guard"])


@router.post("/check", response_model=GuardCheckResponse)
async def check_payment_guard(payload: GuardCheckRequest):
    """Transaction Guard analysis to prevent financial fraud resulting from recent phishing clicks."""
    payee_clean = payload.payee.strip().lower()

    # Check if payee domain or address is blocklisted
    is_blocked, _ = is_domain_blocklisted(payee_clean)
    if is_blocked:
        return GuardCheckResponse(
            allowed=False,
            risk_level=VerdictEnum.DANGEROUS,
            cooling_off_seconds=300,  # 5 minute hard cool-off
            warning_title="High Risk Transfer Intercepted",
            reason=f"Payee '{payload.payee}' matches an active fraudulent recipient in the threat blocklist.",
        )

    # Check if recent scans had high risk within session
    if payload.recent_scan_ids:
        # A recent suspicious link click was registered in this active session
        return GuardCheckResponse(
            allowed=False,
            risk_level=VerdictEnum.SUSPICIOUS,
            cooling_off_seconds=60,  # 60 second cooling-off period
            warning_title="Cooling-off Period Triggered",
            reason="You recently accessed an unverified or suspicious link. For your security, this transaction is paused for 60 seconds.",
        )

    # Safe to proceed
    return GuardCheckResponse(
        allowed=True,
        risk_level=VerdictEnum.SAFE,
        cooling_off_seconds=0,
        reason="No immediate correlation with known phishing activity or flagged destinations.",
    )
