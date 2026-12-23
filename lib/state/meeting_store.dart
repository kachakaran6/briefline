import 'package:flutter/foundation.dart';
import 'package:share_plus/share_plus.dart';

import '../models/meeting.dart';
import '../services/meeting_storage.dart';
import '../services/openrouter_client.dart';
import '../services/pipeline_runner.dart';
import '../services/recorder_service.dart';

class MeetingStore extends ChangeNotifier {
  final MeetingStorage _storage;
  final RecorderService _recorder;
  late final PipelineRunner _pipeline;

  List<Meeting> _meetings = [];
  bool _initialized = false;
  bool _isLoading = true;
  String? _activeRecordingId;
  int _recordingElapsedMs = 0;
  int _activeChunkIndex = 0;
  int _activeChunkMs = 0;
  double _inputLevel = 0.0;
  String? _recordingError;

  MeetingStore({
    MeetingStorage? storage,
    RecorderService? recorder,
    OpenRouterClient? client,
  })  : _storage = storage ?? MeetingStorage(),
        _recorder = recorder ?? RecorderService(storage: storage ?? MeetingStorage()) {
    _pipeline = PipelineRunner(
      storage: _storage,
      client: client ?? OpenRouterClient(),
      getMeeting: getMeetingById,
      updateMeeting: saveMeeting,
    );
  }

  List<Meeting> get meetings => List.unmodifiable(_meetings);
  bool get isLoading => _isLoading;
  bool get isRecording => _activeRecordingId != null;
  String? get activeRecordingId => _activeRecordingId;
  int get recordingElapsedMs => _recordingElapsedMs;
  int get activeChunkIndex => _activeChunkIndex;
  int get activeChunkMs => _activeChunkMs;
  double get inputLevel => _inputLevel;
  String? get recordingError => _recordingError;

  Meeting? get activeRecordingMeeting =>
      _activeRecordingId == null ? null : getMeetingById(_activeRecordingId!);

  Meeting? getMeetingById(String id) {
    for (final m in _meetings) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _isLoading = true;
    notifyListeners();
    try {
      _meetings = await _storage.loadAllMeetings();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
    for (final meeting in _meetings) {
      if (meeting.status == MeetingStatus.transcribing ||
          meeting.status == MeetingStatus.transcribed ||
          meeting.status == MeetingStatus.extracting) {
        _pipeline.processMeeting(meeting.id);
      }
    }
  }

  Future<void> saveMeeting(Meeting updated) async {
    final idx = _meetings.indexWhere((m) => m.id == updated.id);
    if (idx >= 0) {
      _meetings = [..._meetings]..[idx] = updated;
    } else {
      _meetings = [updated, ..._meetings];
    }
    notifyListeners();
    await _storage.saveMeeting(updated);
  }

  Future<Meeting> startRecording() async {
    if (_activeRecordingId != null) {
      throw StateError('A recording is already in progress.');
    }
    final permError = await _recorder.ensurePermissions();
    if (permError != null) {
      throw StateError(permError);
    }
    final now = DateTime.now();
    final id = 'mtg_${now.millisecondsSinceEpoch}';
    final meeting = Meeting(
      id: id,
      createdAt: now,
      timeZoneName: now.timeZoneName,
      timeZoneOffsetMinutes: now.timeZoneOffset.inMinutes,
      status: MeetingStatus.recording,
      chunks: const [],
    );
    await saveMeeting(meeting);
    _activeRecordingId = id;
    _recordingElapsedMs = 0;
    _activeChunkIndex = 0;
    _activeChunkMs = 0;
    _inputLevel = 0.0;
    _recordingError = null;
    notifyListeners();

    try {
      await _recorder.start(
        meetingId: id,
        onChunkClosed: (AudioChunk chunk) async {
          final current = getMeetingById(id);
          if (current == null) return;
          final chunks = [...current.chunks, chunk]
            ..sort((a, b) => a.index.compareTo(b.index));
          await saveMeeting(current.copyWith(chunks: chunks));
          _pipeline.triggerWhileRecording(id);
        },
        onProgress: ({
          required int elapsedMs,
          required int activeChunkIndex,
          required int activeChunkMs,
          required double normalizedLevel,
        }) {
          _recordingElapsedMs = elapsedMs;
          _activeChunkIndex = activeChunkIndex;
          _activeChunkMs = activeChunkMs;
          _inputLevel = normalizedLevel;
          notifyListeners();
        },
        onStreamError: (Object error) {
          _recordingError = error.toString();
          notifyListeners();
        },
      );
      return meeting;
    } catch (e) {
      _activeRecordingId = null;
      await _storage.deleteMeeting(id);
      _meetings = _meetings.where((m) => m.id != id).toList();
      notifyListeners();
      rethrow;
    }
  }

  Future<Meeting?> stopRecording() async {
    final id = _activeRecordingId;
    if (id == null) return null;
    final finalChunk = await _recorder.stop();
    _activeRecordingId = null;
    _inputLevel = 0.0;
    var current = getMeetingById(id);
    if (current == null) {
      notifyListeners();
      return null;
    }
    final chunks = [...current.chunks];
    if (finalChunk != null) {
      chunks.add(finalChunk);
      chunks.sort((a, b) => a.index.compareTo(b.index));
    }
    if (chunks.isEmpty) {
      current = current.copyWith(
        status: MeetingStatus.failed,
        chunks: chunks,
        errorKind: ErrorKind.unknown,
        errorMessage: 'No audio was captured during this recording.',
        failedStage: MeetingStatus.transcribing,
      );
      await saveMeeting(current);
      return current;
    }
    current = current.copyWith(
      status: MeetingStatus.transcribing,
      chunks: chunks,
      clearErrorMessage: true,
      errorKind: ErrorKind.none,
      clearFailedStage: true,
    );
    await saveMeeting(current);
    _pipeline.processMeeting(id);
    return current;
  }

  Future<void> retryMeeting(String meetingId) async {
    final current = getMeetingById(meetingId);
    if (current == null || current.status == MeetingStatus.recording) return;
    final resetChunks = current.chunks
        .map((c) => c.status == ChunkStatus.done
            ? c
            : c.copyWith(status: ChunkStatus.pending, clearError: true))
        .toList();
    final allTranscribed = resetChunks.isNotEmpty &&
        resetChunks.every((c) => c.status == ChunkStatus.done);
    final updated = current.copyWith(
      status: allTranscribed ? MeetingStatus.transcribed : MeetingStatus.transcribing,
      chunks: resetChunks,
      clearErrorMessage: true,
      errorKind: ErrorKind.none,
      clearFailedStage: true,
    );
    await saveMeeting(updated);
    _pipeline.processMeeting(meetingId);
  }

  Future<String> chunkFilePath(String meetingId, String fileName) async {
    final file = await _storage.chunkFile(meetingId, fileName);
    return file.path;
  }

  Future<void> toggleTaskDone(String meetingId, String taskId) async {
    final meeting = getMeetingById(meetingId);
    final extraction = meeting?.extraction;
    if (meeting == null || extraction == null) return;
    final tasks = extraction.tasks
        .map((t) => t.id == taskId ? t.copyWith(isDone: !t.isDone) : t)
        .toList();
    await saveMeeting(meeting.copyWith(extraction: extraction.copyWith(tasks: tasks)));
  }

  Future<void> updateTask(String meetingId, TaskItem updatedTask) async {
    final meeting = getMeetingById(meetingId);
    final extraction = meeting?.extraction;
    if (meeting == null || extraction == null) return;
    final tasks = extraction.tasks
        .map((t) => t.id == updatedTask.id ? updatedTask : t)
        .toList();
    await saveMeeting(meeting.copyWith(extraction: extraction.copyWith(tasks: tasks)));
  }

  Future<void> shareMeetingText(Meeting meeting) async {
    final text = formatMeetingForShare(meeting);
    await SharePlus.instance.share(
      ShareParams(text: text, subject: meeting.displayTitle),
    );
  }

  static String formatMeetingForShare(Meeting meeting) {
    final buf = StringBuffer();
    buf.writeln(meeting.displayTitle);
    final local = meeting.createdAt.toLocal();
    buf.writeln(
      'Date: ${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}',
    );
    buf.writeln();
    final ext = meeting.extraction;
    if (ext != null) {
      if (ext.summary.isNotEmpty) {
        buf.writeln('SUMMARY');
        buf.writeln(ext.summary);
        buf.writeln();
      }
      if (ext.tasks.isNotEmpty) {
        buf.writeln('TASKS');
        for (final t in ext.tasks) {
          final check = t.isDone ? '[x]' : '[ ]';
          final owner = t.owner != null && t.owner!.isNotEmpty ? ' • Owner: ${t.owner}' : '';
          final due = t.dueDate != null
              ? ' • Due: ${t.dueDate}'
              : (t.dueText != null && t.dueText!.isNotEmpty ? ' • Due: ${t.dueText}' : '');
          buf.writeln('$check ${t.title} (${t.priority}$owner$due)');
          if (t.details.isNotEmpty) buf.writeln('    ${t.details}');
          if (t.evidence.isNotEmpty) buf.writeln('    Evidence: "${t.evidence}"');
        }
        buf.writeln();
      }
      if (ext.decisions.isNotEmpty) {
        buf.writeln('DECISIONS');
        for (final d in ext.decisions) {
          buf.writeln('- ${d.text}');
          if (d.evidence.isNotEmpty) buf.writeln('  Evidence: "${d.evidence}"');
        }
        buf.writeln();
      }
      if (ext.minutes.isNotEmpty) {
        buf.writeln('MINUTES');
        for (final m in ext.minutes) {
          buf.writeln('* ${m.topic}');
          for (final p in m.points) {
            buf.writeln('  - $p');
          }
        }
        buf.writeln();
      }
      if (ext.openQuestions.isNotEmpty) {
        buf.writeln('OPEN QUESTIONS');
        for (final q in ext.openQuestions) {
          buf.writeln('- $q');
        }
        buf.writeln();
      }
    } else if (meeting.combinedTranscript.isNotEmpty) {
      buf.writeln('TRANSCRIPT');
      buf.writeln(meeting.combinedTranscript);
    }
    return buf.toString().trim();
  }

  Future<void> deleteMeeting(String meetingId) async {
    if (_activeRecordingId == meetingId) {
      await stopRecording();
    }
    await _storage.deleteMeeting(meetingId);
    _meetings = _meetings.where((m) => m.id != meetingId).toList();
    notifyListeners();
  }
}
