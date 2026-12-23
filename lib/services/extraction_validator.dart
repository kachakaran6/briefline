import 'dart:convert';

import '../models/meeting.dart';

class ExtractionValidationException implements Exception {
  final String message;
  const ExtractionValidationException(this.message);

  @override
  String toString() => message;
}

class ExtractionValidator {
  ExtractionValidator._();

  static const Set<String> _validPriorities = {'high', 'medium', 'low'};
  static final RegExp _datePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

  static bool isValidIsoDate(String dueDate) {
    final match = _datePattern.firstMatch(dueDate);
    if (match == null) return false;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (month < 1 || month > 12 || day < 1 || day > 31) return false;
    final dt = DateTime(year, month, day);
    return dt.year == year && dt.month == month && dt.day == day;
  }

  static String normalizeForEvidence(String text) {
    return text.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  static bool isEvidenceFoundInTranscript(String evidence, String transcript) {
    final normEvidence = normalizeForEvidence(evidence);
    if (normEvidence.isEmpty) return false;
    final normTranscript = normalizeForEvidence(transcript);
    return normTranscript.contains(normEvidence);
  }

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

  static List<MinuteTopic> parseMinutes(Map<String, dynamic> decoded) {
    final rawMinutes = requireList(decoded, 'minutes');
    final minutes = <MinuteTopic>[];
    for (var i = 0; i < rawMinutes.length; i++) {
      final item = rawMinutes[i];
      if (item is! Map<String, dynamic>) {
        throw ExtractionValidationException('minutes[$i] must be an object.');
      }
      final topic = requireString(item, 'topic', path: 'minutes[$i].topic');
      final rawPoints = requireList(item, 'points', path: 'minutes[$i].points');
      final points = <String>[];
      for (var j = 0; j < rawPoints.length; j++) {
        if (rawPoints[j] is! String) {
          throw ExtractionValidationException('minutes[$i].points[$j] must be a string.');
        }
        points.add(rawPoints[j] as String);
      }
      minutes.add(MinuteTopic(topic: topic, points: points));
    }
    return minutes;
  }

  static List<DecisionItem> parseDecisions(Map<String, dynamic> decoded, String transcript) {
    final rawDecisions = requireList(decoded, 'decisions');
    final decisions = <DecisionItem>[];
    for (var i = 0; i < rawDecisions.length; i++) {
      final item = rawDecisions[i];
      if (item is! Map<String, dynamic>) {
        throw ExtractionValidationException('decisions[$i] must be an object.');
      }
      final text = requireString(item, 'text', path: 'decisions[$i].text');
      final evidence = requireString(item, 'evidence', path: 'decisions[$i].evidence');
      final found = isEvidenceFoundInTranscript(evidence, transcript);
      decisions.add(DecisionItem(text: text, evidence: evidence, needsReview: !found));
    }
    return decisions;
  }

  static List<TaskItem> parseTasks(Map<String, dynamic> decoded, String transcript) {
    final rawTasks = requireList(decoded, 'tasks');
    final tasks = <TaskItem>[];
    for (var i = 0; i < rawTasks.length; i++) {
      final item = rawTasks[i];
      if (item is! Map<String, dynamic>) {
        throw ExtractionValidationException('tasks[$i] must be an object.');
      }
      final title = requireString(item, 'title', path: 'tasks[$i].title');
      final details = requireString(item, 'details', path: 'tasks[$i].details');
      final owner = optionalString(item, 'owner', path: 'tasks[$i].owner');
      final dueDate = optionalString(item, 'due_date', path: 'tasks[$i].due_date');
      if (dueDate != null && !isValidIsoDate(dueDate)) {
        throw ExtractionValidationException(
          'tasks[$i].due_date "$dueDate" must be null or a valid YYYY-MM-DD date.',
        );
      }
      final dueText = optionalString(item, 'due_text', path: 'tasks[$i].due_text');
      final priority = requireString(item, 'priority', path: 'tasks[$i].priority');
      if (!_validPriorities.contains(priority)) {
        throw ExtractionValidationException(
          'tasks[$i].priority "$priority" must be one of high, medium, low.',
        );
      }
      final evidence = requireString(item, 'evidence', path: 'tasks[$i].evidence');
      final found = isEvidenceFoundInTranscript(evidence, transcript);
      tasks.add(
        TaskItem(
          id: 'task_${DateTime.now().microsecondsSinceEpoch}_$i',
          title: title,
          details: details,
          owner: owner,
          dueDate: dueDate,
          dueText: dueText,
          priority: priority,
          evidence: evidence,
          needsReview: !found,
        ),
      );
    }
    return tasks;
  }

  static ExtractionResult parseAndValidate({
    required String rawResponse,
    required String transcript,
    String? modelUsed,
  }) {
    final decoded = decodeJsonObject(rawResponse);
    final title = requireString(decoded, 'title');
    final summary = requireString(decoded, 'summary');
    return ExtractionResult(
      title: title,
      summary: summary,
      minutes: parseMinutes(decoded),
      decisions: parseDecisions(decoded, transcript),
      tasks: parseTasks(decoded, transcript),
      openQuestions: parseOpenQuestions(decoded),
      modelUsed: modelUsed,
    );
  }

  static List<String> parseOpenQuestions(Map<String, dynamic> decoded) {
    final rawQuestions = requireList(decoded, 'open_questions');
    final questions = <String>[];
    for (var i = 0; i < rawQuestions.length; i++) {
      if (rawQuestions[i] is! String) {
        throw ExtractionValidationException('open_questions[$i] must be a string.');
      }
      questions.add(rawQuestions[i] as String);
    }
    return questions;
  }

  static String requireString(Map<String, dynamic> map, String key, {String? path}) {
    final label = path ?? key;
    if (!map.containsKey(key)) {
      throw ExtractionValidationException('Missing required field "$label".');
    }
    final value = map[key];
    if (value is! String) {
      throw ExtractionValidationException('Field "$label" must be a string.');
    }
    return value;
  }

  static String? optionalString(Map<String, dynamic> map, String key, {String? path}) {
    final label = path ?? key;
    if (!map.containsKey(key)) {
      throw ExtractionValidationException('Missing required field "$label".');
    }
    final value = map[key];
    if (value == null) return null;
    if (value is! String) {
      throw ExtractionValidationException('Field "$label" must be a string or null.');
    }
    return value;
  }

  static List<dynamic> requireList(Map<String, dynamic> map, String key, {String? path}) {
    final label = path ?? key;
    if (!map.containsKey(key)) {
      throw ExtractionValidationException('Missing required field "$label".');
    }
    final value = map[key];
    if (value is! List<dynamic>) {
      throw ExtractionValidationException('Field "$label" must be an array.');
    }
    return value;
  }
}
