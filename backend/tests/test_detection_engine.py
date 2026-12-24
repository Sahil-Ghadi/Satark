import pytest
from fastapi.testclient import TestClient
from app.main import app
from app.models.schemas import AnalyzeResponse, VerdictEnum
from app.services.redact import redact_pii
from app.services.brand_check import check_brand_impersonation
from app.services.url_features import detect_scam_playbook, extract_url_features, has_unicode_confusable
from app.services.url_normalize import extract_nested_urls, is_shortener_host, normalize_url

from unittest.mock import AsyncMock, patch

client = TestClient(app)

from app.services.gemini import generate_template_explanation

@pytest.fixture(autouse=True)
def mock_network_lookups():
    with patch("app.routers.link.trace_redirects", new_callable=AsyncMock) as mock_trace, \
         patch("app.routers.link.inspect_ssl") as mock_ssl, \
         patch("app.routers.link.check_safe_browsing", new_callable=AsyncMock) as mock_sb, \
         patch("app.routers.link.explain_verdict", new_callable=AsyncMock) as mock_exp_link, \
         patch("app.routers.text.explain_verdict", new_callable=AsyncMock) as mock_exp_text, \
         patch("app.routers.link.lookup_rdap_age_days", new_callable=AsyncMock) as mock_rdap:
        mock_trace.side_effect = lambda u, **kwargs: ([u], u)
        mock_ssl.return_value = {"valid": True, "reason": "Certificate valid"}
        mock_sb.return_value = {"hit": False, "threats": [], "checked": True}
        mock_rdap.return_value = None
        
        async def fake_explain(target, verdict, risk_score, signals, brand_impersonated=None, lang="en"):
            return generate_template_explanation(target, verdict, signals, brand_impersonated, lang)
            
        mock_exp_link.side_effect = fake_explain
        mock_exp_text.side_effect = fake_explain
        yield

KNOWN_PHISHING_URLS = [
    "http://sbi-kyc-pan-update.com/login.php",
    "http://onlinesbi-verification.xyz/auth",
    "http://hdfc-bank-rewards-points.top/claim",
    "http://icici-account-deactivation-warning.buzz/verify",
    "http://axis-netbanking-alert.club/signin",
    "http://paypa1-security-verification.com/webscr",
    "http://paytm-kyc-fastag-urgent.buzz/wallet",
    "http://phonepe-cashback-scratchcard.top/claim-reward",
    "http://accounts-google-recovery-login.top/signin/v2",
    "http://appleid-apple-manage-security.xyz/login",
    "http://netflix-billing-update-required.online/youraccount",
    "http://amazon-account-suspended-order.club/ap/signin",
    "http://192.241.212.15/bank/login.html",
    "http://45.142.214.123/kyc/verify?token=93821038",
    "http://binance-kyc-unlock-withdrawals.buzz/login",
    "http://electricity-bill-power-cut-warning.buzz/pay",
    "http://challan-traffic-police-fine-urgent.xyz/pay",
    "http://epfo-pf-balance-withdrawal-online.site/portal",
    "http://www.amzon-security.top/order",
    "http://secure-login-account-update.xyz/login",
]

KNOWN_SAFE_URLS = [
    "https://www.onlinesbi.sbi",
    "https://www.hdfcbank.com",
    "https://www.icicibank.com",
    "https://www.axisbank.com",
    "https://www.kotak.com",
    "https://www.pnbindia.in",
    "https://www.rbi.org.in",
    "https://uidai.gov.in",
    "https://paytm.com",
    "https://www.phonepe.com",
    "https://pay.google.com",
    "https://www.paypal.com",
    "https://accounts.google.com",
    "https://appleid.apple.com",
    "https://login.microsoftonline.com",
    "https://www.netflix.com",
    "https://www.amazon.in",
    "https://github.com",
    "https://stackoverflow.com",
    "https://flutter.dev",
]


def test_20_known_phishing_urls():
    """Verify 20 known phishing URLs are flagged correctly."""
    assert len(KNOWN_PHISHING_URLS) == 20
    for url in KNOWN_PHISHING_URLS:
        response = client.post("/v1/analyze/link", json={"url": url, "lang": "en"})
        assert response.status_code == 200, f"Failed for URL: {url}"
        data = response.json()
        # Verify schema validity
        validated = AnalyzeResponse(**data)
        assert validated.verdict in (VerdictEnum.DANGEROUS, VerdictEnum.SUSPICIOUS), (
            f"Expected dangerous/suspicious for {url}, got {validated.verdict} (score: {validated.risk_score})"
        )
        assert validated.risk_score >= 0.25


def test_20_known_safe_urls():
    """Verify 20 known legitimate URLs are classified as safe."""
    assert len(KNOWN_SAFE_URLS) == 20
    for url in KNOWN_SAFE_URLS:
        response = client.post("/v1/analyze/link", json={"url": url, "lang": "en"})
        assert response.status_code == 200, f"Failed for URL: {url}"
        data = response.json()
        validated = AnalyzeResponse(**data)
        assert validated.verdict == VerdictEnum.SAFE, (
            f"Expected safe for {url}, got {validated.verdict} (score: {validated.risk_score})"
        )
        assert validated.risk_score < 0.25


def test_text_analysis_smishing():
    """Verify SMS smishing detection and text highlights."""
    smishing_text = "Dear customer, your SBI account KYC is suspended. Update immediately at http://sbi-kyc-pan-update.com"
    response = client.post("/v1/analyze/text", json={"text": smishing_text, "lang": "en"})
    assert response.status_code == 200
    data = response.json()
    validated = AnalyzeResponse(**data)
    assert validated.verdict in (VerdictEnum.DANGEROUS, VerdictEnum.SUSPICIOUS)
    assert len(validated.highlights) > 0


def test_pii_redaction():
    """Verify sensitive PII is masked before analysis."""
    raw = "My card is 4111 2222 3333 4444 and OTP is 984021. Call me at 9876543210 or email test@gmail.com"
    redacted = redact_pii(raw)
    assert "4111 2222 3333 4444" not in redacted
    assert "984021" not in redacted
    assert "9876543210" not in redacted
    assert "test@gmail.com" not in redacted


def test_brand_check():
    """Verify typosquatting and impersonation detection."""
    brand, is_impersonating, reason, _ = check_brand_impersonation("http://paypa1-security.top")
    assert is_impersonating is True
    assert brand == "PayPal"

    brand_safe, is_safe_imp, _, _ = check_brand_impersonation("https://www.paypal.com/in/home")
    assert is_safe_imp is False


def test_metrics_endpoint():
    """Verify /metrics returns the required precision, recall, and confusion matrix."""
    response = client.get("/v1/metrics")
    assert response.status_code == 200
    data = response.json()
    assert "overall" in data
    assert "precision" in data["overall"]
    assert "recall" in data["overall"]
    assert "fraud_detection_rate" in data["overall"]


def test_voice_analysis_vishing_call():
    """Verify scripted fake-bank-officer call recording is flagged Dangerous with OTP and urgency intents."""
    scripted_call = (
        "Hello sir, I am speaking from SBI head office. Your bank account has been suspended "
        "due to incomplete KYC. Please read out the 6 digit OTP you just received immediately "
        "to prevent permanent deactivation."
    )
    response = client.post("/v1/analyze/voice", data={"transcript": scripted_call})
    assert response.status_code == 200
    data = response.json()
    assert data["verdict"] == "dangerous"
    assert data["risk_score"] >= 0.75
    
    intent_names = [i["name"] for i in data["detected_intents"]]
    assert "otp_credential_theft" in intent_names
    assert "bank_kyc_expiry" in intent_names
    radar = data["manipulation_radar"]
    assert radar["urgency"] > 0
    assert radar["authority"] > 0
    assert len(data["signals"]) > 0
    assert len(data["advice"]) > 0


def test_qr_analysis():
    """Verify QR code payload inspection (quishing)."""
    malicious_payload = "http://paypa1-security-verification.com/webscr"
    response = client.post("/v1/analyze/qr", json={"payload": malicious_payload})
    assert response.status_code == 200
    data = response.json()
    assert data["verdict"] in (VerdictEnum.DANGEROUS, VerdictEnum.SUSPICIOUS)
    assert data["risk_score"] >= 0.25


def test_deepscan_streaming(monkeypatch):
    """Verify /deepscan returns SSE stream with checklist steps."""
    url = "https://example.test"
    monkeypatch.setattr("app.agent.graph.tool_unshorten_and_trace", AsyncMock(return_value=([url], url)))
    monkeypatch.setattr("app.agent.graph.tool_whois_lookup", AsyncMock(return_value={"estimated_age_days": 365}))
    monkeypatch.setattr("app.agent.graph.tool_ssl_inspect", lambda _: {"valid": True})
    monkeypatch.setattr("app.agent.graph.tool_fetch_page_static", AsyncMock(return_value={}))
    monkeypatch.setattr("app.agent.graph.tool_blocklist_lookup", lambda _: (False, None))
    response = client.post("/v1/deepscan", json={"scan_id": "test_123", "url": url})
    assert response.status_code == 200
    assert "text/event-stream" in response.headers.get("content-type", "")
    content = response.text
    assert "data: " in content
    assert "trace_redirects" in content
    assert "synthesis" in content


def test_nested_and_encoded_url_extracted():
    wrapped = "https://accounts.google.com/url?q=http%3A%2F%2Fsbi-kyc-pan-update.com%2Flogin.php"
    nested = extract_nested_urls(wrapped)
    assert any("sbi-kyc-pan-update.com" in u for u in nested)

    response = client.post("/v1/analyze/link", json={"url": wrapped, "lang": "en"})
    assert response.status_code == 200
    data = response.json()
    assert data["verdict"] in ("dangerous", "suspicious")
    assert data["registered_domain"]
    assert data["simple_reason"]


def test_shortener_and_playbook_and_confusable():
    assert is_shortener_host("https://bit.ly/abc") is True
    assert detect_scam_playbook("http://epfo-pf-balance-withdrawal-online.site/portal") == "pension"
    mixed = "p" + "\u0430" + "ypal.com"  # Cyrillic a
    assert has_unicode_confusable(mixed) is True

    feats = extract_url_features("https://bit.ly/sbi-kyc")
    assert feats["is_shortener"] == 1

    brand, is_imp, _, official = check_brand_impersonation("http://epfo-kyc-update.xyz")
    assert is_imp is True
    assert brand == "EPFO"
    assert official

    norm = normalize_url("  <HTTP://SBI-KYC-PAN-UPDATE.COM/login>  ")
    assert "sbi-kyc-pan-update.com" in norm["canonical"].lower()
    assert data_has_simple_fields()


def data_has_simple_fields():
    response = client.post(
        "/v1/analyze/link",
        json={"url": "http://sbi-kyc-pan-update.com/login.php", "lang": "en"},
    )
    data = response.json()
    assert data.get("simple_verdict")
    assert data.get("looks_like_brand")
    assert data.get("official_domain")
    return True
