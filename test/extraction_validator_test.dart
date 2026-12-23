import 'package:briefline/services/extraction_validator.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('ExtractionValidator JSON & date checks', () {
    const transcript = 'Rohan: Send Q4 budget sheet by 2026-12-28.';

    test('strips code fences and parses valid extraction JSON', () {
      const raw = '''```json
{
  "title": "Q4 Planning",
  "summary": "Discussed budget.",
  "minutes": [{"topic": "Budget", "points": ["Send sheet"]}],
  "decisions": [{"text": "Freeze scope", "evidence": "Send Q4 budget sheet"}],
  "tasks": [
    {
      "title": "Send Q4 budget sheet",
      "details": "",
      "owner": "Rohan",
      "due_date": "2026-12-28",
      "due_text": null,
      "priority": "high",
      "evidence": "Send Q4 budget sheet by 2026-12-28."
    }
  ],
  "open_questions": []
}
```''';
      final res = ExtractionValidator.parseAndValidate(
        rawResponse: raw,
        transcript: transcript,
      );
      expect(res.title, 'Q4 Planning');
      expect(res.tasks.single.dueDate, '2026-12-28');
    });

    test('rejects invalid calendar date in due_date', () {
      const badDate = '''{
        "title": "T", "summary": "S", "minutes": [], "decisions": [],
        "tasks": [{"title": "A", "details": "", "owner": null, "due_date": "2026-02-30", "due_text": null, "priority": "medium", "evidence": "Send Q4"}],
        "open_questions": []
      }''';
      expect(
        () => ExtractionValidator.parseAndValidate(rawResponse: badDate, transcript: transcript),
        throwsA(isA<ExtractionValidationException>()),
      );
    });

    test('rejects invalid priority and missing fields', () {
      const badPriority = '''{
        "title": "T", "summary": "S", "minutes": [], "decisions": [],
        "tasks": [{"title": "A", "details": "", "owner": null, "due_date": null, "due_text": null, "priority": "urgent", "evidence": "Send Q4"}],
        "open_questions": []
      }''';
      expect(
        () => ExtractionValidator.parseAndValidate(rawResponse: badPriority, transcript: transcript),
        throwsA(isA<ExtractionValidationException>()),
      );
      expect(
        () => ExtractionValidator.parseAndValidate(rawResponse: '{"title":"only"}', transcript: transcript),
        throwsA(isA<ExtractionValidationException>()),
      );
    });
    test('evidence matching ignores case/whitespace and flags missing quotes', () {
      const transcript = 'Priya: I will book the vendor call for next Friday.';
      const raw = '''{
        "title": "Vendor",
        "summary": "Vendor sync",
        "minutes": [],
        "decisions": [{"text": "Bad quote", "evidence": "invented quote"}],
        "tasks": [
          {"title": "Book call", "details": "", "owner": "Priya", "due_date": null, "due_text": "next Friday", "priority": "medium", "evidence": "I  will   BOOK the vendor call for\\nnext Friday."},
          {"title": "Ghost task", "details": "", "owner": null, "due_date": null, "due_text": null, "priority": "low", "evidence": "Not in transcript"}
        ],
        "open_questions": []
      }''';
      final res = ExtractionValidator.parseAndValidate(rawResponse: raw, transcript: transcript);
      expect(res.decisions.single.needsReview, isTrue);
      expect(res.tasks[0].needsReview, isFalse);
      expect(res.tasks[1].needsReview, isTrue);
    });
  });
}
