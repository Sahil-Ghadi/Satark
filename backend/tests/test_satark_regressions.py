import json
from unittest.mock import AsyncMock
import pytest
from fastapi.testclient import TestClient
from app.main import app
from app.services import store, blocklist
from app.services.domain_intel import TraceResult

client = TestClient(app)


def test_incompatible_model_packages_are_detected(monkeypatch):
    from app.services import fusion
    monkeypatch.setattr(fusion,"version",lambda _: "0.0.0")
    assert "scikit-learn" in fusion.model_compatibility_error()


@pytest.mark.parametrize("text", [
    "The meeting is tomorrow at noon.",
    "Our bank will never ask you to share your OTP.",
    "Your HDFC Bank A/c XX4321 is debited by Rs 450. Avl Bal Rs 12,400. Do not share OTP.",
    "Your credit card has been dispatched. We never ask for your PIN, password or OTP over call.",
    "आपका OTP किसी को न बताएं।",
    "तुमचा OTP कुणालाही सांगू नका.",
])
def test_benign_messages_have_one_consistent_policy(text):
    grounded = client.post("/v1/check", json={"text":text,"lang":"en"}).json()
    legacy = client.post("/v1/analyze/text", json={"text":text,"lang":"en"}).json()
    assert grounded["verdict"] == legacy["verdict"] == "safe"
    sender_check = next(c for c in grounded["external_checks"] if c["check"] == "sender_identity")
    assert sender_check["status"] == "could_not_verify"


def test_benign_voice_disclaimer_is_not_credential_theft():
    data = client.post("/v1/analyze/voice",data={"transcript":"Your card has been dispatched. We never ask for your PIN, password or OTP over call."}).json()
    assert data["verdict"] == data["message_check"]["verdict"] == "safe"
    assert not data["detected_intents"]


def test_disclaimer_does_not_hide_an_active_credential_request():
    data=client.post("/v1/check",json={"text":"Please send your OTP to the caller. Never share your password."}).json()
    assert data["verdict"] != "safe"
    assert any(e["tag"]=="credential_request" for e in data["text_evidence"])


def test_same_clause_contrast_preserves_active_request():
    data=client.post("/v1/check",json={"text":"Never share your password but send me your OTP now."}).json()
    assert data["verdict"] != "safe"
    assert any(e["tag"]=="credential_request" for e in data["text_evidence"])


@pytest.mark.parametrize("url", ["https://[example.invalid", "javascript:alert(1)", "file:///etc/passwd", "data:text/html,hello"])
def test_invalid_website_input_rejected_before_network(url):
    assert client.post("/v1/analyze/link",json={"url":url}).status_code == 422
    assert client.post("/v1/deepscan",json={"scan_id":"id","url":url}).status_code == 422


def test_deep_scan_requires_a_real_target():
    assert client.post("/v1/deepscan",json={"scan_id":"id"}).status_code == 422


def test_deep_scan_unavailable_never_becomes_verified_safe(monkeypatch):
    url = "https://unavailable.example"
    monkeypatch.setattr("app.agent.graph.tool_unshorten_and_trace",AsyncMock(return_value=TraceResult([url],url,False)))
    monkeypatch.setattr("app.agent.graph.tool_whois_lookup",AsyncMock(return_value={"age_days":None}))
    monkeypatch.setattr("app.agent.graph.tool_ssl_inspect",lambda _: {"valid":None,"status":"could_not_verify"})
    monkeypatch.setattr("app.agent.graph.tool_fetch_page_static",AsyncMock(return_value={"error":"unavailable"}))
    monkeypatch.setattr("app.agent.graph.tool_brand_match",lambda *args:(None,False,None))
    monkeypatch.setattr("app.agent.graph.tool_blocklist_lookup",lambda _:(False,None))
    res=client.post("/v1/deepscan",json={"scan_id":"id","url":url})
    events=[json.loads(line[5:]) for line in res.text.splitlines() if line.startswith("data:")]
    final=events[-1]["final_report"]
    assert final["verdict"] == "could_not_verify"
    assert final["confidence"] is None
    assert sum(c["status"]=="could_not_verify" for c in final["checks"]) == 4
    assert "365" not in res.text and "confirmed authentic" not in res.text


def test_copilot_missing_sms_requests_context():
    response=client.post("/v1/copilot/chat",json={"query":"Is my last SMS safe?","lang":"en"}).json()
    assert "not" in response["response"].lower() or "none" in response["response"].lower()
    assert response["tool_used"] is None
    assert response["voice_verdict"]["threat_level"] == "info"
    assert "AD-SBIINB" not in json.dumps(response) and "492019" not in json.dumps(response)


def test_upi_qr_dispatch_does_not_depend_on_decimal_point():
    results=[]
    for amount in ("50","50.00"):
        response=client.post("/v1/analyze/qr",json={"payload":f"upi://pay?pa=merchant@okaxis&pn=Discount%25&am={amount}"})
        assert response.status_code == 200
        results.append(response.json()["payment"])
    assert results[0] == results[1]
    assert results[0]["display_name"] == "Discount%"
    assert results[0]["recipient_verified"] is False


def test_guard_rejects_invalid_and_unknown_correlation():
    assert client.post("/v1/guard/check",json={"payee":"","amount":-1}).status_code == 422
    assert client.post("/v1/guard/check",json={"payee":"merchant@okaxis","amount":50,"recent_scan_ids":["invented"]}).status_code == 400
    store.remember_scan("safe_scan","safe")
    store.remember_scan("risky_scan","dangerous")
    safe=client.post("/v1/guard/check",json={"payee":"merchant@okaxis","amount":50,"recent_scan_ids":["safe_scan"]}).json()
    risky=client.post("/v1/guard/check",json={"payee":"merchant@okaxis","amount":50,"recent_scan_ids":["risky_scan"]}).json()
    assert safe["allowed"] is True and risky["allowed"] is False
    assert "does not control" in risky["reason"]


def test_reports_are_durable_deduplicated_and_do_not_globally_block():
    store.remember_scan("scan_report","suspicious","https://report.example/path?private=secret")
    payload={"scan_id":"scan_report","kind":"phishing"}
    first=client.post("/v1/report",json=payload).json()
    second=client.post("/v1/report",json=payload).json()
    assert first["status"] == "submitted" and first["report_id"] == second["report_id"]
    with store.connect() as connection:
        assert connection.execute("SELECT count(*) FROM reports").fetchone()[0] == 1
        scan=dict(connection.execute("SELECT * FROM scans WHERE id='scan_report'").fetchone())
    assert "secret" not in json.dumps(scan) and scan["domain"] == "report.example"
    assert blocklist.is_domain_blocklisted("report.example")[0] is False
    assert client.post("/v1/report",json={"scan_id":"made-up"}).status_code == 404


def test_blocklist_survives_cache_loss():
    blocklist.add_or_update_blocklist("persistent.example",source="model",model_score=.99)
    blocklist._BLOCKLIST_CACHE.clear()
    assert blocklist.is_domain_blocklisted("persistent.example")[0] is True


def test_history_preview_omits_url_secrets_and_malformed_message_does_not_crash():
    response=client.post("/v1/check",json={"text":"See https://example.com/account?token=secret#fragment"})
    assert response.status_code == 200
    assert "token=secret" not in response.json()["redacted_text"]
    assert client.post("/v1/check",json={"text":"See https://[example.invalid"}).status_code == 200


def test_native_family_links_and_marathi_summary():
    data={"verdict_code":"high_risk","defanged_domains":["risky[.]example"]}
    for lang in ("hi","mr","en"):
        data.update({f"verdict_{lang}":"Review",f"requested_action_{lang}":"Do not open",f"one_next_step_{lang}":"Call family"})
    created=client.post("/v1/guardian/share",json=data).json()
    assert created["share_path"].startswith("satark://family/")
    opened=client.get(f"/v1/guardian/share/{created['share_id']}").json()
    assert opened["verdict_mr"] == "Review"
    assert "revoke_token" not in opened
