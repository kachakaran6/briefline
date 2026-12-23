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
  final int quietWindowSamples;
  final double quietRmsThreshold;

  AudioChunker({
    this.sampleRate = Config.sampleRate,
    int quietWindowMs = 200,
    this.quietRmsThreshold = 0.015,
  }) : quietWindowSamples = math.max(1, (sampleRate * quietWindowMs) ~/ 1000);

  static double computeRms(Uint8List pcm16Bytes) {
    final sampleCount = pcm16Bytes.length ~/ 2;
    if (sampleCount == 0) return 0.0;
    final bd = ByteData.sublistView(pcm16Bytes);
    var sumSquares = 0.0;
    for (var i = 0; i < sampleCount; i++) {
      final s = bd.getInt16(i * 2, Endian.little);
      sumSquares += s * s;
    }
    return math.sqrt(sumSquares / sampleCount) / 32768.0;
  }

  bool isQuietWindow(Uint8List pcm16Bytes) {
    return computeRms(pcm16Bytes) < quietRmsThreshold;
  }

  static double rmsToNormalizedLevel(double rms) {
    if (rms <= 1e-6) return 0.0;
    final db = 20.0 * (math.log(rms) / math.ln10);
    const minDb = -55.0;
    const maxDb = -3.0;
    return ((db - minDb) / (maxDb - minDb)).clamp(0.0, 1.0);
  }
}
