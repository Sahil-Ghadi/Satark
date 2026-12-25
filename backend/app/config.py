import json
from pathlib import Path
from typing import Any
from pydantic import field_validator
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    # App Settings
    APP_NAME: str = "Satark API"
    APP_VERSION: str = "2.0.0"
    ENVIRONMENT: str = "development"
    DEBUG: bool = True
    HOST: str = "0.0.0.0"
    PORT: int = 8000

    # API Prefix
    API_V1_STR: str = "/v1"

    # Security & Rate Limiting
    SERVICE_KEY: str = ""
    RATE_LIMIT_PER_MINUTE: int = 60
    RATE_LIMIT_ENABLED: bool = True
    MAX_MESSAGE_CHARS: int = 4000
    MAX_URLS_PER_MESSAGE: int = 5
    SSRF_PROTECTION_ENABLED: bool = True
    ENABLE_EXTERNAL_DOMAIN_CHECKS: bool = False
    CORS_ORIGINS: list[str] = [
        "http://localhost:8000",
        "http://127.0.0.1:8000",
        "http://localhost:3000",
    ]
    CORS_ORIGIN_REGEX: str = r"^https://([a-z0-9-]+\.)?vercel\.app$"
    GUARDIAN_SHARE_TTL_SECONDS: int = 86400  # 24 hours

    # Risk Decision Thresholds (Section 3 & 13 of PLAN.md)
    SAFE_THRESHOLD: float = 0.25
    DANGEROUS_THRESHOLD: float = 0.75
    MODEL_BLOCKLIST_THRESHOLD: float = 0.90
    BLOCKLIST_PROMOTION_REPORTS: int = 3

    # Timeouts & Limits
    GEMINI_TIMEOUT_SECONDS: float = 3.0
    STATIC_FETCH_TIMEOUT_SECONDS: float = 5.0
    STATIC_FETCH_MAX_SIZE_BYTES: int = 1024 * 1024  # 1 MB
    MAX_REDIRECT_HOPS: int = 8

    # External APIs
    GEMINI_API_KEY: str = ""
    GEMINI_MODEL: str = "gemini-3.5-flash-lite"
    GEMINI_FALLBACK_MODEL: str = "gemini-3.5-flash"
    SAFE_BROWSING_API_KEY: str = ""

    # Paths
    BASE_DIR: Path = Path(__file__).resolve().parent.parent
    DATA_DIR: Path = Path(__file__).resolve().parent.parent / "data"
    ML_ARTIFACTS_DIR: Path = Path(__file__).resolve().parent / "ml" / "artifacts"
    METRICS_FILE: Path = Path(__file__).resolve().parent / "ml" / "metrics.json"

    @field_validator("CORS_ORIGINS", mode="before")
    @classmethod
    def _parse_cors_origins(cls, value: Any) -> list[str]:
        if isinstance(value, str):
            raw = value.strip()
            if not raw:
                return []
            if raw.startswith("["):
                parsed = json.loads(raw)
                return [str(item).strip() for item in parsed if str(item).strip()]
            return [item.strip() for item in raw.split(",") if item.strip()]
        return value

    model_config = SettingsConfigDict(
        env_file=Path(__file__).resolve().parent.parent.parent / ".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )


settings = Settings()
