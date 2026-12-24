# सतर्क — Satark 🛡️

> **Hindi, Marathi & English AI Scam & Link Safety Assistant for India's Next 100 Million Internet Users**  
> **Core Flow:** Paste or share one suspicious SMS/WhatsApp message → read or hear the reason in simple Hindi or Marathi with quoted evidence and explicit uncertainty → pause & verify independently or ask a trusted family member for help.

---

## 🎯 Problem Statement

**Older Hindi-speaking smartphone users and first-time internet users in India** struggle with **identifying whether urgent SMS/WhatsApp messages and links (fake KYC, electricity disconnection, remote-access apps, prize lures) are genuine or scams**, which costs them **their hard-earned savings, time, and confidence in using digital services**.

---

## ✨ What Satark (सतर्क) Does (Core End-to-End Flow)

1. **Zero-Install Hindi-First Mobile Web App (`GET /` & `/app`)**
   - Lightweight HTML/CSS/JS (~20 KB, zero heavy frameworks or font downloads) designed for low-end Android phones and slow 2G/3G networks.
   - Single large paste box with 1-tap **Paste**, optional **Voice Input** (`hi-IN` / `en-IN`), **Hindi / English toggle** (`हिंदी` default), and clearly labeled **synthetic sample messages**.
   - **Weak-Connection Handling:** 12-second request timeout with a Retry button and a clearly labeled **Offline Safety Checklist** (explicitly labeled as an offline guide, never as offline AI).

2. **Grounded AI Analysis with Explicit Uncertainty (`POST /v1/check`)**
   - **Automatic PII Redaction:** Masks Aadhaar, PAN, OTP/PIN, UPI VPAs, payment cards, bank accounts, phone numbers, and emails *before* any external AI call or family summary.
   - **Multi-Link Inspection:** Extracts and evaluates up to 5 embedded links per message (preventing a benign first link from hiding a malicious second link) and reports partial coverage when more than 5 links are present.
   - **Structured AI + Deterministic Policy:** Uses local ML classifiers (XGBoost URL model + TF-IDF text model), Hindi/Hinglish scam rules, and a bounded Gemini structured extraction call to extract the **requested action** and **quoted evidence** (strictly validated as verbatim substrings of the input to prevent hallucination).
   - **Honest Uncertainty & Evidence Separation:** Separates **Text & Link Evidence** from **External Checks**. Unperformed checks (live website fetch, sender identity, or unavailable cloud AI) explicitly report **`Could not verify` / `पुष्टि नहीं हो सकी`**. Low-risk messages use honest wording (**"No clear red flags found" / "कोई स्पष्ट खतरा नहीं मिला"**) and never claim a sender or site is verified.

3. **Spoken Hindi Audio & Family Handoff (`POST /v1/guardian/share`, `GET /family/{id}`)**
   - **Read Aloud & Replay:** Streams short, jargon-free Hindi audio via `/v1/copilot/tts` with Web Speech API fallback and a graceful textual fallback when Hindi TTS is unavailable.
   - **Redacted Family Summary Preview:** Lets users preview and share a **redacted summary** (omitting raw message text, credentials, and clickable suspicious links — domains are defanged as `example[.]com`).
   - **Expiring, Revocable Guardian Acknowledgment:** Creates a 24-hour revocable link (`/family/{share_id}`) where a trusted family member can tap **"मैं अभी कॉल कर रहा/रही हूँ (I'll call you)"**. Status (`shared` → `viewed` → `acknowledged`) is displayed **only when actually observed**.

---

## 🏗️ Architecture & Tech Stack

- **Web Frontend:** Lightweight, accessible mobile-first HTML/CSS/Vanilla JS served directly by FastAPI (`backend/app/web/index.html`, `family.html`).
- **Backend API:** FastAPI (`0.168.4`) + Starlette (`1.11.2`) + Pydantic v2, with sliding-window rate limiting, narrow CORS policy, and security headers.
- **AI / ML Engine:**
  - Local `scikit-learn` TF-IDF text classifier + `XGBoost` lexical URL classifier (`backend/app/services/fusion.py`).
  - Hindi / Hinglish / Devanagari rule & highlight extractor (`backend/app/services/message_check.py`).
  - Bounded Google Gemini REST structured extraction on **PII-redacted** text (`backend/app/services/message_check.py`, `gemini.py`).
  - Hindi/English audio synthesis via `gTTS` (`/v1/copilot/tts`) + browser Web Speech API fallback.
- **Guardian Persistence:** Lightweight SQLite store (`backend/data/guardian_shares.db`) for expiring, revocable family handoff links.
- **Mobile Companion (Existing Prototype):** Flutter app under `app/` (P0 privacy/honesty issues fixed: opt-in guardian share with confirmation preview, no prefilled phone number, no hardcoded fake Deep Scan results, build-time `--dart-define=PHISHGUARD_API_URL`).

---

## 🔍 Honest Documentation: Real vs. Fallback / Future Scope

| Capability | Current Status | Notes |
|---|---|---|
| **Hindi-first message check (`/v1/check`)** | ✅ Real (End-to-End) | Runs real local ML models, Hindi/Hinglish rules, multi-link lexical/brand/blocklist checks, and bounded Gemini extraction when `GEMINI_API_KEY` is set. |
| **Cloud AI fallback** | ✅ Explicit Fallback | When `GEMINI_API_KEY` is unset or times out, falls back cleanly to local ML + rules and marks `ai_language_analysis` as `could_not_verify`. |
| **Live website fetch / sender identity** | ⚠️ Disabled by default in public MVP | Marked explicitly as `could_not_verify` in every response to prevent SSRF exposure and avoid false verification claims. |
| **Spoken Hindi warning & Replay** | ✅ Real | Uses `/v1/copilot/tts` (`gTTS`) with browser Web Speech API fallback. |
| **Guardian acknowledgment (`/family/{id}`)** | ✅ Real (SQLite) | Expiring (24h), revocable link with real observed `viewed` and `acknowledged` timestamps. |
| **Voice call audio transcription (`/v1/analyze/voice`)** | ⚠️ Requires `GEMINI_API_KEY` | Returns `503 transcription_unavailable` when offline/unconfigured — never fabricates a transcript. |
| **Synthetic Samples (`/v1/check/samples`)** | 🧪 Labeled Synthetic Data | All demo messages are synthetic and clearly labeled; zero real Aadhaar, OTP, or user credentials are collected. |
| **Bundled ML Metrics (`/v1/metrics`)** | 📊 Development-set artifact | Generated from synthetic/dev splits in `ml/train.py`; **not** a real-world fraud prevention rate claim. |

---

## 🚀 Local Setup & Running

### Prerequisites
- **Python 3.13+**

### 1. Configure Environment
```bash
cp .env.example .env
# Optional: set GEMINI_API_KEY in .env for cloud Gemini structured extraction
```

### 2. Install Pinned Dependencies & Run Tests
```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate  |  Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
pytest tests/ -v
```

### 3. Start the Server
```bash
uvicorn app.main:app --host 0.0.0.0 --port 8000
```
- Open **Hindi-first Web App:** `http://localhost:8000/` (or `/app`)
- Verify health & real model readiness: `http://localhost:8000/health`
- Interactive API docs: `http://localhost:8000/docs`

---

## 🌐 Public HTTPS Deployment (Render / Railway)

This repository includes ready-to-deploy single-service Docker configs (`backend/Dockerfile`, `render.yaml`, `railway.json`) that serve both the lightweight Hindi web app and the FastAPI backend on one HTTPS origin.

### Deploy on Render
1. Push this repository to GitHub.
2. In Render Dashboard, click **New → Blueprint** and select your repo (`render.yaml` is detected automatically).
3. Add your `GEMINI_API_KEY` environment variable (optional; local fallback works even without it) and update `CORS_ORIGINS` to your Render URL.
4. Once live, open `https://<your-service>.onrender.com/` on any Android phone.

### Deploy on Railway
1. In Railway Dashboard, click **New Project → Deploy from GitHub Repo** (`railway.json` uses `backend/Dockerfile` automatically).
2. Set `ENVIRONMENT=production`, `DEBUG=false`, and optional `GEMINI_API_KEY`.
3. Generate a public HTTPS domain in Railway Networking settings.
