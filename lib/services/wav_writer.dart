import 'dart:io';
import 'dart:typed_data';

class WavHeaderInfo {
  final int riffSize;
  final int audioFormat;
  final int numChannels;
  final int sampleRate;
  final int byteRate;
  final int blockAlign;
  final int bitsPerSample;
  final int dataSize;

  const WavHeaderInfo({
    required this.riffSize,
    required this.audioFormat,
    required this.numChannels,
    required this.sampleRate,
    required this.byteRate,
    required this.blockAlign,
    required this.bitsPerSample,
    required this.dataSize,
  });
}

/// Canonical 44-byte RIFF/WAVE PCM header builder and parser.
class WavHeader {
  WavHeader._();

  static const int headerSize = 44;

  static Uint8List build({
    required int pcmDataBytes,
    int sampleRate = 16000,
    int numChannels = 1,
    int bitsPerSample = 16,
  }) {
    final byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    final blockAlign = numChannels * (bitsPerSample ~/ 8);
    final riffSize = 36 + pcmDataBytes;

    final data = ByteData(headerSize);
    data.setUint8(0, 0x52); // R
    data.setUint8(1, 0x49); // I
    data.setUint8(2, 0x46); // F
    data.setUint8(3, 0x46); // F
    data.setUint32(4, riffSize, Endian.little);
    data.setUint8(8, 0x57); // W
    data.setUint8(9, 0x41); // A
    data.setUint8(10, 0x56); // V
    data.setUint8(11, 0x45); // E
    data.setUint8(12, 0x66); // f
    data.setUint8(13, 0x6D); // m
    data.setUint8(14, 0x74); // t
    data.setUint8(15, 0x20); // space
    data.setUint32(16, 16, Endian.little);
    data.setUint16(20, 1, Endian.little);
    data.setUint16(22, numChannels, Endian.little);
    data.setUint32(24, sampleRate, Endian.little);
    data.setUint32(28, byteRate, Endian.little);
    data.setUint16(32, blockAlign, Endian.little);
    data.setUint16(34, bitsPerSample, Endian.little);
    data.setUint8(36, 0x64); // d
    data.setUint8(37, 0x61); // a
    data.setUint8(38, 0x74); // t
    data.setUint8(39, 0x61); // a
    data.setUint32(40, pcmDataBytes, Endian.little);

    return data.buffer.asUint8List();
  }

  static WavHeaderInfo? parse(Uint8List bytes) {
    if (bytes.length < headerSize) return null;
    final riff = String.fromCharCodes(bytes.sublist(0, 4));
    final wave = String.fromCharCodes(bytes.sublist(8, 12));
    final fmt = String.fromCharCodes(bytes.sublist(12, 16));
    final dataTag = String.fromCharCodes(bytes.sublist(36, 40));
    if (riff != 'RIFF' || wave != 'WAVE' || fmt != 'fmt ' || dataTag != 'data') {
      return null;
    }
    final bd = ByteData.sublistView(bytes, 0, headerSize);
    return WavHeaderInfo(
      riffSize: bd.getUint32(4, Endian.little),
      audioFormat: bd.getUint16(20, Endian.little),
      numChannels: bd.getUint16(22, Endian.little),
      sampleRate: bd.getUint32(24, Endian.little),
      byteRate: bd.getUint32(28, Endian.little),
      blockAlign: bd.getUint16(32, Endian.little),
      bitsPerSample: bd.getUint16(34, Endian.little),
      dataSize: bd.getUint32(40, Endian.little),
    );
  }
}

class WavChunkFileWriter {
  final File file;
  final int sampleRate;
  final int numChannels;
  final int bitsPerSample;
  final int flushIntervalBytes;

  RandomAccessFile? _raf;
  int _pcmBytesWritten = 0;
  int _bytesSinceFlush = 0;
  bool _closed = false;

  WavChunkFileWriter({
    required this.file,
    this.sampleRate = 16000,
    this.numChannels = 1,
    this.bitsPerSample = 16,
    this.flushIntervalBytes = 32000,
  });

  int get pcmBytesWritten => _pcmBytesWritten;

  int get durationMs {
    final byteRate = sampleRate * numChannels * (bitsPerSample ~/ 8);
    return byteRate > 0 ? (_pcmBytesWritten * 1000) ~/ byteRate : 0;
  }

  Future<void> open() async {
    await file.parent.create(recursive: true);
    _raf = await file.open(mode: FileMode.write);
    final placeholderHeader = WavHeader.build(
      pcmDataBytes: 0,
      sampleRate: sampleRate,
      numChannels: numChannels,
      bitsPerSample: bitsPerSample,
    );
    await _raf!.writeFrom(placeholderHeader);
    await _raf!.flush();
  }

  Future<void> appendPcm(Uint8List pcmBytes) async {
    if (_closed || _raf == null || pcmBytes.isEmpty) return;
    await _raf!.writeFrom(pcmBytes);
    _pcmBytesWritten += pcmBytes.length;
    _bytesSinceFlush += pcmBytes.length;
    if (_bytesSinceFlush >= flushIntervalBytes) {
      await _raf!.flush();
      _bytesSinceFlush = 0;
    }
  }

  Future<void> finalizeAndClose() async {
    if (_closed) return;
    _closed = true;
    final raf = _raf;
    _raf = null;
    if (raf == null) return;
    try {
      await raf.flush();
      await raf.setPosition(0);
      final finalHeader = WavHeader.build(
        pcmDataBytes: _pcmBytesWritten,
        sampleRate: sampleRate,
        numChannels: numChannels,
        bitsPerSample: bitsPerSample,
      );
      await raf.writeFrom(finalHeader);
      await raf.flush();
    } finally {
      await raf.close();
    }
  }
}
