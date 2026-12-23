# Changelog

All notable changes to Briefline will be documented in this file.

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
