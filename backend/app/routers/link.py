import uuid
from fastapi import APIRouter, HTTPException
from urllib.parse import urlparse

from app.config import settings
from app.models.schemas import AnalyzeResponse, LinkAnalyzeRequest, VerdictEnum
from app.services.blocklist import is_domain_blocklisted, add_or_update_blocklist
from app.services.brand_check import check_brand_impersonation
from app.services.domain_intel import trace_redirects, inspect_ssl, lookup_rdap_age_days
from app.services.fusion import fuse_signals, predict_url_probability
from app.services.gemini import explain_verdict, generate_simple_copy
from app.services.safe_browsing import check_safe_browsing
from app.services.store import remember_scan
from starlette.concurrency import run_in_threadpool
from app.services.url_features import detect_scam_playbook, extract_url_features
from app.services.url_normalize import (
    normalize_url,
    redirect_host_mismatch as hosts_mismatch,
    registered_domain_of,
)

router = APIRouter(prefix="/analyze", tags=["Analysis"])


def _pick_analysis_target(canonical: str, nested_urls: list) -> str:
    if not nested_urls:
        return canonical
    # Prefer a nested destination when it looks like a different host (SMS wrapping trick).
    nested = nested_urls[0]
    if registered_domain_of(nested) and registered_domain_of(nested) != registered_domain_of(canonical):
        return nested
    return canonical


@router.post("/link", response_model=AnalyzeResponse)
async def analyze_link(payload: LinkAnalyzeRequest):
    """Analyzes a URL for phishing risk with lexical features, domain intelligence, brand impersonation, and explainability."""
    url = payload.url.strip()
    if not url:
        raise HTTPException(status_code=400, detail="URL cannot be empty")

    scan_id = f"scan_{uuid.uuid4().hex[:12]}"
    norm = normalize_url(url)
    display_url = norm["canonical"]
    analysis_url = _pick_analysis_target(display_url, norm["nested_urls"])

    is_blocked, block_info = is_domain_blocklisted(analysis_url)
    brand_name, is_brand_impersonation, brand_reason, official_domain = check_brand_impersonation(analysis_url)

    url_feats = extract_url_features(analysis_url)
    if norm["has_nested_url"]:
        url_feats["has_nested_url"] = 1
    if norm["is_shortener"]:
        url_feats["is_shortener"] = 1
    url_prob = predict_url_probability(url_feats)

    redirect_chain, final_url = await trace_redirects(analysis_url)
    parsed_final = urlparse(final_url)
    ssl_info = await run_in_threadpool(inspect_ssl, parsed_final.hostname or "") if parsed_final.hostname else {"status": "could_not_verify"}

    mismatch = hosts_mismatch(analysis_url, final_url)
    age_days = await lookup_rdap_age_days(final_url or analysis_url)

    sb_result = await check_safe_browsing(final_url)

    playbook = detect_scam_playbook(analysis_url)
    url_feats["scam_playbook"] = playbook

    verdict, risk_score, confidence, signals, category = fuse_signals(
        url_prob=url_prob,
        text_prob=0.0,
        url_features=url_feats,
        domain_intel={"ssl": ssl_info},
        safe_browsing_hit=sb_result.get("hit", False),
        blocklist_hit=is_blocked,
        brand_impersonated=brand_name if is_brand_impersonation else None,
        redirect_count=len(redirect_chain),
        domain_age_days=age_days,
        redirect_host_mismatch=mismatch,
    )

    if risk_score >= settings.MODEL_BLOCKLIST_THRESHOLD:
        add_or_update_blocklist(analysis_url, source="model", increment_report=False, model_score=risk_score)

    brand_context = f"{brand_name} (Official: {official_domain})" if (is_brand_impersonation and brand_name) else None
    explanation_data = await explain_verdict(
        target=analysis_url,
        verdict=verdict,
        risk_score=risk_score,
        signals=signals,
        brand_impersonated=brand_context,
        lang=payload.lang,
    )
    simple = generate_simple_copy(verdict, brand_context, payload.lang, playbook)

    deep_scan_available = verdict in (VerdictEnum.SUSPICIOUS, VerdictEnum.DANGEROUS)
    looks_like = brand_name if is_brand_impersonation else None

    remember_scan(scan_id, verdict.value, analysis_url)
    return AnalyzeResponse(
        scan_id=scan_id,
        verdict=verdict,
        risk_score=risk_score,
        confidence=confidence,
        category=explanation_data.get("category", category),
        signals=signals,
        highlights=[],
        explanation=explanation_data.get("explanation", ""),
        advice=explanation_data.get("advice", []),
        redirect_chain=redirect_chain,
        brand_impersonated=brand_context,
        deep_scan_available=deep_scan_available,
        registered_domain=registered_domain_of(final_url or analysis_url),
        official_domain=official_domain if is_brand_impersonation else None,
        looks_like_brand=looks_like,
        final_url=final_url,
        scam_playbook=playbook,
        simple_reason=explanation_data.get("simple_reason") or simple["simple_reason"],
        simple_verdict=explanation_data.get("simple_verdict") or simple["simple_verdict"],
    )
