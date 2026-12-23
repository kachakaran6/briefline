<div align="center">

# Briefline

**Offline-resilient Android meeting recorder that turns spoken discussions into transcripts, structured minutes, decisions, and actionable tasks.**

[![CI](https://github.com/kachakaran6/briefline/actions/workflows/ci.yml/badge.svg)](https://github.com/kachakaran6/briefline/actions/workflows/ci.yml)
[![Release](https://img.shields.io/github/v/release/kachakaran6/briefline?label=APK%20Release)](https://github.com/kachakaran6/briefline/releases/latest)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)
[![Flutter](https://img.shields.io/badge/Flutter-3.44%2B-02569B?logo=flutter)](https://flutter.dev)

</div>

---

## Why Briefline?

Most meeting assistants stream everything to paid cloud backends and fail silently when connectivity drops or the screen turns off. **Briefline** is a single-user, backendless Android-first Flutter app designed around durability:

- **Screen-off safe capture**: Streams raw PCM 16-bit, 16 kHz mono audio via `record` under an Android `microphone` foreground service (`flutter_foreground_task`) with a wake lock and persistent timer notification.
- **Sample-exact WAV chunking**: Writes canonical 44-byte RIFF/WAVE files continuously to disk (`~1s` flush cadence). Cuts at the first quiet moment after **150s** or forces a cut at **210s**—never losing or duplicating a sample.
- **Crash recovery on launch**: Repairs unfinished WAV headers from disk byte counts and resumes interrupted transcription or extraction jobs automatically when reopened.
- **Incremental pipeline**: Transcribes closed WAV chunks sequentially while recording continues, persists each chunk immediately, and never re-sends finished chunks on retry.
- **Verified extraction**: Extracts JSON minutes, decisions, tasks, and open questions (`temperature: 0`), validates types and `YYYY-MM-DD` dates, retries once on validation errors before falling back, and flags quotes not found in the transcript as **Needs review**.

---

## Architecture & Pipeline

```mermaid
flowchart LR
    A[Mic PCM16 16kHz Mono] --> B[AudioChunker<br/>150s quiet / 210s hard cut]
    B --> C[WavChunkFileWriter<br/>Flush every ~1s]
    C --> D[(meeting.json + chunk_NNN.wav)]
    C -->|Chunk closed| E[Job A: Sequential STT<br/>OpenRouter :free]
    E -->|Save immediately| D
    E -->|All chunks done| F[Job B: Extraction + Validation<br/>Primary -> Fallback :free]
    F --> D
    D --> G[Home / Recording / Meeting UI<br/>Transcript • Minutes • Tasks]
```

### Status State Machine

`recording` → `transcribing` → `transcribed` → `extracting` → `done` *(or `failed` with `Retry`, keeping all audio and completed chunk transcripts)*

---

## Models (`:free` only)

All model IDs are centralized in [`lib/config.dart`](lib/config.dart) and guarded by `Config.assertFreeModel()` so paid models are never called:

| Job | Primary Model | Fallback | Endpoint |
|---|---|---|---|
| **Speech to text** | `fish-audio/transcribe-2-pro:free` | None | `POST /api/v1/audio/transcriptions` |
| **Minutes & tasks** | `z-ai/glm-5.3:free` | `nvidia/nemotron-3-ultra-550b-a55b:free` | `POST /api/v1/chat/completions` |

---

## Screens

1. **Home**: Chronological meeting list with live status chips (`Recording`, `Transcribing (X/Y)`, `Transcribed`, `Extracting`, `Done`, `Failed` / `Daily limit reached`), deletion confirmation, and a large **Start** button.
2. **Recording**: Live elapsed timer, active chunk duration, real-time dBFS input level meter, background chunk transcription progress, and **Stop** button.
3. **Meeting**: Three tabs:
   - **Transcript**: Combined transcript + ordered chunk cards with native Android WAV playback and progress/retry banner.
   - **Minutes**: Summary, topic-grouped discussion points, decisions with evidence quotes (`Needs review` badge when unverified), and open questions.
   - **Tasks**: Interactive completion checkboxes, bottom-sheet task editor (title, details, owner, `YYYY-MM-DD` due date, priority, spoken due text), evidence quotes, and plain-text sharing via `share_plus`.

---

## Setup & Installation

### Option 1: Install Prebuilt APK

Download the latest APK from [GitHub Releases](https://github.com/kachakaran6/briefline/releases/latest) and install it on Android (`API 21+`).

### Option 2: Build from Source

#### Prerequisites
- Flutter stable SDK (`3.44+` / Dart `3.12+`)
- Android SDK (`compileSdk 37`) and an Android device or emulator with microphone access
- A free OpenRouter API key from <https://openrouter.ai/>

```bash
git clone https://github.com/kachakaran6/briefline.git
cd briefline
flutter pub get
```

Run on a connected Android device (never hardcode or commit your key):

```bash
flutter run --dart-define=OPENROUTER_API_KEY=sk-or-v1-your-key
```

Build a release APK:

```bash
flutter build apk --release --dart-define=OPENROUTER_API_KEY=sk-or-v1-your-key
```

---

## Verification

Run static analysis and the automated test suite (`24` unit and widget tests covering WAV header encoding/repair, sample-exact 10-minute chunking, OpenRouter retry/backoff/`Retry-After`, JSON/date/evidence validation, crash recovery, task editing, and UI):

```bash
flutter analyze
flutter test
```

See [docs/ACCEPTANCE.md](docs/ACCEPTANCE.md) and [CHANGELOG.md](CHANGELOG.md) for verification details and release history.

---

## Background Recording & Battery Settings

Briefline runs an Android `microphone` foreground service with a partial wake lock and persistent notification while recording.
On devices with aggressive OEM background killers (e.g., MIUI, ColorOS, OneUI), set Battery usage for Briefline to **Unrestricted** in Android App Info if recordings stop after locking the screen.

---

## Privacy, Storage & Free-Tier Limits

- **Local storage**: Each meeting lives in `<app_documents>/meetings/<meeting_id>/` with `meeting.json` and `chunk_NNN.wav`. Audio stays on your device until you delete the meeting.
- **API key security (POC limit)**: `--dart-define=OPENROUTER_API_KEY=...` compiles the key into the APK binary and can be extracted from a distributed APK. For multi-user or production deployments, proxy requests through an authenticated backend.
- **OpenRouter free-tier limits**: `:free` models enforce daily request limits (`429`), and OpenRouter audio endpoints may require a minimum account credit balance (`402`). Briefline preserves all recorded audio and completed chunks on disk so you can tap **Retry** later without losing work.

---

## Project Structure

```text
lib/
├── config.dart                      # Free-only model IDs, prompt, chunk & retry constants
├── main.dart                        # App entry point & foreground task port init
├── routes.dart                      # Named route constants
├── models/
│   ├── meeting.dart                 # Meeting & AudioChunk JSON models
│   ├── meeting_status.dart          # MeetingStatus, ChunkStatus, ErrorKind enums
│   └── task.dart                    # ExtractionResult, MinuteTopic, DecisionItem, TaskItem
├── screens/
│   ├── home_screen.dart             # Meeting list, delete confirmation, Start button
│   ├── recording_screen.dart        # Live timer, chunk counter, dBFS meter, Stop button
│   └── meeting_screen.dart          # Transcript, Minutes, Tasks tabs + task editor
├── services/
│   ├── audio_chunker.dart           # 150s silence / 210s hard-cut sample-exact chunker
│   ├── extraction_validator.dart    # JSON schema, YYYY-MM-DD, and evidence quote verifier
│   ├── foreground_service.dart      # Android microphone foreground service wrapper
│   ├── meeting_storage.dart         # Atomic meeting.json writes & startup WAV repair
│   ├── openrouter_client.dart       # STT + Chat HTTP client with 90s timeout & backoff
│   ├── permission_service.dart      # Runtime microphone permission handling
│   ├── pipeline_runner.dart         # Sequential Job A + Job B orchestration & fallback
│   ├── recorder_service.dart        # record PCM16 stream -> WAV chunk pipeline
│   ├── wav_player.dart              # Native Android MediaPlayer MethodChannel wrapper
│   └── wav_writer.dart              # 44-byte RIFF/WAVE header, periodic flush, crash repair
├── state/
│   └── meeting_store.dart           # ChangeNotifier store + plain-text share formatter
├── theme/
│   └── app_theme.dart               # Material 3 light & dark themes
└── widgets/
    ├── error_view.dart              # Reusable error + retry view
    └── status_chip.dart             # Meeting pipeline status badge
```

## License

[MIT](LICENSE)
