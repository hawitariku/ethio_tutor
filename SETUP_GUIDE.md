# Ethio Tutor - Setup Guide

Complete guide to set up and run the Amharic & Oromo language learning app.

## Project Structure

```
ethio_tutor/
├── lib/
│   ├── main.dart          # Main UI and app entry point
│   └── ai_service.dart    # Addis AI API integration
├── android/
│   └── app/
│       └── src/
│           └── main/
│               └── AndroidManifest.xml
├── pubspec.yaml          # Dependencies and project config
├── README.md             # Project documentation
├── SETUP_GUIDE.md        # This file
├── build_apk.bat         # Windows build script
└── build_apk.sh          # Unix build script
```

## Prerequisites

- Flutter SDK (3.0 or higher)
- Dart SDK (bundled with Flutter)
- Android Studio or VS Code with Flutter plugin
- Android device or emulator for testing

## Installation Steps

### 1. Install Flutter

If you haven't installed Flutter yet:

1. Download from [flutter.dev](https://flutter.dev)
2. Extract to a folder (e.g., `C:\src\flutter`)
3. Add Flutter's bin directory to your PATH environment variable
4. Run `flutter doctor` to verify installation

### 2. Get the Project

Clone or download this repository to your local machine.

### 3. Install Dependencies

Navigate to the project directory and run:

```bash
flutter pub get
```

This will install all the required packages listed in pubspec.yaml.

### 4. Set Up API Key

Secrets are **never bundled** in the app assets. They are injected at build/run
time with `--dart-define` (the compiler strips the value from the artifact). At
runtime the user can override the key from the in-app setup screen, where it is
stored in the platform secure storage (Android Keystore / iOS Keychain).

1. Register at [addisassistant.com](https://addisassistant.com) to get your API key
2. Run or build with your key supplied as an environment define:

```bash
flutter run \
  --dart-define=ADDIS_AI_API_KEY=your_actual_api_key_here \
  --dart-define=BASE_URL=https://api.addisassistant.com/api/v1
```

`BASE_URL` is optional and defaults to `https://api.addisassistant.com/api/v1`.

## Running the Application

### Development Mode

To run the app in development mode:

```bash
flutter run
```

This will launch the app on your connected device or emulator.

### Release Build (APK)

To build a release APK for distribution:

```bash
flutter build apk --release
```

The APK will be created at:
`build/app/outputs/flutter-apk/app-release.apk`

#### Automated Build Scripts

We've provided build scripts for convenience:

**Windows:**
Double-click `build_apk.bat` or run in command prompt:
```cmd
build_apk.bat
```

**Linux/Mac:**
Run in terminal:
```bash
chmod +x build_apk.sh
./build_apk.sh
```

## Key Features Implemented

1. **Language Selection:** Toggle between Amharic and Afaan Oromo
2. **Voice Recording:** Long-press the mic button to record
3. **AI Interaction:** Connects to Addis AI for language tutoring
4. **Text-to-Speech:** Hear AI responses in the selected language
5. **Ethiopian Script Support:** Proper rendering of Ge'ez script using Google Fonts

## Dependencies Overview

- `http`: For API communications with Addis AI
- `record`: For capturing user voice input
- `just_audio`: For playing AI voice responses
- `path_provider`: For handling file paths on device
- `permission_handler`: For requesting necessary permissions
- `flutter_secure_storage`: For storing the API key in the OS-level secure store
- `google_fonts`: For proper Ethiopian script rendering

## Troubleshooting

### Common Issues:

1. **Missing Permissions:** Make sure to grant microphone permission to the app
2. **API Key Errors:** Verify your key is passed via `--dart-define` or entered in the in-app setup screen
3. **Network Issues:** Ensure device has internet connection for API calls
4. **Build Failures:** Run `flutter clean` and `flutter pub get` before rebuilding

### Debugging:

Check the console output when running `flutter run` for detailed error messages.

## API Integration Details

The app connects to Addis AI APIs:

1. **Chat Generation API:** `POST /api/v1/chat_generate`
   - Sends user input and receives AI tutoring response
   - Includes target language parameter

2. **Text-to-Speech API:** `POST /api/v1/audio`
   - Converts AI text response to audio
   - Returns audio file bytes

## Security Notes

- Secrets are injected with `--dart-define` and are never bundled in app assets.
- The runtime API key is stored in the platform secure storage, not in plaintext
  preferences.
- The app handles permissions appropriately for voice recording.
- All API communication happens over HTTPS.

### Urgent: If you previously committed a real API key

- Rotate the exposed Addis AI API key immediately from your Addis AI dashboard.
- Supply the new key via `--dart-define` (or the in-app setup screen) and never
  commit it.

### Android signing (release)

1. Create a Java keystore if you don't have one:

```powershell
keytool -genkey -v -keystore %USERPROFILE%\my-release-key.jks -alias my-key-alias -keyalg RSA -keysize 2048 -validity 10000
```

2. Copy `android/key.properties.template` to `android/key.properties` and fill the values (do NOT commit `android/key.properties`).

3. `android/app/build.gradle.kts` already reads `android/key.properties` and refuses
   to build a **release** artifact without it. `storeFile` is resolved relative
   to `android/app/`, so use `storeFile=upload-keystore.jks` when the keystore
   lives at `android/app/upload-keystore.jks`.

Optional helper: there's a helper script at `scripts/create_keystore.ps1` that runs `keytool` interactively and creates a keystore for you (Windows PowerShell). After running it, update `android/key.properties` from the template.

### CI and pre-commit hooks

- `.github/workflows/ci.yml` runs `flutter analyze --fatal-warnings` and `flutter test --coverage` on PRs, and fails if an env file is committed.
- `.github/workflows/release.yml` builds a signed release App Bundle (AAB) on GitHub Actions. To use it you must add the following repository secrets (Settings → Secrets → Actions):

   - `ADDIS_AI_API_KEY` — your Addis AI API key (string)
   - `BASE_URL` — optional, defaults to https://api.addisassistant.com/api/v1 (string)
   - `ANDROID_KEYSTORE_BASE64` — base64-encoded contents of your keystore file (optional if you don't want to sign)
   - `KEYSTORE_PASSWORD` — keystore password
   - `KEY_PASSWORD` — key password
   - `KEY_ALIAS` — key alias used in the keystore

Steps to create and upload the keystore secret (PowerShell example):

1. Create your keystore locally (or on any machine with Java JDK installed):

```powershell
keytool -genkey -v -keystore C:\path\to\upload-keystore.jks -alias my-key-alias -keyalg RSA -keysize 2048 -validity 10000
```

2. Convert the keystore to base64 (PowerShell):

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes('C:\path\to\upload-keystore.jks')) | Out-File -Encoding ascii keystore.base64.txt
```

3. Copy the contents of `keystore.base64.txt` and paste into the `ANDROID_KEYSTORE_BASE64` secret in GitHub repo settings. Add the other secrets (`KEYSTORE_PASSWORD`, `KEY_PASSWORD`, `KEY_ALIAS`, `ADDIS_AI_API_KEY`, `BASE_URL`) in the Secrets UI.

4. Trigger the release build from the Actions tab (or push a `v*` tag). The workflow decodes the keystore, writes `android/key.properties`, builds an AAB with the key/Base URL injected via `--dart-define`, and uploads it as an artifact you can download.
- A local git hook template is available at `.githooks/pre-commit`. To enable it locally run:

```bash
git config core.hooksPath .githooks
```

This prevents accidental commits of `.env`.

## Next Steps

1. Test the app thoroughly on different devices
2. Optimize for performance if needed
3. Add additional language learning features
4. Implement offline capabilities if required
5. Polish UI/UX based on user feedback