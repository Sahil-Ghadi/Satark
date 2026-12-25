import os
import sys

# Ensure backend root is in sys.path regardless of working directory or uvicorn reloader subprocess
_backend_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _backend_dir not in sys.path:
    sys.path.insert(0, _backend_dir)

import hmac
import logging
import time
from collections import defaultdict, deque
from contextlib import asynccontextmanager
from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import JSONResponse

from app.config import settings
from app.routers import blocklist, check, copilot, deepscan, guard, guardian, health, link, metrics, qr, report, text, voice
from app.services.fusion import load_models

# Setup logging
logging.basicConfig(
    level=logging.INFO if not settings.DEBUG else logging.DEBUG,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger("satark")
# Provider keys and message bodies must never appear in transport logs.
logging.getLogger("httpx").setLevel(logging.WARNING)
logging.getLogger("httpcore").setLevel(logging.WARNING)

# In-memory sliding-window rate limiter per client IP
_RATE_BUCKETS: dict[str, deque[float]] = defaultdict(deque)
_RATE_WINDOW_SECONDS = 60.0


def reset_rate_limiter() -> None:
    """Clears rate limit buckets (used by tests)."""
    _RATE_BUCKETS.clear()


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("Initializing %s v%s...", settings.APP_NAME, settings.APP_VERSION)
    settings.DATA_DIR.mkdir(parents=True, exist_ok=True)
    settings.ML_ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    load_models()
    yield
    logger.info("Shutting down %s...", settings.APP_NAME)


app = FastAPI(
    title=settings.APP_NAME,
    version=settings.APP_VERSION,
    description="Satark mobile safety API",
    lifespan=lifespan,
)


@app.middleware("http")
async def security_and_rate_limit_middleware(request: Request, call_next):
    # Skip rate limiting for health/static/docs and TestClient loopback in automated tests
    path = request.url.path
    client_host = request.client.host if request.client else "unknown"
    forwarded = request.headers.get("x-forwarded-for", "").split(",")[0].strip()
    client_ip = forwarded or client_host

    is_exempt_path = (
        request.method == "GET" and (
            path in ("/", "/health", "/v1/health", "/docs", "/openapi.json", "/v1/capabilities")
            or path.startswith("/static/")
        )
    )
    is_public_probe = (
        request.method == "OPTIONS"
        or (
            request.method == "GET"
            and path in ("/", "/health", "/v1/health", "/docs", "/openapi.json")
        )
    )

    configured_key = settings.SERVICE_KEY.strip()
    if configured_key and not is_public_probe:
        provided = request.headers.get("x-service-key", "").strip()
        if not provided:
            auth_header = request.headers.get("authorization", "").strip()
            if auth_header.lower().startswith("bearer "):
                provided = auth_header[7:].strip()
        if not provided or not hmac.compare_digest(provided, configured_key):
            return JSONResponse(
                status_code=401,
                content={"detail": "Invalid or missing service key."},
            )
    if (
        settings.RATE_LIMIT_ENABLED
        and settings.RATE_LIMIT_PER_MINUTE > 0
        and not is_exempt_path
        and client_host != "testclient"
    ):
        now = time.monotonic()
        bucket = _RATE_BUCKETS[client_ip]
        while bucket and (now - bucket[0]) > _RATE_WINDOW_SECONDS:
            bucket.popleft()
        if len(bucket) >= settings.RATE_LIMIT_PER_MINUTE:
            return JSONResponse(
                status_code=429,
                content={
                    "detail": "Too many requests. Please wait a moment and try again.",
                    "retry_after_seconds": 60,
                },
                headers={"Retry-After": "60"},
            )
        bucket.append(now)

    response = await call_next(request)
    response.headers.setdefault("X-Content-Type-Options", "nosniff")
    response.headers.setdefault("X-Frame-Options", "DENY")
    response.headers.setdefault("Referrer-Policy", "no-referrer")
    return response


# Narrow CORS policy (configure CORS_ORIGINS / CORS_ORIGIN_REGEX in env for external frontend origins)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_origin_regex=settings.CORS_ORIGIN_REGEX or None,
    allow_credentials=False,
    allow_methods=["GET", "POST", "DELETE", "OPTIONS"],
    allow_headers=["Content-Type", "Accept", "Authorization", "X-Service-Key", "X-Satark-Revoke-Token"],
)

# Root level health check for cloud probes & phone connectivity test
app.include_router(health.router)
app.include_router(health.router, prefix=settings.API_V1_STR)

_API_ROUTERS = (
    check.router,
    guardian.router,
    link.router,
    text.router,
    voice.router,
    qr.router,
    deepscan.router,
    blocklist.router,
    metrics.router,
    report.router,
    guard.router,
    copilot.router,
)

# Expose versioned (/v1) routes and unprefixed routes for backwards compatibility
for _router in _API_ROUTERS:
    app.include_router(_router, prefix=settings.API_V1_STR)
    app.include_router(_router)

@app.get("/")
async def root():
    return {"app": settings.APP_NAME, "version": settings.APP_VERSION,
            "platform": "native_mobile", "docs": "/docs", "health": "/health"}


@app.get("/v1/capabilities")
async def capabilities():
    from app.services.fusion import get_models_readiness
    return {"models_ready": get_models_readiness()["ready"],
            "cloud_configured": bool(settings.GEMINI_API_KEY),
            "safe_browsing_configured": bool(settings.SAFE_BROWSING_API_KEY),
            "cloud_availability": "verified_per_request",
            "live_url_checks": "verified_per_request",
            "version": settings.APP_VERSION}
