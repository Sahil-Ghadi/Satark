# Satark and Firebase

Firebase is not required for the current Satark app. Family handoffs, reports, and scan metadata use SQLite on the API server. Phone settings and redacted history use secure device storage. Incoming SMS reminders use local Android notifications.

The previous Firebase/Firestore/FCM guide described planned prototype features that are not implemented. Following it would not enable anonymous authentication, guardian push alerts, or a verified community ban system in this app.

The Android Google Services plugin is optional and activates only when a local `google-services.json` exists. Keep any service credentials outside Git. Use [USB setup](android_usb.md) for the working configuration, and persist the backend data directory for deployment.
