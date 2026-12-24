import uuid
from fastapi import APIRouter, HTTPException
from app.config import settings
from app.models.schemas import AnalyzeResponse, TextAnalyzeRequest, VerdictEnum
from app.services.fusion import fuse_signals, predict_text_probability, predict_url_probability
from app.services.gemini import explain_verdict, generate_simple_copy
from app.services.text_features import extract_text_highlights, extract_urls_from_text
from app.services.url_features import detect_scam_playbook, extract_url_features
from app.services.brand_check import check_brand_impersonation
from app.services.blocklist import is_domain_blocklisted
from app.services.url_normalize import registered_domain_of

router = APIRouter(prefix="/analyze", tags=["Analysis"])


@router.post("/text", response_model=AnalyzeResponse)
async def analyze_text(payload: TextAnalyzeRequest):
    """Analyzes an SMS or text message for smishing, financial fraud intent, and all embedded links (up to cap)."""
    text = payload.text.strip()
    if not text:
        raise HTTPException(status_code=400, detail="Text cannot be empty")
    if len(text) > settings.MAX_MESSAGE_CHARS:
        text = text[: settings.MAX_MESSAGE_CHARS]

    scan_id = f"scan_{uuid.uuid4().hex[:12]}"

    # 1. Text Model Inference
    text_prob = predict_text_probability(text)

    # 2. Extract Character Highlights for explainability
    highlights = extract_text_highlights(text)

    # 3. Check ALL embedded URLs up to configured cap (prevents first benign link from hiding a later scam link)
    embedded_urls = extract_urls_from_text(text)
    urls_to_check = embedded_urls[: settings.MAX_URLS_PER_MESSAGE]

    best_url = None
    best_url_prob = 0.0
    best_url_feats = None
    brand_impersonated = None
    blocklist_hit = False
    official_domain = None
    looks_like = None
    playbook = detect_scam_playbook(urls_to_check[0] if urls_to_check else "", text)

    for candidate_url in urls_to_check:
        c_feats = extract_url_features(candidate_url)
        c_playbook = detect_scam_playbook(candidate_url, text)
        c_feats["scam_playbook"] = c_playbook
        c_prob = predict_url_probability(c_feats)
        c_brand, c_is_brand, _, c_off_d = check_brand_impersonation(candidate_url)
        c_blocked, _ = is_domain_blocklisted(candidate_url)

        # Rank candidate risk: blocklist > brand impersonation > url model probability
        c_rank = (2.0 if c_blocked else 0.0) + (1.0 if c_is_brand else 0.0) + c_prob
        best_rank = (2.0 if blocklist_hit else 0.0) + (1.0 if brand_impersonated else 0.0) + best_url_prob

        if best_url is None or c_rank > best_rank:
            best_url = candidate_url
            best_url_prob = c_prob
            best_url_feats = c_feats
            playbook = c_playbook or playbook
            if c_is_brand:
                brand_impersonated = f"{c_brand} (Official: {c_off_d})"
                official_domain = c_off_d
                looks_like = c_brand
            if c_blocked:
                blocklist_hit = True
        else:
            # Preserve critical hits from any checked URL
            if c_blocked:
                blocklist_hit = True
            if c_is_brand and not brand_impersonated:
                brand_impersonated = f"{c_brand} (Official: {c_off_d})"
                official_domain = c_off_d
                looks_like = c_brand

    # 4. Signal Fusion
    verdict, risk_score, confidence, signals, category = fuse_signals(
        url_prob=best_url_prob,
        text_prob=text_prob,
        url_features=best_url_feats,
        safe_browsing_hit=False,
        blocklist_hit=blocklist_hit,
        brand_impersonated=brand_impersonated,
        redirect_count=1,
    )

    # 5. Gemini Explanation
    explanation_data = await explain_verdict(
        target=text,
        verdict=verdict,
        risk_score=risk_score,
        signals=signals,
        brand_impersonated=brand_impersonated,
        lang=payload.lang,
    )

    simple = generate_simple_copy(verdict, brand_impersonated, payload.lang, playbook)

    return AnalyzeResponse(
        scan_id=scan_id,
        verdict=verdict,
        risk_score=risk_score,
        confidence=confidence,
        category=explanation_data.get("category", category),
        signals=signals,
        highlights=highlights,
        explanation=explanation_data.get("explanation", ""),
        advice=explanation_data.get("advice", []),
        redirect_chain=embedded_urls,
        brand_impersonated=brand_impersonated,
        deep_scan_available=len(embedded_urls) > 0 and verdict in (VerdictEnum.SUSPICIOUS, VerdictEnum.DANGEROUS),
        registered_domain=registered_domain_of(best_url) if best_url else None,
        official_domain=official_domain,
        looks_like_brand=looks_like,
        final_url=best_url,
        scam_playbook=playbook,
        simple_reason=explanation_data.get("simple_reason") or simple["simple_reason"],
        simple_verdict=explanation_data.get("simple_verdict") or simple["simple_verdict"],
    )
