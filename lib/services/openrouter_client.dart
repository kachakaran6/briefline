import 'dart:convert';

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

  OpenRouterClient({
    http.Client? httpClient,
    String? apiKey,
  })  : _httpClient = httpClient ?? http.Client(),
        _apiKey = apiKey ?? Config.openRouterApiKey;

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

  Future<http.Response> postRaw(Uri uri, String body) {
    return _httpClient.post(uri, headers: buildHeaders(), body: body);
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
