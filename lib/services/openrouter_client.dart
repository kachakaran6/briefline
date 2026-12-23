import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/meeting.dart';

class OpenRouterException implements Exception {
  final ErrorKind kind;
  final String message;
  final int? statusCode;

  const OpenRouterException({
    required this.kind,
    required this.message,
    this.statusCode,
  });

  @override
  String toString() => message;
}

typedef DelayFn = Future<void> Function(Duration duration);

class OpenRouterClient {
  final http.Client _httpClient;
  final String _apiKey;
  final Duration _timeout;
  final int _maxRetries;
  final DelayFn _delay;

  OpenRouterClient({
    http.Client? httpClient,
    String? apiKey,
    Duration? timeout,
    int? maxRetries,
    DelayFn? delayFn,
  })  : _httpClient = httpClient ?? http.Client(),
        _apiKey = apiKey ?? Config.openRouterApiKey,
        _timeout = timeout ?? Config.requestTimeout,
        _maxRetries = maxRetries ?? Config.maxNetworkRetries,
        _delay = delayFn ?? Future<void>.delayed;

  Map<String, String> buildHeaders() {
    if (_apiKey.trim().isEmpty) {
      throw const OpenRouterException(
        kind: ErrorKind.unknown,
        message:
            'OpenRouter API key is missing. Run with --dart-define=OPENROUTER_API_KEY=...',
      );
    }
    return {
      'Authorization': 'Bearer $_apiKey',
      'Content-Type': 'application/json',
      'HTTP-Referer': 'https://briefline.local',
      'X-Title': 'Briefline POC',
    };
  }

  Future<String> transcribeWav({
    required Uint8List wavBytes,
    String model = Config.sttModel,
  }) async {
    Config.assertFreeModel(model);
    final uri = Uri.parse('${Config.openRouterBaseUrl}/audio/transcriptions');
    final body = jsonEncode({
      'model': model,
      'input_audio': {
        'data': base64Encode(wavBytes),
        'format': 'wav',
      },
    });
    final decoded = await postJsonWithRetry(uri: uri, body: body, model: model);
    final text = decoded['text'];
    if (text is! String) {
      throw OpenRouterException(
        kind: ErrorKind.unknown,
        message: 'Unexpected transcription response from $model: missing "text".',
      );
    }
    return text.trim();
  }

  Future<String> chatCompletion({
    required String model,
    required List<Map<String, String>> messages,
    double temperature = 0,
  }) async {
    Config.assertFreeModel(model);
    final uri = Uri.parse('${Config.openRouterBaseUrl}/chat/completions');
    final body = jsonEncode({
      'model': model,
      'temperature': temperature,
      'messages': messages,
    });
    final decoded = await postJsonWithRetry(uri: uri, body: body, model: model);
    final choices = decoded['choices'];
    if (choices is! List || choices.isEmpty) {
      throw OpenRouterException(
        kind: ErrorKind.unknown,
        message: 'Empty completion choices from $model.',
      );
    }
    final first = choices.first;
    if (first is! Map<String, dynamic>) {
      throw OpenRouterException(
        kind: ErrorKind.unknown,
        message: 'Invalid completion choice format from $model.',
      );
    }
    final message = first['message'];
    if (message is! Map<String, dynamic> || message['content'] is! String) {
      throw OpenRouterException(
        kind: ErrorKind.unknown,
        message: 'Missing message content from $model.',
      );
    }
    return message['content'] as String;
  }

  Future<Map<String, dynamic>> postJsonWithRetry({
    required Uri uri,
    required String body,
    required String model,
  }) async {
    final headers = buildHeaders();
    OpenRouterException? lastError;

    for (var attempt = 0; attempt <= _maxRetries; attempt++) {
      try {
        final response = await _httpClient
            .post(uri, headers: headers, body: body)
            .timeout(_timeout);
        if (response.statusCode >= 200 && response.statusCode < 300) {
          final parsed = jsonDecode(response.body);
          if (parsed is Map<String, dynamic>) {
            final embeddedError = parsed['error'];
            if (embeddedError is Map<String, dynamic>) {
              throw _classifyApiError(
                statusCode: (embeddedError['code'] as num?)?.toInt() ?? 500,
                responseBody: response.body,
                headers: response.headers,
                model: model,
              );
            }
            return parsed;
          }
          throw const OpenRouterException(
            kind: ErrorKind.unknown,
            message: 'API returned non-object JSON.',
          );
        }
        final error = _classifyApiError(
          statusCode: response.statusCode,
          responseBody: response.body,
          headers: response.headers,
          model: model,
        );
        lastError = error;
        if (error.kind == ErrorKind.dailyCapReached && _looksLikeHardDailyCap(response.body)) {
          throw error;
        }
        final isRetryable = response.statusCode == 429 || response.statusCode >= 500;
        if (!isRetryable || attempt >= _maxRetries) throw error;
        await _delay(_computeRetryDelay(attempt: attempt, retryAfterHeader: response.headers['retry-after']));
      } on OpenRouterException {
        rethrow;
      } on TimeoutException {
        lastError = OpenRouterException(
          kind: ErrorKind.network,
          message: 'Request timed out after ${_timeout.inSeconds} seconds.',
        );
        if (attempt >= _maxRetries) throw lastError;
        await _delay(Duration(seconds: 1 << (attempt + 1)));
      } on SocketException catch (e) {
        lastError = OpenRouterException(
          kind: ErrorKind.network,
          message: 'Network error: ${e.message}',
        );
        if (attempt >= _maxRetries) throw lastError;
        await _delay(Duration(seconds: 1 << (attempt + 1)));
      } on http.ClientException catch (e) {
        lastError = OpenRouterException(
          kind: ErrorKind.network,
          message: 'Connection error: ${e.message}',
        );
        if (attempt >= _maxRetries) throw lastError;
        await _delay(Duration(seconds: 1 << (attempt + 1)));
      } on FormatException catch (e) {
        throw OpenRouterException(
          kind: ErrorKind.unknown,
          message: 'Invalid JSON from OpenRouter: ${e.message}',
        );
      }
    }
    throw lastError ?? const OpenRouterException(kind: ErrorKind.unknown, message: 'Request failed.');
  }

  OpenRouterException _classifyApiError({
    required int statusCode,
    required String responseBody,
    required Map<String, String> headers,
    required String model,
  }) {
    final msg = extractErrorMessage(responseBody);
    final lower = msg.toLowerCase();
    if (statusCode == 429) {
      if (_looksLikeHardDailyCap(responseBody) || headers['x-ratelimit-remaining'] == '0') {
        return OpenRouterException(
          kind: ErrorKind.dailyCapReached,
          statusCode: statusCode,
          message: 'Daily free OpenRouter request limit reached ($msg). Your audio is safely saved — tap Retry tomorrow.',
        );
      }
      return OpenRouterException(
        kind: ErrorKind.dailyCapReached,
        statusCode: statusCode,
        message: 'Rate limit reached on OpenRouter free tier ($msg). Your audio is saved — please Retry later or tomorrow.',
      );
    }
    if (statusCode == 402 && (lower.contains('free') || lower.contains('limit') || lower.contains('quota'))) {
      return OpenRouterException(
        kind: ErrorKind.dailyCapReached,
        statusCode: statusCode,
        message: 'Free OpenRouter request quota reached ($msg). Your audio is safely saved — tap Retry tomorrow.',
      );
    }
    if (statusCode == 404 ||
        lower.contains('no endpoints found') ||
        lower.contains('model not found') ||
        lower.contains('unavailable')) {
      return OpenRouterException(
        kind: ErrorKind.modelUnavailable,
        statusCode: statusCode,
        message: 'Free model "$model" is currently unavailable: $msg',
      );
    }
    return OpenRouterException(
      kind: statusCode >= 500 ? ErrorKind.network : ErrorKind.unknown,
      statusCode: statusCode,
      message: 'OpenRouter error ($statusCode): $msg',
    );
  }

  static Duration _computeRetryDelay({
    required int attempt,
    String? retryAfterHeader,
  }) {
    if (retryAfterHeader != null && retryAfterHeader.trim().isNotEmpty) {
      final trimmed = retryAfterHeader.trim();
      final seconds = int.tryParse(trimmed);
      if (seconds != null && seconds > 0) {
        return Duration(seconds: seconds.clamp(1, 60));
      }
      try {
        final retryDate = HttpDate.parse(trimmed);
        final diff = retryDate.difference(DateTime.now().toUtc());
        if (diff.inSeconds > 0) {
          return Duration(seconds: diff.inSeconds.clamp(1, 60));
        }
      } catch (_) {}
    }
    return Duration(seconds: 1 << (attempt + 1));
  }

  static bool _looksLikeHardDailyCap(String body) {
    final lower = body.toLowerCase();
    return lower.contains('per-day') ||
        lower.contains('per day') ||
        lower.contains('daily') ||
        lower.contains('free-models-per-day');
  }

  static String extractErrorMessage(String body) {
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final err = decoded['error'];
        if (err is Map<String, dynamic> && err['message'] is String) {
          return err['message'] as String;
        }
        if (decoded['message'] is String) return decoded['message'] as String;
      }
    } catch (_) {}
    final trimmed = body.trim();
    return trimmed.isEmpty ? 'Unknown error' : trimmed;
  }
}
