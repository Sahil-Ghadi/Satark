from fastapi import APIRouter, Response
from app.config import settings
from app.models.schemas import HealthResponse
from app.services.fusion import get_models_readiness

router = APIRouter(tags=["Health"])


@router.get("/health", response_model=HealthResponse)
async def health_check(response: Response):
    """Health check endpoint verifying real in-memory ML model readiness."""
    readiness = get_models_readiness()
    if not readiness["ready"]:
        response.status_code = 503
    return HealthResponse(
        status="ok" if readiness["ready"] else "models_unavailable",
        version=settings.APP_VERSION,
        environment=settings.ENVIRONMENT,
        models_loaded=readiness["ready"],
    )
