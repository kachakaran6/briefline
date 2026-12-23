import 'dart:convert';

class ExtractionValidationException implements Exception {
  final String message;
  const ExtractionValidationException(this.message);

  @override
  String toString() => message;
}

class ExtractionValidator {
  ExtractionValidator._();

  static String stripCodeFences(String raw) {
    var text = raw.trim();
    final fenceStart = RegExp(r'^```[a-zA-Z0-9_-]*\s*\r?\n?');
    final fenceEnd = RegExp(r'\r?\n?```\s*$');
    if (text.startsWith('```')) {
      text = text.replaceFirst(fenceStart, '');
      text = text.replaceFirst(fenceEnd, '');
    }
    return text.trim();
  }

  static Map<String, dynamic> decodeJsonObject(String raw) {
    final cleaned = stripCodeFences(raw);
    final dynamic decoded;
    try {
      decoded = jsonDecode(cleaned);
    } on FormatException catch (e) {
      throw ExtractionValidationException('Invalid JSON: ${e.message}');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const ExtractionValidationException('Top-level JSON must be an object.');
    }
    return decoded;
  }
}
