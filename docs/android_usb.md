# Install Satark over USB

Use Flutter 3.50.4 / Dart 3.14.4 or a compatible newer SDK, Android SDK, Java 17+, and a real Android NDK. Enable USB debugging and accept the phone's debugging authorization prompt.

Install the pinned backend environment once:

```powershell
cd backend
uv venv .venv
uv pip install --python .venv/Scripts/python.exe -r requirements.txt
```

Start the API from `backend/`:

```powershell
$env:DEBUG = 'false'
.venv/Scripts/python.exe -m uvicorn app.main:app --host 127.0.0.1 --port 8000
```

Build and install from a second terminal:

```powershell
adb devices -l
adb reverse tcp:8000 tcp:8000
cd app
$env:FLUTTER_LINUX = 'false'
$env:FLUTTER_WINDOWS = 'false'
flutter pub get
flutter build apk --release --target-platform android-arm64 --dart-define=SATARK_API_URL=http://127.0.0.1:8000
adb install -r build/app/outputs/flutter-apk/app-release.apk
adb shell am start -n com.phishguard.phishguard/.MainActivity
```

Add `-s DEVICE_SERIAL` immediately after `adb` if several devices are connected. The launcher label is Satark; the legacy package name preserves upgrade compatibility. This is an optimized local release build using the existing debug signing key.

Keep the API running and USB connected. Repeat `adb reverse tcp:8000 tcp:8000` after reconnecting or rebooting. Settings shows backend reachability and model/cloud configuration. Phone localhost reaches this computer only while the reverse connection exists.

For use without USB, deploy the API with persistent `backend/data` storage and configure a reachable HTTPS origin in Settings. Both family-review devices must use that same backend. Remote cleartext HTTP is rejected. No PWA is served, and family links require Satark.

Test with synthetic messages. Sending a shared message only prefills the review box; analysis requires a user action. Camera, microphone, SMS, and notifications are requested when their features are enabled. No SMS sending permission is used.
