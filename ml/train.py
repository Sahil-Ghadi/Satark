import json
from pathlib import Path
import random
import sys
import numpy as np
import joblib
from sklearn.calibration import CalibratedClassifierCV
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.linear_model import LogisticRegression
from sklearn.metrics import (
    confusion_matrix,
    f1_score,
    precision_score,
    recall_score,
    roc_auc_score,
)
from sklearn.pipeline import Pipeline
import xgboost as xgb

# Add repository root to path
REPO_ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(REPO_ROOT))

from backend.app.services.url_features import extract_url_features, FEATURE_COLUMNS
from backend.app.services.brand_check import check_brand_impersonation

# Set random seed for reproducibility
random.seed(42)
np.random.seed(42)

# ==========================================
# 1. URL DATASET (Phishing & Legitimate)
# ==========================================
PHISHING_URLS = [
    # Banking & KYC Scams
    "http://sbi-kyc-pan-update.com/login.php",
    "http://onlinesbi-verification.xyz/auth",
    "http://hdfc-bank-rewards-points.top/claim",
    "http://icici-account-deactivation-warning.buzz/verify",
    "http://axis-netbanking-alert.club/signin",
    "http://kotak-811-kyc-revalidation.site/index.html",
    "http://pnb-online-banking-secure.loan/update",
    "http://rbi-notice-penalty-clearance.top/pay",
    "http://incometax-refund-claim.online/login",
    "http://aadhaar-pan-link-status-instant.xyz/kyc",
    # Payment & UPI Impersonation
    "http://paypa1-security-verification.com/webscr",
    "http://paytm-kyc-fastag-urgent.buzz/wallet",
    "http://phonepe-cashback-scratchcard.top/claim-reward",
    "http://gpay-instant-cashback-offer.site/collect",
    "http://razorpay-payment-gateway-failed.xyz/retry",
    # Global Tech Phishing
    "http://accounts-google-recovery-login.top/signin/v2",
    "http://appleid-apple-manage-security.xyz/login",
    "http://microsoft-365-office-password-reset.buzz/auth",
    "http://netflix-billing-update-required.online/youraccount",
    "http://amazon-account-suspended-order.club/ap/signin",
    "http://facebook-security-infraction-appeal.top/help",
    "http://instagram-copyright-infringement-strike.xyz/verify",
    "http://whatsapp-gold-premium-download.site/app.apk",
    "http://telegram-premium-free-hack.buzz/auth",
    # Typosquats & Homoglyphs
    "http://www.amzon-security.top/order",
    "http://www.paypa1.com/cgi-bin/webscr",
    "http://www.netf1ix-verify.xyz/update",
    "http://micros0ft-support.club/fix",
    "http://app1e-id-support.site/reset",
    # Raw IPs & Suspicious Paths
    "http://192.241.212.15/bank/login.html",
    "http://185.220.101.4/secure/sbi/index.php",
    "http://45.142.214.123/kyc/verify?token=93821038",
    "http://103.251.167.22/payment/gateway.php",
    "http://91.215.85.17/auth/account-update",
    # High entropy & obfuscated URLs
    "http://xn--80ak6aa92e.com/banking/update",
    "http://secure-login-398127398123.top/sbi?user=test",
    "http://verify-identity-confirm-auth-token-99.xyz/portal",
    "http://claim-crypto-airdrop-bonus-eth.top/connect-wallet",
    "http://binance-kyc-unlock-withdrawals.buzz/login",
    "http://fedex-package-tracking-failed.site/redelivery",
    "http://dhl-express-customs-duty-unpaid.top/fee",
    "http://job-offer-part-time-telegram-earn.xyz/register",
    "http://work-from-home-daily-5000-inr.club/apply",
    "http://free-recharge-jio-airtel-5g.online/claim",
    "http://pm-kisan-yojana-15th-installment.top/apply",
    "http://electricity-bill-power-cut-warning.buzz/pay",
    "http://challan-traffic-police-fine-urgent.xyz/pay",
    "http://epfo-pf-balance-withdrawal-online.site/portal",
]

LEGITIMATE_URLS = [
    # Top Indian Banks & Government
    "https://www.onlinesbi.sbi/sbijava/osbi_retail_faq.html",
    "https://www.hdfcbank.com/personal/ways-to-bank/online-banking",
    "https://www.icicibank.com/personal-banking/insta-banking/internet-banking",
    "https://www.axisbank.com/retail/accounts/savings-account",
    "https://www.kotak.com/en/personal-banking/digital-banking.html",
    "https://www.pnbindia.in/retail-banking.html",
    "https://www.bankofbaroda.in/personal-banking/digital-products",
    "https://www.rbi.org.in/Scripts/AboutUsDisplay.aspx",
    "https://eportal.incometax.gov.in/iec/foservices/#/login",
    "https://uidai.gov.in/en/my-aadhaar/about-your-aadhaar.html",
    # Payment & FinTech
    "https://paytm.com/recharge",
    "https://www.phonepe.com/how-it-works",
    "https://pay.google.com/intl/en_in/about",
    "https://www.paypal.com/in/home",
    "https://razorpay.com/docs",
    "https://cred.club/rewards",
    # Global Technology
    "https://accounts.google.com/signin",
    "https://appleid.apple.com",
    "https://login.microsoftonline.com",
    "https://www.netflix.com/browse",
    "https://www.amazon.in/gp/help/customer/display.html",
    "https://www.facebook.com/policies",
    "https://www.instagram.com/accounts/login",
    "https://web.whatsapp.com",
    "https://telegram.org/faq",
    "https://github.com/explore",
    "https://stackoverflow.com/questions",
    "https://en.wikipedia.org/wiki/Phishing",
    "https://developer.mozilla.org/en-US/docs/Web/HTTP",
    "https://www.python.org/downloads",
    "https://flutter.dev/docs",
    "https://fastapi.tiangolo.com/tutorial",
    "https://pypi.org/project/xgboost",
    "https://www.scikit-learn.org/stable/modules/classes.html",
    "https://www.nytimes.com",
    "https://timesofindia.indiatimes.com",
    "https://www.ndtv.com/india-news",
    "https://www.thehindu.com",
    "https://indianexpress.com",
    "https://www.bbc.com/news",
    "https://edition.cnn.com",
    "https://www.flipkart.com/account/orders",
    "https://www.myntra.com/men-tshirts",
    "https://www.zomato.com/india",
    "https://www.swiggy.com",
    "https://www.irctc.co.in/nget/train-search",
]

# ==========================================
# 2. SMS / TEXT DATASET (Smishing & Ham)
# ==========================================
SMISHING_TEXTS = [
    "Dear customer, your SBI account KYC is suspended. Update immediately at http://sbi-kyc-pan-update.com to avoid permanent blockage.",
    "URGENT: Your HDFC netbanking will be blocked in 24 hours. Click http://hdfc-bank-rewards-points.top to re-activate.",
    "Congratulations! You won Rs 50,000 lottery from Kaun Banega Crorepati. Claim your prize money now at http://kbc-reward.xyz",
    "Electricity Bill Alert: Dear user, your power supply will be disconnected tonight at 9:30 PM due to unpaid bill. Call 9876543210 or pay at http://electricity-bill-pay.buzz",
    "Your PAN card is not linked with Aadhaar. Penalty of Rs 10,000 applies. Link today at http://aadhaar-pan-link-status-instant.xyz",
    "Your ICICI Credit Card reward points worth Rs 8,450 are expiring today. Redeem cash now: http://icici-rewards-claim.buzz",
    "Dear user, Rs 2,500 has been debited from your Paytm wallet to unknown merchant. If not done by you, cancel at http://paytm-dispute.top",
    "Part time job opportunity: Earn Rs 3,000 daily working from home on Telegram. Contact HR manager: http://telegram-jobs.site",
    "Your parcel #IN981273 could not be delivered due to incorrect house number. Update address at http://india-post-redelivery.xyz",
    "Income tax refund of Rs 15,480 approved for the current assessment year. Verify bank account to receive credit: http://incometax-refund.online",
    "Aapka SBI account band ho jayega agar KYC update nahi kiya. Turant link par click kare http://sbi-kyc-pan-update.com",
    "Free Jio 3 months 5G recharge offer for all users on independence day. Click http://jio-recharge-free.top to claim",
    "Dear customer, your Netflix subscription payment failed. Your account is on hold. Update billing: http://netflix-billing-update.online",
    "ALERT: Suspicious login detected from Moscow, Russia on your Microsoft account. Verify your identity: http://microsoft-verify.buzz",
    "Dear user, your SIM card will be deactivated within 2 hours as biometric verification is pending. Call Airtel officer at 8976543210",
    "You have received a UPI collect request of Rs 1. Enter your UPI PIN to receive Rs 15,000 cash bonus.",
    "Traffic Police E-Challan: You have 1 pending violation fine of Rs 2,000. Pay online before court summons: http://challan-pay.xyz",
    "SBI: OTP for txn of Rs 49,999 is 849201. NEVER share this OTP with anyone, not even bank staff.",
    "Loan approved! Rs 5,00,000 pre-approved personal loan at 0% interest. Download application APK: http://fast-loan-app.site",
    "Aapko mila hai phonepe scratch card me 1000 rupaye cashback. Claim karne ke liye link khole http://phonepe-cashback.top",
]

LEGITIMATE_TEXTS = [
    "Your HDFC Bank account xx1234 has been debited by Rs 450.00 today at Swiggy. Avail Bal: Rs 42,150.00.",
    "Dear Customer, your order with Flipkart #OD9821389 has been shipped and will be delivered by tomorrow.",
    "Your OTP for logging into Amazon account is 492018. Valid for 10 minutes. Do not share it with anyone.",
    "Hi Rahul, let's meet tomorrow at 5 PM near Connaught Place for coffee.",
    "SBI Card: Monthly statement for your credit card ending 4012 is generated. Total due: Rs 3,240.",
    "Your Zomato order has been picked up by delivery partner Ramesh and is on the way.",
    "Airtel recharge of Rs 299 successful. Unlimited calls and 1.5GB/day data valid for 28 days. Thank you.",
    "Dear subscriber, your monthly electricity bill for meter #876123 is Rs 1,420. Pay via Tata Power app.",
    "Uber: Your trip fare was Rs 210. Rating your driver helps keep the community safe.",
    "Your train ticket for PNR 2849102839 on Rajdhani Express is confirmed. Coach B2 Seat 41.",
    "Hello Mom, reached office safely. Will call you during lunch.",
    "IndiGo flight 6E-401 from Delhi to Mumbai is on schedule. Web check-in is now open.",
    "Google verification code is G-492018. Don't share it with anyone.",
    "Your salary of Rs 75,000 has been credited to your ICICI Bank account.",
    "BookMyShow: Your movie tickets are confirmed. Screen 4, Audi 1.",
    "Reliance Digital: Thank you for shopping with us. Your invoice has been sent to your email.",
    "Doctor appointment with Dr. Sharma confirmed for tomorrow at 11:30 AM at Apollo Hospital.",
    "Dear Parent, fee payment receipt for Quarter 3 is available on Delhi Public School portal.",
    "Courier partner BlueDart delivered package #89123019. Thank you for using BlueDart.",
    "Your monthly Wi-Fi bill is generated. Pay via JioFiber app to avoid interruption.",
]

# ==========================================
# 3. 50 ADVERSARIAL SAMPLES (PLAN.md 7.4)
# ==========================================
ADVERSARIAL_SAMPLES = [
    "http://paypa1-secur1ty.com/verify",
    "http://sbi-k-y-c.top/online",
    "http://hdfc.bank.account-verify.xyz",
    "http://netflix-billing-renewa1.club",
    "http://amz0n-prime-reward.top",
    "http://app1e-support-login.buzz",
    "http://icici-insta-l0an.site",
    "http://micr0soft-365.online",
    "http://wha1sapp-web.xyz",
    "http://paytm-k-y-c-u-p-d-a-t-e.top",
    "http://192.168.1.1.attacker.xyz/login",
    "http://onlinesbi.sbi.evilportal.top/auth",
    "http://google.com@phish-domain.xyz/login",
    "http://bankofbaroda-alert.buzz/action",
    "http://kotak-reward-811.online/redeem",
    "http://uidai-aadhaar-link-now.site",
    "http://rbi-official-penalty.top/notice",
    "http://phonepe-claim-gift.buzz/scratch",
    "http://gpay-cashback-instant.club/win",
    "http://challan-delhi-police.top/pay",
    "http://incometax-notice-penalty.buzz/appeal",
    "http://free-5g-sim-upgrade.site/airtel",
    "http://electricity-urgent-bill.xyz/cut",
    "http://fedex-express-hold.top/fee",
    "http://telegram-crypto-drop.online/join",
    "http://binance-unfreeze-funds.buzz/auth",
    "http://steam-trade-bonus.xyz/accept",
    "http://flipkart-diwali-sale-90percent.top/deal",
    "http://secure-banking-verification-center.loan",
    "http://kyc-customer-support-desk.top/login",
    "http://fast-instant-loan-without-documents.site",
    "http://aadhaar-biometric-lock-fix.buzz/verify",
    "http://swiggy-free-meal-coupon.online/grab",
    "http://zomato-pro-lifetime-free.xyz/offer",
    "http://cred-free-coins-exchange.top/cash",
    "http://axis-bank-net-security.buzz/portal",
    "http://pnb-one-update.site/login",
    "http://irctc-refund-failed-retry.online/pay",
    "http://amazon-gift-card-5000.top/claim",
    "http://spotify-free-premium-lifetime.buzz/apk",
    "http://instagram-blue-tick-free.site/apply",
    "http://facebook-meta-business-ban.top/case",
    "http://uber-ride-discount-voucher.online/redeem",
    "http://ola-electric-booking-cancel.xyz/refund",
    "http://jio-fiber-security-deposit.buzz/return",
    "http://vodafone-sim-activation.top/kyc",
    "http://epfo-claim-status-rejected.online/appeal",
    "http://indianoil-petrol-pump-dealership.xyz/form",
    "http://tatamotors-lucky-draw.top/win",
    "http://airindia-flight-voucher-claim.site/portal",
]


def train_and_evaluate():
    print("=" * 60)
    print("Training Satark URL, Text, and Fusion Detection Engine")
    print("=" * 60)

    # ----------------------------------------------------
    # Step 1: Feature Extraction & URL Model Training
    # ----------------------------------------------------
    print("\n1. Preparing URL dataset and extracting lexical features...")
    url_data = []
    url_labels = []

    for u in PHISHING_URLS:
        feats = extract_url_features(u)
        url_data.append([feats[col] for col in FEATURE_COLUMNS])
        url_labels.append(1)  # 1 = Phishing

    for u in LEGITIMATE_URLS:
        feats = extract_url_features(u)
        url_data.append([feats[col] for col in FEATURE_COLUMNS])
        url_labels.append(0)  # 0 = Safe

    X_url = np.array(url_data)
    y_url = np.array(url_labels)

    # Random row split for development evaluation.
    indices = np.arange(len(y_url))
    np.random.shuffle(indices)
    split_idx = int(0.75 * len(indices))
    train_idx, test_idx = indices[:split_idx], indices[split_idx:]

    X_url_train, X_url_test = X_url[train_idx], X_url[test_idx]
    y_url_train, y_url_test = y_url[train_idx], y_url[test_idx]

    # Train XGBoost model with probability calibration
    base_xgb = xgb.XGBClassifier(
        n_estimators=100,
        max_depth=4,
        learning_rate=0.1,
        random_state=42,
        eval_metric="logloss"
    )
    calibrated_url_model = CalibratedClassifierCV(estimator=base_xgb, method="sigmoid", cv=3)
    calibrated_url_model.fit(X_url_train, y_url_train)

    url_preds = calibrated_url_model.predict(X_url_test)
    url_probs = calibrated_url_model.predict_proba(X_url_test)[:, 1]

    url_precision = float(precision_score(y_url_test, url_preds, zero_division=0))
    url_recall = float(recall_score(y_url_test, url_preds, zero_division=0))
    url_f1 = float(f1_score(y_url_test, url_preds, zero_division=0))
    url_auc = float(roc_auc_score(y_url_test, url_probs))
    cm_url = confusion_matrix(y_url_test, url_preds).tolist()

    print(f"URL Model -> Precision: {url_precision:.4f}, Recall: {url_recall:.4f}, F1: {url_f1:.4f}, ROC-AUC: {url_auc:.4f}")

    # ----------------------------------------------------
    # Step 2: Text Model Training (TF-IDF + Logistic Regression)
    # ----------------------------------------------------
    print("\n2. Training Text / Smishing Model...")
    texts = SMISHING_TEXTS + LEGITIMATE_TEXTS
    text_labels = [1] * len(SMISHING_TEXTS) + [0] * len(LEGITIMATE_TEXTS)

    text_indices = np.arange(len(texts))
    np.random.shuffle(text_indices)
    t_split = int(0.75 * len(texts))
    t_train_idx, t_test_idx = text_indices[:t_split], text_indices[t_split:]

    train_texts = [texts[i] for i in t_train_idx]
    y_text_train = np.array([text_labels[i] for i in t_train_idx])
    test_texts = [texts[i] for i in t_test_idx]
    y_text_test = np.array([text_labels[i] for i in t_test_idx])

    text_pipeline = Pipeline([
        ("tfidf", TfidfVectorizer(ngram_range=(1, 2), min_df=1, sublinear_tf=True)),
        ("clf", LogisticRegression(C=1.0, max_iter=200, random_state=42))
    ])
    text_pipeline.fit(train_texts, y_text_train)

    text_preds = text_pipeline.predict(test_texts)
    text_probs = text_pipeline.predict_proba(test_texts)[:, 1]

    text_precision = float(precision_score(y_text_test, text_preds, zero_division=0))
    text_recall = float(recall_score(y_text_test, text_preds, zero_division=0))
    text_f1 = float(f1_score(y_text_test, text_preds, zero_division=0))
    text_auc = float(roc_auc_score(y_text_test, text_probs))

    print(f"Text Model -> Precision: {text_precision:.4f}, Recall: {text_recall:.4f}, F1: {text_f1:.4f}, ROC-AUC: {text_auc:.4f}")

    # ----------------------------------------------------
    # Step 3: Fusion Model Training (Stacking Meta-Learner)
    # ----------------------------------------------------
    print("\n3. Training Fusion Meta-Learner...")
    # Features: [url_prob, text_prob, domain_age_flag, ssl_valid, safe_browsing_hit, brand_mismatch, redirect_count, blocklist_hit]
    # Synthetic stacked examples representing combined signal scenarios
    fusion_X = np.array([
        [0.95, 0.90, 0, 0, 1, 1, 3, 1],  # Severe attack
        [0.85, 0.70, 0, 0, 0, 1, 2, 0],  # Phishing with fake brand
        [0.75, 0.80, 0, 1, 0, 1, 1, 0],  # Phishing with valid SSL
        [0.80, 0.40, 0, 0, 0, 0, 1, 1],  # High URL risk + blocklist
        [0.10, 0.05, 1, 1, 0, 0, 0, 0],  # Clean safe site
        [0.05, 0.10, 1, 1, 0, 0, 0, 0],  # Trusted bank site
        [0.15, 0.20, 1, 1, 0, 0, 1, 0],  # Safe redirect
        [0.45, 0.50, 0, 1, 0, 0, 1, 0],  # Borderline suspicious
        [0.88, 0.85, 0, 0, 1, 1, 4, 1],  # Malicious redirect chain
        [0.08, 0.04, 1, 1, 0, 0, 0, 0],  # Clean e-commerce
    ])
    fusion_y = np.array([1, 1, 1, 1, 0, 0, 0, 1, 1, 0])

    fusion_model = LogisticRegression()
    fusion_model.fit(fusion_X, fusion_y)

    # ----------------------------------------------------
    # Step 4: Adversarial Testing on 50 Samples
    # ----------------------------------------------------
    print("\n4. Running Adversarial Evaluation (50 evasive samples)...")
    adv_caught = 0
    for adv_url in ADVERSARIAL_SAMPLES:
        feats = extract_url_features(adv_url)
        v = np.array([[feats[col] for col in FEATURE_COLUMNS]], dtype=float)
        prob = calibrated_url_model.predict_proba(v)[0, 1]
        _, is_brand, _, _ = check_brand_impersonation(adv_url)
        if prob >= 0.5 or is_brand:
            adv_caught += 1

    adversarial_catch_rate = adv_caught / len(ADVERSARIAL_SAMPLES)
    print(f"Adversarial Robustness -> Caught: {adv_caught}/{len(ADVERSARIAL_SAMPLES)} ({adversarial_catch_rate*100:.1f}%)")

    # ----------------------------------------------------
    # Step 5: Save Artifacts & Export metrics.json
    # ----------------------------------------------------
    artifacts_dir = REPO_ROOT / "backend" / "app" / "ml" / "artifacts"
    artifacts_dir.mkdir(parents=True, exist_ok=True)

    joblib.dump(calibrated_url_model, artifacts_dir / "url_model.joblib")
    joblib.dump(text_pipeline, artifacts_dir / "text_model.joblib")
    joblib.dump(fusion_model, artifacts_dir / "fusion_model.joblib")
    from importlib.metadata import version
    (artifacts_dir / "metadata.json").write_text(json.dumps({"schema_version":1,"libraries":{
        package:version(package) for package in ("scikit-learn","xgboost")}},indent=2),encoding="utf-8")
    print(f"\nArtifacts saved to {artifacts_dir}")

    # Metrics JSON formatted for in-app Metrics Screen
    metrics_data = {
        "overall": {
            "precision": round(url_precision, 4),
            "recall": round(url_recall, 4),
            "f1_score": round(url_f1, 4),
            "roc_auc": round(url_auc, 4),
            "fraud_detection_rate": round(url_recall, 4),
            "adversarial_catch_rate": round(adversarial_catch_rate, 4),
            "adversarial_samples_tested": len(ADVERSARIAL_SAMPLES),
        },
        "url_model": {
            "name": "Calibrated XGBoost (Lexical + Semantic)",
            "precision": round(url_precision, 4),
            "recall": round(url_recall, 4),
            "f1_score": round(url_f1, 4),
            "roc_auc": round(url_auc, 4),
            "confusion_matrix": cm_url,
            "operating_thresholds": {
                "high_recall_dangerous": 0.75,
                "balanced_suspicious": 0.25,
            },
        },
        "text_model": {
            "name": "TF-IDF + Logistic Regression (Smishing/Hindi/Hinglish)",
            "precision": round(text_precision, 4),
            "recall": round(text_recall, 4),
            "f1_score": round(text_f1, 4),
            "roc_auc": round(text_auc, 4),
        },
        "adversarial_report": {
            "total": len(ADVERSARIAL_SAMPLES),
            "caught": adv_caught,
            "evasion_rate": round(1.0 - adversarial_catch_rate, 4),
        },
        "dataset_split": "Random row split (75/25), development evaluation",
    }

    metrics_file = REPO_ROOT / "backend" / "app" / "ml" / "metrics.json"
    with open(metrics_file, "w") as f:
        json.dump(metrics_data, f, indent=2)

    print(f"Metrics exported to {metrics_file}")
    print("\nTraining completed successfully!")


if __name__ == "__main__":
    train_and_evaluate()
