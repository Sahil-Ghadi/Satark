import json

import httpx
import pytest
from fastapi.testclient import TestClient
from app.main import app
from app.config import settings
from app.routers import guardian
from app.services.redact import redact_pii

client = TestClient(app)

@pytest.fixture(autouse=True)
def local_demo(monkeypatch, tmp_path):
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "")
    monkeypatch.setattr(guardian, "_DB_PATH", tmp_path / "guardian_shares.db")


def test_hindi_first_hinglish_scam_check():
    msg = (
        "Dear Customer, aapka SBI account KYC aaj raat band ho jayega. "
        "Turant PAN update karein: http://sbi-kyc-pan-update.com/verify"
    )
    resp = client.post("/v1/check", json={"text": msg, "lang": "hi"})
    assert resp.status_code == 200
    data = resp.json()
    assert data["verdict_code"] in ("high_risk", "be_careful")
    assert data["verdict_hi"]
    assert data["spoken_hindi"]
    assert data["one_next_step_hi"]
    assert "KYC/PAN" in data["requested_action_en"]
    assert not any(item["tag"] == "remote_access" for item in data["text_evidence"])
    assert len(data["quoted_evidence"]) > 0
    # Every quoted evidence string must appear in the redacted input
    redacted_lower = redact_pii(msg).lower()
    for quote in data["quoted_evidence"]:
        assert quote.lower() in redacted_lower
    # External checks must explicitly report uncertainty
    ext_by_name = {c["check"]: c["status"] for c in data["external_checks"]}
    assert ext_by_name["live_website_fetch"] == "could_not_verify"
    assert ext_by_name["sender_identity"] == "could_not_verify"
    # Family summary must omit raw clickable URL
    assert "http://sbi-kyc-pan-update.com" not in data["family_summary_hi"]
    assert "sbi-kyc-pan-update[.]com" in data["family_summary_hi"]


def test_benign_bank_alert_honest_low_risk_wording():
    msg = (
        "Your HDFC Bank A/c XX4321 is debited by Rs 450.00 at Swiggy on 24-Dec. "
        "Avl Bal Rs 12,400. If not done by you, call official toll-free number. Do not share OTP."
    )
    resp = client.post("/v1/check", json={"text": msg, "lang": "hi"})
    assert resp.status_code == 200
    data = resp.json()
    assert data["verdict_code"] == "no_red_flags"
    assert "कोई स्पष्ट खतरा नहीं मिला" in data["verdict_hi"]
    assert "No clear red flags found" in data["verdict_en"]

@pytest.mark.parametrize("message", [
    "Your electricity bill is available. No payment is due.",
    "आपका बिजली बिल तैयार है। कोई भुगतान बाकी नहीं है।",
    "तुमचे वीज बिल तयार आहे.",
])
def test_ordinary_bill_is_informational(message):
    response = client.post("/v1/check", json={"text": message})
    assert response.status_code == 200
    data = response.json()
    assert data["verdict_code"] == "no_red_flags"
    assert data["requested_action_en"] == "Appears to be an informational electricity bill notice"


def test_remote_app_reference_is_not_an_install_request():
    response = client.post("/v1/check", json={
        "text": "Our IT training explains how AnyDesk works. Do not install it.",
    })
    assert response.status_code == 200
    data = response.json()
    assert data["verdict_code"] != "high_risk"
    assert not any(item["tag"] == "remote_access" for item in data["text_evidence"])


def test_otp_notice_masks_the_code_without_inventing_a_request():
    response = client.post("/v1/check", json={
        "text": "123456 is your sign-in OTP. Never share this code.",
    })
    assert response.status_code == 200
    data = response.json()
    assert data["pii_redacted"] is True
    assert "123456" not in response.text
    assert not any(item["tag"] == "credential_request" for item in data["text_evidence"])
    assert "share an OTP" not in data["requested_action_en"]
    assert redact_pii("ओटीपी: १२३४५६") == "ओटीपी: [OTP_MASKED]"


def test_oversized_message_is_rejected_instead_of_silently_cropped():
    response = client.post("/v1/check", json={"text": "message " * 510})
    assert response.status_code == 413


def test_unreadable_link_reports_partial_coverage():
    response = client.post("/v1/check", json={"text": "See https://[example.invalid"})
    assert response.status_code == 200
    data = response.json()
    assert data["links_total"] == 1
    assert data["links_analyzed"] == 0
    assert data["partial_link_coverage"] is True
    assert data["verdict_code"] == "be_careful"


@pytest.mark.parametrize("cloud_reply, expected_status", [
    ({"quoted_evidence": ["PAN update", "invented phrase"]}, "gemini_structured"),
    ({"quoted_evidence": "PAN update"}, "local_fallback"),
])
def test_cloud_evidence_is_validated_and_receives_redacted_text(
    monkeypatch, cloud_reply, expected_status,
):
    monkeypatch.setattr(settings, "GEMINI_API_KEY", "test-key")

    async def reply(self, url, *, params, json):
        prompt = json["contents"][0]["parts"][0]["text"]
        assert "[OTP_MASKED]" in prompt
        assert "123456" not in prompt
        assert "https://example.test" not in prompt
        return httpx.Response(200, request=httpx.Request("POST", url), json={
            "candidates": [{"content": {"parts": [{"text": encoded_reply}]}}],
        })

    encoded_reply = json.dumps(cloud_reply)
    monkeypatch.setattr(httpx.AsyncClient, "post", reply)
    response = client.post("/v1/check", json={
        "text": "PAN update karein: https://example.test/form. 123456 is your sign-in OTP.",
    })
    assert response.status_code == 200
    data = response.json()
    assert data["ai_status"] == expected_status
    assert ("PAN update" in data["quoted_evidence"]) == (expected_status == "gemini_structured")
    assert "invented phrase" not in data["quoted_evidence"]


def test_multi_link_second_malicious_url_not_overshadowed():
    msg = (
        "Official info at https://www.onlinesbi.sbi and submit KYC within 2 hours at "
        "http://onlinesbi-verification.xyz/claim"
    )
    resp = client.post("/v1/check", json={"text": msg, "lang": "hi"})
    assert resp.status_code == 200
    data = resp.json()
    assert data["links_total"] == 2
    assert data["links_analyzed"] == 2
    assert data["partial_link_coverage"] is False
    assert data["verdict_code"] in ("high_risk", "be_careful")
    assert any("onlinesbi-verification[.]xyz" in d for d in data["defanged_domains"])


def test_partial_link_coverage_cap():
    urls = " ".join(f"https://example{i}.com/path" for i in range(7))
    resp = client.post("/v1/check", json={"text": f"Check these links: {urls}", "lang": "en"})
    assert resp.status_code == 200
    data = resp.json()
    assert data["links_total"] == 7
    assert data["links_analyzed"] == 5
    assert data["partial_link_coverage"] is True


def test_pii_redaction_india_fields():
    raw = "Aadhaar 2345 6789 0123, PAN ABCDE1234F, OTP 918273, UPI rahul@okhdfcbank, phone 9876543210"
    redacted = redact_pii(raw)
    assert "2345 6789 0123" not in redacted
    assert "ABCDE1234F" not in redacted
    assert "918273" not in redacted
    assert "rahul@okhdfcbank" not in redacted
    assert "9876543210" not in redacted


def test_voice_endpoint_never_invents_transcript():
    # Missing input -> 400
    resp_empty = client.post("/v1/analyze/voice")
    assert resp_empty.status_code == 400

    # Audio upload without Gemini API key -> 503 transcription_unavailable (never fabricated speech)
    resp_audio = client.post(
        "/v1/analyze/voice",
        files={"file": ("sbi_arrest_scam.wav", b"RIFF0000WAVEfmt ", "audio/wav")},
    )
    assert resp_audio.status_code == 503
    assert resp_audio.json()["detail"]["status"] == "transcription_unavailable"


def test_guardian_share_ack_and_revoke_lifecycle():
    create_resp = client.post(
        "/v1/guardian/share",
        json={
            "requester_label": "Papa",
            "verdict_code": "high_risk",
            "verdict_hi": "खतरा — यह ठगी हो सकती है",
            "verdict_en": "High risk — likely a scam",
            "requested_action_hi": "KYC लिंक खोलने को कह रहा है",
            "requested_action_en": "Asks to open a KYC link",
            "one_next_step_hi": "लिंक न खोलें।",
            "one_next_step_en": "Do not open the link.",
            "defanged_domains": ["sbi-kyc[.]top"],
        },
    )
    assert create_resp.status_code == 200
    created = create_resp.json()
    share_id = created["share_id"]
    revoke_token = created["revoke_token"]
    assert created["status"] == "shared"

    # Before family opens: status must remain "shared"
    st0 = client.get(f"/v1/guardian/share/{share_id}/status").json()
    assert st0["status"] == "shared"
    assert st0["viewed_at"] is None

    # Family opens the share
    view_resp = client.get(f"/v1/guardian/share/{share_id}")
    assert view_resp.status_code == 200
    assert view_resp.json()["status"] == "viewed"

    # Family acknowledges ("I'll call you")
    ack_resp = client.post(
        f"/v1/guardian/share/{share_id}/ack",
        json={"action": "will_call", "note": "2 min mein call karta hoon"},
    )
    assert ack_resp.status_code == 200
    assert ack_resp.json()["status"] == "acknowledged"

    # Original user observes acknowledged status
    st1 = client.get(f"/v1/guardian/share/{share_id}/status").json()
    assert st1["status"] == "acknowledged"
    assert st1["ack_action"] == "will_call"
    assert st1["acknowledged_at"] is not None

    # Wrong revoke token rejected
    bad_rev = client.delete(f"/v1/guardian/share/{share_id}", params={"revoke_token": "wrong"})
    assert bad_rev.status_code == 403

    # Valid revoke deletes access
    good_rev = client.delete(f"/v1/guardian/share/{share_id}", params={"revoke_token": revoke_token})
    assert good_rev.status_code == 200
    assert client.get(f"/v1/guardian/share/{share_id}").status_code == 404


def test_web_ui_routes_serve_html():
    r_app = client.get("/app")
    assert r_app.status_code == 200
    assert "text/html" in r_app.headers["content-type"]
    assert "सतर्क (Satark)" in r_app.text

    r_root_browser = client.get("/", headers={"Accept": "text/html"})
    assert r_root_browser.status_code == 200
    assert "text/html" in r_root_browser.headers["content-type"]

    r_family = client.get("/family/demo123")
    assert r_family.status_code == 200
    assert "text/html" in r_family.headers["content-type"]


def test_marathi_message_check_and_output():
    msg = (
        "सावधान: तुमचे वीज बिल अपडेट झालेले नाही. आज रात्री 9:30 वाजता वीज खंडित होईल. "
        "तत्काळ पैसे भरा किंवा AnyDesk इंस्टॉल करा: http://electricity-bill-pay.buzz"
    )
    resp = client.post("/v1/check", json={"text": msg, "lang": "mr"})
    assert resp.status_code == 200
    data = resp.json()
    assert data["detected_language"] == "mr"
    assert data["verdict_code"] == "high_risk"
    assert data["verdict_mr"]
    assert data["spoken_marathi"]
    assert data["one_next_step_mr"]
    assert "electricity-bill-pay[.]buzz" in data["family_summary_mr"]


def test_pwa_manifest_share_target_and_sw():
    m = client.get("/manifest.json")
    assert m.status_code == 200
    manifest = m.json()
    assert manifest["share_target"]["action"] == "/app"
    assert manifest["share_target"]["method"] == "POST"
    assert manifest["share_target"]["params"]["text"] == "text"
    assert manifest["share_target"]["params"]["url"] == "url"

    sw = client.get("/sw.js")
    assert sw.status_code == 200
    assert "javascript" in sw.headers["content-type"]

    icon = client.get("/icon.svg")
    assert icon.status_code == 200
    assert "image/svg+xml" in icon.headers["content-type"]


def test_shared_message_is_prefilled_for_review():
    response = client.post("/app", data={"title": "Notice", "text": "Use <example> & review."})
    assert response.status_code == 200
    assert response.headers["cache-control"] == "no-store"
    assert "Notice Use &lt;example&gt; &amp; review.</textarea>" in response.text
    assert "<!-- SHARED_MESSAGE -->" not in client.get("/app").text
