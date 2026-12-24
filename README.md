# Satark · सतर्क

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
