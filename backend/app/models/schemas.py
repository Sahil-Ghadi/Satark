from enum import Enum
from typing import List, Optional
from pydantic import BaseModel, Field


class VerdictEnum(str, Enum):
    SAFE = "safe"
    SUSPICIOUS = "suspicious"
    DANGEROUS = "dangerous"


class CategoryEnum(str, Enum):
    BANK_KYC = "bank_kyc"
    UPI_COLLECT = "upi_collect"
    DELIVERY = "delivery"
    PRIZE = "prize"
    JOB = "job"
    TECH_SUPPORT = "tech_support"
    OTHER = "other"


class SignalItem(BaseModel):
    name: str = Field(..., description="Short identifier for signal")
    weight: float = Field(..., description="Contribution weight or score impact")
    detail: str = Field(..., description="Human-readable explanation of signal")


class HighlightItem(BaseModel):
    start: int = Field(..., description="Character start offset in text")
    end: int = Field(..., description="Character end offset in text")
    reason: str = Field(..., description="Why this segment was flagged")


class AnalyzeResponse(BaseModel):
    scan_id: str
    verdict: VerdictEnum
    risk_score: float = Field(..., ge=0.0, le=1.0)
    confidence: float = Field(..., ge=0.0, le=1.0)
    category: CategoryEnum
    signals: List[SignalItem] = Field(default_factory=list)
    highlights: List[HighlightItem] = Field(default_factory=list)
    explanation: str
    advice: List[str] = Field(default_factory=list)
    redirect_chain: List[str] = Field(default_factory=list)
    brand_impersonated: Optional[str] = None
    deep_scan_available: bool = False
    registered_domain: Optional[str] = None
    official_domain: Optional[str] = None
    looks_like_brand: Optional[str] = None
    final_url: Optional[str] = None
    scam_playbook: Optional[str] = None
    simple_reason: Optional[str] = None
    simple_verdict: Optional[str] = None


# Request Schemas
class LinkAnalyzeRequest(BaseModel):
    url: str
    source: str = Field(default="direct", description="sms, clipboard, share, qr, intent, direct")
    lang: str = Field(default="en", description="User preferred language code: en, hi, etc.")


class TextAnalyzeRequest(BaseModel):
    text: str
    sender: Optional[str] = None
    lang: str = Field(default="en")


class QRAnalyzeRequest(BaseModel):
    payload: str
    lang: str = Field(default="en")


class DeepScanRequest(BaseModel):
    scan_id: str
    url: Optional[str] = None


class ReportRequest(BaseModel):
    scan_id: str
    kind: str = Field(default="phishing", description="phishing, scam, false_positive")
    comment: Optional[str] = None


class GuardCheckRequest(BaseModel):
    payee: str
    amount: float
    recent_scan_ids: List[str] = Field(default_factory=list)


class GuardCheckResponse(BaseModel):
    allowed: bool
    risk_level: VerdictEnum
    cooling_off_seconds: int = 0
    reason: str
    warning_title: Optional[str] = None


class BlocklistCheckResponse(BaseModel):
    domain: str
    is_blocked: bool
    source: Optional[str] = None
    report_count: int = 0


class HealthResponse(BaseModel):
    status: str
    version: str
    environment: str
    models_loaded: bool
