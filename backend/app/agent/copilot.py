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

SYSTEM_PROMPT = """You are Satark Copilot, an elite cybersecurity assistant specializing in phishing, smishing, and financial fraud defense.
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

# Ordered candidate models (main model + fallback)
CANDIDATE_GEMINI_MODELS = [
    "gemini-3.5-flash-lite",     # Primary: fast, low-cost default
    "gemini-3.5-flash",          # Fallback: higher-capacity model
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
            if not ctx.get("last_sms_body"):
                return json.dumps({"status":"awaiting_device_sms","message":"No selected SMS was supplied. Ask the user to use the Check screen."})
            if ctx.get("last_sms_body"):
                arguments["sms_body"] = ctx.get("last_sms_body")
                arguments["sender"] = ctx.get("last_sms_sender")
            return await tool_inspect_last_sms.ainvoke(arguments)
        elif tool_name == "tool_list_all_sms":
            sms_list = ctx.get("recent_sms_list") or []
            count = arguments.get("count", 30)
            return await tool_list_all_sms.ainvoke({"sms_list": sms_list, "count": count})
        elif tool_name == "tool_list_recent_sms":
            sms_list = ctx.get("recent_sms_list") or []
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
    preferred_lang: str = "en",
) -> Dict[str, Any]:
    """Inner core LLM orchestrator evaluating tools and online Gemini candidate models."""
    last_sms_body = device_ctx.get("last_sms_body")
    last_sms_sender = device_ctx.get("last_sms_sender")

    api_key = settings.GEMINI_API_KEY.strip()
    if not api_key:
        return await _fallback_rule_based_agent(clean_query, device_ctx)

    user_prompt = "Reply in " + {"hi":"Hindi (Devanagari)","mr":"Marathi (Devanagari)"}.get(preferred_lang,"English") + ". Clearly distinguish unavailable checks from observations.\n" + redact_pii(clean_query)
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

    # Iterate through configured primary and fallback Gemini models
    candidates = list(
        dict.fromkeys(
            m.strip()
            for m in (settings.GEMINI_MODEL, settings.GEMINI_FALLBACK_MODEL, *CANDIDATE_GEMINI_MODELS)
            if m and m.strip()
        )
    )
    for idx, model_name in enumerate(candidates):
        gemini_endpoint = f"https://generativelanguage.googleapis.com/v1beta/models/{model_name}:generateContent"
        timeout_sec = 6.0 if idx == 0 else 8.0

        try:
            async with httpx.AsyncClient(timeout=timeout_sec) as client:
                try:
                    resp = await client.post(gemini_endpoint, headers={"x-goog-api-key":api_key}, json=payload)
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
                    resp2 = await client.post(gemini_endpoint, headers={"x-goog-api-key":api_key}, json=followup_payload)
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

    if not device_ctx.get("last_sms_body") and any(k in clean_query.lower() for k in ("last sms", "latest sms", "my sms", "मेरा sms", "माझा sms", "पिछला संदेश")):
        message = {"hi":"पहले संदेश चुनें या पेस्ट करें। कोई SMS नहीं दिया गया, इसलिए उसकी जाँच नहीं हुई है।", "mr":"आधी संदेश निवडा किंवा पेस्ट करा. कोणताही SMS दिलेला नसल्याने तपासणी झालेली नाही."}.get(preferred_lang,"Please select or paste a message first. No device SMS was provided, so none was inspected.")
        return {"query":clean_query,"response":message,"tool_used":None,"tool_output":None,"model_used":None,
                "voice_verdict":generate_vernacular_voice_verdict(clean_query,message,preferred_lang=preferred_lang)}
    raw_res = await _process_copilot_core(clean_query, device_ctx, preferred_lang)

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
        if not last_sms_body:
            return {
                "query": query,
                "response": "Please select or paste a message first. No device SMS was provided, so I have not inspected one.",
                "tool_used": None, "tool_output": None, "model_used": None,
            }
        body = last_sms_body
        sender = last_sms_sender or "Unknown (not verified)"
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
        extracted_url = _extract_url_from_query(query)
        if not extracted_url:
            return {"query":query,"response":"Please paste the exact website address to inspect.","tool_used":None}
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
        extracted_domain = _extract_domain_from_query(query)
        if not extracted_domain:
            return {"query":query,"response":"Please provide a domain to inspect.","tool_used":None}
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
            "response": "I am your Satark Copilot. You can ask me to: (1) 'Analyze my last SMS', (2) 'Where does this bit.ly link go?', (3) 'Who owns this domain?', (4) 'List my recent SMS messages', or (5) 'Why is this harmful or safe?'",
            "tool_used": None,
            "tool_output": None,
        }


def generate_vernacular_voice_verdict(query, response_text, tool_used=None, tool_output=None, device_context=None, preferred_lang="hi"):
    output = tool_output or {}
    observed = str(output.get("verdict", "info")).lower()
    level = observed if observed in ("safe","suspicious","dangerous") else "info"
    phrases = {
        "dangerous": ("Savdhaan! Isme khatre ke sanket mile. OTP ya paise na dein; swatantra jaanch karein.",
            "सावधान! खतरे के संकेत मिले हैं। OTP या पैसे न दें; स्वतंत्र जाँच करें।",
            "सावधान! धोक्याचे संकेत आढळले. OTP किंवा पैसे देऊ नका; स्वतंत्र पडताळणी करा.",
            "Warning: risk indicators were found. Do not share an OTP or send money. Verify independently."),
        "suspicious": ("Savdhaan! Pehle swatantra jaanch karein.",
            "सावधान! कार्रवाई से पहले स्वतंत्र जाँच करें।",
            "सावधान! कृतीपूर्वी स्वतंत्र पडताळणी करा.",
            "Be careful. Verify independently before acting."),
        "safe": ("Koi spasht khatra nahi mila. Bhejne wale ki pehchan ki pushti nahi hui.",
            "कोई स्पष्ट खतरा नहीं मिला। भेजने वाले की पहचान की पुष्टि नहीं हुई।",
            "स्पष्ट धोका आढळला नाही. पाठवणाऱ्याची ओळख पडताळलेली नाही.",
            "No clear red flags found. Sender identity has not been verified."),
        "info": ("Jaanch ke liye sandesh ya link dein.",
            "जाँच के लिए संदेश या लिंक दें।",
            "तपासणीसाठी संदेश किंवा लिंक द्या.",
            "Provide a message or link for an assessment. General advice is not a verified check."),
    }
    hindi, native, marathi, english = phrases[level]
    return {"hindi":hindi,"hindi_devanagari":native,"marathi":marathi,"english":english,
            "summary_spoken":native if preferred_lang=="hi" else marathi if preferred_lang=="mr" else english,
            "threat_level":level,"title":"Satark guidance","detected_brand":None,
            "action_advice":"Verify independently before acting."}
