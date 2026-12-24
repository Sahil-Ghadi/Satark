> Historical baseline: this audit describes the pre-consolidation build. See [Satark implementation](satark_implementation.md) for current fixes and validation.

# Satark / PhishGuard feature audit — 24 December 2026

The main web flow works in automated checks, but several native app features are incomplete or give stronger assurances than their evidence supports. Fix the trust and integration problems before adding more detection modes.

## What was actually checked

- Read the Flutter feature screens, API client, provider state, Android activity/manifest, backend routers, analysis helpers, Deep Scan tools, web client, and service worker.
- Flutter static analysis: **no issues**.
- Existing Flutter tests: **2 passed** (home smoke test and QR permission/manual-input rendering).
- Backend suite in the global Python environment: **39 passed, 1 failed**; expanding the failing fixture revealed **20/20 legitimate URL fixtures were flagged**.
- Created `backend/.venv` and installed the exact versions in `backend/requirements.txt`. Rerun: **40 passed**. The expanded URL fixture check then classified **20/20 legitimate URLs as safe and flagged 20/20 scam-shaped fixtures**. External network results were mocked for this deterministic check; it is not a real-world accuracy measurement.
- Additional checks: 5 message samples × 3 language choices × 2 API paths, QR/UPI dispatch, voice transcript cases, invalid input, reporting, transaction guard, and Deep Scan with failed external checks. Structured observations are in [feature_audit_results.json](feature_audit_results.json).
- Two temporary Flutter characterization tests reproduced invalid-payment clearance and an exception on a valid percent-encoded payment name. These confirm bugs; their passing status does not mean the behavior is correct.
- Redmi Note 8 Pro: app running, USB reverse active, synthetic Android share intent reached the analysis API and displayed an assessment report. A benign meeting reminder was labeled suspicious.
- Live cloud checks: configured Gemini model returned HTTP 200; the actual Copilot endpoint returned HTTP 200 with a response, a voice-verdict text object, and `model_used=gemini-3.5-flash-lite` in about 5.4 seconds. No speech playback was requested.
- A live `https://example.com` link check returned HTTP 200 in 13.1 seconds, but its TLS inspection could not validate the local certificate chain (`unable to get local issuer certificate`). The API still returned `safe` at risk 0.1087. Treat this as a completed classifier response with unavailable TLS verification, not a verified destination. Configure the machine's trusted certificate roots; do not disable certificate validation.

The local backend has been restarted from the pinned environment. Its URL models load without the earlier dependency-version warnings. No application behavior fixes were applied as part of this audit.

## Feature coverage

| Feature | Assessment | Evidence / remaining gap |
|---|---|---|
| Link analysis | Works with pinned dependencies in fixture tests | All 40 URL fixtures behaved as expected. Malformed URL input still returns HTTP 500. Live fetching depends on network availability. |
| Paste/share text analysis | Working transport, detection problems | Synthetic phone share reached a result. Native text endpoint flags the bundled benign bank sample and an ordinary meeting reminder. |
| Hindi/Marathi/English message checker | Strongest existing flow | Web `/v1/check` correctly separates bundled benign and scam samples, with evidence, redaction, and uncertainty tests passing. Flutter uses `/v1/analyze/text` instead. |
| SMS inbox | Partially implemented | Native permission/inbox code exists; no private inbox content was used for testing. Permission callback uses a fixed 600 ms delay rather than a completed permission result. |
| Incoming SMS monitoring | Foreground only | Receiver is registered in `onResume` and unregistered in `onPause`; the SMS screen's listener is removed when that screen is disposed. It does not provide the advertised always-on background protection. |
| QR scanner | Partial | Existing widget test covers permission-denied/manual-input rendering. Camera decoding was not physically tested. UPI QR data goes through generic link/text classification instead of Payment Guard. |
| Payment Guard | Incorrect assurances | Arbitrary text can be labeled `CLEARED PAYMENT LINK`. A valid `%25` display name throws during double decoding. Screen does not call backend guard. |
| Voice transcript analysis | Responds, but false positives | English digital-arrest fixture detected. A benign card-dispatch message saying the bank never asks for PIN/password/OTP was also labeled dangerous at risk 0.88. Rules ignore negation/context. |
| Live microphone / call monitoring | Not verified on hardware; misleading error state | Code can display recording/mic-active wording and start its timer when speech recognition is unavailable. It uses microphone speech recognition, not direct call-audio interception. |
| Uploaded call recording | Error contracts work; real transcription unverified | Missing/empty audio rejected; unavailable transcription returns 503. No real recording was provided. Successful live text generation does not validate audio transcription. |
| AI Copilot | Live path works; fallback unsafe | Actual endpoint returned a cloud-backed response. Local fallback fabricates a bank OTP message when asked about the latest SMS without any SMS context. |
| Read aloud | Contract tested, audible result unverified | Existing backend test mocks the speech provider. Flutter TTS language/fallback code reviewed. Speaker output and installed Hindi voices were not audibly tested. |
| Deep Scan | Critical correctness and UI integration problems | Failure simulation produced a `safe` / `Legitimate` report at fixed 0.98 confidence. Flutter reads the wrong response shape and buffers the stream. |
| Family handoff | Web lifecycle works; native integration partial | Create → viewed → acknowledged → revoked tests pass. Native SMS sharing previews a redacted summary, but does not use the web acknowledgment/revocation workflow. No SMS was sent. |
| Report / blocklist | Reporting succeeds; blocking incomplete | Report is appended to an in-memory list. No scan-to-domain association or actual block is added by Report. Blocklist also lives in process memory. |
| Warning gate / link interception | Partial | Warning screens exist. Android declares VIEW filters but the activity only handles SEND, so incoming web links are not fed into the scanner. |
| History / statistics | Session only, misleading number | Provider history is memory-only. `98.4% AI Defense Active` is hardcoded. “Threats blocked” counts suspicious/dangerous results rather than observed blocked actions. |
| Backend settings | Session only, inconsistent clients | URL is not persisted or validated. Embedded Copilot constructs its own API client, so changing the provider client's URL does not update it. Wi-Fi shortcut is a hardcoded address. |
| Web app / PWA | Routes and share contracts pass | App, manifest, icon, service worker and escaped share-target prefill tests pass. Service worker caches shell, not API decisions. Actual offline browser installation was not exercised. |

## Findings to fix first

### 1. Deep Scan treats unavailable evidence as proof of safety — highest priority

`backend/app/agent/tools.py:39` substitutes 365 days when registration age is unknown. `backend/app/agent/graph.py:79` reports that as established age. A failed page fetch is rendered as no credential forms found. The final branch at `graph.py:221` can claim authenticity despite unavailable checks, with fixed confidence 0.98.

Controlled reproduction: redirects return only the original URL, RDAP unavailable, TLS times out, page fetch fails, no brand/blocklist match. Result: `safe`, risk 0.2, explanation claiming SSL and authenticity were confirmed.

Use explicit per-check states (`completed`, `unavailable`, `failed`) and an overall `could_not_verify` outcome when required checks did not complete. Missing evidence must not contribute reassuring findings.

The native modal has a separate contract bug: backend puts verdict/evidence inside `final_report`, but `app/lib/features/scan/presentation/widgets/deep_scan_modal.dart:57` reads top-level `verdict` and `evidence`. It therefore builds UNKNOWN/zero/empty results from synthesis events. `ResponseType.plain` also buffers the whole response instead of showing real-time progress. Read streamed SSE chunks and the nested report, and gate Deep Scan on a real URL rather than sending an entire pasted SMS as `res.target`.

### 2. Missing SMS context is replaced with an invented message

`backend/app/agent/copilot.py:426` supplies a hardcoded SBI OTP and sender when no message exists. With cloud AI disabled, `/v1/copilot/chat` with only `Is my last SMS safe?` returns “I inspected your recent SMS” and declares the synthetic message safe.

Return a request to select/paste a message. Synthetic examples must be explicit user-selected examples, never device context fallbacks.

### 3. Payment and QR analysis need one validated parser

`app/lib/features/guard/presentation/transaction_guard_screen.dart:68` accepts arbitrary schemes/input and initializes low risk without requiring a valid UPI payment. The string `hello` renders `CLEARED PAYMENT LINK`. At lines 93–94, `queryParameters` has already decoded the value, so decoding again makes a legitimate `pn=Discount%25` throw.

QR dispatch uses the presence of a dot as part of URL detection. Changing a payment amount from `50` to `50.00` sends the same UPI payment through different analysis paths and changes its verdict. Neither QR route integrates the payment screen's scam checks.

The backend guard accepts empty recipients/negative amounts and grants `allowed=true`; any nonempty `recent_scan_ids` list triggers a pause, even `not-a-real-scan`. No scan lookup or actual transaction correlation is performed. Reject invalid data, resolve real scan IDs, and describe the feature as advice unless an actual payment integration enforces it.

### 4. Native text/voice verdicts need benign and negation coverage

The bundled benign bank message is `no_red_flags` on `/v1/check` but `suspicious` on native `/v1/analyze/text`, even with exact dependencies. The benign voice example “We never ask for your PIN, password or OTP over call” is classified dangerous at 0.88.

Unify mobile with the grounded message checker where possible. Expand evaluation with benign bank alerts, anti-fraud disclaimers, short ordinary messages, Hindi/Marathi negation, and uncertainty cases. Do not infer real-world accuracy from the small development split's perfect metrics.

### 5. “Block & Report” does not block

`backend/app/routers/report.py:8` stores reports only in a list; line 23 notes missing scan/domain mapping. The native result screen also claims `Report logged locally` after a failed network submission, without implementing local storage. Some report controls can repeatedly submit after reporting.

Persist reports and scan associations, implement a local block choice separately from community moderation, and show distinct queued/submitted/blocked states backed by real events.

### 6. Protection coverage is overstated

`app/android/app/src/main/kotlin/com/phishguard/phishguard/MainActivity.kt:62` only handles SEND, despite declared VIEW filters. Incoming links can therefore reach the app without being inspected. SMS receivers/listeners operate only while the relevant activity/screen is active. Native dashboard “blocked” and “active” claims do not reflect measured protection.

Implement and test incoming link routing, document the exact supported monitoring scope, and use Android-supported background processing plus explicit user consent where appropriate. Android distinguishes activity-bound receivers from manifest receivers that can receive events outside the current activity ([official broadcast guidance](https://developer.android.com/develop/background-work/background-tasks/broadcasts)).

### 7. Validation, persistence and localization need completion

- Malformed `https://[example.invalid` returns HTTP 500 instead of a validation error. Non-HTTP inputs are accepted by the link endpoint.
- Web refuses overlong messages with 413, while native text analysis silently truncates to 4,000 characters and returns an apparently complete result.
- History/settings/family phone preference are not persisted. `clearCurrent()` cannot clear the nullable result because `copyWith` replaces null with the old value.
- Home supports EN/HI only, defaults to English, and leaves most UI labels English. Marathi web support is not available consistently across native screens; subscreens do not share the home language setting.
- Metrics default missing values to 1.0. The dashboard's 98.4% value has no live source. Replace missing values with “unavailable.”
- The installed debug APK is approximately 712 MiB. Its largest entries include `libflutter.so` (384 MiB), the Vulkan validation layer (264 MiB), and the Dart kernel (120 MiB), before ZIP compression. Android configuration retains symbols for every native library and disables symbol-stripping tasks; release builds also use debug signing. Measure a properly configured release build separately before distribution. No release-size or release-startup claim was verified in this audit.

## Better feature priorities

1. **One simple multilingual check flow.** Share/paste → one plain-language recommendation → quoted evidence → clearly listed unavailable checks → next action. Reuse the web checker's grounded contract across mobile. Add a large-text Hindi/Marathi-first mode and persistent language choice.
2. **UPI payment preview shared by QR and pasted links.** Display recipient VPA, amount, currency, and whether the link initiates payment; show “recipient identity not verified” unless genuinely verified. Flag a request to enter a PIN to receive money. This matches [NPCI's fraud-awareness guidance](https://www.npci.org.in/fraud-awareness).
3. **Screenshot scanning with a review step.** Accept WhatsApp/SMS screenshots, extract text on-device, let users correct OCR, then run the same analysis. Clearly distinguish OCR extraction from verified evidence. This addresses messages people cannot easily copy.
4. **Native family review requests.** Reuse existing expiring summary links, acknowledgment status and revocation. Add a chosen trusted contact and a visible “family has replied” state. Keep forwarding deliberate and avoid silently sending raw inbox content.
5. **Private, persistent case history.** Store redacted results locally with search, deletion, retention controls, and an evidence export. Persist queued reports and show when they actually reach the server.
6. **Connection and capability status.** Separate backend connected, local rules available, cloud explanation available, live URL checks available, SMS permission granted, and microphone available. Replace unconditional “AI Defense Active” claims.
7. **After-incident guidance.** Offer different next steps for “clicked a link,” “shared an OTP,” and “sent money,” with links to verified official reporting channels and an export of relevant evidence. It should not claim a report was filed unless the user completed that action.

Suggested order: fix findings 1–5, unify native/web analysis, then add screenshot scanning and native family acknowledgments. Persistent history and capability indicators should accompany those changes.

## Limits

This was a functional/code audit, not a penetration test or a claim that every hardware interaction works. No real SMS was sent, no payment was initiated, no real call was recorded, and no private inbox was used as test data. Physical QR capture, sustained microphone recognition, actual audio-file transcription, audible TTS, offline PWA installation, and background behavior across Android versions still need dedicated device tests. Railway configuration was read, but no deployed Railway service was supplied or validated.
