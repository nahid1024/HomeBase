# Google Drive Sync Setup Guide

HomeBase syncs your routines, to-dos, Pomodoro sessions, expenses, workouts, and cross-device preferences to a private `homebase-sync.json` file inside Google Drive's hidden **App Data folder** (`drive.appdata` scope).

Because Google Drive API requires your own OAuth 2.0 Client IDs, follow these steps once to enable Google Drive sign-in on Android and macOS.

---

## 1. Create / Configure a Google Cloud Project
1. Go to [Google Cloud Console](https://console.cloud.google.com/).
2. Create a new project (e.g. **HomeBase**) or select an existing one.
3. Navigate to **APIs & Services → Library**, search for **Google Drive API**, and click **Enable**.
4. Navigate to **APIs & Services → OAuth consent screen**:
   - Choose **External** (or **Internal** if using Google Workspace) and fill in App name (**HomeBase**) and support email.
   - Under **Scopes**, click **Add or Remove Scopes** and add:
     `https://www.googleapis.com/auth/drive.appdata`
   - Under **Test users** (while in Testing mode), add the Google account(s) you will sign in with.

---

## 2. Create OAuth 2.0 Client IDs
Navigate to **APIs & Services → Credentials → Create Credentials → OAuth client ID**:

### A. Web Application Client (used as `GOOGLE_SERVER_CLIENT_ID` on Android)
1. Application type: **Web application**
2. Name: `HomeBase Web Client`
3. Copy the generated **Client ID** (`...apps.googleusercontent.com`).

### B. Android Client
1. Application type: **Android**
2. Package name: `com.homebase.homebase`
3. SHA-1 certificate fingerprint:
   ```bash
   keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android | grep SHA1
   ```
   *(For release builds, also add your release keystore SHA-1.)*

### C. macOS Client (created as an **iOS** client type in Google Cloud)
1. Application type: **iOS** *(GoogleSignIn on macOS uses the iOS OAuth client type)*
2. Bundle ID: `com.homebase.homebase`
3. Copy the generated **Client ID** (`<CLIENT_ID_PREFIX>.apps.googleusercontent.com`).
4. Note the **Reversed Client ID**: `com.googleusercontent.apps.<CLIENT_ID_PREFIX>`.

---

## 3. Configure Local Untracked Files

### Local Dart Defines (`config/google_drive.local.json`)
Copy `config/google_drive.example.json` to `config/google_drive.local.json` (git-ignored):
```json
{
  "GOOGLE_SERVER_CLIENT_ID": "YOUR_WEB_CLIENT_ID.apps.googleusercontent.com",
  "GOOGLE_MACOS_CLIENT_ID": "YOUR_MACOS_CLIENT_ID.apps.googleusercontent.com"
}
```

### macOS Native Config (`macos/Runner/Configs/GoogleSignIn.local.xcconfig`)
Create `macos/Runner/Configs/GoogleSignIn.local.xcconfig` (git-ignored):
```xcconfig
GOOGLE_MACOS_CLIENT_ID = YOUR_MACOS_CLIENT_ID.apps.googleusercontent.com
GOOGLE_MACOS_REVERSED_CLIENT_ID = com.googleusercontent.apps.YOUR_MACOS_CLIENT_ID_PREFIX
```

---

## 4. Run or Build With Local Config

### macOS
```bash
flutter run -d macos --dart-define-from-file=config/google_drive.local.json
# or Release build:
flutter build macos --release --dart-define-from-file=config/google_drive.local.json
```

### Android
```bash
flutter run -d android --dart-define-from-file=config/google_drive.local.json
# or APK build:
flutter build apk --release --dart-define-from-file=config/google_drive.local.json
```
