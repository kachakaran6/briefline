import 'dart:async';
import 'dart:convert';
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

class OpenRouterClient {
  final http.Client _httpClient;
  final String _apiKey;
  final Duration _timeout;

  OpenRouterClient({
    http.Client? httpClient,
    String? apiKey,
    Duration? timeout,
  })  : _httpClient = httpClient ?? http.Client(),
        _apiKey = apiKey ?? Config.openRouterApiKey,
        _timeout = timeout ?? Config.requestTimeout;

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
    final http.Response response;
    try {
      response = await _httpClient
          .post(uri, headers: buildHeaders(), body: body)
          .timeout(_timeout);
    } on TimeoutException {
      throw OpenRouterException(
        kind: ErrorKind.network,
        message: 'Request timed out after ${_timeout.inSeconds} seconds.',
      );
    }
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw OpenRouterException(
        kind: response.statusCode >= 500 ? ErrorKind.network : ErrorKind.unknown,
        statusCode: response.statusCode,
        message: 'OpenRouter error (${response.statusCode}): ${extractErrorMessage(response.body)}',
      );
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! Map<String, dynamic> || decoded['text'] is! String) {
      throw OpenRouterException(
        kind: ErrorKind.unknown,
        message: 'Unexpected transcription response from $model: missing "text".',
      );
    }
    return (decoded['text'] as String).trim();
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
