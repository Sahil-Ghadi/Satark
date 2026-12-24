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


def test_service_key_protects_api_while_keeping_health_public(monkeypatch):
    from app.config import settings

    monkeypatch.setattr(settings, "SERVICE_KEY", "test-render-secret-key")
    # Public Render probes remain accessible without a key
    assert client.get("/health").status_code == 200
    assert client.get("/").status_code == 200

    # Protected endpoints reject missing or wrong keys
    assert client.get("/v1/capabilities").status_code == 401
    assert (
        client.get("/v1/capabilities", headers={"X-Service-Key": "wrong"}).status_code
        == 401
    )

    # Both X-Service-Key and Authorization: Bearer are accepted
    assert (
        client.get(
            "/v1/capabilities",
            headers={"X-Service-Key": "test-render-secret-key"},
        ).status_code
        == 200
    )
    assert (
        client.get(
            "/v1/capabilities",
            headers={"Authorization": "Bearer test-render-secret-key"},
        ).status_code
        == 200
    )


def test_cors_origins_accepts_csv_and_json():
    from app.config import Settings

    assert Settings._parse_cors_origins(
        "https://satark.onrender.com, https://example.com"
    ) == ["https://satark.onrender.com", "https://example.com"]
    assert Settings._parse_cors_origins('["https://satark.onrender.com"]') == [
        "https://satark.onrender.com"
    ]
