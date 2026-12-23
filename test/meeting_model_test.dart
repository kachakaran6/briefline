import 'package:briefline/models/meeting.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Meeting and AudioChunk round-trip through JSON', () {
    final meeting = Meeting(
      id: 'mtg_1',
      createdAt: DateTime.utc(2026, 12, 23, 10, 30),
      timeZoneName: 'IST',
      timeZoneOffsetMinutes: 330,
      status: MeetingStatus.transcribing,
      chunks: const [
        AudioChunk(
          index: 1,
          fileName: 'chunk_001.wav',
          durationMs: 15000,
          byteCount: 480000,
          status: ChunkStatus.pending,
        ),
        AudioChunk(
          index: 0,
          fileName: 'chunk_000.wav',
          durationMs: 160000,
          byteCount: 5120000,
          status: ChunkStatus.done,
          transcript: 'Hello team.',
        ),
      ],
    );

    final decoded = Meeting.fromJson(meeting.toJson());
    expect(decoded.id, 'mtg_1');
    expect(decoded.status, MeetingStatus.transcribing);
    expect(decoded.chunks.map((c) => c.index).toList(), [0, 1]);
    expect(decoded.chunks[0].transcript, 'Hello team.');
    expect(decoded.totalDurationMs, 175000);
    expect(decoded.completedChunksCount, 1);
  });
}
