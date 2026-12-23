# Contributing to Briefline

Thank you for helping improve Briefline.

## Ground Rules

- Keep AI model IDs in [`lib/config.dart`](lib/config.dart) and strictly `:free` (`Config.assertFreeModel`).
- Never commit API keys, recorded `.wav` / `.pcm` audio, transcripts, or build output.
- Follow Conventional Commits (`type(scope): subject`, imperative, <= 72 chars).
- Keep the project clean under `dart analyze --fatal-infos` and `flutter test` before opening a pull request.

## Local Development

```bash
flutter pub get
dart analyze --fatal-infos
flutter test
flutter run --dart-define=OPENROUTER_API_KEY=sk-or-v1-your-key
```
