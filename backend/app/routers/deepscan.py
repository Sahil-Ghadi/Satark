from fastapi import APIRouter
from fastapi.responses import StreamingResponse
from app.agent.graph import run_deep_scan_streaming
from app.models.schemas import DeepScanRequest

router = APIRouter(tags=["Deep Scan"])


@router.post("/deepscan")
async def start_deep_scan(payload: DeepScanRequest):
    """Initiates an autonomous Deep Scan investigation agent on the target URL.
    Returns a Server-Sent Events (SSE) stream of real-time progress steps, concluding with the synthesized threat report.
    """
    target_url = payload.url or f"https://target-{payload.scan_id}.xyz"

    async def event_generator():
        async for step_json in run_deep_scan_streaming(payload.scan_id, target_url):
            yield f"data: {step_json}\n\n"

    return StreamingResponse(
        event_generator(),
        media_type="text/event-stream",
        headers={
            "Cache-Control": "no-cache",
            "Connection": "keep-alive",
            "X-Accel-Buffering": "no",
        },
    )
