import 'dart:async';

import '../config.dart';
import '../models/meeting.dart';
import 'meeting_storage.dart';
import 'openrouter_client.dart';

typedef MeetingLookup = Meeting? Function(String meetingId);
typedef MeetingUpdater = Future<void> Function(Meeting updated);

class PipelineRunner {
  final MeetingStorage _storage;
  final OpenRouterClient _client;
  final MeetingLookup _getMeeting;
  final MeetingUpdater _updateMeeting;

  final Map<String, Future<void>> _activeLocks = {};

  PipelineRunner({
    required this._storage,
    required this._client,
    required this._getMeeting,
    required this._updateMeeting,
  });

  Future<void> processMeeting(String meetingId) {
    return _serialized(meetingId, () => _runTranscriptionLoop(meetingId));
  }

  Future<void> _serialized(String meetingId, Future<void> Function() task) {
    final prev = _activeLocks[meetingId] ?? Future<void>.value();
    final next = prev.catchError((_) {}).then((_) => task());
    _activeLocks[meetingId] = next;
    next.whenComplete(() {
      if (identical(_activeLocks[meetingId], next)) {
        _activeLocks.remove(meetingId);
      }
    });
    return next;
  }

  Future<void> _runTranscriptionLoop(String meetingId) async {
    final meeting = _getMeeting(meetingId);
    if (meeting == null || meeting.status == MeetingStatus.recording) return;
    final ordered = [...meeting.chunks]..sort((a, b) => a.index.compareTo(b.index));
    for (final chunk in ordered) {
      final file = await _storage.chunkFile(meetingId, chunk.fileName);
      final text = await _client.transcribeWav(
        wavBytes: await file.readAsBytes(),
        model: Config.sttModel,
      );
      final latest = _getMeeting(meetingId);
      if (latest == null) return;
      await _updateMeeting(
        _replaceChunk(latest, chunk.copyWith(status: ChunkStatus.done, transcript: text)),
      );
    }
  }

  static Meeting _replaceChunk(Meeting meeting, AudioChunk updatedChunk) {
    final chunks = [...meeting.chunks];
    final idx = chunks.indexWhere((c) => c.index == updatedChunk.index);
    if (idx >= 0) {
      chunks[idx] = updatedChunk;
    } else {
      chunks.add(updatedChunk);
      chunks.sort((a, b) => a.index.compareTo(b.index));
    }
    return meeting.copyWith(chunks: chunks);
  }
}
