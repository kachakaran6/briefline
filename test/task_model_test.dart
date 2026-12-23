import 'package:briefline/models/task.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ExtractionResult and TaskItem preserve null owner/due and flags', () {
    const result = ExtractionResult(
      title: 'Sync',
      summary: 'Aligned on release.',
      minutes: [
        MinuteTopic(topic: 'Scope', points: ['Cut scope']),
      ],
      decisions: [
        DecisionItem(text: 'Ship v1', evidence: 'We ship v1 Friday'),
      ],
      tasks: [
        TaskItem(
          id: 't1',
          title: 'Write notes',
          details: 'Send summary',
          owner: null,
          dueDate: null,
          dueText: 'next week',
          priority: 'high',
          evidence: 'Someone write notes next week',
          isDone: true,
          needsReview: true,
        ),
      ],
      openQuestions: ['Who deploys?'],
      modelUsed: 'z-ai/glm-5.3:free',
    );

    final decoded = ExtractionResult.fromJson(result.toJson());
    expect(decoded.title, 'Sync');
    expect(decoded.tasks.single.owner, isNull);
    expect(decoded.tasks.single.dueDate, isNull);
    expect(decoded.tasks.single.dueText, 'next week');
    expect(decoded.tasks.single.isDone, isTrue);
    expect(decoded.tasks.single.needsReview, isTrue);
  });
}
