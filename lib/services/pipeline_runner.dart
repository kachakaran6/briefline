import 'dart:async';

import '../config.dart';
import '../models/meeting.dart';
import 'extraction_validator.dart';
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
    return _serialized(meetingId, () async {
      var meeting = _getMeeting(meetingId);
      if (meeting == null ||
          meeting.status == MeetingStatus.done ||
          meeting.status == MeetingStatus.recording) {
        return;
      }
      if (!meeting.allChunksTranscribed) {
        await _runTranscriptionLoop(meetingId, whileRecording: false);
        meeting = _getMeeting(meetingId);
        if (meeting == null || meeting.status == MeetingStatus.failed) return;
      }
      meeting = _getMeeting(meetingId);
      if (meeting == null) return;
      if (meeting.allChunksTranscribed &&
          (meeting.status == MeetingStatus.transcribing ||
              meeting.status == MeetingStatus.transcribed ||
              meeting.status == MeetingStatus.extracting)) {
        await _runExtraction(meetingId);
      }
    });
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

  Future<void> _runExtraction(String meetingId) async {
    var meeting = _getMeeting(meetingId);
    if (meeting == null) return;
    final transcript = meeting.combinedTranscript;
    if (transcript.trim().isEmpty) {
      await _updateMeeting(
        meeting.copyWith(
          status: MeetingStatus.done,
          extraction: ExtractionResult(
            title: meeting.displayTitle,
            summary: 'No speech detected in the recording.',
            minutes: const [],
            decisions: const [],
            tasks: const [],
            openQuestions: const [],
          ),
          clearErrorMessage: true,
          errorKind: ErrorKind.none,
          clearFailedStage: true,
        ),
      );
      return;
    }
    meeting = meeting.copyWith(
      status: MeetingStatus.extracting,
      clearErrorMessage: true,
      errorKind: ErrorKind.none,
      clearFailedStage: true,
    );
    await _updateMeeting(meeting);
    final userPrompt = buildExtractionUserPrompt(meeting, transcript);
    try {
      final result = await extractWithFallback(
        userPrompt: userPrompt,
        transcript: transcript,
      );
      final latest = _getMeeting(meetingId);
      if (latest == null) return;
      await _updateMeeting(
        latest.copyWith(
          status: MeetingStatus.done,
          extraction: result,
          clearErrorMessage: true,
          errorKind: ErrorKind.none,
          clearFailedStage: true,
        ),
      );
    } on OpenRouterException catch (e) {
      final latest = _getMeeting(meetingId);
      if (latest == null) return;
      await _updateMeeting(
        latest.copyWith(
          status: MeetingStatus.failed,
          errorKind: e.kind,
          errorMessage: e.message,
          failedStage: MeetingStatus.extracting,
        ),
      );
    } on ExtractionValidationException catch (e) {
      final latest = _getMeeting(meetingId);
      if (latest == null) return;
      await _updateMeeting(
        latest.copyWith(
          status: MeetingStatus.failed,
          errorKind: ErrorKind.validation,
          errorMessage: 'Extraction output failed validation on primary and fallback models: ${e.message}',
          failedStage: MeetingStatus.extracting,
        ),
      );
    } catch (e) {
      final latest = _getMeeting(meetingId);
      if (latest == null) return;
      await _updateMeeting(
        latest.copyWith(
          status: MeetingStatus.failed,
          errorKind: ErrorKind.unknown,
          errorMessage: e.toString(),
          failedStage: MeetingStatus.extracting,
        ),
      );
    }
  }

  Future<ExtractionResult> extractWithFallback({
    required String userPrompt,
    required String transcript,
  }) async {
    try {
      return await extractWithSingleModel(
        model: Config.extractionModel,
        userPrompt: userPrompt,
        transcript: transcript,
      );
    } on OpenRouterException catch (e) {
      if (e.kind == ErrorKind.dailyCapReached) rethrow;
      return extractWithSingleModel(
        model: Config.extractionFallbackModel,
        userPrompt: userPrompt,
        transcript: transcript,
      );
    } on ExtractionValidationException {
      return extractWithSingleModel(
        model: Config.extractionFallbackModel,
        userPrompt: userPrompt,
        transcript: transcript,
      );
    }
  }

  Future<ExtractionResult> extractWithSingleModel({
    required String model,
    required String userPrompt,
    required String transcript,
  }) async {
    final baseMessages = <Map<String, String>>[
      {'role': 'system', 'content': Config.extractionSystemPrompt},
      {'role': 'user', 'content': userPrompt},
    ];
    final firstRaw = await _client.chatCompletion(
      model: model,
      messages: baseMessages,
      temperature: 0,
    );
    try {
      return ExtractionValidator.parseAndValidate(
        rawResponse: firstRaw,
        transcript: transcript,
        modelUsed: model,
      );
    } on ExtractionValidationException catch (validationErr) {
      final retryMessages = <Map<String, String>>[
        ...baseMessages,
        {'role': 'assistant', 'content': firstRaw},
        {
          'role': 'user',
          'content':
              'Your previous output was invalid: ${validationErr.message}\n'
              'Fix the JSON and return ONLY valid JSON matching the schema, with no markdown.',
        },
      ];
      final secondRaw = await _client.chatCompletion(
        model: model,
        messages: retryMessages,
        temperature: 0,
      );
      return ExtractionValidator.parseAndValidate(
        rawResponse: secondRaw,
        transcript: transcript,
        modelUsed: model,
      );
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
