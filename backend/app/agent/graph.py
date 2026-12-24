"""Streaming observations. An unavailable check is never evidence of safety."""
import json
from starlette.concurrency import run_in_threadpool
from urllib.parse import urlparse
from app.agent.tools import (tool_blocklist_lookup, tool_brand_match, tool_fetch_page_static,
                             tool_ssl_inspect, tool_unshorten_and_trace, tool_whois_lookup)


async def run_deep_scan_streaming(scan_id, url):
    checks = []
    evidence = []
    risk = 0.0
    final_url = url
    hostname = urlparse(url).hostname or ""

    def event(step, title, status, detail):
        return json.dumps({"step":step,"title":title,"status":status,"detail":detail})

    yield event("trace_redirects", "Website redirects", "running", "Checking the destination…")
    try:
        traced = await tool_unshorten_and_trace(url)
        chain, final_url = traced
        checked = getattr(traced, "checked", False)
        status = "completed" if checked else "could_not_verify"
        detail = f"Observed {max(0,len(chain)-1)} redirects." if checked else "Website could not be reached; redirects are unverified."
    except Exception:
        chain = [url]
        status, detail = "could_not_verify", "Website could not be reached."
    checks.append({"check":"trace_redirects","status":status,"detail":detail})
    yield event("trace_redirects", "Website redirects", status, detail)

    yield event("whois", "Domain registration", "running", "Looking up the registration date…")
    try:
        whois = await tool_whois_lookup(urlparse(final_url).hostname or hostname)
        age = whois.get("age_days")
    except Exception:
        age = None
    status = "completed" if age is not None else "could_not_verify"
    detail = f"Registered about {age} days ago." if age is not None else "Registration age is unavailable."
    if age is not None and age <= 30:
        risk += .22
        evidence.append("Domain registered within the last 30 days.")
    checks.append({"check":"whois","status":status,"detail":detail})
    yield event("whois", "Domain registration", status, detail)

    yield event("ssl", "Encrypted connection", "running", "Checking the certificate…")
    try:
        tls = await run_in_threadpool(tool_ssl_inspect, urlparse(final_url).hostname or hostname)
    except Exception:
        tls = {}
    valid = tls.get("valid")
    status = "completed" if valid is True else ("flagged" if valid is False and tls.get("status") == "flagged" else "could_not_verify")
    detail = "Certificate validation completed. This does not verify the sender or business." if valid is True else "Certificate could not be verified."
    if status == "flagged":
        risk += .20
        evidence.append("Certificate validation found a problem.")
    checks.append({"check":"ssl","status":status,"detail":detail})
    yield event("ssl", "Encrypted connection", status, detail)

    yield event("static_fetch", "Page content", "running", "Inspecting static page content…")
    try:
        page = await tool_fetch_page_static(final_url)
    except Exception:
        page = {"error":"unavailable"}
    status = "could_not_verify" if page.get("error") else "completed"
    detail = "Page could not be inspected." if page.get("error") else "Static content inspected; interactive content was not executed."
    if not page.get("error") and (page.get("has_password_input") or page.get("has_credit_card_input")):
        evidence.append("Page requests credentials or payment details. Verify the recipient independently.")
        risk += .20
        detail = evidence[-1]
    checks.append({"check":"static_fetch","status":status,"detail":detail})
    yield event("static_fetch", "Page content", status, detail)

    yield event("brand_match", "Brand and blocklist", "running", "Checking local indicators…")
    brand, impersonates, reason = tool_brand_match(final_url, page.get("page_text_preview", ""))
    blocked, _ = tool_blocklist_lookup(urlparse(final_url).hostname or hostname)
    if impersonates:
        risk = max(risk, .85)
        evidence.append(reason or f"Domain resembles {brand} but does not match its official address.")
    if blocked:
        risk = 1.0
        evidence.append("Domain is on the active threat blocklist.")
    detail = "Risk indicators found." if impersonates or blocked else "No match in local brand/blocklist checks. This is not identity verification."
    checks.append({"check":"brand_match","status":"flagged" if impersonates or blocked else "completed","detail":detail})
    yield event("brand_match", "Brand and blocklist", checks[-1]["status"], detail)

    incomplete = any(c["status"] == "could_not_verify" for c in checks)
    verdict = "dangerous" if risk >= .75 else "suspicious" if risk >= .25 or any(c["status"] == "flagged" for c in checks) else "could_not_verify" if incomplete else "no_red_flags"
    report = {"scan_id":scan_id,"target_url":final_url,"verdict":verdict,
              "risk_score":round(risk,4),"confidence":None,"checks":checks,
              "evidence_list":evidence,"redirect_chain":chain,
              "explanation":"Some checks are unavailable. Do not treat this destination as verified." if incomplete else "Observed checks completed. Sender and recipient identity remain unverified.",
              "advice":["Never enter credentials or send money based only on this result.","Verify through an independently obtained official channel."]}
    yield json.dumps({"step":"synthesis","title":"Website check results","status":"completed",
                      "detail":report["explanation"],"final_report":report})
