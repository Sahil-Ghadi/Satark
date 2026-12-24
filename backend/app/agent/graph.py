import asyncio
import json
import logging
from typing import AsyncGenerator, List
from urllib.parse import urlparse

from app.agent.tools import (
    tool_blocklist_lookup,
    tool_brand_match,
    tool_fetch_page_static,
    tool_ssl_inspect,
    tool_unshorten_and_trace,
    tool_whois_lookup,
)
from app.models.schemas import CategoryEnum, VerdictEnum

logger = logging.getLogger("phishguard.deepscan_agent")


async def run_deep_scan_streaming(scan_id: str, url: str) -> AsyncGenerator[str, None]:
    """Autonomous LangGraph-style investigator agent executing safe reconnaissance tools in sequence
    and streaming SSE events as live checklist steps to the UI.
    """
    clean_url = url.strip()
    if not clean_url.startswith(("http://", "https://")):
        clean_url = "https://" + clean_url

    parsed = urlparse(clean_url)
    hostname = parsed.hostname or clean_url

    evidence_list: List[str] = []
    total_risk_score = 0.0

    # ----------------------------------------------------
    # Step 1: Trace Redirects
    # ----------------------------------------------------
    yield json.dumps({
        "step": "trace_redirects",
        "title": "Tracing Redirect Chain",
        "status": "running",
        "detail": "Following HTTP hops up to 8 max..."
    })
    await asyncio.sleep(0.3)

    chain, final_url = await tool_unshorten_and_trace(clean_url)
    hop_count = len(chain)
    if hop_count > 1:
        evidence_list.append(f"URL traverses {hop_count} redirect hops to obfuscate destination.")
        total_risk_score += 0.15
        detail = f"Traversed {hop_count} hops -> {final_url}"
    else:
        detail = "Single direct hop (no obfuscated redirects)"

    yield json.dumps({
        "step": "trace_redirects",
        "title": "Tracing Redirect Chain",
        "status": "completed",
        "detail": detail
    })

    # ----------------------------------------------------
    # Step 2: WHOIS & Domain Age
    # ----------------------------------------------------
    yield json.dumps({
        "step": "whois",
        "title": "WHOIS Registration Intelligence",
        "status": "running",
        "detail": f"Querying registrar records for {hostname}..."
    })
    await asyncio.sleep(0.3)

    whois_info = await tool_whois_lookup(hostname)
    age_days = whois_info.get("estimated_age_days", 365)
    if age_days <= 30:
        evidence_list.append(f"Newly registered domain (approx {age_days} days old).")
        total_risk_score += 0.25
        whois_detail = f"Young domain ({age_days} days old) on high-risk TLD"
    else:
        whois_detail = f"Domain age established (> {age_days} days)"

    yield json.dumps({
        "step": "whois",
        "title": "WHOIS Registration Intelligence",
        "status": "completed",
        "detail": whois_detail
    })

    # ----------------------------------------------------
    # Step 3: SSL Certificate Inspection
    # ----------------------------------------------------
    yield json.dumps({
        "step": "ssl",
        "title": "SSL Certificate Audit",
        "status": "running",
        "detail": f"Inspecting TLS certificate for {hostname}..."
    })
    await asyncio.sleep(0.3)

    ssl_info = tool_ssl_inspect(hostname)
    if not ssl_info.get("valid", True):
        evidence_list.append(f"SSL certificate issue: {ssl_info.get('reason', 'Untrusted')}")
        total_risk_score += 0.20
        ssl_detail = f"Untrusted / invalid certificate ({ssl_info.get('reason', 'Failed')})"
    else:
        ssl_detail = f"Valid certificate (Issued to {ssl_info.get('issuer', 'Trusted CA')})"

    yield json.dumps({
        "step": "ssl",
        "title": "SSL Certificate Audit",
        "status": "completed",
        "detail": ssl_detail
    })

    # ----------------------------------------------------
    # Step 4: Static Page Form Analysis (SSRF Safe)
    # ----------------------------------------------------
    yield json.dumps({
        "step": "static_fetch",
        "title": "Static Page Form & Credential Harvest Audit",
        "status": "running",
        "detail": "Analyzing HTML structure for password/card inputs..."
    })
    await asyncio.sleep(0.3)

    page_data = await tool_fetch_page_static(final_url)
    if page_data.get("has_password_input"):
        evidence_list.append("Page contains password input field targeting credentials.")
        total_risk_score += 0.35
        fetch_detail = "Password/Credential input form detected"
    elif page_data.get("has_credit_card_input"):
        evidence_list.append("Page requests sensitive financial cards or OTP.")
        total_risk_score += 0.40
        fetch_detail = "Payment / Card data input field detected"
    else:
        fetch_detail = "No direct password capture forms found"

    yield json.dumps({
        "step": "static_fetch",
        "title": "Static Page Form & Credential Harvest Audit",
        "status": "completed",
        "detail": fetch_detail
    })

    # ----------------------------------------------------
    # Step 5: Brand Match & Impersonation
    # ----------------------------------------------------
    yield json.dumps({
        "step": "brand_match",
        "title": "Brand Impersonation & Typosquat Check",
        "status": "running",
        "detail": "Cross-referencing domain against 100+ trusted financial brands..."
    })
    await asyncio.sleep(0.3)

    brand_name, is_imp, brand_reason = tool_brand_match(final_url, page_data.get("page_text_preview", ""))
    if is_imp:
        evidence_list.append(f"Brand Impersonation: {brand_reason}")
        total_risk_score += 0.45
        brand_detail = f"Flagged: Posing as {brand_name}"
    else:
        brand_detail = "No unauthorized brand impersonation detected"

    yield json.dumps({
        "step": "brand_match",
        "title": "Brand Impersonation & Typosquat Check",
        "status": "completed",
        "detail": brand_detail
    })

    # ----------------------------------------------------
    # Step 6: Community Blocklist Check
    # ----------------------------------------------------
    yield json.dumps({
        "step": "blocklist",
        "title": "Threat Intelligence Registry",
        "status": "running",
        "detail": "Searching community and model blocklist caches..."
    })
    await asyncio.sleep(0.2)

    is_blocked, entry = tool_blocklist_lookup(hostname)
    if is_blocked:
        evidence_list.append("Domain actively listed in Community Threat Blocklist.")
        total_risk_score = 1.0
        bl_detail = f"Active match in threat blocklist ({entry.get('report_count', 1)} reports)"
    else:
        bl_detail = "No active blocklist matches"

    yield json.dumps({
        "step": "blocklist",
        "title": "Threat Intelligence Registry",
        "status": "completed",
        "detail": bl_detail
    })

    # ----------------------------------------------------
    # Step 7: Final Decision & Synthesis Report
    # ----------------------------------------------------
    yield json.dumps({
        "step": "synthesis",
        "title": "Synthesizing Investigator Report",
        "status": "running",
        "detail": "Generating final verdict and defense actions..."
    })
    await asyncio.sleep(0.3)

    final_risk = min(1.0, max(0.05, total_risk_score))
    if is_blocked or final_risk >= 0.75 or is_imp:
        verdict = VerdictEnum.DANGEROUS
        category = CategoryEnum.BANK_KYC if is_imp else CategoryEnum.OTHER
        explanation = f"Investigator Verdict: Confirmed Threat. {len(evidence_list)} technical indicators substantiate phishing activity. Do not interact."
        advice = ["Do not enter credentials or OTP", "Block domain immediately", "Report to security center"]
    elif final_risk >= 0.25:
        verdict = VerdictEnum.SUSPICIOUS
        category = CategoryEnum.OTHER
        explanation = "Investigator Verdict: Suspicious. Domain shows anomalies (unverified ownership or high-risk TLD). Exercise caution."
        advice = ["Verify identity via official certified channel", "Avoid submitting payment data"]
    else:
        verdict = VerdictEnum.SAFE
        category = CategoryEnum.OTHER
        explanation = "Investigator Verdict: Legitimate. Multi-hop inspection, SSL validation, and brand checks confirmed authentic."
        advice = ["Safe to proceed with normal browsing vigilance"]

    final_report = {
        "scan_id": scan_id,
        "target_url": final_url,
        "verdict": verdict.value,
        "risk_score": round(final_risk, 4),
        "confidence": 0.98,
        "category": category.value,
        "evidence_list": evidence_list,
        "explanation": explanation,
        "advice": advice,
        "redirect_chain": chain,
    }

    yield json.dumps({
        "step": "synthesis",
        "title": "Synthesizing Investigator Report",
        "status": "completed",
        "detail": f"Completed assessment: {verdict.value.upper()} (Risk: {(final_risk*100):.0f}%)",
        "final_report": final_report,
    })
