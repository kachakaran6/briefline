# Acceptance Test Record

## Automated Verification (Verified in CI/Local Suite)
- **WAV header & crash repair** (`test/wav_writer_test.dart`): Verified canonical 44-byte PCM16 16 kHz mono WAV headers, periodic disk flushing, header repair from disk size, and odd trailing byte truncation.
- **Audio chunking** (`test/audio_chunker_test.dart`): Verified 150s quiet-moment soft cut, 210s forced hard cut, and 10-minute (600s) continuous stream preserving 100% of samples across irregular buffer boundaries.
- **OpenRouter client & retry** (`test/openrouter_client_test.dart`): Verified `:free` model enforcement, `POST /audio/transcriptions` payload, 90s timeout, 5xx/429 backoff with `Retry-After`, and `dailyCapReached` classification.
- **Extraction & validation** (`test/extraction_validator_test.dart`): Verified code-fence stripping, schema/type validation, calendar `YYYY-MM-DD` checks, and case/whitespace-insensitive evidence matching (`Needs review`).
- **Resume, fallback & UI** (`test/pipeline_and_resume_test.dart`, `test/task_editing_test.dart`, `test/home_screen_test.dart`, `test/tasks_tab_test.dart`): Verified incremental chunk saving, skipping finished chunks on Retry, validation-error retry + fallback model switching, empty-transcript skip, startup crash recovery, task editing/toggling, and text sharing.

## Device Checklist (Requires Physical Android Device + Live API Key)
- [ ] 10-minute screen-off recording on physical Android hardware.
- [ ] Live airplane-mode toggle + Retry verification against OpenRouter.
- [ ] Live 3-task meeting extraction check against OpenRouter free models.
