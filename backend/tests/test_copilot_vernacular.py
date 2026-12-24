import pytest
from httpx import ASGITransport, AsyncClient

from app.agent.copilot import generate_vernacular_voice_verdict
from app.main import app


def test_vernacular_verdict_sbi_kyc():
    """Validates the exact Vernacular Audio Warning required for bank KYC scams."""
    verdict = generate_vernacular_voice_verdict(
        query="Is this SMS genuine?",
        response_text="Message detected as Smishing: fake SBI KYC trap with malicious domain.",
        tool_used="tool_inspect_last_sms",
        tool_output={
            "verdict": "DANGEROUS",
            "sender": "Unknown",
            "embedded_urls": ["https://sbi-kyc.top/login"],
        },
        device_context={"last_sms_body": "Dear customer, your SBI KYC expired. Update at sbi-kyc.top to avoid freeze."},
        preferred_lang="hi",
    )

    assert "Savdhaan!" in verdict["hindi"]
    assert "SBI KYC" in verdict["hindi"]
    assert "sbi-kyc.top" in verdict["hindi"]
    assert "Bank kabhi bhi SMS par PAN update karne ke liye nahi kehta" in verdict["hindi"]

    assert "Caution!" in verdict["english"]
    assert "fake SBI KYC" in verdict["english"]
    assert verdict["threat_level"] == "dangerous"
    assert verdict["summary_spoken"] == verdict["hindi"]


def test_vernacular_verdict_electricity_scam():
    """Validates the Vernacular Audio Warning for power cutoff fraud."""
    verdict = generate_vernacular_voice_verdict(
        query="Analyze electricity disconnection alert",
        response_text="Fake electricity bill notice with personal phone number.",
        tool_used="tool_inspect_last_sms",
        tool_output={"verdict": "DANGEROUS"},
        device_context={"last_sms_body": "Your electricity power cut tonight at 9:30 PM due to unpaid bill. Call officer 9876543210 immediately."},
        preferred_lang="hi",
    )

    assert "Bijli katne ka yeh sandesh poori tarah se farzi hai" in verdict["hindi"]
    assert verdict["threat_level"] == "dangerous"


def test_vernacular_verdict_safe_otp():
    """Validates the Vernacular Audio Warning for genuine transactional OTPs."""
    verdict = generate_vernacular_voice_verdict(
        query="Is my OTP safe?",
        response_text="Legitimate banking transactional alert with anti-share disclaimer.",
        tool_used="tool_inspect_last_sms",
        tool_output={"verdict": "SAFE"},
        device_context={"last_sms_body": "Your SBI OTP is 492019 for transaction of Rs 500 at Amazon. Do not share OTP with anyone."},
        preferred_lang="hi",
    )

    assert "Surakshit!" in verdict["hindi"]
    assert "asli transaction OTP" in verdict["hindi"]
    assert verdict["threat_level"] == "safe"


@pytest.mark.asyncio
async def test_copilot_chat_returns_voice_verdict():
    """Validates /v1/copilot/chat endpoint returns voice_verdict in payload."""
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        res = await client.post(
            "/v1/copilot/chat",
            json={
                "query": "Is my last SMS safe?",
                "last_sms_body": "Dear customer, your SBI KYC is suspended. Update at sbi-kyc.top",
                "lang": "hi",
            },
        )
        assert res.status_code == 200
        data = res.json()
        assert "response" in data
        assert "voice_verdict" in data
        assert data["voice_verdict"] is not None
        vv = data["voice_verdict"]
        assert "hindi" in vv
        assert "english" in vv
        assert "threat_level" in vv
        assert "Savdhaan!" in vv["hindi"]


@pytest.mark.asyncio
async def test_copilot_tts_streaming_audio(monkeypatch):
    """Check the response contract without calling the speech provider."""
    provider_result = b"fixture audio response"

    class FakeTTS:
        def __init__(self, *, text, lang, slow, timeout):
            assert text and lang == "hi"

        def write_to_fp(self, fp):
            fp.write(provider_result)

    monkeypatch.setattr("app.routers.copilot.gTTS", FakeTTS)
    transport = ASGITransport(app=app)
    async with AsyncClient(transport=transport, base_url="http://test") as client:
        res = await client.post(
            "/v1/copilot/tts",
            json={
                "text": "Savdhaan! Yeh message nakli SBI KYC ka hai.",
                "lang": "hi",
            },
        )
        assert res.status_code == 200
        assert res.headers["content-type"].startswith("audio/mpeg")
        assert res.headers["cache-control"] == "no-store"
        assert res.content == provider_result
