import time
from fastapi import APIRouter
from app.models.schemas import ReportRequest

router = APIRouter(tags=["Reporting"])

# In-memory record of reports
_REPORTS_STORE = []


@router.post("/report")
async def report_threat(payload: ReportRequest):
    """Submits a user community threat report for a flagged or suspicious scan."""
    report_entry = {
        "report_id": f"rep_{len(_REPORTS_STORE) + 1}",
        "scan_id": payload.scan_id,
        "kind": payload.kind,
        "comment": payload.comment,
        "created_at": time.time(),
    }
    _REPORTS_STORE.append(report_entry)

    # In a full flow, scan_id points to domain; if domain is found, promote report count
    return {
        "status": "success",
        "message": "Report received and added to threat intelligence review.",
        "report_id": report_entry["report_id"],
    }
