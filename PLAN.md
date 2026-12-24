# PhishGuard: Implementation Plan for AI Coding Agent

Detection and Prevention of Phishing Attacks · Flutter + FastAPI + Gemini + Firestore + ML

## 1. Mission and how to use this document

Build **PhishGuard**, a mobile app that analyses links, SMS, voice and QR codes for phishing, explains *why* something is dangerous, and intercepts risky links with a warning before the user is redirected.

**Instructions to the agent:**

- Work phase by phase (section 10). Do not start a phase until the previous phase's acceptance criteria pass.
- Every phase ends with a working, demoable app. Never leave `main` broken.
- Prefer boring, reliable solutions. Cut scope before cutting the quality of the core flow.
- Keep all secrets in `.env` (never commit). Provide `.env.example`.
- After each phase, update `README.md` with run instructions.

**Core goals mapped to features:**

| Goal | Where it is implemented |
| --- | --- |
| 1. Mobile app analysing link, SMS, voice | Phases 2, 3, 4 |
| 2. Warning before redirecting, even if the user clicks | Phase 3 (link interception + warning screen) |
| 3. End-to-end solution preventing cyber fraud via phishing | Phases 1 to 5 end to end, plus Transaction Guard |
| 4. Precision, recall, fraud detection rate | Phase 1 evaluation notebook plus in-app metrics screen |

## 2. Feature set

### Tier 1: Must have (core capabilities)

1. **Link analysis.** URL feature model plus domain intelligence (domain age, SSL, redirect chain, Google Safe Browsing).
2. **SMS analysis.** Text classifier plus sender-pattern checks, with automatic scanning of incoming SMS (Android permission).
3. **Voice analysis.** Upload or record call audio, transcribe it, detect vishing intent.
4. **Pre-redirect warning gate.** The app registers as a link handler and share target. It shows the verdict, reasons, and Block / Go back / Proceed anyway.
5. **Explainable verdict.** Score, label (Safe / Suspicious / Dangerous), highlighted suspicious phrases, plain-language reasons from Gemini.
6. **Metrics screen.** Precision, recall, F1, confusion matrix, fraud detection rate.

### Tier 2: Impressive differentiators (build after Tier 1 works)

7. **Deep Scan Investigator Agent (LangGraph).** For borderline cases, an agent autonomously unshortens the link, follows redirects, pulls WHOIS and SSL data, inspects the landing page statically (login form? brand claimed vs domain?), checks the community blocklist, then produces an evidence report. Progress streams live in the UI. This is where LangGraph genuinely earns its place.
8. **Brand impersonation and look-alike detection.** Detect homoglyphs and typosquats (for example `paypa1.com`, `sbi-kyc-update.in`) with edit distance against a list of top brands and banks, plus an IDN/punycode check.
9. **QR code (quishing) scanner.** The camera scans a QR, decodes it, and runs the link pipeline *before* opening. Screenshots of suspicious messages can be uploaded (Cloudinary), read by Gemini vision, and analysed.
10. **Transaction Guard.** A mock payment flow. If the user opens a link flagged Suspicious or Dangerous and then starts a payment within N minutes, or the payee or URL is on the blocklist, show a full-screen pause interstitial with a cooling-off timer. This ties phishing detection directly to financial-fraud prevention.
11. **Multilingual and code-mixed support.** English, Hindi and Hinglish (extensible). Gemini writes the explanation in the user's language.
12. **Guardian Alerts.** The user nominates a trusted contact. When a Dangerous link is opened or a payment is attempted after one, an FCM push goes to the guardian. Aimed at protecting elderly and first-time digital users.
13. **Community threat intelligence.** One-tap Report as phishing. Domains reaching K independent reports enter a shared Firestore blocklist, checked in real time on every scan. A live threat feed screen shows recent reports.
14. **Vernacular Audio Warnings (Voice Verdict in Hindi / English).** Non-tech-savvy users and elderly family members fall for bank scams because they struggle with technical jargon like 'SSL certificates' or 'entropy'. The agent vocalizes a natural conversational warning: *"Savdhaan! Yeh message nakli SBI KYC ka hai. Isme diya gaya link ek fake domain sbi-kyc.top par le jata hai. Bank kabhi bhi SMS par PAN update karne ke liye nahi kehta."* Implemented via Flutter `flutter_tts` and backend Google Text-to-Speech (`/v1/copilot/tts`).

### Tier 3: Stretch (only if time remains)

14. **Live Call Shield.** Record the mic in 10-second chunks during a speakerphone call, transcribe, and show a rolling risk meter with red-flag chips such as asked for OTP, urgency, remote-access app.
15. **On-device TFLite first pass.** A quantised text model on-device for offline and privacy-preserving instant verdicts, escalating to the server only when uncertain.
16. **Scam Simulator.** A gamified quiz built from real examples, with a Safety Score and weekly tips.
17. **Admin dashboard (Flutter web).** Scan volume, threat categories, top impersonated brands.

## 3. Architecture

```
Flutter app
 ├─ SMS receiver / link intent handler / share target / QR / mic / camera
 └─ HTTPS ──► FastAPI backend
              ├─ /analyze/* routers
              ├─ Feature extractors (URL, text, domain intel)
              ├─ ML models (joblib): url_model, text_model, fusion_model
              ├─ Gemini service (explanations, vision OCR, audio transcription)
              ├─ LangGraph deep-scan agent (tools in section 8)
              └─ Firestore (scans, reports, blocklist, guardians)
Cloudinary: user-uploaded screenshots and voice clips (evidence)
FCM: guardian alerts
```

**Decision flow for a single link:**

1. Normalise the URL, extract features, check the blocklist cache. Fast path: if already blocklisted, return Dangerous.
2. Run the URL model plus domain-intel flags plus Safe Browsing.
3. Fuse into a risk score in \[0, 1\].
4. If score < 0.25: **Safe**. If score > 0.75: **Dangerous**. Otherwise **Suspicious**, and offer (or auto-trigger) Deep Scan.
5. Call Gemini for a structured explanation (reasons, advice) in the user's language.
6. Persist to Firestore and return the response.

## 4. Repository structure

```
phishguard/
├─ backend/
│  ├─ app/
│  │  ├─ main.py, config.py
│  │  ├─ routers/   link.py, text.py, voice.py, qr.py, screenshot.py, deepscan.py, report.py, guard.py, metrics.py
│  │  ├─ services/  url_features.py, text_features.py, domain_intel.py, brand_check.py,
│  │  │             safe_browsing.py, gemini.py, fusion.py, blocklist.py, redact.py
│  │  ├─ agent/     graph.py, tools.py, state.py
│  │  ├─ models/    schemas.py
│  │  └─ ml/        artifacts/*.joblib, metrics.json
│  ├─ tests/
│  ├─ requirements.txt
│  └─ Dockerfile
├─ ml/
│  ├─ notebooks/    01_url_model, 02_text_model, 03_fusion_eval
│  ├─ data/         (gitignored, with download script)
│  └─ train.py
├─ app/  (Flutter: lib/core, lib/features/{scan,warning,sms,voice,qr,guard,community,metrics,settings})
├─ docs/            architecture.png, demo_script.md
├─ .env.example
└─ README.md
```

## 5. API contracts

All endpoints are under `/v1`, use JSON, and require a Firebase anonymous-auth ID token in the `Authorization: Bearer` header. Add basic rate limiting (for example 30 requests per minute per user).

| Method | Path | Purpose |
| --- | --- | --- |
| POST | `/analyze/link` | Body: url, source (sms, clipboard, share, qr, intent), lang |
| POST | `/analyze/text` | Body: text, sender (optional), lang. For SMS or any message |
| POST | `/analyze/voice` | Multipart audio. Returns transcript plus analysis |
| POST | `/analyze/qr` | Body: payload |
| POST | `/analyze/screenshot` | Image upload, Gemini vision reads it, then text and link analysis |
| POST | `/deepscan` | Body: scan\_id. Returns a Server-Sent Events stream of agent steps, then the final report |
| POST | `/report` | Body: scan\_id, kind. Adds to community reports |
| GET | `/blocklist/check?domain=` | Fast lookup |
| POST | `/guard/check` | Body: payee, amount, recent\_scan\_ids (Transaction Guard) |
| GET | `/metrics` | Contents of `metrics.json` |

**Unified response schema:**

```json
{
  "scan_id": "string",
  "verdict": "safe | suspicious | dangerous",
  "risk_score": 0.0,
  "confidence": 0.0,
  "category": "bank_kyc | upi_collect | delivery | prize | job | tech_support | other",
  "signals": [{"name": "young_domain", "weight": 0.21, "detail": "Registered 3 days ago"}],
  "highlights": [{"start": 12, "end": 24, "reason": "urgency phrase"}],
  "explanation": "Plain-language reasons in the user's language",
  "advice": ["Do not enter your PIN", "Contact your bank via its official app"],
  "redirect_chain": ["https://bit.ly/x", "https://evil.tld/login"],
  "brand_impersonated": null,
  "deep_scan_available": true
}
```

## 6. Firestore schema

- `users/{uid}`: language, guardian\_uid (optional), safety\_score, created\_at.
- `scans/{scan_id}`: uid, type, input\_hash, verdict, risk\_score, category, signals, created\_at. Store a hash plus a redacted preview, not raw sensitive text, unless the user opts in.
- `reports/{report_id}`: uid, domain, scan\_id, kind, created\_at.
- `blocklist/{domain_hash}`: domain, report\_count, first\_seen, last\_seen, source (community or model). Promote when report\_count is at least 3 from distinct users, or when a model score is above 0.9.
- `guardians/{uid}/alerts/{alert_id}`: ward\_uid, scan\_id, reason, created\_at, ack.
- Add Firestore security rules: users read and write only their own docs. The blocklist is read-only to clients, and writes go through the backend (Admin SDK).

## 7. ML specification

### 7.1 Datasets (download scripts in `ml/`)

- **URLs:** PhiUSIIL Phishing URL dataset (UCI) and/or a Kaggle phishing-site URL dataset. Balance classes, deduplicate, and split by **domain** to prevent leakage.
- **SMS:** UCI SMS Spam Collection plus a smishing dataset (Mendeley or Kaggle). Add 200 to 300 hand-written or Gemini-generated Hindi, Hinglish and financial-scam examples, reviewed by a human. Mark synthetic data clearly in the README.
- **Brand list:** top 100 global brands plus major banks and payment apps, with their official domains.

### 7.2 Models

1. **URL model.** Features: length, digit and special-character ratios, subdomain count, has IP, has `@`, punycode, TLD risk, entropy, keywords (`login`, `verify`, `kyc`, `secure`), HTTPS flag, brand edit distance. Train XGBoost or LightGBM and calibrate probabilities (isotonic).
2. **Text model.** TF-IDF (word and char n-grams) plus Logistic Regression or LinearSVC as the baseline. Optionally fine-tune a small multilingual transformer such as `distilbert-base-multilingual-cased` if GPU time allows. Keep the baseline as the fallback.
3. **Fusion model.** Logistic regression stacking over: url\_prob, text\_prob, log domain age, ssl\_valid, safe\_browsing\_hit, brand\_mismatch, redirect\_count, blocklist\_hit. Output is the calibrated risk score.

### 7.3 Explainability

- URL model: SHAP top-3 features converted to readable signals.
- Text model: top-weighted n-grams mapped to character offsets for `highlights`.

### 7.4 Evaluation

- Report precision, recall, F1, ROC-AUC, PR-AUC and the confusion matrix on a held-out, domain-disjoint test set.
- **Fraud detection rate** is recall on the phishing class. Also report false-positive rate, and show metrics at two operating thresholds: *high-recall* (default for Dangerous) and *balanced*.
- Run an **adversarial check**: 50 hand-crafted evasive samples (homoglyphs, shortened links, obfuscated words) and report how many are caught.
- Export everything to `backend/app/ml/metrics.json`, which powers the in-app Metrics screen.

## 8. LangGraph Deep Scan agent

**State:** url, scan\_id, evidence list, redirect\_chain, whois, ssl, page\_summary, brand\_guess, blocklist\_hit, risk\_score, report.

**Tools (each with timeouts and strict input validation):**

- `unshorten_and_trace(url)`: follows redirects (max 8 hops), no JS execution.
- `whois_lookup(domain)`: registration age and registrar.
- `ssl_inspect(domain)`: issuer, certificate age, mismatch.
- `fetch_page_static(url)`: static HTML only, 1 MB size limit. Parses forms, password inputs, form action domain, title, logo alt text, external-script domains.
- `brand_match(domain, page_text)`: does the page claim a brand that the domain does not own?
- `blocklist_lookup(domain)`: Firestore.
- `safe_browsing(url)`: Google Safe Browsing API.

**Graph:** plan, then tools in parallel, then synthesize, then decide. The decide node can loop once for another tool if evidence is contradictory (for example valid SSL but a very young domain plus a password form). The final node calls Gemini with all the evidence and returns a structured report matching the unified schema, plus a timeline of steps.

**Streaming:** emit one SSE event per node, such as step: Tracing redirects, status: done, detail: 3 hops. The Flutter UI renders this as a live checklist, which makes a strong demo moment.

**Safety rules for the fetcher (mandatory):**

- Block SSRF: resolve DNS first and refuse private, loopback and link-local IP ranges and any non-http(s) scheme.
- Never execute page JavaScript or download files. Enforce a 5-second timeout and a size cap.
- Never submit forms or send credentials anywhere.

## 9. Gemini usage

Use structured output (JSON schema) for every call. Redact PII first in `redact.py`: mask phone numbers, account and card numbers, OTPs and emails before anything leaves the backend.

- **Explain prompt:** input is the redacted message or URL plus model signals. Output is category, explanation, advice list and highlights, in the user's language. Instruct: be concise, specific and non-alarmist, and cite concrete red flags.
- **Voice:** send audio to Gemini to get a transcript plus a vishing analysis. Output includes the transcript, intents (otp\_request, remote\_access\_request, impersonating\_authority, urgency, payment\_demand), risk and explanation. Run the transcript through the text model as a second opinion.
- **Vision (screenshot):** extract text, links and the claimed brand, then feed them into the text and link pipeline.
- **Fallback:** if Gemini fails or times out (3 seconds), return the ML-only verdict with template-based reasons. The app must never hang on the LLM.
- Cache explanations by input hash to save quota during the demo.

## 10. Phased build plan

### Phase 0: Setup

- Create the monorepo, FastAPI skeleton with `/health`, Flutter project, Firebase project (anonymous Auth, Firestore, FCM), Cloudinary account, Gemini key, `.env.example`.
- **Accept:** `/health` returns 200 from the phone (same network or via a tunnel such as ngrok, or Cloud Run), and the app signs in anonymously.

### Phase 1: Detection engine (backend plus ML)

1. Download datasets, write feature extractors with unit tests.
2. Train URL and text models, save artifacts, write `metrics.json`.
3. Implement `domain_intel`, `brand_check`, `safe_browsing`, `blocklist`, `fusion`.
4. Implement `/analyze/link` and `/analyze/text` with Gemini explanation and fallback.

- **Accept:** 20 known phishing and 20 known-safe URLs behave correctly. The response matches the schema. The notebook shows precision, recall and F1.

### Phase 2: Core mobile flow

1. Screens: Home (paste link or text, recent scans), Result (verdict ring, score, signals, highlighted text, advice), History.
2. Dio API client, Riverpod state management, error and loading states, dark mode.
3. Report as phishing button.

- **Accept:** paste a phishing URL, get a Dangerous result with reasons in under 3 seconds (cached) and under 6 seconds (cold).

### Phase 3: Interception and SMS

1. Android intent filters for `http` and `https` VIEW so the app can be chosen as a link handler. Add a share target for text and URLs. Also check the clipboard on app open.
2. **Warning Gate screen:** full-screen, red, shows the destination domain, reasons, and three actions: Block and report, Go back, Proceed anyway (behind a confirm). If the link is safe, auto-forward to the browser via `url_launcher`.
3. **SMS:** request RECEIVE\_SMS and READ\_SMS with a clear permission rationale, use a background receiver (platform channel or an SMS plugin), analyse each message, and fire a local notification when it is Suspicious or Dangerous. Extract links and run them through the link pipeline.

- **Accept:** tapping a phishing link from another app opens the Warning Gate before any browser opens. An incoming test SMS with a phishing link triggers a notification.
- **Note:** if background SMS reading is blocked on the demo device, provide an in-app Scan my inbox fallback that reads recent messages on demand.

### Phase 4: Voice

1. In-app recorder (`record` package) and a file picker for existing recordings. Upload to Cloudinary and send the URL or bytes to `/analyze/voice`.
2. The result screen shows the transcript with highlighted red-flag phrases, detected intents as chips, and the verdict.
3. Be honest in the UI: it analyses recorded calls and voicemails. Do not claim real-time interception.

- **Accept:** a scripted fake-bank-officer call recording (record one yourselves) is flagged Dangerous with OTP and urgency intents.

### Phase 5: Differentiators (build in this order, each independently shippable)

1. **Deep Scan agent** (section 8) with the live progress UI.
2. **Brand impersonation badge** on results (for example, Pretending to be: HDFC Bank).
3. **QR scanner** (`mobile_scanner`).
4. **Screenshot analysis** (Cloudinary upload plus Gemini vision).
5. **Transaction Guard** mock payment flow with interstitial and cooling-off timer.
6. **Community feed and blocklist promotion.**
7. **Guardian Alerts** via FCM (Cloud Function or backend trigger).
8. **Hindi and Hinglish UI strings** (`flutter_localizations`) and multilingual explanations.

- **Accept (per item):** works end to end on a device and is covered by at least one test or a recorded demo clip.

### Phase 6: Polish, metrics, demo

1. Metrics screen reading `/metrics` (confusion matrix heatmap, PR curve).
2. Onboarding (3 screens), permission explainer, app icon, splash.
3. Deploy the backend (Cloud Run or Render) with a stable URL. Pre-warm models.
4. Record a 2-minute backup demo video. Prepare 10 canned test inputs.
5. Write the final README: problem, architecture diagram, setup, metrics, limitations, future work.

- **Accept:** a fresh install on a clean device completes the full demo script (section 12) without the dev machine.

## 11. Testing checklist

- Unit tests: feature extractors, fusion, SSRF guard, redaction.
- API tests with FastAPI `TestClient` for each endpoint, including the Gemini-down fallback.
- A `tests/fixtures/` set of labelled URLs, SMS and one audio file for regression.
- Manual device matrix: Android 12 or higher physical device, slow network, airplane mode (graceful error), permission-denied paths.
- Privacy check: confirm no raw OTPs, card numbers or full SMS bodies reach Gemini or Firestore by default.

## 12. Demo script (3 to 4 minutes)

1. **Problem hook** (15 seconds): a realistic fake bank KYC SMS arrives.
2. **SMS auto-flag:** a notification appears. Open it and show highlighted phrases and the explanation.
3. **Tap the link:** the Warning Gate appears *before* the browser. Show the reasons, then press Block and report.
4. **Deep Scan:** run it on a borderline link and show the live agent checklist (redirects, domain age, brand mismatch, login form).
5. **Voice:** play the recorded vishing call and show transcript, intents and the Dangerous verdict.
6. **QR:** scan a malicious QR printed on paper.
7. **Transaction Guard:** start a payment right after a risky link and show the cooling-off interstitial plus the guardian notification on a second phone.
8. **Metrics:** show precision, recall, F1 and fraud detection rate, and mention the adversarial test.
9. **Close:** community blocklist growing in real time, then the roadmap (on-device model, bank API integration).

## 13. Engineering conventions for the agent

- **Backend:** Python 3.11, Pydantic v2 schemas, async endpoints, `ruff` and `black`, type hints everywhere, structured logging, no print statements.
- **Flutter:** Riverpod, feature-first folders, immutable models, no business logic in widgets.
- **Config:** all thresholds (0.25, 0.75, K reports, timeouts) live in `config.py` or a constants file, not scattered.
- **Commits:** small, one feature per commit, format `feat(scope): summary`.
- **Errors:** every network call has a timeout and a user-friendly failure state. Never show raw stack traces.
- **Ethics and safety:** this is a defensive tool. Do not build features that send crafted phishing content to third parties or interact with suspect sites beyond the safe static fetch described in section 8.

## 14. Risks and cut list

| Risk | Mitigation |
| --- | --- |
| SMS permissions blocked on the demo phone | In-app inbox scan and share-to-app fallback |
| Gemini latency or quota | Caching, 3-second timeout, ML-only fallback |
| Model overfits to dataset quirks | Domain-disjoint split, adversarial set, honest reporting |
| Link interception differs across Android versions | Test on the demo device early (Phase 3), keep the share-sheet flow as backup |
| Running out of time | Cut in this order: Live Call Shield, on-device TFLite, Scam Simulator, admin dashboard, Guardian Alerts, Hindi UI. **Never cut** Tier 1, Deep Scan, or the metrics screen |

## 15. Definition of done

- All Tier 1 features work on a physical phone against the deployed backend.
- At least four Tier 2 features are demoed end to end.
- The metrics screen and notebook show precision, recall, F1 and fraud detection rate.
- README, architecture diagram, `.env.example` and demo video are complete.
