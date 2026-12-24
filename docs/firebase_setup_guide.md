# PhishGuard: Firebase Setup Guide 🔥

This guide provides a step-by-step procedure to configure **Firebase Anonymous Auth**, **Cloud Firestore**, **Firebase Cloud Messaging (FCM)**, and the **Firebase Admin SDK** for both the FastAPI backend and the Flutter mobile app, matching the exact specifications in [PLAN.md](../PLAN.md).

---

## 📋 Overview of What We Are Setting Up

1. **Firebase Project**: `phishguard-poc` (or your chosen project ID)
2. **Authentication**: Anonymous Authentication (zero-friction user identification)
3. **Firestore Database**: Real-time stores for scans, reports, community blocklist, and guardian alerts
4. **Firestore Security Rules**: Strict client-side isolation with Admin SDK backend promotion
5. **Firebase Admin SDK (Python)**: Service account key for backend operations
6. **Flutter Client (Android/iOS)**: `google-services.json` and FlutterFire integration
7. **Cloud Messaging (FCM)**: Push alerts for nominated guardians

---

## 🛠️ Step 1: Create a Project in Firebase Console

1. Navigate to the [Firebase Console](https://console.firebase.google.com/).
2. Click **Add project** (or **Create a project**).
3. Project Name: `PhishGuard` (e.g. `phishguard-poc`).
4. **Google Analytics**: Enable or Disable (optional for demo/PoC) $\rightarrow$ Click **Create project**.
5. Wait for the project creation to complete, then click **Continue**.

---

## 🔑 Step 2: Enable Anonymous Authentication

Per Section 5 of [PLAN.md](../PLAN.md), clients authenticate anonymously to provide a unique `uid` without requiring personal information (phone/email):

1. In the left navigation menu, go to **Build** $\rightarrow$ **Authentication**.
2. Click **Get Started**.
3. Under the **Sign-in method** tab, scroll to **Additional providers**.
4. Click on **Anonymous** $\rightarrow$ Toggle **Enable** $\rightarrow$ Click **Save**.

---

## 🗄️ Step 3: Create Firestore Database & Apply Security Rules

### 3.1 Initialize Firestore
1. In the left navigation menu, go to **Build** $\rightarrow$ **Firestore Database**.
2. Click **Create database**.
3. Select database location (e.g., `asia-south1` (Mumbai) or your closest region) $\rightarrow$ Click **Next**.
4. Choose **Start in production mode** $\rightarrow$ Click **Create**.

### 3.2 Apply Firestore Security Rules
According to Section 6 of [PLAN.md](../PLAN.md):
- Users read and write only their own records (`users/{uid}` and `scans/{scan_id}`).
- The `blocklist` is read-only to clients (writes go through the backend Admin SDK).
- Reports can be submitted by authenticated users.

Go to the **Rules** tab in Firestore and paste the following rules:

```javascript
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    
    // User profile: only readable and writable by the user themselves
    match /users/{uid} {
      allow read, write: if request.auth != null && request.auth.uid == uid;
    }
    
    // Scans: users can read and write only their own scans
    match /scans/{scan_id} {
      allow read, create: if request.auth != null && request.resource.data.uid == request.auth.uid;
      allow update, delete: if request.auth != null && resource.data.uid == request.auth.uid;
    }
    
    // Reports: authenticated users can submit threat reports
    match /reports/{report_id} {
      allow create: if request.auth != null && request.resource.data.uid == request.auth.uid;
      allow read: if request.auth != null;
    }
    
    // Blocklist: READ-ONLY to clients. Writes must go through FastAPI Backend (Admin SDK)
    match /blocklist/{domain_hash} {
      allow read: if true;
      allow write: if false; 
    }
    
    // Guardian Alerts: Wards and Guardians can read their alerts
    match /guardians/{uid}/alerts/{alert_id} {
      allow read, update: if request.auth != null && request.auth.uid == uid;
      allow create: if request.auth != null;
    }
  }
}
```
Click **Publish**.

---

## 🐍 Step 4: Configure Backend (FastAPI Firebase Admin SDK)

The backend needs service account credentials to promote domains to the blocklist and verify client auth tokens.

### 4.1 Generate Private Key File
1. In Firebase Console, click the **Settings Gear** (top left next to Project Overview) $\rightarrow$ **Project settings**.
2. Select the **Service accounts** tab.
3. Click **Generate new private key** $\rightarrow$ Click **Generate key**.
4. A JSON file will be downloaded (e.g., `phishguard-poc-firebase-adminsdk-xxxxx.json`).

### 4.2 Save and Link in Backend
1. Rename the downloaded file to `firebase-service-account.json`.
2. Move it to your local backend config directory:
   ```
   backend/firebase-service-account.json
   ```
   *(Note: This file is already excluded in `.gitignore` so it will never be committed).*
3. Update your local [`.env`](../.env):
   ```env
   FIREBASE_PROJECT_ID=phishguard-poc
   FIREBASE_CREDENTIALS_PATH=backend/firebase-service-account.json
   ```

---

## 📱 Step 5: Configure the Flutter Mobile App (Android)

### 5.1 Register Android App
1. In Firebase Console $\rightarrow$ **Project settings** $\rightarrow$ Under **General**, scroll down to **Your apps**.
2. Click the **Android** icon.
3. **Android package name**: `com.phishguard.phishguard`  
   *(Matches the `applicationId` in `app/android/app/build.gradle`)*
4. **App nickname**: `PhishGuard Mobile`
5. **Debug signing certificate SHA-1** (Optional for Anonymous Auth, recommended):
   Run in powershell to get SHA-1 if needed:
   ```powershell
   keytool -list -v -keystore $env:USERPROFILE\.android\debug.keystore -alias androiddebugkey -storepass android -keypass android
   ```
6. Click **Register app**.

### 5.2 Download and Place `google-services.json`
1. Download `google-services.json`.
2. Move it directly into your Flutter app's android directory:
   ```
   app/android/app/google-services.json
   ```

### 5.3 Verify Gradle Setup
Ensure the Google Services Gradle plugin is configured:

1. **Root Gradle** (`app/android/build.gradle` or `app/android/settings.gradle`):
   Check that Google's Maven repository is present:
   ```groovy
   repositories {
       google()
       mavenCentral()
   }
   ```
2. **App Gradle** (`app/android/app/build.gradle`):
   ```groovy
   plugins {
       id "com.android.application"
       id "kotlin-android"
       id "dev.flutter.flutter-gradle-plugin"
       id "com.google.gms.google-services" // Add this line
   }
   ```

---

## 📲 Step 6: Enable Cloud Messaging (FCM for Guardian Alerts)

For Guardian Alerts (see [PLAN.md](../PLAN.md)):

1. In Firebase Console $\rightarrow$ **Project settings** $\rightarrow$ **Cloud Messaging** tab.
2. Under **Firebase Cloud Messaging API (V1)**, ensure it is **Enabled**. (If disabled, click the three dots $\rightarrow$ **Manage API in Google Cloud Console** $\rightarrow$ Click **Enable**).
3. The backend uses the service account key configured in Step 4 to dispatch FCM push notifications to nominated guardians when high-risk links are opened.

---

## 🧪 Step 7: Verification Checklist

| Step | How to Verify | Expected Result |
|---|---|---|
| **1. Anonymous Auth** | Run Flutter app or test curl | Anonymous session created with UID in Firebase Auth table |
| **2. Firestore Rules** | Inspect Rules Simulator in Firebase | Client can read own `scans/{scan_id}`, client cannot write to `blocklist/{hash}` |
| **3. Backend Admin** | Start FastAPI backend: `python -m uvicorn backend.app.main:app` | Logs indicate `Firebase Admin SDK initialized successfully` (or fallback to local cache if offline) |
| **4. Blocklist Sync** | Submit a report via `/v1/report` | Domain report count increments in Firestore |
