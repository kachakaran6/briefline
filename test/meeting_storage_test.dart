import 'dart:io';

import 'package:briefline/models/meeting.dart';
import 'package:briefline/services/meeting_storage.dart';
import 'package:briefline/state/meeting_store.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tempDir;
  late MeetingStorage storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('storage_test_');
    storage = MeetingStorage(baseDirectory: tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  test('saves, sorts by date descending, ignores corrupt JSON, and deletes', () async {
    final older = Meeting(
      id: 'm1',
      createdAt: DateTime.utc(2026, 12, 20),
      timeZoneName: 'UTC',
      timeZoneOffsetMinutes: 0,
      status: MeetingStatus.done,
      chunks: const [],
    );
    final newer = Meeting(
      id: 'm2',
      createdAt: DateTime.utc(2026, 12, 23),
      timeZoneName: 'UTC',
      timeZoneOffsetMinutes: 0,
      status: MeetingStatus.done,
      chunks: const [],
    );
    await storage.saveMeeting(older);
    await storage.saveMeeting(newer);

    final corruptDir = await storage.meetingDir('m_bad');
    await File('${corruptDir.path}/meeting.json').writeAsString('{corrupt');

    final store = MeetingStore(storage: storage);
    await store.initialize();
    expect(store.meetings.map((m) => m.id).toList(), ['m2', 'm1']);

    await store.deleteMeeting('m1');
    expect(store.meetings.map((m) => m.id).toList(), ['m2']);
    expect(await storage.loadMeeting('m1'), isNull);
  });
}
