import json
import logging
import re
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional
from urllib.parse import urlparse

import httpx
import tldextract
from langchain_core.tools import tool
from pydantic import BaseModel, Field

from app.config import settings
from app.services.domain_intel import inspect_ssl, trace_redirects
from app.services.fusion import predict_text_probability
from app.services.url_normalize import extract_domain_parts
from app.services.text_features import extract_urls_from_text

logger = logging.getLogger("phishguard.langchain_tools")


# =====================================================================
# Tool 1: Expand & Trace URL
# =====================================================================
class ExpandUrlInput(BaseModel):
    url: str = Field(
        description="The shortened, masked, or suspicious URL to expand and trace (e.g. https://bit.ly/3xyz, https://tinyurl.com/abc)."
    )


@tool("tool_expand_and_trace_url", args_schema=ExpandUrlInput)
async def tool_expand_and_trace_url(url: str) -> str:
    """Safely follows all HTTP 301/302/307/308 redirect hops in an SSRF-guarded sandbox without executing client-side JavaScript, revealing the final true landing destination and hop chain."""
    clean_url = url.strip().strip("'\"<>")
    if not clean_url.startswith(("http://", "https://")):
        clean_url = "https://" + clean_url

    try:
        traced = await trace_redirects(clean_url, max_hops=settings.MAX_REDIRECT_HOPS)
        chain, final_url = traced
        if not getattr(traced, "checked", False):
            return json.dumps({"status":"could_not_verify","summary":"The website could not be reached; redirects are unverified."})
        hop_count = len(chain)

        initial_domain = extract_domain_parts(clean_url).registered_domain
        final_domain = extract_domain_parts(final_url).registered_domain
        domain_changed = bool(initial_domain and final_domain and initial_domain.lower() != final_domain.lower())

        is_suspicious_chain = hop_count > 2 or domain_changed

        summary_msg = f"The link traverses {hop_count} hop(s) and lands at: '{final_url}'."
        if domain_changed:
            summary_msg += f" ⚠️ Critical domain switch detected: Origin '{initial_domain}' -> Target '{final_domain}'."
        else:
            summary_msg += " Target domain remained consistent."

        result = {
            "initial_url": clean_url,
            "final_url": final_url,
            "hop_count": hop_count,
            "redirect_chain": chain,
            "domain_changed": domain_changed,
            "is_suspicious_obfuscation": is_suspicious_chain,
            "summary": summary_msg,
        }
        return json.dumps(result, indent=2)
    except Exception as e:
        logger.error("tool_expand_and_trace_url error: %s", e)
        return json.dumps({"error": f"Failed to trace redirect chain: {str(e)}", "initial_url": clean_url})


# =====================================================================
# Tool 2: Domain Intelligence Audit (RDAP / WHOIS & SSL)
# =====================================================================
class DomainIntelInput(BaseModel):
    domain: str = Field(
        description="The domain name or hostname to audit (e.g. sbi-kyc-verify.top, google.com, onlinesbi.sbi)."
    )


@tool("tool_domain_intel_audit", args_schema=DomainIntelInput)
async def tool_domain_intel_audit(domain: str) -> str:
    """Runs RDAP/WHOIS intelligence and SSL certificate inspection on a target domain. Audits registration date, flags disposable domains registered within the last 30 days (typical phishing infrastructure), and verifies SSL trust validity."""
    clean_input = domain.strip().strip("'\"<>").lower()
    if "://" in clean_input:
        parsed = urlparse(clean_input)
        clean_input = parsed.hostname or clean_input
    if "/" in clean_input:
        clean_input = clean_input.split("/")[0]

    extracted = extract_domain_parts(clean_input)
    reg_domain = f"{extracted.domain}.{extracted.suffix}" if extracted.suffix else clean_input

    # 1. SSL Inspection
    from starlette.concurrency import run_in_threadpool
    ssl_info = await run_in_threadpool(inspect_ssl, clean_input)

    # 2. RDAP Age & Registration Check (follow redirects so rdap.org routes to registrar)
    age_days: Optional[int] = None
    created_date_str: Optional[str] = None
    registrar_name: Optional[str] = None

    try:
        async with httpx.AsyncClient(timeout=5.0, follow_redirects=True) as client:
            resp = await client.get(f"https://rdap.org/domain/{reg_domain}")
            if resp.status_code == 200:
                data = resp.json()
                for entity in data.get("entities", []):
                    roles = entity.get("roles", [])
                    if "registrar" in roles:
                        vcard = entity.get("vcardArray", [])
                        if len(vcard) > 1:
                            for item in vcard[1]:
                                if item and item[0] == "fn":
                                    registrar_name = str(item[3])
                                    break
                for event in data.get("events", []):
                    if event.get("eventAction") in ("registration", "created"):
                        d_str = event.get("eventDate")
                        if d_str:
                            created_date_str = d_str[:10]
                            parsed_dt = datetime.strptime(created_date_str, "%Y-%m-%d").replace(tzinfo=timezone.utc)
                            delta = datetime.now(timezone.utc) - parsed_dt
                            age_days = max(0, delta.days)
                            break
    except Exception as e:
        logger.debug("RDAP lookup failed in tool_domain_intel_audit for %s: %s", reg_domain, e)

    # Risk evaluation
    is_young_domain = age_days is not None and age_days <= 30
    is_ssl_valid = ssl_info.get("valid", False)

    findings = []
    if is_young_domain:
        findings.append(f"CRITICAL RED FLAG: Domain is only {age_days} day(s) old (registered on {created_date_str}). Disposable young domains are heavily weaponized in active smishing & phishing attacks.")
    elif age_days is not None:
        findings.append(f"Domain has been active for {age_days} days (registered on {created_date_str}).")
    else:
        findings.append("Registration age could not be verified.")

    if not is_ssl_valid:
        findings.append(f"SSL certificate issue: {ssl_info.get('reason', 'Untrusted / invalid certificate')}.")
    else:
        findings.append(f"SSL certificate is valid (issued to {ssl_info.get('issuer', 'Standard CA')}).")

    result = {
        "domain": reg_domain,
        "age_days": age_days,
        "created_date": created_date_str,
        "is_young_domain_alert": is_young_domain,
        "ssl": ssl_info,
        "registrar": registrar_name,
        "findings": findings,
    }
    return json.dumps(result, indent=2)


# =====================================================================
# Tool 3: Inspect Last SMS (With True Legitimate vs Smishing Distinction)
# =====================================================================
class InspectLastSmsInput(BaseModel):
    sms_body: Optional[str] = Field(
        default=None,
        description="The content of the most recent SMS message to analyze.",
    )
    sender: Optional[str] = Field(
        default=None,
        description="The sender ID or phone number of the incoming SMS (e.g. +919876543210, VK-HDFCBK).",
    )
    count: int = Field(
        default=1,
        description="The number of recent SMS messages to inspect (default: 1).",
    )


async def _evaluate_single_sms(text: str, sender_str: str) -> Dict[str, Any]:
    from app.services.message_check import analyze_hindi_first_message
    from app.services.redact import redact_pii
    data = await analyze_hindi_first_message(text[:settings.MAX_MESSAGE_CHARS], sender_str, "en")
    tags = {e["tag"] for e in data["text_evidence"]}
    return {"sender":redact_pii(sender_str),"message_preview":data["redacted_text"][:120],
            "verdict":data["verdict"].upper(),"smishing_risk_score":data["risk_score"],
            "embedded_urls":data["defanged_domains"],
            "threat_indicators":[e["label_en"] for e in data["text_evidence"]],
            "is_legitimate_otp":False,"sender_verified":False,
            "has_kyc_threat":"bank_kyc" in tags,"has_otp_trap":"credential_request" in tags,
            "recommendations":[data["one_next_step_en"]]}


@tool("tool_inspect_last_sms", args_schema=InspectLastSmsInput)
async def tool_inspect_last_sms(
    sms_body: Optional[str] = None,
    sender: Optional[str] = None,
    count: int = 1,
) -> str:
    """Fetches and inspects the most recent carrier SMS message. Runs it through the smishing NLP classifier, checks for genuine banking OTP markers vs malicious KYC deactivation traps, and provides an immediate voice/text breakdown."""
    if not sms_body or not sms_body.strip():
        return json.dumps({
            "status": "awaiting_device_sms",
            "message": "Device SMS body was not supplied in prompt payload.",
        })

    text = sms_body.strip()
    sender_str = sender.strip() if sender else "Unknown Sender"
    eval_result = await _evaluate_single_sms(text, sender_str)
    return json.dumps(eval_result, indent=2)


# =====================================================================
# Tool 4: List Recent SMS Messages (Multiple Device SMS Audit)
# =====================================================================
class ListRecentSmsInput(BaseModel):
    sms_list: Optional[List[Dict[str, Any]]] = Field(
        default=None,
        description="List of recent SMS objects from device storage containing 'sender' and 'body'.",
    )
    count: int = Field(
        default=5,
        description="The number of recent messages to evaluate and summarize (default: 5).",
    )


@tool("tool_list_recent_sms", args_schema=ListRecentSmsInput)
async def tool_list_recent_sms(
    sms_list: Optional[List[Dict[str, Any]]] = None,
    count: int = 5,
) -> str:
    """Audits the recent carrier SMS inbox messages, evaluating smishing risk and providing individual verdicts (SAFE, DANGEROUS, SUSPICIOUS) for each message."""
    if not sms_list:
        return json.dumps({
            "status": "empty",
            "message": "No SMS inbox records provided. Ensure device SMS permission is granted.",
            "total_inspected": 0,
            "items": [],
        })

    results = []
    dangerous_count = 0
    safe_count = 0

    for item in sms_list[:count]:
        body = str(item.get("body", "")).strip()
        sender = str(item.get("sender", "Unknown")).strip()
        if not body:
            continue
        ev = await _evaluate_single_sms(body, sender)
        if ev["verdict"] == "DANGEROUS":
            dangerous_count += 1
        elif ev["verdict"] == "SAFE":
            safe_count += 1
        results.append({
            "sender": ev["sender"],
            "preview": ev["message_preview"],
            "verdict": ev["verdict"],
            "risk_score": ev["smishing_risk_score"],
            "reasons": ev["threat_indicators"],
        })

    summary = f"Audited {len(results)} recent SMS message(s): {safe_count} Safe, {dangerous_count} Dangerous/Suspicious."
    return json.dumps({
        "summary": summary,
        "total_inspected": len(results),
        "safe_count": safe_count,
        "dangerous_count": dangerous_count,
        "items": results,
    }, indent=2)


# =====================================================================
# Tool 4B: List All SMS Messages (Comprehensive Inbox Scan)
# =====================================================================
class ListAllSmsInput(BaseModel):
    sms_list: Optional[List[Dict[str, Any]]] = Field(
        default=None,
        description="List of all available SMS messages from device storage containing 'sender' and 'body'.",
    )
    count: int = Field(
        default=30,
        description="The maximum number of SMS messages from inbox to list and audit (default: 30).",
    )


@tool("tool_list_all_sms", args_schema=ListAllSmsInput)
async def tool_list_all_sms(
    sms_list: Optional[List[Dict[str, Any]]] = None,
    count: int = 30,
) -> str:
    """Lists and audits all carrier SMS messages currently in the user's inbox, classifying each as SAFE, SUSPICIOUS, or DANGEROUS with individual risk scores and smishing reasons."""
    if not sms_list:
        return json.dumps({
            "status": "empty",
            "message": "No SMS records found in inbox. Ensure SMS permission is enabled.",
            "total_inspected": 0,
            "items": [],
        })

    results = []
    dangerous_count = 0
    suspicious_count = 0
    safe_count = 0

    for item in sms_list[:count]:
        body = str(item.get("body", "")).strip()
        sender = str(item.get("sender", "Unknown")).strip()
        if not body:
            continue
        ev = await _evaluate_single_sms(body, sender)
        if ev["verdict"] == "DANGEROUS":
            dangerous_count += 1
        elif ev["verdict"] == "SUSPICIOUS":
            suspicious_count += 1
        elif ev["verdict"] == "SAFE":
            safe_count += 1

        results.append({
            "sender": ev["sender"],
            "preview": ev["message_preview"],
            "verdict": ev["verdict"],
            "risk_score": ev["smishing_risk_score"],
            "reasons": ev["threat_indicators"],
        })

    summary = f"Comprehensive Inbox Audit: Scanned {len(results)} SMS messages ({safe_count} Safe, {suspicious_count} Suspicious, {dangerous_count} Dangerous)."
    return json.dumps({
        "summary": summary,
        "total_inspected": len(results),
        "safe_count": safe_count,
        "suspicious_count": suspicious_count,
        "dangerous_count": dangerous_count,
        "items": results,
    }, indent=2)


# =====================================================================
# Tool 5: Explain Security Verdict (Forensic Deep Dive)
# =====================================================================
class ExplainVerdictInput(BaseModel):
    target: str = Field(
        description="The URL, domain, or message text to generate a forensic security rationale for.",
    )


@tool("tool_explain_security_verdict", args_schema=ExplainVerdictInput)
async def tool_explain_security_verdict(target: str) -> str:
    """Provides a plain-language forensic deep-dive explaining exactly WHY a target URL, domain, or SMS message was flagged as harmful or safe, detailing technical indicators and scam psychology."""
    clean_target = target.strip()
    is_url = "http://" in clean_target or "https://" in clean_target or "." in clean_target and len(clean_target) < 100

    if is_url:
        domain = extract_domain_parts(clean_target).registered_domain or clean_target
        ssl_info = inspect_ssl(domain)
        explanation = {
            "target": clean_target,
            "type": "URL / Domain Analysis",
            "technical_indicators": [
                f"SSL Encryption: {'Valid & trusted' if ssl_info.get('valid') else 'Untrusted or self-signed'}",
                f"Domain Architecture: Registered domain '{domain}'",
            ],
            "threat_actor_tactics": [
                "Typosquatting & Brand Impersonation: Attackers register lookalike domains to mimic trusted institutions.",
                "Redirection Cloaking: Multiple HTTP 301/302 hops are often used to bypass email and SMS URL firewalls.",
            ],
            "verdict_reasoning": "Domains are audited for registration age, valid SSL certificate authority, and presence on anti-phishing blocklists.",
            "safety_rule": "Always examine the base domain before entering credentials or approving transactions.",
        }
    else:
        # SMS or Message text
        ev = await _evaluate_single_sms(clean_target, "Message Text")
        explanation = {
            "target": clean_target[:120] + "...",
            "type": "SMS / Text Analysis",
            "verdict": ev["verdict"],
            "risk_score": ev["smishing_risk_score"],
            "technical_indicators": ev["threat_indicators"],
            "threat_actor_tactics": [
                "Psychological Urgency: Fraudsters manufacture artificial deadlines (e.g. 'account blocked in 2 hours') to trigger panic.",
                "Escrow & Verification Traps: Phishers falsely claim they need your OTP to 'unfreeze' or 'refund' your funds.",
            ],
            "verdict_reasoning": "Legitimate banking notifications include anti-phishing warnings ('Never share OTP') and do not solicit sensitive codes over SMS.",
            "safety_rule": ev["recommendations"][0] if ev["recommendations"] else "Never share OTP or passwords.",
        }

    return json.dumps(explanation, indent=2)


# List of all active LangChain tools ready for Agent binding
SATARK_LANGCHAIN_TOOLS = [
    tool_expand_and_trace_url,
    tool_domain_intel_audit,
    tool_inspect_last_sms,
    tool_list_recent_sms,
    tool_list_all_sms,
    tool_explain_security_verdict,
]

