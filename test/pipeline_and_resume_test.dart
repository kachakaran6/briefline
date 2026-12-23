import 'dart:convert';
import 'dart:io';

import 'package:briefline/config.dart';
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

  test('Job B retries validation once then falls back and preserves owner', () async {
    const mtgId = 'mtg_fb';
    await writeDummyWav(mtgId, 'chunk_000.wav');
    var meeting = Meeting(
      id: mtgId,
      createdAt: DateTime(2026, 12, 23, 14, 0),
      timeZoneName: 'IST',
      timeZoneOffsetMinutes: 330,
      status: MeetingStatus.transcribed,
      chunks: const [
        AudioChunk(
          index: 0,
          fileName: 'chunk_000.wav',
          durationMs: 1000,
          byteCount: 32000,
          status: ChunkStatus.done,
          transcript: 'Meera will prepare the demo.',
        ),
      ],
    );
    await storage.saveMeeting(meeting);
    final models = <String>[];
    final mock = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      final m = body['model'] as String;
      models.add(m);
      if (m == Config.extractionModel) {
        return http.Response(jsonEncode({'choices': [{'message': {'content': '{"title":"bad"}'}}]}), 200);
      }
      return http.Response(jsonEncode({
        'choices': [{
          'message': {
            'content': jsonEncode({
              'title': 'Demo Prep', 'summary': 'Demo plan.', 'minutes': [], 'decisions': [],
              'tasks': [{'title': 'Prepare demo', 'details': '', 'owner': 'Meera', 'due_date': null, 'due_text': null, 'priority': 'medium', 'evidence': 'Meera will prepare the demo.'}],
              'open_questions': [],
            }),
          }
        }]
      }), 200);
    });
    final runner = PipelineRunner(
      storage: storage,
      client: OpenRouterClient(httpClient: mock, apiKey: 'k', delayFn: (_) async {}),
      getMeeting: (id) => id == mtgId ? meeting : null,
      updateMeeting: (u) async { meeting = u; await storage.saveMeeting(u); },
    );
    await runner.processMeeting(mtgId);
    expect(models, [Config.extractionModel, Config.extractionModel, Config.extractionFallbackModel]);
    expect(meeting.status, MeetingStatus.done);
    expect(meeting.extraction?.tasks.single.owner, 'Meera');
  });

  test('Crash recovery repairs WAV and transitions recording -> transcribing', () async {
    const mtgId = 'mtg_crash';
    final file = await storage.chunkFile(mtgId, 'chunk_000.wav');
    await file.parent.create(recursive: true);
    await file.writeAsBytes([...WavHeader.build(pcmDataBytes: 0), ...List<int>.filled(640, 2)], flush: true);
    await storage.saveMeeting(Meeting(
      id: mtgId,
      createdAt: DateTime(2026, 12, 23, 17, 0),
      timeZoneName: 'IST',
      timeZoneOffsetMinutes: 330,
      status: MeetingStatus.recording,
      chunks: const [],
    ));
    final loaded = await storage.loadAllMeetingsWithRepair();
    expect(loaded.single.status, MeetingStatus.transcribing);
    expect(loaded.single.chunks.single.byteCount, 640);
  });

  test('Temporary upstream 429 on primary extraction model falls back to fallback model', () async {
    const mtgId = 'mtg_429_fb';
    await writeDummyWav(mtgId, 'chunk_000.wav');
    var meeting = Meeting(
      id: mtgId,
      createdAt: DateTime(2026, 12, 23, 18, 0),
      timeZoneName: 'IST',
      timeZoneOffsetMinutes: 330,
      status: MeetingStatus.transcribed,
      chunks: const [
        AudioChunk(
          index: 0,
          fileName: 'chunk_000.wav',
          durationMs: 1000,
          byteCount: 32000,
          status: ChunkStatus.done,
          transcript: 'Karan will share the release link.',
        ),
      ],
    );
    await storage.saveMeeting(meeting);
    final mock = MockClient((req) async {
      final body = jsonDecode(req.body) as Map<String, dynamic>;
      if (body['model'] == Config.extractionModel) {
        return http.Response(
          jsonEncode({
            'error': {'message': 'z-ai/glm-5.3:free is temporarily rate-limited upstream', 'code': 429},
          }),
          429,
        );
      }
      return http.Response(
        jsonEncode({
          'choices': [
            {
              'message': {
                'content': jsonEncode({
                  'title': 'Release Sync',
                  'summary': 'Sharing link.',
                  'minutes': [],
                  'decisions': [],
                  'tasks': [
                    {
                      'title': 'Share release link',
                      'details': '',
                      'owner': 'Karan',
                      'due_date': null,
                      'due_text': null,
                      'priority': 'medium',
                      'evidence': 'Karan will share the release link.',
                    },
                  ],
                  'open_questions': [],
                }),
              },
            },
          ],
        }),
        200,
      );
    });
    final runner = PipelineRunner(
      storage: storage,
      client: OpenRouterClient(httpClient: mock, apiKey: 'k', maxRetries: 0, delayFn: (_) async {}),
      getMeeting: (id) => id == mtgId ? meeting : null,
      updateMeeting: (u) async {
        meeting = u;
        await storage.saveMeeting(u);
      },
    );
    await runner.processMeeting(mtgId);
    expect(meeting.status, MeetingStatus.done);
    expect(meeting.extraction?.modelUsed, Config.extractionFallbackModel);
    expect(meeting.extraction?.tasks.single.owner, 'Karan');
  });
}
