/// Central configuration for OpenRouter free models and recording rules.
class Config {
  Config._();

  static const String openRouterBaseUrl = 'https://openrouter.ai/api/v1';

  /// Provided at build/run time via --dart-define=OPENROUTER_API_KEY=...
  static const String openRouterApiKey = String.fromEnvironment(
    'OPENROUTER_API_KEY',
  );

  static bool get hasApiKey => openRouterApiKey.trim().isNotEmpty;

  // Free-only OpenRouter models (must always end with `:free`).
  static const String sttModel = 'fish-audio/transcribe-2-pro:free';
  static const String? sttFallbackModel = null;

  static const String extractionModel = 'z-ai/glm-5.3:free';
  static const String extractionFallbackModel =
      'nvidia/nemotron-3-ultra-550b-a55b:free';

  /// Ensures no paid model is ever called.
  static void assertFreeModel(String modelId) {
    if (!modelId.endsWith(':free')) {
      throw StateError(
        'Refusing to call non-free model "$modelId". Only :free models are permitted.',
      );
    }
  }

  // Audio capture format: PCM 16-bit, 16 kHz, mono.
  static const int sampleRate = 16000;
  static const int numChannels = 1;
  static const int bitsPerSample = 16;

  // Chunking durations.
  static const int softCutSeconds = 150;
  static const int hardCutSeconds = 210;

  // HTTP retry and timeout configuration.
  static const Duration requestTimeout = Duration(seconds: 90);
  static const int maxNetworkRetries = 3;
}
