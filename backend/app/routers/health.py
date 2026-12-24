from fastapi import APIRouter
from app.config import settings
from app.models.schemas import HealthResponse
from app.services.fusion import get_models_readiness

router = APIRouter(tags=["Health"])


@router.get("/health", response_model=HealthResponse)
async def health_check():
    """Health check endpoint verifying real in-memory ML model readiness."""
    readiness = get_models_readiness()
    return HealthResponse(
        status="ok",
        version=settings.APP_VERSION,
        environment=settings.ENVIRONMENT,
        models_loaded=readiness["ready"],
    )
