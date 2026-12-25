# Satark · सतर्क — by Team Epitome

**Satark helps Hindi-, Marathi-, and English-speaking Indian smartphone users—especially seniors and first-time digital payment users—verify suspicious SMS, links, UPI QR codes, screenshots, and voice messages before falling for scams.**

## Sample Data for Judges (No Login Required)

No account or login is needed. Copy and paste any of these inputs directly into Satark (or use the built-in **Sample Message** button inside the app):

| Feature | Sample Input to Paste | Expected Result |
| :--- | :--- | :--- |
| **Check Tab — Hinglish KYC Scam SMS** | `Dear Customer, aapka SBI account KYC aaj raat band ho jayega. Turant PAN update karein: http://sbi-kyc-pan-update.com` | **High Risk** — flags KYC/PAN suspension pressure, urgency, and SBI lookalike domain |
| **Check Tab — Marathi UPI Scam SMS** | `अभिनंदन! तुम्ही ₹25,000 जिंकले आहेत. रक्कम मिळवण्यासाठी खालील लिंकवर क्लिक करून UPI PIN टाका: http://claim-prize-upi-fast.top/win` | **High Risk** — flags lottery bait, UPI PIN request, and suspicious link |
| **UPI Check / Scan QR (Manual Paste)** | `upi://pay?pa=kyc-refund-desk@okaxis&pn=SBI%20Support&am=4999&cu=INR&tn=KYC` | Parses `kyc-refund-desk@okaxis`, `₹4999.00`, and warns that display name (`SBI Support`) is **unverified** |
| **Ask Satark (AI Copilot)** | `Someone sent a UPI collect request for 5000 rupee refund. Is it safe?` | Explains the **UPI Collect Request Scam** (legitimate refunds never require a UPI PIN) |
| **Check Tab — Safe Everyday Message** | `Hi, reaching home by 8 PM today. Please keep dinner ready.` | **Low Risk** — no scam signals detected (with honest note that sender identity is unverified) |

## Live Demo & Links

- **Live Website / Demo:** https://satark-bharat.vercel.app/
- **Live Backend API (Render):** https://satark-bharat.onrender.com ([Health Check](https://satark-bharat.onrender.com/health) · [API Docs](https://satark-bharat.onrender.com/docs))
- **Android APK Download (GitHub Releases):** https://github.com/Sahil-Ghadi/Satark/releases/latest/download/app-release.apk *(after publishing `v2.0.0` release)*
- **2-Minute Demo Video:** *(add your YouTube / Loom demo video link here)*

> **Note for judges testing the APK:** The APK connects to `https://satark-bharat.onrender.com` (also configurable in **Settings**). Render's free tier may take ~30 seconds to wake up on the first request.

## What Is Real vs. What Is Mocked

- **Real (Live & Working):**
  - FastAPI backend deployed in production on Render (`https://satark-bharat.onrender.com`) with `scikit-learn` + `XGBoost` ML models loaded at startup.
  - Shared multi-signal scam & phishing evidence policy combining ML classification, Indian scam heuristics (UPI/KYC/impersonation/urgency), and live bounded website inspection (redirects, HTML/TLS/WHOIS/domain signals).
  - Strict UPI QR payload parser & preview (validates recipient VPA, currency, amount, and duplicate fields; opens external payment app only after explicit review).
  - On-device Latin + Devanagari screenshot OCR (`google_mlkit_text_recognition`), on-device TTS (`flutter_tts`), encrypted local history (`flutter_secure_storage`), and opt-in SMS inbox review.
  - Durable SQLite persistence (`satark.db` and `guardian_shares.db`) for scan metadata, deduplicated scam reports, domain blocklist, and 24-hour `satark://family/...` family handoffs.
  - Gemini-powered Copilot and audio transcription when `GEMINI_API_KEY` is configured on the server (checked per request; unavailable cloud checks are disclosed honestly).
- **Not Mocked / Explicit Limitations:**
  - There are **no fake/mocked scan verdicts**. Development evaluation metrics are explicitly labeled as development data rather than live protection rates.
  - Satark does **not** intercept phone calls, silently upload SMS in the background, verify official sender/UPI identity, or reverse bank transfers.

## Tech Stack

- **Mobile App:** Flutter (Dart), Material UI, Dio, Google ML Kit OCR (Latin + Devanagari), `mobile_scanner`, `flutter_tts`, `speech_to_text`, `flutter_secure_storage`
- **Backend & AI/ML:** Python 3.14, FastAPI, Uvicorn, `scikit-learn`, `XGBoost`, `google-genai` (Gemini), LangGraph, BeautifulSoup4, `tldextract`, `python-whois`, SQLite
- **Deployment:** Docker, Render (`render.yaml`), Railway (`railway.json`)

---

## Architecture Overview

One native Android safety app in Hindi, Marathi, and English. The former Flutter prototype and Hindi-first web experience are combined in `app/`. The PWA, browser frontend, service worker, web manifest, and browser family page have been removed. The backend root returns API metadata.

## Features

- Check a message, shared text, or website with one consistent evidence policy. Results quote observed signals, distinguish unavailable checks, and suggest a next step without claiming a verified sender.
- Inspect every detected website (up to five per check); choose which destination to inspect or open. Detailed website checks stream their actual progress and nested final report.
- Scan camera QR codes or enter a payload manually. UPI previews validate the recipient address, currency, amount, and duplicate fields. Display names are unverified; a payment opens only after review in an external app.
- Extract screenshot text on the phone with Latin and Devanagari OCR; review it before sending text for analysis. Images are not uploaded by the screenshot flow.
- Review selected SMS messages after explicit permission. Optional incoming-SMS notifications are local reminders to review; they do not automatically upload messages.
- Dictate and edit a transcript, paste one, or explicitly upload an audio file for transcription. Availability depends on installed speech services and the configured cloud provider. Satark does not intercept calls.
- Read results aloud using the phone's installed TTS language. Missing voices leave the text available.
- Ask the Copilot a question without sending the device inbox as background context.
- Share a redacted family summary, open a `satark://family/...` request in Satark, acknowledge it, refresh its actual status, or revoke it. Both phones need Satark and access to the same backend; requests expire after 24 hours.
- Keep encrypted, redacted history and settings, search/delete history, choose retention, increase text size, save local website blocks, and retry queued reports. Blocks apply to opening through Satark. Reports are durable backend records, not automatic community bans.
- Follow offline safety guides when analysis is unavailable. Development metrics are labeled as development data rather than live protection rates.

## Run on Android

See [USB setup](docs/android_usb.md). This repository is currently configured for a local backend over USB debugging:

```powershell
cd backend
.venv/Scripts/python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

In a second terminal:

```powershell
adb reverse tcp:8000 tcp:8000
cd app
$env:FLUTTER_LINUX = 'false'
$env:FLUTTER_WINDOWS = 'false'
flutter pub get
flutter build apk --release --target-platform android-arm64 --dart-define=SATARK_API_URL=http://127.0.0.1:8000
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -n com.phishguard.phishguard/.MainActivity
```

The launcher name is **Satark**. The legacy Android application ID is retained for in-place updates. The local release is signed with the existing debug key; use a private release signing key for public distribution. Only loopback HTTP is permitted. For use without USB, configure a reachable HTTPS API in Settings or with `SATARK_API_URL`.

## Backend setup and verification

Use the pinned environment; incompatible ML package versions are rejected rather than producing unreliable predictions.

```powershell
cd backend
uv venv .venv
uv pip install --python .venv/Scripts/python.exe -r requirements.txt
.venv/Scripts/python.exe -m pytest tests -q
```

Copy `.env.example` to `.env` for a new setup and keep secrets out of Git. Local rules and compatible bundled models work without cloud keys. Cloud availability is checked per request and missing analysis is disclosed. Live website checks require internet access and may be unavailable for some sites. Uploaded audio requires a working Gemini configuration. No Firebase project is needed for current features.

```powershell
cd app
flutter analyze --no-pub
flutter test --no-pub
```

## Architecture and data

- `app/lib/satark/`: native screens, shared API/controller, encrypted persistence, translations, capture and review flows.
- `app/android/`: share/deep-link handling, permission results, SMS inbox access, and opt-in local reminders.
- `backend/app/`: FastAPI, shared message policy, ML compatibility checks, bounded website checks, reports, and family handoffs.
- `backend/data/satark.db`: scan metadata with 24-hour expiry, deduplicated reports, and domain blocklist persistence. Reports retain a domain snapshot; raw messages and URL queries are not stored here.
- `backend/data/guardian_shares.db`: redacted family handoffs, expiry, acknowledgments, and revoke secrets. Persist the data directory when deploying the API.
- Phone history stores redacted API results. Complete URLs are kept only in the current in-memory assessment and excluded from serialized history. Raw text/audio is transmitted for the requested analysis; OCR images stay on device. Transport/body logging is disabled for provider requests.

This is a risk-assessment tool. It cannot establish who sent a message, verify a UPI recipient, block other apps, reverse a bank transfer, or guarantee that an unflagged message is safe. Android is the validated target; iOS and desktop builds have not been validated in this Windows environment.

See [implementation and validation notes](docs/satark_implementation.md), [demo](docs/demo_script.md), and [next priorities](PLAN.md). The dated feature audit records the previous build, not the current feature set.
