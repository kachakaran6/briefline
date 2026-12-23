import 'dart:io';

import 'package:briefline/models/meeting.dart';
import 'package:briefline/screens/home_screen.dart';
import 'package:briefline/services/meeting_storage.dart';
import 'package:briefline/state/meeting_store.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('HomeScreen displays saved meetings, status chips, and delete dialog', (tester) async {
    final tempDir = Directory.systemTemp.createTempSync('home_ui_test_');
    addTearDown(() {
      if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
    });
    final storage = MeetingStorage(baseDirectory: tempDir);
    await tester.runAsync(() async {
      await storage.saveMeeting(Meeting(
        id: 'm_done',
        createdAt: DateTime(2026, 12, 23, 9, 0),
        timeZoneName: 'IST',
        timeZoneOffsetMinutes: 330,
        status: MeetingStatus.done,
        chunks: const [],
        extraction: const ExtractionResult(
          title: 'Design Sync',
          summary: 'Agreed on layout.',
          minutes: [],
          decisions: [],
          tasks: [],
          openQuestions: [],
        ),
      ));
    });
    final store = MeetingStore(storage: storage);
    await tester.runAsync(() => store.initialize());

    await tester.pumpWidget(MaterialApp(home: HomeScreen(store: store)));
    await tester.pump();

    expect(find.text('Design Sync'), findsOneWidget);
    expect(find.text('Done'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.delete_outline));
    await tester.pumpAndSettle();
    expect(find.text('Delete meeting?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Design Sync'), findsOneWidget);
  });
}
