# ET-SmartGlass Mobile (Flutter)

Android mobile application for **ET-SmartGlass** — an affordable AI-assisted smart glasses system for people with visual impairments in Ethiopia (AASTU IETP Group 60).

## Implemented Scope (Phase 3.2)

- **Navigation & Theme (`go_router`, `AppTheme`)**: Accessible dark and high-contrast Material 3 themes with GoRouter routes for Home, Describe, Ask, Read, Settings, and placeholders for Bluetooth/Navigation.
- **Backend Integration (`Dio` + `ApiService`)**:
  - `GET /api/v1/health` (live backend connectivity check on `HomeScreen`)
  - `POST /api/v1/ai/describe` (multipart image upload with `detail_level` (`concise` | `detailed`), `language`, `CancelToken`, cooldown protection, 95s receive timeout)
  - `POST /api/v1/ai/ask` (multipart image + trimmed 1–500 char question, reactive submit button, `CancelToken`, cooldown protection)
  - Standardized error mapping (`400`, `413`, `415`, `429` + `Retry-After`, `500`, `503`, `504`, network/timeouts) preserving `request_id` in debug logs without exposing server internals or API keys.
- **Image Validation (`ImageUtils`)**: Enforces 5 MB maximum upload size and magic-byte detection (`JPEG`, `PNG`, `WebP`) with matching multipart MIME types and filenames before upload or OCR.
- **On-Device OCR (`ReadScreen`)**: Offline text recognition via `google_mlkit_text_recognition`.
  - **Language/Script Limitation:** `google_mlkit_text_recognition` (`0.13.1`) supports Latin, Chinese, Devanagari, Japanese, and Korean scripts on-device. **Amharic / Ethiopic (Ge'ez) script is NOT supported on-device** by this plugin.
- **Local Storage (`DatabaseService`, SQLite)**: Saves local preferences (`tts_speed`, `tts_pitch`, `high_contrast`, `save_history`) and text history (when `save_history` is enabled; no image files or paths persisted).
- **Future Team Integration Ports (`integration_interfaces.dart`)**: Clean abstract interfaces (`CameraImageSource`, `VoiceFeedbackPort`, `VoiceInputPort`, `HardwareStatusPort`) reserved for hardware/BLE, STT/TTS, and GPS/navigation modules owned by Abdurahman Mifta (placeholders kept for Bluetooth and Navigation routes).

## Prerequisites

- **Flutter SDK**: `3.44.7` (or compatible matching `Dart SDK ^3.12.0`), installed at `~/programfiles/flutter`
- **Android SDK** (for building/running on Android emulator or physical device)
- **FastAPI Backend**: Running from `backend/` (defaults to port `8000`)

## Configuration (`--dart-define`)

No API keys (such as Gemini keys) are stored in the Flutter app. Configure backend connectivity at build/run time:

| Target Environment | `--dart-define=API_BASE_URL=...` | Notes |
|---|---|---|
| Android Emulator (default) | `http://10.0.2.2:8000` | Used automatically if omitted |
| Physical Android via USB | `http://127.0.0.1:8000` | Run `adb reverse tcp:8000 tcp:8000` first |
| Physical Android on LAN | `http://<HOST_LAN_IP>:8000` | Host and phone must share the same LAN |
| Production / Staging | `https://<YOUR_BACKEND_DOMAIN>` | HTTPS only (cleartext HTTP is debug-only) |

Optional mock mode (returns contract-compatible mock responses for `/health`, `/ai/describe`, and `/ai/ask` without a running backend):

```bash
--dart-define=USE_MOCK_AI=true
```

## Common Commands (Ubuntu Linux)

```bash
cd mobile

# Install dependencies
~/programfiles/flutter/bin/flutter --no-version-check pub get

# Static analysis
~/programfiles/flutter/bin/flutter --no-version-check analyze

# Run all unit & widget tests (mocked HTTP, local SQLite FFI)
~/programfiles/flutter/bin/flutter --no-version-check test --reporter expanded

# Run on Android emulator (default API_BASE_URL=http://10.0.2.2:8000)
~/programfiles/flutter/bin/flutter run

# Run on physical device via ADB reverse
adb reverse tcp:8000 tcp:8000
~/programfiles/flutter/bin/flutter run --dart-define=API_BASE_URL=http://127.0.0.1:8000

# Run with mock AI interceptor (offline UI demo)
~/programfiles/flutter/bin/flutter run --dart-define=USE_MOCK_AI=true
```

> **PATH Note:** If `/usr/bin/flutter` on your default `PATH` points to a snap wrapper and hangs or checks versions, invoke `~/programfiles/flutter/bin/flutter --no-version-check` directly or prepend `~/programfiles/flutter/bin` to `PATH`.
