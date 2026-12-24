from fastapi import APIRouter, HTTPException
from app.models.schemas import ReportRequest
from app.services.store import get_scan, submit_report

router = APIRouter(tags=["Reporting"])

@router.post("/report")
async def report_threat(payload: ReportRequest):
    """Persist a deduplicated report; a report alone never globally blocks a site."""
    if not get_scan(payload.scan_id):
        raise HTTPException(404, "Scan not found or older than 24 hours. Check it again before reporting.")
    return {
        "status": "submitted",
        "message": "Report saved for review. Community blocking is not automatic.",
        "report_id": submit_report(payload.scan_id, payload.kind),
    }
