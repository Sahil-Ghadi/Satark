import pytest
from app.config import settings
from app.services import store, blocklist
from app.routers import guardian


@pytest.fixture(autouse=True)
def isolated_backend(monkeypatch, tmp_path):
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "")
    monkeypatch.setattr(settings, "SAFE_BROWSING_API_KEY", "")
    monkeypatch.setattr(settings, "RATE_LIMIT_ENABLED", False)
    monkeypatch.setattr(store, "DB_PATH", tmp_path / "satark.db")
    monkeypatch.setattr(guardian, "_DB_PATH", tmp_path / "family.db")
    monkeypatch.setattr(blocklist, "_BLOCKLIST_CACHE", {})
    blocklist.init_blocklist()
