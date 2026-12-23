# Changelog

All notable changes to Briefline will be documented in this file.

## [1.0.2] - 2026-12-23

### Fixed
- Allow extraction fallback (`nvidia/nemotron-3-ultra-550b-a55b:free`) when the primary model hits a temporary upstream `429` rate limit, reserving `dailyCapReached` for actual daily quota exhaustion.

### Documentation
- Added architecture Mermaid diagram, badges, screen guide, project tree, `CONTRIBUTING.md`, and GitHub issue template.

## [1.0.1] - 2026-12-23

### Fixed
- Cap Gradle JVM heap (`-Xmx2G`) and worker count (`2`) so Android release APK builds succeed on hosts with limited free RAM.

## [1.0.0] - 2026-12-23

### Added
- Accessibility semantics labels and permanent microphone denial Settings action.
- Home and Tasks widget test suites.
- Complete setup, run/build, privacy/limits README documentation and acceptance record.

## [0.8.0] - 2026-12-23

### Added
- Tabbed `MeetingScreen` with Transcript, Minutes (summary, topics, decisions, open questions), and Tasks.
- Interactive task completion checkboxes, bottom-sheet editing (title, details, owner, `YYYY-MM-DD` due date, priority), evidence quotes, and `Needs review` badges.
- Plain-text sharing via `share_plus` and delete confirmation dialogs.

## [0.7.0] - 2026-12-23

### Added
- Verbatim extraction prompt and OpenRouter chat completion support (`z-ai/glm-5.3:free`, fallback `nvidia/nemotron-3-ultra-550b-a55b:free`, temperature `0`).
- Strict JSON schema, `YYYY-MM-DD` calendar date, and case/whitespace-insensitive evidence verification (`Needs review`).
- Automatic validation-error retry, fallback model switching, empty-transcript skip, and startup resume.

## [0.6.0] - 2026-12-23

### Added
- `OpenRouterClient` for `fish-audio/transcribe-2-pro:free` with 90s timeout, exponential backoff, `Retry-After` support, and daily cap detection.
- `PipelineRunner` sequential transcription queue saving per-chunk results immediately and skipping completed chunks on retry.
- Transcript screen with progress banner, retry button, and native WAV chunk audio playback.

## [0.5.0] - 2026-12-23

### Added
- Android `microphone` foreground service (`flutter_foreground_task`) with wake lock and live timer notification.
- Android 13+ notification permission request and audio interruption status updates.
- Battery optimization guidance for long screen-off recordings.

## [0.4.0] - 2026-12-23

### Added
- PCM 16-bit 16 kHz mono streaming via `record`, continuous WAV chunk writing, and regular disk flushes.
- Sample-exact `AudioChunker` with 150s quiet-moment soft cuts and 210s forced cuts.
- `RecordingScreen` with live elapsed timer, chunk indicator, and real-time input level meter.
- Startup WAV header repair and crash recovery.

## [0.3.0] - 2026-12-23

### Added
- File-system `MeetingStorage` with per-meeting folders and atomic `meeting.json` writes.
- Corrupt JSON resilience, chronological listing, and meeting deletion.
- `MeetingStore` `ChangeNotifier` wired into `HomeScreen` with live `StatusChip` badges.

## [0.2.0] - 2026-12-23

### Added
- Light and dark Material 3 themes, app root, and named routes.
- `Meeting`, `AudioChunk`, `TaskItem`, `DecisionItem`, `MinuteTopic`, and `ExtractionResult` models with JSON serialization tests.
- Home screen scaffold, empty state, and reusable `ErrorView` widget.

## [0.1.0] - 2026-12-23

### Added
- Initial Flutter Android project setup for Briefline (`com.briefline.app`).
- Strict Dart lint rules, `.editorconfig`, folder structure, and CI workflow.
- Free-only OpenRouter model configuration and `--dart-define` API key support.
