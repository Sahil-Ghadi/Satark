from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)


def test_health_root():
    response = client.get("/health")
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "ok"
    assert "version" in data
    assert "environment" in data
    assert data["models_loaded"] is True


def test_health_reports_missing_models(monkeypatch):
    monkeypatch.setattr("app.routers.health.get_models_readiness", lambda: {"ready": False})
    response = client.get("/health")
    assert response.status_code == 503
    assert response.json()["models_loaded"] is False


def test_health_v1():
    response = client.get("/v1/health")
    assert response.status_code == 200
    data = response.json()
    assert data["status"] == "ok"


def test_root():
    response = client.get("/")
    assert response.status_code == 200
    data = response.json()
    assert data["app"] == "Satark API"
