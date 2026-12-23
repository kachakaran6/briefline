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
