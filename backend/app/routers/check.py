from typing import Any, Dict, List, Optional
from fastapi import APIRouter, HTTPException
from pydantic import BaseModel, Field

from app.config import settings
from app.services.message_check import analyze_hindi_first_message
from app.services.store import remember_scan
from app.services.text_features import extract_urls_from_text

router = APIRouter(prefix="/check", tags=["Hindi-First Message Check"])


class MessageCheckRequest(BaseModel):
    text: str = Field(..., min_length=1, max_length=6000, description="Pasted SMS, WhatsApp, or suspicious message")
    sender: Optional[str] = Field(default=None, max_length=100, description="Optional sender label or phone")
    lang: str = Field(default="hi", description="Preferred display language: 'hi' or 'en'")


class LinkFinding(BaseModel):
    index: int
    defanged_url: str
    defanged_domain: str
    risk: str
    brand_impersonated: Optional[str] = None
    blocklist_hit: bool = False
    is_shortener: bool = False
    source: str


class EvidenceItem(BaseModel):
    source: str
    tag: str
    label_hi: str
    label_mr: str = ""
    label_en: str
    quote: Optional[str] = None


class ExternalCheckItem(BaseModel):
    check: str
    status: str  # "verified" | "flagged" | "checked_no_match" | "could_not_verify"
    label_hi: str
    label_mr: str = ""
    label_en: str


class MessageCheckResponse(BaseModel):
    scan_id: str
    verdict: str
    verdict_code: str
    verdict_hi: str
    verdict_mr: str
    verdict_en: str
    risk_score: float
    detected_language: str
    pii_redacted: bool
    redacted_text: str = ""
    requested_action_hi: str
    requested_action_mr: str
    requested_action_en: str
    observed_reason_hi: str
    observed_reason_mr: str
    observed_reason_en: str
    one_next_step_hi: str
    one_next_step_mr: str
    one_next_step_en: str
    spoken_hindi: str
    spoken_marathi: str
    spoken_english: str
    quoted_evidence: List[str] = Field(default_factory=list)
    text_evidence: List[EvidenceItem] = Field(default_factory=list)
    external_checks: List[ExternalCheckItem] = Field(default_factory=list)
    links_total: int = 0
    links_analyzed: int = 0
    partial_link_coverage: bool = False
    link_findings: List[LinkFinding] = Field(default_factory=list)
    defanged_domains: List[str] = Field(default_factory=list)
    ai_status: str
    family_summary_hi: str
    family_summary_mr: str
    family_summary_en: str


SYNTHETIC_SAMPLES: List[Dict[str, Any]] = [
    {
        "id": "hinglish_kyc",
        "label_hi": "नकली SBI KYC (Hinglish)",
        "label_mr": "बनावट SBI KYC (Hinglish)",
        "label_en": "Fake SBI KYC (Hinglish)",
        "is_synthetic": True,
        "text": "Dear Customer, aapka SBI account KYC aaj raat band ho jayega. Turant PAN update karein: http://sbi-kyc-pan-update.com/verify",
    },
    {
        "id": "marathi_bijli",
        "label_hi": "बिजली कटने की धमकी (मराठी)",
        "label_mr": "वीज खंडित धमकी (मराठी)",
        "label_en": "Electricity Scam (Marathi)",
        "is_synthetic": True,
        "text": "सावधान: तुमचे वीज बिल अपडेट झालेले नाही. आज रात्री 9:30 वाजता वीज खंडित होईल. तत्काळ पैसे भरा किंवा AnyDesk इंस्टॉल करा: http://electricity-bill-pay.buzz",
    },
    {
        "id": "hindi_bijli",
        "label_hi": "बिजली कटने की धमकी (हिंदी)",
        "label_mr": "वीज बिल धमकी (हिंदी)",
        "label_en": "Electricity Cut Scam (Hindi)",
        "is_synthetic": True,
        "text": "चेतावनी: आपका बिजली बिल अपडेट नहीं हुआ है। आज रात 9:30 बजे बिजली काट दी जाएगी। तुरंत भुगतान करें या AnyDesk इंस्टॉल करें: http://electricity-bill-pay.buzz",
    },
    {
        "id": "benign_bank",
        "label_hi": "सामान्य बैंक सूचना (सुरक्षित)",
        "label_mr": "सामान्य बँक संदेश (सुरक्षित)",
        "label_en": "Ordinary Bank Alert (Benign)",
        "is_synthetic": True,
        "text": "Your HDFC Bank A/c XX4321 is debited by Rs 450.00 at Swiggy on 24-Dec. Avl Bal Rs 12,400. If not done by you, call official toll-free number. Do not share OTP.",
    },
    {
        "id": "multi_link_tricky",
        "label_hi": "दो लिंक वाला संदेश (चालाक ठगी)",
        "label_mr": "दोन लिंकचा संदेश (फसवणूक)",
        "label_en": "Multi-Link Tricky Message",
        "is_synthetic": True,
        "text": "Check official rules at https://www.onlinesbi.sbi and then submit your KYC reward form within 2 hours at http://onlinesbi-verification.xyz/claim",
    },
]


@router.get("/samples")
async def get_synthetic_samples():
    """Returns clearly labeled synthetic demonstration messages (zero real user data)."""
    return {"samples": SYNTHETIC_SAMPLES}


@router.post("", response_model=MessageCheckResponse)
async def check_message(payload: MessageCheckRequest):
    """Primary Hindi-first message check endpoint with grounded evidence and explicit uncertainty."""
    cleaned = payload.text.strip()
    if not cleaned:
        raise HTTPException(status_code=400, detail="Please paste a message to check.")
    if len(cleaned) > settings.MAX_MESSAGE_CHARS:
        raise HTTPException(status_code=413, detail="The message is too long to check in full.")

    result = await analyze_hindi_first_message(
        raw_text=cleaned,
        sender=payload.sender,
        lang=payload.lang,
    )
    urls = extract_urls_from_text(cleaned)
    remember_scan(result["scan_id"], result["verdict"], urls[0] if urls else None)
    return MessageCheckResponse(**result)
