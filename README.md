# Briefline

Android-first meeting recorder that captures raw PCM audio in WAV chunks, transcribes chunks incrementally while recording continues, and extracts structured minutes, decisions, and tasks using OpenRouter free-tier models.

## Setup

### Prerequisites
- Flutter stable SDK (`3.44+` / Dart `3.12+`)
- Android SDK (`compileSdk 37`) and an Android device or emulator with microphone access
- A free OpenRouter API key from <https://openrouter.ai/>

### Models (`:free` only)
Model IDs live in [`lib/config.dart`](lib/config.dart) and enforce `:free` suffixes:
- Speech to text: `fish-audio/transcribe-2-pro:free` (no fallback)
- Extraction: `z-ai/glm-5.3:free` (fallback: `nvidia/nemotron-3-ultra-550b-a55b:free`)

## Background Recording & Battery Settings

Briefline runs an Android `microphone` foreground service with a partial wake lock and persistent notification while recording.
On devices with aggressive OEM background killers (e.g. MIUI, ColorOS, OneUI), set Battery usage for Briefline to **Unrestricted** in Android App Info if recordings stop after locking the screen.

## Run & Build Commands

Install dependencies:
```bash
flutter pub get
```

Run on Android (pass API key via `--dart-define`):
```bash
flutter run --dart-define=OPENROUTER_API_KEY=sk-or-v1-your-key
```

Build release APK:
```bash
flutter build apk --release --dart-define=OPENROUTER_API_KEY=sk-or-v1-your-key
```

Analyze and test:
```bash
flutter analyze
flutter test
```

## Privacy, Storage & Free-Tier Limits

- **Local storage**: Each meeting is saved in `<app_documents>/meetings/<meeting_id>/` with `meeting.json` and `chunk_NNN.wav`. Audio is kept on disk until you delete the meeting.
- **API key security (POC limit)**: `--dart-define=OPENROUTER_API_KEY=...` compiles the key into the client APK. For production, replace direct OpenRouter calls with an authenticated backend proxy.
- **Free-tier daily cap**: OpenRouter `:free` models enforce daily request limits (`429`). When reached, Briefline keeps all audio and finished chunk transcripts and lets you tap **Retry** the next day.
