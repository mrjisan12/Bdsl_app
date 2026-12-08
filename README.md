# BdSL Connect — Flutter Mobile App

**BdSL Connect** is a two-way Bengali Sign Language (BdSL) communication mobile application built with Flutter. It bridges communication between deaf/hard-of-hearing users, hearing users, and visually impaired users using real-time camera sign recognition, Bengali speech recognition, text-to-sign video playback, and bilingual Text-to-Speech (TTS) audio feedback.

---

## Features

### 1. Sign to Text & Voice (Camera + Accessibility)
- **Scan 1 Sign (2.5s)**: Includes a brief `"Get ready..."` countdown, captures 32 compressed JPEG frames in a persistent background isolate (`PersistentFrameEncoder`), and sends them to the FastAPI backend.
- **Start Live Scan**: Streams live camera frames over WebSocket (`ws://<host>/api/v1/ws/live`) with consecutive-frame confirmation to filter transitional noise.
- **Voice Output for Blind & Low-Vision Users**: Automatically speaks detected Bengali sign words aloud via `flutter_tts` (with a replay speaker button and AppBar mute/unmute toggle).
- **Confidence & Motion Feedback**: Rejects stationary/ambiguous captures and displays an accessible **"সাইনটি স্পষ্ট বোঝা যায়নি"** retry popup (both text and TTS audio) instead of showing false predictions. Error alerts also include spoken audio feedback.

### 2. Speech to Sign
- **Bengali Speech Recognition**: Uses on-device `speech_to_text` (`bn_BD`) with speculative background pre-fetching, keep-alive HTTP connection reuse, and automatic mic reset back to **`Tap to speak (বাংলা)`** as soon as speech is retrieved.
- **Word Not in Records Popup (Text + Audio)**: When a spoken word is absent from the 102-word directory, displays a clear bilingual popup and speaks `"দুঃখিত, <word> শব্দটি আমাদের রেকর্ডে নেই।"` aloud, with replay and retry controls.

### 3. Text to Sign
- Type Bengali, Banglish, or English words/synonyms (e.g., `পানি`, `জল`, `কুরবানি ঈদ`, `korbani eid`) to look up and play the matching looping sign video (`SignVideoPlayer`).

### 4. Supported 102-Word Directory
- Accessible directly from **Speech to Sign** and **Text to Sign** (`102 Words` button and inline browse button).
- Opens a searchable modal bottom sheet (`SignDirectorySheet`) listing all 102 supported signs from the backend; tapping any word immediately plays its sign video.

### 5. Conversation Mode, History & Settings
- **Conversation Mode**: Word-mode two-way chat combining camera sign capture, voice input, text input, and inline sign video playback.
- **Live Backend Status Banner**: Displays backend health/device status and lets you update the server IP directly inside the app without rebuilding.

---

## Project Structure

```text
bdsl/
├── lib/
│   ├── main.dart
│   ├── app/                 # App entry, Material 3 light/dark theme & routes
│   ├── core/
│   │   ├── config/          # ApiConfig (.env & --dart-define support)
│   │   ├── models/          # SignPrediction, PredictionFrame, SignVideo, SignLookupResult
│   │   └── services/        # BdslApiClient, BackendStatusService, CameraFrameEncoder,
│   │                        # SpeechInputClient, VoiceFeedback (flutter_tts)
│   ├── features/
│   │   ├── splash/          # SplashScreen
│   │   ├── home/            # HomeShell & HomeScreen
│   │   ├── sign_to_text/    # SignToTextScreen (camera + live/clip + TTS)
│   │   ├── speech_to_sign/  # SpeechToSignScreen (ASR + auto-stop + not-found popup)
│   │   ├── text_to_sign/    # TextToSignScreen
│   │   ├── conversation/    # ConversationScreen
│   │   ├── history/         # HistoryScreen
│   │   └── settings/        # SettingsScreen
│   └── shared/
│       ├── media/           # SignVideoPlayer (video_player)
│       └── widgets/         # SignDirectorySheet, BackendStatusBanner, ListeningWave, etc.
├── test/                    # Unit and widget tests
├── android/                 # Android configuration & permissions (CAMERA, RECORD_AUDIO, TTS)
├── .env                     # Default backend base URL asset (BDSL_API_BASE)
└── pubspec.yaml
```

---

## Prerequisites

- **Flutter SDK** (`>= 3.35.x`, Dart SDK `^3.9.2`)
- **Android Studio / Android SDK** (for running on an Android emulator or physical device)
- **Running BdSL FastAPI Backend** (`../Backend`) reachable over localhost or LAN Wi-Fi

---

## Configuration (Backend URL)

The app resolves the backend URL in this order:
1. `--dart-define=BDSL_API_BASE=http://<PC_IP>:8000` (command-line override)
2. `bdsl/.env` asset (`BDSL_API_BASE=http://192.168.0.105:8000`)
3. Fallback `http://10.0.2.2:8000` (Android emulator localhost)

> Update `bdsl/.env` with your PC's current IPv4 address (and keep your phone and PC on the same Wi-Fi network) before building for a physical phone. You can also edit the URL at runtime from the **Backend Status Banner** error dialog.

---

## How to Run

```powershell
cd bdsl
flutter pub get

# Run on a connected Android phone using .env:
flutter run

# Or override the backend IP on the command line:
flutter run --dart-define=BDSL_API_BASE=http://192.168.0.105:8000
```

> **Note:** On Android devices, ensure Google Speech Services (`bn_BD`) and a Text-to-Speech engine (Google TTS with Bangla voice data) are enabled for best speech recognition and spoken audio output.

---

## Analysis & Tests

```powershell
cd bdsl
flutter analyze
flutter test
```
