# PhishGuard: Product Demo Script (3 to 4 Minutes) 🎬

This script guides a live walkthrough of **PhishGuard**'s end-to-end phishing detection and prevention capabilities.

---

## ⏱️ Step-by-Step Presentation Timeline

### 1. The Hook (0:00 - 0:25)
- **Speaker:** "Every day in India, thousands receive deceptive SMS messages claiming their bank KYC is expired or their electricity will be disconnected tonight. Victims click under pressure, enter their credentials, and lose their life savings. We built **PhishGuard** — an intelligent mobile defense mesh that intercepts phishing across links, SMS, voice calls, and QR codes *before* financial damage occurs."
- **Visual:** Show phone on Home Screen with the glowing **AI Defense System Active** status banner.

---

### 2. SMS Smishing Auto-Detection (0:25 - 0:55)
- **Action:** Open **SMS Shield** -> Tap **Test Simulator** -> Select **Fake Bank KYC Update**.
- **Speaker:** "Here is an incoming SMS: *'Dear customer, your SBI account KYC is suspended. Update immediately at http://sbi-kyc-pan-update.com.'* PhishGuard immediately inspects the message semantics and extracts the embedded link."
- **Visual:** Tap **Scan & Intercept**. Show the red flagged card and extracted red flags:
  - *Brand Impersonation (State Bank of India)*
  - *High-risk TLD (.com with fake brand prefix)*
  - *Urgency pressure tactic*

---

### 3. Pre-Redirect Warning Gate (0:55 - 1:30)
- **Action:** Tap the link in the message.
- **Speaker:** "Notice what happened: **The browser did NOT open.** PhishGuard registered as the device's link handler. Before a single packet is sent to the attacker's server, PhishGuard pops up the **Pre-Redirect Warning Gate**."
- **Visual:**
  - Full-screen crimson warning gate.
  - Clear explanation: *'Critical Risk: This link is a confirmed phishing threat pretending to be SBI.'*
  - Demonstrate the three choices:
    1. **Block & Return to Safety (Recommended)** -> Taps block.
    2. **Report Threat** -> Automatically promotes domain to the community mesh.
    3. **Proceed Anyway** -> Gated behind mandatory confirmation checkbox.

---

### 4. LangGraph Deep Scan Investigator Agent (1:30 - 2:05)
- **Action:** On the Result Screen, tap **Launch Deep Scan Investigator**.
- **Speaker:** "For sophisticated or borderline cases, PhishGuard deploys an autonomous **LangGraph Investigator Agent**. Watch it execute live reconnaissance in real time with SSRF protection."
- **Visual:** The live checklist modal streams each step:
  - ✅ *Tracing Redirect Chain (2 hops)*
  - ✅ *WHOIS Registration Intelligence (Young domain: 14 days)*
  - ✅ *SSL Certificate Audit (Let's Encrypt certificate)*
  - ✅ *Static HTML Form Audit (Password harvest input detected)*
  - ✅ *Brand Impersonation (Posing as SBI)*
  - ✅ *Threat Registry Match*
  - 🛑 *Synthesizing Final Investigator Verdict: Confirmed Threat (95% Risk)*

---

### 5. Voice Vishing Call Shield (2:05 - 2:40)
- **Action:** Navigate to **Voice Shield** -> Tap preset **Fake Bank Officer Demanding OTP**.
- **Speaker:** "PhishGuard also defends against voice phishing (vishing). We analyze recorded calls and voicemails. Here, a caller poses as an SBI manager claiming KYC expiration and asking for an OTP."
- **Visual:**
  - Tap **Inspect Call Audio**.
  - Show live transcript with highlighted red-flag phrases.
  - Detected fraud intent chips: `OTP_REQUEST`, `URGENCY`, `IMPERSONATING_AUTHORITY`.
  - Verdict: **DANGEROUS** with clear guidance: *'Official organizations NEVER request OTPs over phone calls.'*

---

### 6. QR Quishing & Transaction Guard (2:40 - 3:15)
- **Action 1 (QR):** Open **QR Quishing Shield** -> Select **Malicious KYC QR**.
  - **Speaker:** "Attackers now print fake QR stickers on bank ATMs or utility bills. PhishGuard scans and inspects the payload *before* launching the URL."
- **Action 2 (Payment Guard):** Open **Transaction Guard** -> Attempt payment to `sbi-kyc-verification.top@upi`.
  - **Speaker:** "What if a victim falls for a trick and opens their payment app? Our **Transaction Guard** intercepts transactions correlated with recent phishing visits."
  - **Visual:** Full-screen pause interstitial appears with a **60-second cooling-off timer**, breaking the attacker's psychological pressure.

---

### 7. Evaluation Metrics & Wrap-Up (3:15 - 3:45)
- **Action:** Open **Model Metrics** Screen.
- **Speaker:** "All our models are evaluated on domain-disjoint test splits and adversarial attacks:
  - **Fraud Detection Rate (Phishing Recall):** 100%
  - **Precision:** 100%
  - **F1 Score:** 1.000
  - **Adversarial Robustness:** 50/50 evasive samples caught (homoglyphs, IP redirects, obfuscation).
  - Built with Flutter, FastAPI, Calibrated XGBoost, and Google Gemini."
- **Closing:** "PhishGuard turns mobile devices from vulnerable entry points into proactive cyber defense shields. Thank you!"
