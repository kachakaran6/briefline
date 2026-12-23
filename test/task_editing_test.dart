import 'dart:io';

import 'package:briefline/models/meeting.dart';
import 'package:briefline/services/meeting_storage.dart';
import 'package:briefline/state/meeting_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late MeetingStorage storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('task_edit_test_');
    storage = MeetingStorage(baseDirectory: tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('toggleTaskDone, updateTask, and formatMeetingForShare persist edits', () async {
    final meeting = Meeting(
      id: 'm_edit',
      createdAt: DateTime(2026, 12, 23, 10, 0),
      timeZoneName: 'IST',
      timeZoneOffsetMinutes: 330,
      status: MeetingStatus.done,
      chunks: const [],
      extraction: const ExtractionResult(
        title: 'Sprint Review',
        summary: 'Reviewed tasks.',
        minutes: [MinuteTopic(topic: 'Release', points: ['Tag v1'])],
        decisions: [DecisionItem(text: 'Ship Friday', evidence: 'Ship on Friday')],
        tasks: [
          TaskItem(
            id: 't1',
            title: 'Tag release',
            details: 'Old details',
            owner: null,
            dueDate: null,
            priority: 'medium',
            evidence: 'Someone tag release',
          ),
        ],
        openQuestions: ['Who deploys?'],
      ),
    );
    await storage.saveMeeting(meeting);
    final store = MeetingStore(storage: storage);
    await store.initialize();

    await store.toggleTaskDone('m_edit', 't1');
    var updated = store.getMeetingById('m_edit')!.extraction!.tasks.single;
    expect(updated.isDone, isTrue);

    await store.updateTask(
      'm_edit',
      updated.copyWith(owner: 'Karan', dueDate: '2026-12-25', priority: 'high'),
    );
    final reloaded = await storage.loadMeeting('m_edit');
    updated = reloaded!.extraction!.tasks.single;
    expect(updated.owner, 'Karan');
    expect(updated.dueDate, '2026-12-25');
    expect(updated.priority, 'high');

    final shared = MeetingStore.formatMeetingForShare(reloaded);
    expect(shared, contains('[x] Tag release (high • Owner: Karan • Due: 2026-12-25)'));
    expect(shared, contains('Ship Friday'));
  });
}
