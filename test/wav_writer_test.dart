import 'dart:typed_data';

import 'package:briefline/services/wav_writer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('WavHeader', () {
    test('builds valid 44-byte canonical PCM16 16kHz mono header', () {
      const pcmBytes = 32000 * 5;
      final header = WavHeader.build(pcmDataBytes: pcmBytes);

      expect(header.length, 44);
      final info = WavHeader.parse(header);
      expect(info, isNotNull);
      expect(info!.audioFormat, 1);
      expect(info.numChannels, 1);
      expect(info.sampleRate, 16000);
      expect(info.bitsPerSample, 16);
      expect(info.blockAlign, 2);
      expect(info.byteRate, 32000);
      expect(info.dataSize, pcmBytes);
      expect(info.riffSize, 36 + pcmBytes);
    });

    test('parse returns null for invalid header', () {
      expect(WavHeader.parse(Uint8List(10)), isNull);
      expect(WavHeader.parse(Uint8List(44)), isNull);
    });
  });
}
