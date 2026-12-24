from fastapi import APIRouter, Query
from app.models.schemas import BlocklistCheckResponse
from app.services.blocklist import is_domain_blocklisted

router = APIRouter(prefix="/blocklist", tags=["Blocklist"])


@router.get("/check", response_model=BlocklistCheckResponse)
async def check_domain(domain: str = Query(..., description="Domain name or URL to check")):
    """Fast cache and registry lookup to verify if a domain is on the community or threat intel blocklist."""
    is_blocked, entry = is_domain_blocklisted(domain)
    return BlocklistCheckResponse(
        domain=domain,
        is_blocked=is_blocked,
        source=entry.get("source") if entry else None,
        report_count=entry.get("report_count", 0) if entry else 0,
    )
