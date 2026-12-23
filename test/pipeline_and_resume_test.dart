import 'dart:convert';
import 'dart:io';

import 'package:briefline/models/meeting.dart';
import 'package:briefline/services/meeting_storage.dart';
import 'package:briefline/services/openrouter_client.dart';
import 'package:briefline/services/pipeline_runner.dart';
import 'package:briefline/services/wav_writer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  late Directory tempDir;
  late MeetingStorage storage;

  setUp(() async {
    tempDir = await Directory.systemTemp.createTemp('pipeline_test_');
    storage = MeetingStorage(baseDirectory: tempDir);
  });

  tearDown(() async {
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  Future<void> writeDummyWav(String meetingId, String fileName) async {
    final file = await storage.chunkFile(meetingId, fileName);
    await file.parent.create(recursive: true);
    final header = WavHeader.build(pcmDataBytes: 320);
    await file.writeAsBytes([...header, ...List<int>.filled(320, 1)], flush: true);
  }

  test('transcribes chunks in index order, skips done chunks, and joins transcript', () async {
    const meetingId = 'mtg_order';
    await writeDummyWav(meetingId, 'chunk_000.wav');
    await writeDummyWav(meetingId, 'chunk_001.wav');

    var meeting = Meeting(
      id: meetingId,
      createdAt: DateTime(2026, 12, 23, 10, 0),
      timeZoneName: 'IST',
      timeZoneOffsetMinutes: 330,
      status: MeetingStatus.transcribing,
      chunks: const [
        AudioChunk(
          index: 1,
          fileName: 'chunk_001.wav',
          durationMs: 10,
          byteCount: 320,
          status: ChunkStatus.pending,
        ),
        AudioChunk(
          index: 0,
          fileName: 'chunk_000.wav',
          durationMs: 10,
          byteCount: 320,
          status: ChunkStatus.done,
          transcript: 'First chunk.',
        ),
      ],
    );
    await storage.saveMeeting(meeting);

    var calls = 0;
    final mock = MockClient((req) async {
      if (req.url.path.endsWith('/chat/completions')) {
        return http.Response(jsonEncode({
          'choices': [{'message': {'content': jsonEncode({'title': 'T', 'summary': 'S', 'minutes': [], 'decisions': [], 'tasks': [], 'open_questions': []})}}]
        }), 200);
      }
      calls++;
      return http.Response(jsonEncode({'text': 'Second chunk.'}), 200);
    });

    final runner = PipelineRunner(
      storage: storage,
      client: OpenRouterClient(httpClient: mock, apiKey: 'k', delayFn: (_) async {}),
      getMeeting: (id) => id == meetingId ? meeting : null,
      updateMeeting: (updated) async {
        meeting = updated;
        await storage.saveMeeting(updated);
      },
    );

    await runner.processMeeting(meetingId);
    expect(calls, 1);
    expect(meeting.status, MeetingStatus.done);
    expect(meeting.combinedTranscript, 'First chunk.\n\nSecond chunk.');
  });
}
