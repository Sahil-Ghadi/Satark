import logging
import json
from importlib.metadata import version, PackageNotFoundError
from typing import Any, Dict, List, Optional, Tuple
import joblib
import numpy as np

from app.config import settings
from app.models.schemas import CategoryEnum, SignalItem, VerdictEnum
from app.services.url_features import FEATURE_COLUMNS

logger = logging.getLogger("phishguard.fusion")

# Model singletons
_URL_MODEL = None
_TEXT_MODEL = None
_FUSION_MODEL = None


def model_compatibility_error():
    metadata_path = settings.ML_ARTIFACTS_DIR / "metadata.json"
    try:
        metadata = json.loads(metadata_path.read_text(encoding="utf-8"))
        for package, expected in metadata["libraries"].items():
            if version(package) != expected:
                return f"{package} must match artifact version {expected}. Use the pinned environment or retrain."
    except (OSError, ValueError, KeyError, PackageNotFoundError):
        return "Model metadata is unavailable. Retrain with the pinned environment."
    return None


def load_models():
    """Lazy loader for trained ML models."""
    global _URL_MODEL, _TEXT_MODEL, _FUSION_MODEL
    artifacts_dir = settings.ML_ARTIFACTS_DIR
    if _URL_MODEL is not None and _TEXT_MODEL is not None and _FUSION_MODEL is not None:
        return
    if model_compatibility_error():
        logger.error("Model versions do not match the trained artifacts. Only explicit rule checks are available.")
        return

    if _URL_MODEL is None and (artifacts_dir / "url_model.joblib").exists():
        try:
            _URL_MODEL = joblib.load(artifacts_dir / "url_model.joblib")
            logger.info("Loaded URL model from artifacts")
        except Exception as e:
            logger.error("Failed to load url_model.joblib: %s", e)

    if _TEXT_MODEL is None and (artifacts_dir / "text_model.joblib").exists():
        try:
            _TEXT_MODEL = joblib.load(artifacts_dir / "text_model.joblib")
            logger.info("Loaded Text model from artifacts")
        except Exception as e:
            logger.error("Failed to load text_model.joblib: %s", e)

    if _FUSION_MODEL is None and (artifacts_dir / "fusion_model.joblib").exists():
        try:
            _FUSION_MODEL = joblib.load(artifacts_dir / "fusion_model.joblib")
            logger.info("Loaded Fusion model from artifacts")
        except Exception as e:
            logger.error("Failed to load fusion_model.joblib: %s", e)


def get_models_readiness() -> Dict[str, bool]:
    """Triggers real model initialization and reports actual in-memory readiness."""
    load_models()
    return {
        "url_model": _URL_MODEL is not None,
        "text_model": _TEXT_MODEL is not None,
        "fusion_model": _FUSION_MODEL is not None,
        "ready": (_URL_MODEL is not None and _TEXT_MODEL is not None),
    }


def predict_url_probability(features: Dict[str, Any]) -> float:
    """Predicts phishing probability from URL features."""
    load_models()
    if _URL_MODEL is None:
        # Fallback heuristic if model not loaded
        heuristic_score = 0.0
        if features.get("brand_impersonation"):
            heuristic_score += 0.45
        if features.get("tld_risk"):
            heuristic_score += 0.25
        if features.get("has_ip"):
            heuristic_score += 0.30
        if features.get("suspicious_keyword_count", 0) > 0:
            heuristic_score += min(0.35, features["suspicious_keyword_count"] * 0.15)
        return min(1.0, heuristic_score)

    vector = np.array([[features[col] for col in FEATURE_COLUMNS]], dtype=float)
    try:
        prob = _URL_MODEL.predict_proba(vector)[0, 1]
        return float(prob)
    except Exception as e:
        logger.error("URL model prediction failed: %s", e)
        return 0.5


def predict_text_probability(text: str) -> float:
    """Predicts smishing / phishing probability from raw message text."""
    load_models()
    if _TEXT_MODEL is None:
        # Fallback keyword matching
        lower = text.lower()
        score = 0.0
        if any(w in lower for w in ["kyc", "suspended", "blocked", "immediately", "urgent"]):
            score += 0.4
        if any(w in lower for w in ["otp", "pin", "cvv", "password"]):
            score += 0.35
        if any(w in lower for w in ["won", "lottery", "cashback", "prize"]):
            score += 0.35
        return min(1.0, score)

    try:
        prob = _TEXT_MODEL.predict_proba([text])[0, 1]
        return float(prob)
    except Exception as e:
        logger.error("Text model prediction failed: %s", e)
        return 0.5


def fuse_signals(
    url_prob: float,
    text_prob: float,
    url_features: Optional[Dict[str, Any]] = None,
    domain_intel: Optional[Dict[str, Any]] = None,
    safe_browsing_hit: bool = False,
    blocklist_hit: bool = False,
    brand_impersonated: Optional[str] = None,
    redirect_count: int = 1,
    domain_age_days: Optional[int] = None,
    redirect_host_mismatch: bool = False,
) -> Tuple[VerdictEnum, float, float, List[SignalItem], CategoryEnum]:
    """Combines all detection sources into a calibrated risk score, verdict, and explainable signal items."""
    signals: List[SignalItem] = []

    # 1. Immediate Critical Overrides (Fast Path)
    if blocklist_hit:
        signals.append(
            SignalItem(
                name="blocklist_hit",
                weight=1.0,
                detail="Domain is flagged in the active phishing blocklist registry.",
            )
        )
        return VerdictEnum.DANGEROUS, 1.0, 0.99, signals, CategoryEnum.BANK_KYC

    if safe_browsing_hit:
        signals.append(
            SignalItem(
                name="safe_browsing_hit",
                weight=0.95,
                detail="Google Safe Browsing flagged this site as social engineering or malware.",
            )
        )
        return VerdictEnum.DANGEROUS, 0.98, 0.95, signals, CategoryEnum.BANK_KYC

    # 2. Weighted Signal Compilation
    if brand_impersonated:
        signals.append(
            SignalItem(
                name="brand_impersonation",
                weight=0.35,
                detail=f"Deceptive domain mimics trusted brand: {brand_impersonated}",
            )
        )

    if url_features:
        if url_features.get("has_ip"):
            signals.append(
                SignalItem(
                    name="raw_ip_host",
                    weight=0.30,
                    detail="URL uses direct IP address instead of registered domain.",
                )
            )
        if url_features.get("tld_risk"):
            signals.append(
                SignalItem(
                    name="high_risk_tld",
                    weight=0.20,
                    detail="Domain uses an unusual or high-risk top-level domain (TLD).",
                )
            )
        if url_features.get("is_punycode"):
            signals.append(
                SignalItem(
                    name="punycode_homoglyph",
                    weight=0.30,
                    detail="Internationalized Domain Name (IDN/Punycode) detected, common in homoglyph spoofing.",
                )
            )
        if url_features.get("has_at_symbol"):
            signals.append(
                SignalItem(
                    name="embedded_credentials_at",
                    weight=0.25,
                    detail="URL contains '@' symbol, frequently used to mislead browser destination display.",
                )
            )
        if url_features.get("is_shortener"):
            signals.append(
                SignalItem(
                    name="url_shortener",
                    weight=0.12,
                    detail="Link uses a URL shortener, which hides the real destination until it is expanded.",
                )
            )
        if url_features.get("has_nested_url"):
            signals.append(
                SignalItem(
                    name="nested_url",
                    weight=0.22,
                    detail="Another website address is hidden inside this link (encoded or nested URL).",
                )
            )
        if url_features.get("unicode_confusable"):
            signals.append(
                SignalItem(
                    name="unicode_confusable",
                    weight=0.32,
                    detail="The web address mixes look-alike characters from different alphabets.",
                )
            )
        kw_count = url_features.get("suspicious_keyword_count", 0)
        if kw_count > 0:
            signals.append(
                SignalItem(
                    name="phishing_keywords",
                    weight=min(0.25, kw_count * 0.1),
                    detail=f"URL contains {kw_count} high-risk credential/verification keywords.",
                )
            )

    if domain_intel:
        ssl_info = domain_intel.get("ssl", {})
        if ssl_info and ssl_info.get("valid") is False:
            signals.append(
                SignalItem(
                    name="invalid_ssl",
                    weight=0.15,
                    detail=f"SSL certificate issue: {ssl_info.get('reason', 'Untrusted certificate')}",
                )
            )

    if redirect_count > 2:
        signals.append(
            SignalItem(
                name="multiple_redirects",
                weight=0.15,
                detail=f"URL traverses {redirect_count} hops, obfuscating final landing page.",
            )
        )

    if redirect_host_mismatch:
        signals.append(
            SignalItem(
                name="redirect_host_mismatch",
                weight=0.18,
                detail="Link redirects to a different domain than the one shown.",
            )
        )

    if domain_age_days is not None and domain_age_days <= 30:
        signals.append(
            SignalItem(
                name="newly_registered_domain",
                weight=0.22,
                detail=f"Domain was registered recently ({domain_age_days} days ago), a common phishing indicator.",
            )
        )

    # 3. Model Probability Blending
    # Weighted ensemble between ML model outputs and extracted signal weights
    signal_weight_sum = sum(s.weight for s in signals)
    base_prob = max(url_prob, text_prob)

    # Risk score calculation
    if signal_weight_sum > 0:
        # Boost probability if strong deterministic signals trigger
        final_risk = min(1.0, base_prob * 0.6 + min(0.6, signal_weight_sum) * 0.4 + (0.2 if brand_impersonated else 0.0))
    else:
        final_risk = base_prob

    # Confidence calculation based on margin from decision boundaries (0.25 and 0.75)
    margin = abs(final_risk - 0.5)
    confidence = min(0.99, max(0.65, 0.5 + margin))

    # 4. Decision Thresholds (Section 3 of PLAN.md)
    if final_risk < settings.SAFE_THRESHOLD:
        verdict = VerdictEnum.SAFE
        if not signals:
            signals.append(
                SignalItem(
                    name="clean_domain",
                    weight=0.0,
                    detail="Domain structure and lexical patterns match recognized legitimate entities.",
                )
            )
    elif final_risk > settings.DANGEROUS_THRESHOLD:
        verdict = VerdictEnum.DANGEROUS
    else:
        verdict = VerdictEnum.SUSPICIOUS

    # 5. Category Determination
    category = CategoryEnum.OTHER
    if brand_impersonated or (url_features and url_features.get("suspicious_keyword_count", 0) > 0):
        category = CategoryEnum.BANK_KYC

    return verdict, round(float(final_risk), 4), round(float(confidence), 4), signals, category
