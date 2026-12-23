import 'dart:io';

import 'package:briefline/models/meeting.dart';
import 'package:briefline/screens/meeting_screen.dart';
import 'package:briefline/services/meeting_storage.dart';
import 'package:briefline/state/meeting_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MeetingScreen renders tabs, Needs review badge, and toggles task checkbox', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('tasks_ui_test_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final storage = MeetingStorage(baseDirectory: tempDir);
    await tester.runAsync(() async {
      await storage.saveMeeting(Meeting(
        id: 'm_ui',
        createdAt: DateTime(2026, 12, 23, 11, 0),
        timeZoneName: 'IST',
        timeZoneOffsetMinutes: 330,
        status: MeetingStatus.done,
        chunks: const [
          AudioChunk(
            index: 0,
            fileName: 'chunk_000.wav',
            durationMs: 2000,
            byteCount: 64000,
            status: ChunkStatus.done,
            transcript: 'Asha will send the budget tomorrow.',
          ),
        ],
        extraction: const ExtractionResult(
          title: 'Budget Sync',
          summary: 'Asha sending budget.',
          minutes: [MinuteTopic(topic: 'Finance', points: ['Send budget'])],
          decisions: [DecisionItem(text: 'Use Q4 sheet', evidence: 'use Q4 sheet', needsReview: true)],
          tasks: [
            TaskItem(
              id: 't1',
              title: 'Send budget',
              details: 'Email team',
              owner: 'Asha',
              dueDate: '2026-12-24',
              priority: 'high',
              evidence: 'Asha will send the budget tomorrow.',
              needsReview: false,
            ),
          ],
          openQuestions: [],
        ),
      ));
    });
    final store = MeetingStore(storage: storage);
    await tester.runAsync(() => store.initialize());

    await tester.pumpWidget(MaterialApp(home: MeetingScreen(store: store, meetingId: 'm_ui')));
    await tester.pump();

    await tester.tap(find.text('Minutes'));
    await tester.pumpAndSettle();
    expect(find.text('Asha sending budget.'), findsOneWidget);
    expect(find.text('Needs review'), findsOneWidget);

    await tester.tap(find.text('Tasks'));
    await tester.pumpAndSettle();
    expect(find.text('Send budget'), findsOneWidget);
    expect(find.text('0 of 1 completed'), findsOneWidget);

    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    expect(find.text('1 of 1 completed'), findsOneWidget);
  });
}
