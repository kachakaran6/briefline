import 'dart:io';

import 'package:briefline/main.dart';
import 'package:briefline/services/meeting_storage.dart';
import 'package:briefline/state/meeting_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('BrieflineApp renders empty state when no meetings exist', (
    tester,
  ) async {
    final tempDir = Directory.systemTemp.createTempSync('briefline_home_');
    addTearDown(() {
      if (tempDir.existsSync()) {
        tempDir.deleteSync(recursive: true);
      }
    });
    final store = MeetingStore(storage: MeetingStorage(baseDirectory: tempDir));
    await tester.runAsync(() => store.initialize());
    await tester.pumpWidget(BrieflineApp(store: store));
    await tester.pump();
    expect(find.text('No meetings yet'), findsOneWidget);
    expect(find.text('Start'), findsOneWidget);
  });
}
