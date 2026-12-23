import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import '../config.dart';
import '../models/meeting.dart';
import 'audio_chunker.dart';
import 'foreground_service.dart';
import 'meeting_storage.dart';
import 'wav_writer.dart';

typedef ChunkClosedCallback = Future<void> Function(AudioChunk chunk);
typedef ActiveChunkProgressCallback = void Function({
  required int elapsedMs,
  required int activeChunkIndex,
  required int activeChunkMs,
  required double normalizedLevel,
});

class RecorderService {
  final MeetingStorage _storage;
  final ForegroundRecordingService _foregroundService;

  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _streamSub;
  StreamSubscription<RecordState>? _stateSub;
  Timer? _ticker;

  final AudioChunker _chunker = AudioChunker();
  WavChunkFileWriter? _activeWriter;
  int _nextChunkIndex = 0;
  String? _activeMeetingId;
  DateTime? _startedAt;
  double _latestLevel = 0.0;
  int _lastNotificationSecond = -1;

  Future<void> _writeQueue = Future.value();
  bool _isStopping = false;
  bool _acceptingStreamData = false;

  RecorderService({
    required this._storage,
    ForegroundRecordingService? foregroundService,
  }) : _foregroundService = foregroundService ?? ForegroundRecordingService();

  bool get isRecording => _activeMeetingId != null && !_isStopping;

  Future<String?> ensurePermissions() =>
      _foregroundService.ensurePermissions();

  Future<void> start({
    required String meetingId,
    required ChunkClosedCallback onChunkClosed,
    required ActiveChunkProgressCallback onProgress,
    required void Function(Object error) onStreamError,
  }) async {
    if (_activeMeetingId != null) {
      throw StateError('A recording is already active.');
    }
    _isStopping = false;
    _acceptingStreamData = true;
    _chunker.reset();
    _nextChunkIndex = 0;
    _latestLevel = 0.0;
    _lastNotificationSecond = -1;
    _writeQueue = Future.value();
    _activeMeetingId = meetingId;
    _startedAt = DateTime.now();

    final recorder = AudioRecorder();
    _recorder = recorder;
    final hasPerm = await recorder.hasPermission(request: false);
    if (!hasPerm) {
      _activeMeetingId = null;
      await recorder.dispose();
      _recorder = null;
      throw StateError('Microphone permission not granted.');
    }

    await _foregroundService.start(title: 'Recording meeting');

    try {
      await _openNextChunkWriter(meetingId);
      final stream = await recorder.startStream(
        const RecordConfig(
          encoder: AudioEncoder.pcm16bits,
          sampleRate: Config.sampleRate,
          numChannels: Config.numChannels,
          autoGain: false,
          echoCancel: false,
          noiseSuppress: false,
        ),
      );

      _stateSub = recorder.onStateChanged().listen((state) {
        if (state == RecordState.pause && !_isStopping) {
          _foregroundService.updateNotification(
            title: 'Recording paused (audio interrupted)',
            text: 'Waiting for audio focus to resume',
          );
        } else if (state == RecordState.record && !_isStopping) {
          _foregroundService.updateNotification(
            title: 'Recording meeting',
            text: 'Microphone active • Chunk ${_nextChunkIndex + 1}',
          );
        }
      });

      _streamSub = stream.listen(
        (Uint8List data) {
          if (!_acceptingStreamData) return;
          final output = _chunker.addBytes(data);
          _latestLevel = output.normalizedLevel;
          _writeQueue = _writeQueue.then((_) async {
            await _processActions(
              meetingId: meetingId,
              actions: output.actions,
              onChunkClosed: onChunkClosed,
            );
          }).catchError((Object e) {
            onStreamError(e);
          });
        },
        onError: onStreamError,
        cancelOnError: false,
      );

      _ticker = Timer.periodic(const Duration(milliseconds: 200), (_) {
        if (_startedAt == null || _isStopping) return;
        final elapsedMs = DateTime.now().difference(_startedAt!).inMilliseconds;
        onProgress(
          elapsedMs: elapsedMs,
          activeChunkIndex: _nextChunkIndex,
          activeChunkMs: _chunker.currentChunkDurationMs,
          normalizedLevel: _latestLevel,
        );
        _latestLevel *= 0.85;
        final elapsedSeconds = elapsedMs ~/ 1000;
        if (elapsedSeconds != _lastNotificationSecond) {
          _lastNotificationSecond = elapsedSeconds;
          final formatted = _formatDuration(Duration(seconds: elapsedSeconds));
          _foregroundService.updateNotification(
            title: 'Recording meeting',
            text: '$formatted • Chunk ${_nextChunkIndex + 1}',
          );
        }
      });
    } catch (e) {
      await _cleanupOnStartFailure();
      rethrow;
    }
  }

  Future<void> _openNextChunkWriter(String meetingId) async {
    final fileName = MeetingStorage.chunkFileName(_nextChunkIndex);
    final file = await _storage.chunkFile(meetingId, fileName);
    final writer = WavChunkFileWriter(
      file: file,
      sampleRate: Config.sampleRate,
      numChannels: Config.numChannels,
      bitsPerSample: Config.bitsPerSample,
    );
    await writer.open();
    _activeWriter = writer;
  }

  Future<void> _processActions({
    required String meetingId,
    required List<ChunkerAction> actions,
    required ChunkClosedCallback onChunkClosed,
  }) async {
    for (final action in actions) {
      switch (action) {
        case WriteChunkBytes(:final bytes):
          await _activeWriter?.appendPcm(bytes);
        case CloseCurrentChunk():
          final finishedWriter = _activeWriter;
          _activeWriter = null;
          if (finishedWriter != null) {
            await finishedWriter.finalizeAndClose();
            final closedIndex = _nextChunkIndex;
            _nextChunkIndex++;
            final chunk = AudioChunk(
              index: closedIndex,
              fileName: MeetingStorage.chunkFileName(closedIndex),
              durationMs: finishedWriter.durationMs,
              byteCount: finishedWriter.pcmBytesWritten,
              status: ChunkStatus.pending,
            );
            await onChunkClosed(chunk);
          }
          if (!_isStopping) {
            await _openNextChunkWriter(meetingId);
          }
      }
    }
  }

  Future<AudioChunk?> stop() async {
    if (_activeMeetingId == null) return null;
    _isStopping = true;
    _ticker?.cancel();
    _ticker = null;

    final recorder = _recorder;
    _recorder = null;
    try {
      if (recorder != null) {
        await recorder.stop();
        await recorder.dispose();
      }
    } catch (_) {}

    _acceptingStreamData = false;
    await _stateSub?.cancel();
    _stateSub = null;
    await _stateSub?.cancel();
    _stateSub = null;
    await _streamSub?.cancel();
    _streamSub = null;
    await _writeQueue;

    AudioChunk? finalChunk;
    final writer = _activeWriter;
    _activeWriter = null;
    if (writer != null) {
      await writer.finalizeAndClose();
      if (writer.pcmBytesWritten > 0) {
        finalChunk = AudioChunk(
          index: _nextChunkIndex,
          fileName: MeetingStorage.chunkFileName(_nextChunkIndex),
          durationMs: writer.durationMs,
          byteCount: writer.pcmBytesWritten,
          status: ChunkStatus.pending,
        );
      } else {
        try {
          if (await writer.file.exists()) await writer.file.delete();
        } catch (_) {}
      }
    }

    _chunker.reset();
    _activeMeetingId = null;
    _startedAt = null;
    await _foregroundService.stop();
    return finalChunk;
  }

  Future<void> _cleanupOnStartFailure() async {
    _isStopping = true;
    _acceptingStreamData = false;
    _ticker?.cancel();
    _ticker = null;
    await _stateSub?.cancel();
    _stateSub = null;
    await _streamSub?.cancel();
    _streamSub = null;
    try {
      await _activeWriter?.finalizeAndClose();
    } catch (_) {}
    _activeWriter = null;
    try {
      await _recorder?.dispose();
    } catch (_) {}
    _recorder = null;
    _activeMeetingId = null;
    _startedAt = null;
    await _foregroundService.stop();
  }

  static String _formatDuration(Duration d) {
    final hours = d.inHours;
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mins:$secs';
    }
    return '$mins:$secs';
  }
}
