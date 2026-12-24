import os
import sys

# Ensure backend root is in sys.path regardless of working directory or uvicorn reloader subprocess
_backend_dir = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
if _backend_dir not in sys.path:
    sys.path.insert(0, _backend_dir)

import logging
import time
from collections import defaultdict, deque
from contextlib import asynccontextmanager
from html import escape
from pathlib import Path
from fastapi import FastAPI, Form, Request
from fastapi.middleware.cors import CORSMiddleware
from fastapi.responses import HTMLResponse, JSONResponse, Response

from app.config import settings
from app.routers import blocklist, check, copilot, deepscan, guard, guardian, health, link, metrics, qr, report, text, voice
from app.services.fusion import load_models

# Setup logging
logging.basicConfig(
    level=logging.INFO if not settings.DEBUG else logging.DEBUG,
    format="%(asctime)s [%(levelname)s] %(name)s: %(message)s",
)
logger = logging.getLogger("phishguard")

# In-memory sliding-window rate limiter per client IP
_RATE_BUCKETS: dict[str, deque[float]] = defaultdict(deque)
_RATE_WINDOW_SECONDS = 60.0


def reset_rate_limiter() -> None:
    """Clears rate limit buckets (used by tests)."""
    _RATE_BUCKETS.clear()


@asynccontextmanager
async def lifespan(app: FastAPI):
    logger.info("Initializing %s v%s...", settings.APP_NAME, settings.APP_VERSION)
    settings.ML_ARTIFACTS_DIR.mkdir(parents=True, exist_ok=True)
    load_models()
    yield
    logger.info("Shutting down %s...", settings.APP_NAME)


app = FastAPI(
    title=settings.APP_NAME,
    version=settings.APP_VERSION,
    description="Backend API for PhishGuard - Hindi-First AI Scam & Link Safety Assistant",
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
            path in ("/", "/app", "/health", "/v1/health", "/docs", "/openapi.json", "/manifest.json", "/sw.js", "/icon.svg")
            or path.startswith("/static/")
        )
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


# Narrow CORS policy (configure CORS_ORIGINS in env for external frontend origins)
app.add_middleware(
    CORSMiddleware,
    allow_origins=settings.CORS_ORIGINS,
    allow_credentials=False,
    allow_methods=["GET", "POST", "DELETE", "OPTIONS"],
    allow_headers=["Content-Type", "Accept", "Authorization"],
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

_WEB_DIR = Path(__file__).resolve().parent / "web"


def _render_message_page(shared_message: str = "") -> str:
    page = (_WEB_DIR / "index.html").read_text(encoding="utf-8")
    return page.replace("<!-- SHARED_MESSAGE -->", escape(shared_message), 1)


@app.get("/")
async def root(request: Request):
    """Serves the lightweight Hindi-first Web App to browsers, and API metadata to JSON clients."""
    accept = request.headers.get("accept", "")
    if "text/html" in accept and (_WEB_DIR / "index.html").exists():
        return HTMLResponse(_render_message_page())
    return {
        "app": settings.APP_NAME,
        "version": settings.APP_VERSION,
        "web_ui": "/app",
        "docs": "/docs",
        "health": "/health",
    }


@app.get("/app", response_class=HTMLResponse)
async def web_app_page():
    """Direct URL for the lightweight Hindi-first PhishGuard web app."""
    return HTMLResponse(_render_message_page())


@app.post("/app", response_class=HTMLResponse)
async def receive_shared_message(
    title: str = Form(default="", max_length=512),
    text: str = Form(default="", max_length=6000),
    url: str = Form(default="", max_length=2048),
):
    """Present a shared message for review before the user chooses to scan it."""
    parts = dict.fromkeys(part.strip() for part in (title, text, url) if part.strip())
    return HTMLResponse(_render_message_page(" ".join(parts)), headers={"Cache-Control": "no-store"})


@app.get("/family/{share_id}", response_class=HTMLResponse)
async def family_help_page(share_id: str):
    """Guardian acknowledgment page for family members."""
    return HTMLResponse((_WEB_DIR / "family.html").read_text(encoding="utf-8"))


@app.get("/manifest.json")
async def pwa_manifest():
    """Web App Manifest with Android Web Share Target support."""
    return Response(
        content=(_WEB_DIR / "manifest.json").read_text(encoding="utf-8"),
        media_type="application/manifest+json",
    )


@app.get("/sw.js")
async def pwa_service_worker():
    """Lightweight offline shell Service Worker."""
    return Response(
        content=(_WEB_DIR / "sw.js").read_text(encoding="utf-8"),
        media_type="application/javascript",
        headers={"Service-Worker-Allowed": "/"},
    )


@app.get("/icon.svg")
async def pwa_icon():
    """Lightweight SVG app icon."""
    return Response(
        content=(_WEB_DIR / "icon.svg").read_text(encoding="utf-8"),
        media_type="image/svg+xml",
        headers={"Cache-Control": "public, max-age=86400"},
    )
