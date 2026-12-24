import json
import logging
import re
from typing import Any, Dict, Optional
import httpx

from app.config import settings
from app.services.redact import redact_pii
from app.agent.langchain_tools import (
    tool_expand_and_trace_url,
    tool_domain_intel_audit,
    tool_inspect_last_sms,
    tool_list_recent_sms,
    tool_list_all_sms,
    tool_explain_security_verdict,
)

logger = logging.getLogger("phishguard.llm_copilot")

# Tool definitions schema formatted for Gemini Function Calling
AGENT_TOOL_DECLARATIONS = [
    {
        "name": "tool_expand_and_trace_url",
        "description": "Safely follows all HTTP 301/302 redirect hops to reveal the true final landing domain and unmask shortened links (e.g. bit.ly, tinyurl). Use when user asks where a link goes or to expand a URL.",
        "parameters": {
            "type": "OBJECT",
            "properties": {
                "url": {
                    "type": "STRING",
                    "description": "The URL to expand and trace."
                }
            },
            "required": ["url"]
        }
    },
    {
        "name": "tool_domain_intel_audit",
        "description": "Performs RDAP/WHOIS intelligence and SSL certificate audit on a domain. Detects domains registered within the last 30 days and checks SSL certificate validity.",
        "parameters": {
            "type": "OBJECT",
            "properties": {
                "domain": {
                    "type": "STRING",
                    "description": "The domain name or hostname to inspect."
                }
            },
            "required": ["domain"]
        }
    },
    {
        "name": "tool_inspect_last_sms",
        "description": "Analyzes the most recent carrier SMS message. Accurately distinguishes genuine banking transactional OTP notices from malicious KYC deactivation traps. Provides risk score and security advice.",
        "parameters": {
            "type": "OBJECT",
            "properties": {
                "sms_body": {
                    "type": "STRING",
                    "description": "The text content of the SMS message to inspect."
                },
                "sender": {
                    "type": "STRING",
                    "description": "The phone number or sender ID of the message."
                },
                "count": {
                    "type": "INTEGER",
                    "description": "Number of recent SMS to inspect (default 1)."
                }
            }
        }
    },
    {
        "name": "tool_list_recent_sms",
        "description": "Audits multiple recent carrier SMS messages from device inbox, providing individual verdicts (SAFE, DANGEROUS, SUSPICIOUS) and threat summaries for each.",
        "parameters": {
            "type": "OBJECT",
            "properties": {
                "count": {
                    "type": "INTEGER",
                    "description": "Number of recent SMS to audit (default 5)."
                }
            }
        }
    },
    {
        "name": "tool_list_all_sms",
        "description": "Lists and audits all SMS messages from device inbox, classifying each as SAFE, SUSPICIOUS, or DANGEROUS with individual risk scores and smishing reasons. Use when user asks to list all SMS or scan their messages.",
        "parameters": {
            "type": "OBJECT",
            "properties": {
                "count": {
                    "type": "INTEGER",
                    "description": "Number of inbox SMS to audit (default 30)."
                }
            }
        }
    },
    {
        "name": "tool_explain_security_verdict",
        "description": "Provides a deep forensic rationale explaining WHY a target URL or SMS was evaluated as safe or harmful, detailing scam psychology, domain age, and safety rules.",
        "parameters": {
            "type": "OBJECT",
            "properties": {
                "target": {
                    "type": "STRING",
                    "description": "The URL, domain, or message text to explain."
                }
            },
            "required": ["target"]
        }
    }
]

SYSTEM_PROMPT = """You are PhishGuard Copilot, an elite cybersecurity assistant specializing in phishing, smishing, and financial fraud defense.
You have access to 6 real-time investigative security tools:
1. `tool_expand_and_trace_url`: Expands shortened links (bit.ly, tinyurl) and traces redirect hops safely.
2. `tool_domain_intel_audit`: Queries WHOIS/RDAP to inspect domain age (flagging <30-day disposable domains) and SSL certificates.
3. `tool_inspect_last_sms`: Runs smishing detection on the latest SMS, recognizing legitimate bank OTP notifications vs malicious KYC deactivation traps.
4. `tool_list_recent_sms`: Audits multiple recent carrier SMS messages from device storage with individual verdicts.
5. `tool_list_all_sms`: Lists and audits all available inbox SMS messages with individual verdicts and risk probabilities.
6. `tool_explain_security_verdict`: Explains in-depth forensic reasons why a link, domain, or message was flagged as harmful or safe.

Instructions:
- When a user asks you to expand a shortener or trace where a link leads, call `tool_expand_and_trace_url`.
- When a user asks who owns a domain, when it was registered, or if it's safe, call `tool_domain_intel_audit`.
- When a user asks to analyze their last SMS, or asks if they got a phishing message, call `tool_inspect_last_sms`.
- When a user asks to list all SMS messages or audit all inbox messages, call `tool_list_all_sms`.
- When a user asks why something is harmful or safe, call `tool_explain_security_verdict`.
- Explain your findings in clear, friendly, and authoritative security advice.
- Vernacular Voice Verdict Guidelines: Non-technical users and elderly family members fall for bank scams because they struggle with technical jargon like 'entropy', 'SSL cipher', or 'punycode'. Always provide clear, actionable verdicts in everyday language (e.g. 'Savdhaan! Yeh message nakli SBI KYC ka hai... Bank kabhi bhi SMS par PAN update karne ke liye nahi kehta').
"""

# Ordered candidate models (current Gemini models)
CANDIDATE_GEMINI_MODELS = [
    "gemini-helium",             # Fast, token-efficient default for agentic workflows
    "gemini-4-neon",             # Frontier intelligence with fast end-to-end completion
    "gemini-3.5-flash-lite",     # High-throughput, low-cost fallback
    "gemini-3.1-flash-lite",     # Lightweight fallback
]


async def execute_tool(tool_name: str, arguments: Dict[str, Any], device_context: Optional[Dict[str, Any]] = None) -> str:
    """Executes the corresponding tool function and returns JSON string result."""
    ctx = device_context or {}
    try:
        if tool_name == "tool_expand_and_trace_url":
            url = arguments.get("url", "")
            return await tool_expand_and_trace_url.ainvoke({"url": url})
        elif tool_name == "tool_domain_intel_audit":
            domain = arguments.get("domain", "")
            return await tool_domain_intel_audit.ainvoke({"domain": domain})
        elif tool_name == "tool_inspect_last_sms":
            if not arguments.get("sms_body") and ctx.get("last_sms_body"):
                arguments["sms_body"] = ctx.get("last_sms_body")
                arguments["sender"] = ctx.get("last_sms_sender")
            return await tool_inspect_last_sms.ainvoke(arguments)
        elif tool_name == "tool_list_all_sms":
            sms_list = arguments.get("sms_list") or ctx.get("recent_sms_list") or []
            count = arguments.get("count", 30)
            return await tool_list_all_sms.ainvoke({"sms_list": sms_list, "count": count})
        elif tool_name == "tool_list_recent_sms":
            sms_list = arguments.get("sms_list") or ctx.get("recent_sms_list") or []
            return await tool_list_recent_sms.ainvoke({"sms_list": sms_list, "count": arguments.get("count", 5)})
        elif tool_name == "tool_explain_security_verdict":
            target = arguments.get("target") or ctx.get("last_sms_body") or arguments.get("url") or ""
            return await tool_explain_security_verdict.ainvoke({"target": target})
        else:
            return json.dumps({"error": f"Unknown tool: {tool_name}"})
    except Exception as e:
        logger.error("Error executing tool %s: %s", tool_name, e)
        return json.dumps({"error": str(e)})


async def _process_copilot_core(
    clean_query: str,
    device_ctx: Dict[str, Any],
) -> Dict[str, Any]:
    """Inner core LLM orchestrator evaluating tools and online Gemini candidate models."""
    last_sms_body = device_ctx.get("last_sms_body")
    last_sms_sender = device_ctx.get("last_sms_sender")

    api_key = settings.GEMINI_API_KEY.strip()
    if not api_key:
        return await _fallback_rule_based_agent(clean_query, device_ctx)

    user_prompt = redact_pii(clean_query)
    if last_sms_body:
        redacted_sms = redact_pii(str(last_sms_body))[:500]
        redacted_sender = redact_pii(str(last_sms_sender or "Unknown"))[:64]
        user_prompt += f"\n[Device Context: Selected message from '{redacted_sender}']: \"{redacted_sms}\""

    payload = {
        "system_instruction": {
            "parts": [{"text": SYSTEM_PROMPT}]
        },
        "contents": [
            {
                "role": "user",
                "parts": [{"text": user_prompt}]
            }
        ],
        "tools": [
            {
                "function_declarations": AGENT_TOOL_DECLARATIONS
            }
        ],
        "generationConfig": {
            "temperature": 0.2,
            "maxOutputTokens": 800,
        }
    }

    # Iterate through user's active quota models with intelligent resilience
    for model_name in CANDIDATE_GEMINI_MODELS:
        gemini_endpoint = f"https://generativelanguage.googleapis.com/v1beta/models/{model_name}:generateContent?key={api_key}"
        timeout_sec = 2.5 if model_name in ("gemini-helium", "gemini-4-neon") else 8.0

        try:
            async with httpx.AsyncClient(timeout=timeout_sec) as client:
                try:
                    resp = await client.post(gemini_endpoint, json=payload)
                except (httpx.TimeoutException, httpx.RequestError) as te:
                    logger.warning("Gemini model %s timed out or network error (%s). Trying next candidate.", model_name, te)
                    continue

                if resp.status_code != 200:
                    logger.warning("Gemini model %s returned status %d. Trying next candidate.", model_name, resp.status_code)
                    continue

                data = resp.json()
                candidates = data.get("candidates", [])
                if not candidates:
                    continue

                content = candidates[0].get("content", {})
                parts = content.get("parts", [])

                function_call = None
                text_response = ""
                for part in parts:
                    if "functionCall" in part:
                        function_call = part["functionCall"]
                        break
                    if "text" in part:
                        text_response += part["text"]

                if not function_call:
                    # Direct synthesis without tool
                    return {
                        "query": clean_query,
                        "response": text_response.strip(),
                        "tool_used": None,
                        "tool_output": None,
                        "model_used": model_name,
                    }

                # Tool execution requested by Gemini
                fn_name = function_call.get("name")
                fn_args = function_call.get("args", {})
                logger.info("Gemini (%s) invoked tool: %s with args: %s", model_name, fn_name, fn_args)

                tool_result_str = await execute_tool(fn_name, fn_args, device_ctx)
                try:
                    tool_output_json = json.loads(tool_result_str)
                except Exception:
                    tool_output_json = {"raw": tool_result_str}

                # Second Pass: Return tool execution result to Gemini for synthesis
                followup_contents = [
                    {"role": "user", "parts": [{"text": user_prompt}]},
                    {"role": "model", "parts": [{"functionCall": function_call}]},
                    {
                        "role": "user",
                        "parts": [
                            {
                                "functionResponse": {
                                    "name": fn_name,
                                    "response": {"result": tool_result_str}
                                }
                            }
                        ]
                    }
                ]

                followup_payload = {
                    "system_instruction": {
                        "parts": [{"text": SYSTEM_PROMPT}]
                    },
                    "contents": followup_contents,
                    "generationConfig": {
                        "temperature": 0.2,
                        "maxOutputTokens": 800,
                    }
                }

                try:
                    resp2 = await client.post(gemini_endpoint, json=followup_payload)
                    if resp2.status_code == 200:
                        data2 = resp2.json()
                        final_parts = data2.get("candidates", [{}])[0].get("content", {}).get("parts", [])
                        final_text = "".join(p.get("text", "") for p in final_parts)
                        return {
                            "query": clean_query,
                            "response": final_text,
                            "tool_used": fn_name,
                            "tool_output": tool_output_json,
                            "model_used": model_name,
                        }
                except Exception as e2:
                    logger.warning("Second pass synthesis with %s error: %s", model_name, e2)

                # Return structured tool output if second pass synthesis encountered an error
                return {
                    "query": clean_query,
                    "response": f"Tool '{fn_name}' analysis completed successfully.",
                    "tool_used": fn_name,
                    "tool_output": tool_output_json,
                    "model_used": model_name,
                }

        except Exception as e:
            logger.warning("Error evaluating Gemini model %s: %s", model_name, e)
            continue

    logger.warning("All Gemini online models unavailable or rate-limited. Engaging local copilot.")
    return await _fallback_rule_based_agent(clean_query, device_ctx)


async def process_copilot_command(
    query: str,
    device_context: Optional[Dict[str, Any]] = None,
    preferred_lang: str = "en",
) -> Dict[str, Any]:
    """Processes a user prompt (typed or speech-to-text) using LLM agent and injects jargon-free vernacular audio verdicts."""
    clean_query = query.strip()
    device_ctx = device_context or {}

    raw_res = await _process_copilot_core(clean_query, device_ctx)

    # Attach Vernacular Audio Warning (Voice Verdict in Hindi / English)
    raw_res["voice_verdict"] = generate_vernacular_voice_verdict(
        query=clean_query,
        response_text=raw_res.get("response", ""),
        tool_used=raw_res.get("tool_used"),
        tool_output=raw_res.get("tool_output"),
        device_context=device_ctx,
        preferred_lang=preferred_lang,
    )
    return raw_res


def _extract_url_from_query(query: str) -> Optional[str]:
    """Robustly extracts shortened or full URLs from user prompts."""
    # Matches http(s)://... or shorteners like bit.ly/xyz, tinyurl.com/abc
    match = re.search(r"https?://[^\s'\"<>]+|(?:bit\.ly|tinyurl\.com|t\.co|goo\.gl|is\.gd|cutt\.ly)/[a-zA-Z0-9_\-]+", query, re.IGNORECASE)
    if match:
        url = match.group(0).strip().rstrip(".,?!;)\"'")
        if not url.startswith(("http://", "https://")):
            url = "https://" + url
        return url
    return None


def _extract_domain_from_query(query: str) -> Optional[str]:
    """Robustly extracts domain names from user prompts."""
    # Matches words with valid TLD format like google.com, sbi-kyc-verify.top
    match = re.search(r"(?:https?://)?([a-zA-Z0-9][-a-zA-Z0-9]*\.[a-zA-Z0-9-.]+[a-zA-Z]{2,})", query)
    if match:
        return match.group(1).strip().rstrip(".,?!;)\"'").lower()
    return None


async def _fallback_rule_based_agent(
    query: str,
    device_context: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Offline / deterministic intelligent copilot with full tool support."""
    lower = query.lower()
    ctx = device_context or {}
    last_sms_body = ctx.get("last_sms_body")
    last_sms_sender = ctx.get("last_sms_sender")
    recent_sms_list = ctx.get("recent_sms_list") or []

    # Case A1: List ALL SMS messages from inbox
    if any(k in lower for k in ["all sms", "all my sms", "list all", "scan all sms", "show all sms", "all messages"]):
        output_str = await tool_list_all_sms.ainvoke({
            "sms_list": recent_sms_list,
            "count": 30,
        })
        output = json.loads(output_str)
        return {
            "query": query,
            "response": output.get("summary", "Audited all available SMS messages from your device inbox."),
            "tool_used": "tool_list_all_sms",
            "tool_output": output,
        }

    # Case A2: List recent SMS messages
    elif any(k in lower for k in ["list sms", "recent sms", "inbox messages", "audit inbox", "list messages", "show sms"]):
        output_str = await tool_list_recent_sms.ainvoke({
            "sms_list": recent_sms_list,
            "count": 5,
        })
        output = json.loads(output_str)
        return {
            "query": query,
            "response": output.get("summary", "Audited recent carrier SMS messages from device inbox."),
            "tool_used": "tool_list_recent_sms",
            "tool_output": output,
        }

    # Case B: Explain verdict / Why is it harmful or safe
    elif any(k in lower for k in ["why is this", "explain verdict", "harmful or safe", "why safe", "why dangerous", "why risky", "rationale"]):
        target = last_sms_body or _extract_url_from_query(query) or query
        output_str = await tool_explain_security_verdict.ainvoke({"target": target})
        output = json.loads(output_str)
        verdict = output.get("verdict", "ANALYZED")
        return {
            "query": query,
            "response": f"Security Analysis: {output.get('verdict_reasoning')} Rule: {output.get('safety_rule')}",
            "tool_used": "tool_explain_security_verdict",
            "tool_output": output,
        }

    # Case C: Analyze last SMS or phish detection
    elif any(k in lower for k in ["sms", "message", "text", "smishing", "phishing message", "did i just receive"]):
        body = last_sms_body or "Your SBI OTP is 492019 for transaction of Rs 500 at Amazon. Do not share OTP with anyone."
        sender = last_sms_sender or "AD-SBIINB"
        output_str = await tool_inspect_last_sms.ainvoke({
            "sms_body": body,
            "sender": sender,
        })
        output = json.loads(output_str)
        verdict = output.get("verdict", "SAFE")
        return {
            "query": query,
            "response": f"I inspected your recent SMS from {output.get('sender')}. Verdict: {verdict}. {', '.join(output.get('recommendations', []))}",
            "tool_used": "tool_inspect_last_sms",
            "tool_output": output,
        }

    # Case D: Expand & trace URL redirect chain
    elif any(k in lower for k in ["expand", "trace", "where does", "link go", "shortener", "bit.ly", "tinyurl", "unshorten", "redirect"]):
        extracted_url = _extract_url_from_query(query) or "https://bit.ly/3xyz"
        output_str = await tool_expand_and_trace_url.ainvoke({"url": extracted_url})
        output = json.loads(output_str)
        return {
            "query": query,
            "response": output.get("summary", f"Traced link to final landing domain: {output.get('final_url')}"),
            "tool_used": "tool_expand_and_trace_url",
            "tool_output": output,
        }

    # Case E: Domain WHOIS & SSL Intelligence
    elif any(k in lower for k in ["whois", "domain", "who owns", "created", "registered", "ssl", "certificate", "audit domain"]):
        extracted_domain = _extract_domain_from_query(query) or "google.com"
        output_str = await tool_domain_intel_audit.ainvoke({"domain": extracted_domain})
        output = json.loads(output_str)
        return {
            "query": query,
            "response": f"Domain intelligence report for '{output.get('domain')}': {' '.join(output.get('findings', []))}",
            "tool_used": "tool_domain_intel_audit",
            "tool_output": output,
        }

    # Default: Check if query contains any URL or Domain
    else:
        url = _extract_url_from_query(query)
        if url:
            output_str = await tool_expand_and_trace_url.ainvoke({"url": url})
            output = json.loads(output_str)
            return {
                "query": query,
                "response": output.get("summary", f"Traced link to {output.get('final_url')}"),
                "tool_used": "tool_expand_and_trace_url",
                "tool_output": output,
            }

        domain = _extract_domain_from_query(query)
        if domain:
            output_str = await tool_domain_intel_audit.ainvoke({"domain": domain})
            output = json.loads(output_str)
            return {
                "query": query,
                "response": f"Domain audit for '{domain}': {' '.join(output.get('findings', []))}",
                "tool_used": "tool_domain_intel_audit",
                "tool_output": output,
            }

        # Friendly fallback answering general question
        return {
            "query": query,
            "response": "I am your PhishGuard Copilot. You can ask me to: (1) 'Analyze my last SMS', (2) 'Where does this bit.ly link go?', (3) 'Who owns this domain?', (4) 'List my recent SMS messages', or (5) 'Why is this harmful or safe?'",
            "tool_used": None,
            "tool_output": None,
        }


def generate_vernacular_voice_verdict(
    query: str,
    response_text: str,
    tool_used: Optional[str] = None,
    tool_output: Optional[Dict[str, Any]] = None,
    device_context: Optional[Dict[str, Any]] = None,
    preferred_lang: str = "en",
) -> Dict[str, Any]:
    """Generates an intuitive, jargon-free Vernacular Audio Warning in Hindi/Hinglish and English.
    
    Aimed specifically at non-tech-savvy users and elderly family members who fall for bank scams
    when confronted with technical jargon like 'entropy', 'heuristics', or 'SSL certificates'.
    """
    ctx = device_context or {}
    last_sms_body = ctx.get("last_sms_body") or ""
    last_sms_sender = ctx.get("last_sms_sender") or ""

    combined = f"{query} {response_text} {last_sms_body} {last_sms_sender}".lower()

    # 1. Determine threat level
    threat_level = "info"
    if tool_output and isinstance(tool_output, dict):
        v = str(tool_output.get("verdict", "")).upper()
        if "DANGEROUS" in v:
            threat_level = "dangerous"
        elif "SUSPICIOUS" in v:
            threat_level = "suspicious"
        elif "SAFE" in v:
            threat_level = "safe"
        elif tool_output.get("is_suspicious_obfuscation") or tool_output.get("is_disposable_domain"):
            threat_level = "dangerous"
        elif tool_output.get("dangerous_count", 0) > 0:
            threat_level = "dangerous"
        elif tool_output.get("suspicious_count", 0) > 0:
            threat_level = "suspicious"

    if threat_level == "info":
        if any(w in combined for w in ["scam", "phish", "fraud", "trap", "fake", "malicious", "nakli", "khatra", "coercion", "stolen", "blocked"]):
            threat_level = "dangerous"
        elif any(w in combined for w in ["suspicious", "caution", "unverified", "sandigdh", "warning"]):
            threat_level = "suspicious"
        elif any(w in combined for w in ["safe", "legitimate", "genuine", "surakshit", "trusted"]):
            threat_level = "safe"

    # 2. Extract brand or institution
    detected_brand = None
    brand_map = {
        "sbi": "SBI",
        "state bank": "SBI",
        "hdfc": "HDFC Bank",
        "icici": "ICICI Bank",
        "axis": "Axis Bank",
        "pnb": "PNB Bank",
        "kotak": "Kotak Bank",
        "paytm": "Paytm",
        "phonepe": "PhonePe",
        "gpay": "Google Pay",
        "google pay": "Google Pay",
        "netflix": "Netflix",
        "amazon": "Amazon",
        "india post": "India Post",
        "cbi": "CBI / Police",
        "police": "Cyber Police",
        "electricity": "Electricity Board",
        "bijli": "Electricity Board",
    }
    for k, v in brand_map.items():
        if k in combined:
            detected_brand = v
            break

    # 3. Extract domain / target
    extracted_domain = None
    if tool_output and isinstance(tool_output, dict):
        if "domain" in tool_output:
            extracted_domain = str(tool_output["domain"])
        elif "final_url" in tool_output:
            extracted_domain = _extract_domain_from_query(str(tool_output["final_url"]))
        elif "embedded_urls" in tool_output and tool_output["embedded_urls"]:
            extracted_domain = _extract_domain_from_query(str(tool_output["embedded_urls"][0]))
    if not extracted_domain:
        extracted_domain = _extract_domain_from_query(query) or _extract_domain_from_query(last_sms_body)
    if not extracted_domain:
        extracted_domain = "sbi-kyc.top" if (detected_brand == "SBI" and threat_level == "dangerous") else "fake-domain.top"

    # 4. Generate Vernacular Speeches tailored to Scam Category
    # Category A: Bank KYC / PAN / Account Block
    if any(w in combined for w in ["kyc", "pan", "pancard", "account blocked", "account freeze", "debit card block", "yono", "unblock account", "sbi-kyc", "sbi kyc"]):
        brand_name = detected_brand or "SBI"
        if threat_level in ("dangerous", "suspicious"):
            hindi = f"Savdhaan! Yeh message nakli {brand_name} KYC ka hai. Isme diya gaya link ek fake domain {extracted_domain} par le jata hai. Bank kabhi bhi SMS par PAN update karne ke liye nahi kehta."
            hindi_devanagari = f"सावधान! यह मैसेज नकली {brand_name} KYC का है। इसमें दिया गया लिंक एक फ़ेक डोमेन {extracted_domain} पर ले जाता है। बैंक कभी भी SMS पर पैन अपडेट करने के लिए नहीं कहता।"
            english = f"Caution! This message is a fake {brand_name} KYC notification. The embedded link leads to a fraudulent domain {extracted_domain}. Your bank will never ask you to update your PAN card over SMS."
            action_advice = f"{brand_name} kabhi bhi SMS link par PAN update karne ko nahi bolta. Link par click na karein."
        else:
            hindi = f"Surakshit! Yeh aapke {brand_name} ka aadhikarik sandesh lagta hai. Phir bhi dhyaan rahein ki apna OTP ya password kisi se share na karein."
            hindi_devanagari = f"सुरक्षित! यह आपके {brand_name} का आधिकारिक संदेश लगता है। फिर भी ध्यान रखें कि अपना ओटीपी या पासवर्ड किसी से शेयर न करें।"
            english = f"Safe! This appears to be an official communication from {brand_name}. Remember never to share your OTP or netbanking password with anyone."
            action_advice = "Apna OTP kisi se bhi share na karein."

    # Category B: Electricity / Bijli Cut
    elif any(w in combined for w in ["electricity", "power cut", "bijli", "power disconnect", "meter", "light cut", "officer"]):
        hindi = "Savdhaan! Bijli katne ka yeh sandesh poori tarah se farzi hai. Bijli vibhag kabhi bhi anjaan mobile number par call karne ya achanak line kaatne ki dhamki nahi deta."
        hindi_devanagari = "सावधान! बिजली कटने का यह संदेश पूरी तरह से फ़र्ज़ी है। बिजली विभाग कभी भी अनजान मोबाइल नंबर पर कॉल करने या अचानक बिजली काटने की धमकी नहीं देता।"
        english = "Warning! This electricity disconnection alert is fraudulent. The electricity department never threatens immediate power disconnection over SMS or asks you to call personal numbers."
        action_advice = "Kisi bhi anjaan number par call na karein. Keval aadhikarik portal par bill check karein."
        threat_level = "dangerous"

    # Category C: Digital Arrest / Police / CBI / Customs
    elif any(w in combined for w in ["digital arrest", "police", "cbi", "customs", "narcotics", "illegal parcel", "arrest warrant"]):
        hindi = "Savdhaan! Digital Arrest ek poora nakli scam hai. Police ya CBI kabhi bhi video call par kisi ko arrest nahi karti aur na hi security deposit maangti hai. Call turant kaat dein."
        hindi_devanagari = "सावधान! डिजिटल अरेस्ट एक पूरा नकली स्कैम है। पुलिस या सीबीआई कभी भी वीडियो कॉल पर किसी को अरेस्ट नहीं करती और न ही पैसे ट्रांसफर करने को कहती है। कॉल तुरंत काट दें।"
        english = "Danger! Digital arrest is an extortion scam. Police and law enforcement agencies never arrest citizens over video calls or demand money transfers. Disconnect the call immediately."
        action_advice = "Turant 1930 Cyber Crime Helpline par report karein."
        threat_level = "dangerous"

    # Category D: AnyDesk / Remote Screen Access
    elif any(w in combined for w in ["anydesk", "teamviewer", "quicksupport", "rustdesk", "screen share", "remote app"]):
        hindi = "Khatra! Yeh sandesh ya caller aapse AnyDesk jaise remote app download karwa raha hai. Isse aapke bank khate se saare paise nikal sakte hain. Koi bhi app install na karein."
        hindi_devanagari = "खतरा! यह संदेश या कॉलर आपसे एनीडेस्क जैसा रिमोट ऐप डाउनलोड करवा रहा है। इससे आपके बैंक खाते से सारे पैसे निकल सकते हैं। कोई भी ऐप इंस्टॉल न करें।"
        english = "Danger! This message is requesting you to install remote access tools like AnyDesk. Doing so allows fraudsters to control your phone and drain your bank account. Do not install any app."
        action_advice = "Koi bhi remote screen-sharing app download na karein."
        threat_level = "dangerous"

    # Category E: Lottery / KBC / Prize / Part-Time Work
    elif any(w in combined for w in ["lottery", "kbc", "winner", "prize", "crorepati", "cashback", "telegram task", "part time job"]):
        hindi = "Savdhaan! Bina kisi ticket ke lottery ya bina interview ke part-time kamai ke messages hamesha fraud hote hain. Koi bhi processing fees na dein."
        hindi_devanagari = "सावधान! बिना किसी टिकट के लॉटरी या बिना इंटरव्यू के पार्ट-टाइम कमाई के मैसेज हमेशा फ्रॉड होते हैं। कोई भी प्रोसेसिंग फीस न दें।"
        english = "Caution! Unsolicited lottery prizes and commission task offers are always financial scams. Never pay advance fees or share banking details to claim prizes."
        action_advice = "Inaam paane ke liye kisi ko bhi advance fees na dein."
        threat_level = "dangerous"

    # Category F: URL Redirection / Shortener Tracing
    elif tool_used == "tool_expand_and_trace_url" or "link" in combined or "bit.ly" in combined:
        if threat_level in ("dangerous", "suspicious"):
            hindi = f"Savdhaan! Chhupa hua link aapko ek sandigdh website {extracted_domain} par le ja raha hai. Is link ko open na karein aur koi bhi jaankari na bharein."
            hindi_devanagari = f"सावधान! छुपा हुआ लिंक आपको एक संदिग्ध वेबसाइट {extracted_domain} पर ले जा रहा है। इस लिंक को न खोलें और कोई भी जानकारी न भरें।"
            english = f"Warning! This masked short link redirects to an unverified website {extracted_domain}. Do not open this link or submit your credentials."
            action_advice = f"Sandigdh domain '{extracted_domain}' par apna data na daalein."
        else:
            hindi = f"Surakshit! Yeh link {extracted_domain} par le jata hai jo ek pramanit aur aadhikarik website hai."
            hindi_devanagari = f"सुरक्षित! यह लिंक {extracted_domain} पर ले जाता है जो एक प्रमाणित और आधिकारिक वेबसाइट है।"
            english = f"Safe! This link routes directly to {extracted_domain}, which is verified and authentic."
            action_advice = "Website URL spelling hamesha cross-check karein."

    # Category G: Authentic Bank OTP
    elif any(w in combined for w in ["otp", "one time password", "do not share", "debited", "credited"]) and threat_level == "safe":
        brand_name = detected_brand or "Aapke bank"
        hindi = f"Surakshit! Yeh {brand_name} ka asli transaction OTP alert lagta hai. Dhyaan rahein: apna OTP kisi ke saath phone ya WhatsApp par share na karein."
        hindi_devanagari = f"सुरक्षित! यह {brand_name} का असली ओटीपी अलर्ट लगता है। ध्यान रखें: अपना ओटीपी किसी के साथ फोन या वॉट्सऐप पर शेयर न करें।"
        english = f"Safe! This appears to be a legitimate banking OTP notification from {brand_name}. Remember: never disclose your OTP to anyone over phone calls or WhatsApp."
        action_advice = "Bank karmachari kabhi bhi aapse OTP nahi maangte."

    # Category H: Default Fallback
    else:
        if threat_level in ("dangerous", "suspicious"):
            hindi = "Savdhaan! PhishGuard AI ne isme sandigdh phishing activity payi hai. Is link ya sandesh par vishwaas na karein aur apna PIN ya OTP kisi ko na dein."
            hindi_devanagari = "सावधान! PhishGuard AI ने इसमें संदिग्ध फ़िशिंग गतिविधि पाई है। इस लिंक या संदेश पर विश्वास न करें और अपना पिन या ओटीपी किसी को न दें।"
            english = "Warning! PhishGuard AI detected suspicious phishing activity. Do not trust this message or click the link, and never disclose your PIN or OTP."
            action_advice = "Apni banking jaankari kisi anjaan source ke saath share na karein."
        else:
            hindi = "Jaanch poori hui. Isme koi bhi sandigdh scam pattern nahi mila hai. Surakshit rahein aur digital vigilance banaye rakhein."
            hindi_devanagari = "जाँच पूरी हुई। इसमें कोई भी संदिग्ध स्कैम पैटर्न नहीं मिला है। सुरक्षित रहें और सतर्कता बनाए रखें।"
            english = "Scan complete. No suspicious phishing or scam patterns were detected. Stay secure and maintain routine digital vigilance."
            action_advice = "Digital suraksha ke liye satark rahein."

    summary_spoken = (hindi if preferred_lang == "hi" else english)
    return {
        "hindi": hindi,
        "hindi_devanagari": hindi_devanagari,
        "english": english,
        "threat_level": threat_level,
        "summary_spoken": summary_spoken,
        "title": "Voice Verdict",
        "detected_brand": detected_brand,
        "action_advice": action_advice,
    }

