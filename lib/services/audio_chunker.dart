import 'dart:math' as math;
import 'dart:typed_data';

import '../config.dart';

sealed class ChunkerAction {
  const ChunkerAction();
}

class WriteChunkBytes extends ChunkerAction {
  final Uint8List bytes;
  const WriteChunkBytes(this.bytes);
}

class CloseCurrentChunk extends ChunkerAction {
  final int totalPcmBytes;
  final bool forcedHardCut;
  const CloseCurrentChunk({
    required this.totalPcmBytes,
    required this.forcedHardCut,
  });
}

class ChunkerOutput {
  final List<ChunkerAction> actions;
  final double normalizedLevel;

  const ChunkerOutput({
    required this.actions,
    required this.normalizedLevel,
  });
}

class AudioChunker {
  final int sampleRate;
  final int softCutBytes;
  final int hardCutBytes;
  final int quietWindowSamples;
  final double quietRmsThreshold;

  int _currentChunkBytes = 0;
  int _windowSumSquares = 0;
  int _windowSampleCount = 0;
  int? _pendingOddByte;

  AudioChunker({
    this.sampleRate = Config.sampleRate,
    int softCutSeconds = Config.softCutSeconds,
    int hardCutSeconds = Config.hardCutSeconds,
    int quietWindowMs = 200,
    this.quietRmsThreshold = 0.015,
  })  : softCutBytes = softCutSeconds * sampleRate * 2,
        hardCutBytes = hardCutSeconds * sampleRate * 2,
        quietWindowSamples = math.max(1, (sampleRate * quietWindowMs) ~/ 1000) {
    assert(hardCutBytes >= softCutBytes);
  }

  int get currentChunkBytes => _currentChunkBytes;
  int get currentChunkDurationMs => (_currentChunkBytes * 1000) ~/ (sampleRate * 2);

  ChunkerOutput addBytes(Uint8List rawBytes) {
    if (rawBytes.isEmpty) {
      return const ChunkerOutput(actions: [], normalizedLevel: 0.0);
    }
    final Uint8List aligned;
    if (_pendingOddByte != null) {
      final combined = Uint8List(rawBytes.length + 1);
      combined[0] = _pendingOddByte!;
      combined.setRange(1, combined.length, rawBytes);
      _pendingOddByte = null;
      if (combined.length.isOdd) {
        _pendingOddByte = combined.last;
        aligned = combined.sublist(0, combined.length - 1);
      } else {
        aligned = combined;
      }
    } else if (rawBytes.length.isOdd) {
      _pendingOddByte = rawBytes.last;
      aligned = rawBytes.sublist(0, rawBytes.length - 1);
    } else {
      aligned = rawBytes;
    }
    if (aligned.isEmpty) {
      return const ChunkerOutput(actions: [], normalizedLevel: 0.0);
    }
    final actions = <ChunkerAction>[];
    final bd = ByteData.sublistView(aligned);
    final totalSamples = aligned.length ~/ 2;
    var bufferSumSquares = 0.0;
    var sliceStartByte = 0;
    for (var sampleIdx = 0; sampleIdx < totalSamples; sampleIdx++) {
      final sample = bd.getInt16(sampleIdx * 2, Endian.little);
      final sampleSq = sample * sample;
      bufferSumSquares += sampleSq;
      _currentChunkBytes += 2;
      _windowSumSquares += sampleSq;
      _windowSampleCount += 1;
      double? windowRms;
      if (_windowSampleCount >= quietWindowSamples) {
        windowRms = math.sqrt(_windowSumSquares / _windowSampleCount) / 32768.0;
        _windowSumSquares = 0;
        _windowSampleCount = 0;
      }
      final endByte = (sampleIdx + 1) * 2;
      final bool reachedHardCut = _currentChunkBytes >= hardCutBytes;
      final bool reachedQuietSoftCut = _currentChunkBytes >= softCutBytes &&
          windowRms != null &&
          windowRms < quietRmsThreshold;
      if (reachedHardCut || reachedQuietSoftCut) {
        if (endByte > sliceStartByte) {
          actions.add(WriteChunkBytes(aligned.sublist(sliceStartByte, endByte)));
        }
        actions.add(
          CloseCurrentChunk(
            totalPcmBytes: _currentChunkBytes,
            forcedHardCut: reachedHardCut && !reachedQuietSoftCut,
          ),
        );
        _currentChunkBytes = 0;
        _windowSumSquares = 0;
        _windowSampleCount = 0;
        sliceStartByte = endByte;
      }
    }
    if (sliceStartByte < aligned.length) {
      actions.add(WriteChunkBytes(aligned.sublist(sliceStartByte)));
    }
    final rms = math.sqrt(bufferSumSquares / totalSamples) / 32768.0;
    return ChunkerOutput(actions: actions, normalizedLevel: rmsToNormalizedLevel(rms));
  }

  void reset() {
    _currentChunkBytes = 0;
    _windowSumSquares = 0;
    _windowSampleCount = 0;
    _pendingOddByte = null;
  }

  static double rmsToNormalizedLevel(double rms) {
    if (rms <= 1e-6) return 0.0;
    final db = 20.0 * (math.log(rms) / math.ln10);
    const minDb = -55.0;
    const maxDb = -3.0;
    return ((db - minDb) / (maxDb - minDb)).clamp(0.0, 1.0);
  }
}
