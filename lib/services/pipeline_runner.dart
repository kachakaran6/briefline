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

  Future<void> triggerWhileRecording(String meetingId) {
    return _serialized(
      meetingId,
      () => _runTranscriptionLoop(meetingId, whileRecording: true),
    );
  }

  Future<void> processMeeting(String meetingId) {
    return _serialized(
      meetingId,
      () => _runTranscriptionLoop(meetingId, whileRecording: false),
    );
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

  Future<void> _runTranscriptionLoop(
    String meetingId, {
    required bool whileRecording,
  }) async {
    while (true) {
      var meeting = _getMeeting(meetingId);
      if (meeting == null) return;
      if (whileRecording && meeting.status != MeetingStatus.recording) return;
      if (!whileRecording && meeting.status == MeetingStatus.recording) return;
      final ordered = [...meeting.chunks]..sort((a, b) => a.index.compareTo(b.index));
      AudioChunk? nextChunk;
      for (final chunk in ordered) {
        // Never re-send finished chunks.
        if (chunk.status == ChunkStatus.done) continue;
        if (whileRecording && chunk.status == ChunkStatus.failed) continue;
        nextChunk = chunk;
        break;
      }
      if (nextChunk == null) {
        if (whileRecording) return;
        await _updateMeeting(
          meeting.copyWith(
            status: MeetingStatus.transcribed,
            clearErrorMessage: true,
            errorKind: ErrorKind.none,
            clearFailedStage: true,
          ),
        );
        return;
      }

      meeting = _replaceChunk(
        meeting,
        nextChunk.copyWith(status: ChunkStatus.transcribing, clearError: true),
      );
      await _updateMeeting(meeting);

      try {
        final file = await _storage.chunkFile(meetingId, nextChunk.fileName);
        final text = await _client.transcribeWav(
          wavBytes: await file.readAsBytes(),
          model: Config.sttModel,
        );
        final latest = _getMeeting(meetingId);
        if (latest == null) return;
        await _updateMeeting(
          _replaceChunk(
            latest,
            nextChunk.copyWith(status: ChunkStatus.done, transcript: text, clearError: true),
          ),
        );
      } on OpenRouterException catch (e) {
        final latest = _getMeeting(meetingId);
        if (latest == null) return;
        var updated = _replaceChunk(
          latest,
          nextChunk.copyWith(status: ChunkStatus.failed, error: e.message),
        );
        if (!whileRecording) {
          updated = updated.copyWith(
            status: MeetingStatus.failed,
            errorKind: e.kind,
            errorMessage: e.message,
            failedStage: MeetingStatus.transcribing,
          );
        }
        await _updateMeeting(updated);
        return;
      } catch (e) {
        final latest = _getMeeting(meetingId);
        if (latest == null) return;
        var updated = _replaceChunk(
          latest,
          nextChunk.copyWith(status: ChunkStatus.failed, error: e.toString()),
        );
        if (!whileRecording) {
          updated = updated.copyWith(
            status: MeetingStatus.failed,
            errorKind: ErrorKind.unknown,
            errorMessage: e.toString(),
            failedStage: MeetingStatus.transcribing,
          );
        }
        await _updateMeeting(updated);
        return;
      }
    }
  }

  static String buildExtractionUserPrompt(Meeting meeting, String transcript) {
    final local = meeting.createdAt.toLocal();
    final dateStr =
        '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    final weekday = weekdays[local.weekday - 1];
    final offsetMin = meeting.timeZoneOffsetMinutes;
    final sign = offsetMin >= 0 ? '+' : '-';
    final absMin = offsetMin.abs();
    final offsetStr =
        '$sign${(absMin ~/ 60).toString().padLeft(2, '0')}:${(absMin % 60).toString().padLeft(2, '0')}';
    return 'Meeting date: $dateStr\n'
        'Weekday: $weekday\n'
        'Timezone: ${meeting.timeZoneName} (UTC$offsetStr)\n\n'
        'Transcript:\n$transcript';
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
