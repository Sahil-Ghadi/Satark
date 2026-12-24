# Satark native consolidation — 24 December 2026

Satark 2.0 combines the former main app and Hindi-first experience into one native Android app. Hindi is the default; Marathi and English are available throughout the core flows. The PWA assets, Flutter web entry point, service worker, web manifest, and browser family page have been removed. API endpoints remain available; `/` returns native API metadata.

## Fixes implemented

| Previous problem | Current behavior |
| --- | --- |
| Conflicting native/web/voice verdict policies | Message, website text, selected SMS, screenshot text, and voice results use the shared grounded message policy. Voice-specific positive evidence can raise risk without inventing a transcript. |
| False positives from incompatible global Python packages | Pinned backend environment and artifact version metadata; incompatible ML dependencies disable model use explicitly. |
| Ordinary reminders and OTP safety notices flagged | Uncertain text-model scores alone do not establish a scam. Hindi/Marathi negations and English bank safety wording have regression coverage. Independent active credential requests remain visible. |
| Deep Scan fabricated target/result or lost nested final report | A valid target is required; streaming UTF-8/SSE parsing handles arbitrary byte boundaries; UI reads `final_report`. Unavailable checks never become a verified-safe result. |
| Invented Copilot SMS context and silent bulk inbox access | No default device message. Selected-message context is required for inbox analysis; bulk inbox payloads are disabled. |
| QR/payment routing depended on decimal formatting | Explicit UPI scheme dispatch and strict recipient/currency/amount validation, single URI decoding, duplicate-field rejection, and exact preview-to-launch comparison. |
| Payment guard trusted invented scan IDs or claimed bank control | Actual recent stored scan IDs are required; pauses are advisory. Recipient identity remains unverified. |
| Report buttons claimed protection without durable action | Known scans produce durable deduplicated reports; offline phone queue and retry are persisted. A storage failure does not claim the queue was saved. Reports do not automatically ban domains. |
| Block button confused local/global protection | Encrypted local host/subdomain blocks are enforced for openings through Satark and can be removed in Settings. |
| Session-only history/settings and misleading accuracy number | Encrypted redacted history/settings, search/delete, retention choices, real counts, and clearly labeled development metrics. |
| SMS permission timing and misleading background protection | Await native permission results. Explicit inbox selection; optional system-received SMS produces only a local review reminder. No forwarding or automatic cloud upload. |
| Ignored VIEW intents and external-open loops | Native HTTP(S), UPI, and family intents are handled; outbound chooser excludes Satark itself. Shared text is prefilled for review rather than automatically analyzed. |
| Browser-only family flow | Native expiring request links/codes, redacted preview, actual viewed/acknowledged state, refresh, and revoke. Revoke secrets travel in a header, excluded from ordinary access-log URLs. |
| Oversized unstripped debug package | ARM64 optimized release packaging and normal native-symbol stripping restored. Latin and Devanagari OCR are bundled; unused optional OCR script classes have narrowly scoped R8 rules. |

## Verification

- **63 backend tests passed** using the pinned virtual environment.
- **14 Flutter tests passed**, covering main Hindi result flow, Marathi larger-text layout on a small screen across all four tabs, payment validation/decoding, denied-camera manual QR entry, persistence, durable report retry/storage failure, and real SSE report rendering.
- **Flutter analyzer: no issues found.**
- **23 live API checks passed** against the running backend. See [machine-readable results](satark_live_qa.json). This includes removed PWA routes, loaded models, benign and scam fixtures, real reports, UPI validation, voice transcript policy, missing-SMS Copilot behavior, real streamed website checks, and family create/view/acknowledge/revoke.
- Live website inspection returned `could_not_verify` when WHOIS/TLS could not complete; the response retained these missing checks instead of treating them as proof of safety.
- Cloud extraction encountered provider HTTP errors/timeouts during checks; local analysis continued with an explicit cloud-unavailable status. Successful uploaded-audio transcription has not been verified with the configured provider.

Phone verification and final APK details are recorded below after installation.

## UI review

| Severity | Location | Before | After | Why |
| --- | --- | --- | --- | --- |
| HIGH | `app/lib/satark/review.dart` | Missing nested final verdict and invented success states | Actual streamed final report, explicit unavailable/loading states, real report status | State feedback: a safety decision must remain understandable after loading ends. |
| MEDIUM | `app/lib/main.dart` | Fragmented prototype styling | Shared cream/green/gold surfaces, consistent controls and 48px+ hit areas | Surface consistency and accessible interaction density. |
| MEDIUM | `app/lib/satark/home.dart` | Separate language experiences | One navigation structure, global language menu, flexible title | Hierarchy and consistency across supported languages. |
| MEDIUM | `app/lib/satark/settings.dart` | Global language changes could leave a stale dropdown selection | Selection rebuilds with the active locale | Persistent static feedback matches the actual state. |

Inspected loading, empty, disabled, error, and active states in code; automated tests cover the core result and streaming states. Browser hover/focus and 10%-speed browser motion inspection are not applicable to this native Android build. TalkBack, physical camera decoding, real microphone recognition, audible TTS output, incoming carrier-SMS delivery, and multiple Android versions remain **Not verified**. This review approves only the inspected UI scope; distribution readiness needs those additional checks.

## Operational limits

- The USB build uses this computer's API through `adb reverse tcp:8000 tcp:8000`. Without that connection, configure a reachable HTTPS backend. Both phones in a family handoff must reach the same backend.
- The app is a risk-assessment aid. It does not verify sender identity, verify UPI ownership, control a bank, prevent all scams, or continuously filter other apps.
- Local blocks apply inside Satark. Android may offer Satark as a link handler; universal interception is not promised.
- Screenshot OCR runs locally; analyzed text and explicitly selected audio are sent for the requested backend analysis. Redaction recognizes common formats and is not a guarantee that arbitrary personal details are removed.
- Current backend data is SQLite. Persist and back up the data directory for a deployed installation. There is no Firebase authentication or guardian push system in the current app.
- Android is the tested platform. iOS and desktop source branding was updated but their builds were not validated on Windows.
- The local release retains the original application ID and existing debug signing key for in-place upgrades. Public distribution requires a private release signing configuration.
- Flutter currently reports a nonfatal future Kotlin-plugin migration warning for `flutter_tts`; the present toolchain builds successfully once release checks pass.

Approve — inspected scope only; unverified hardware and distribution checks are listed above.
