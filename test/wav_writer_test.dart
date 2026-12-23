import 'dart:io';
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

  group('WavChunkFileWriter & repairWavFileHeader', () {
    late Directory tempDir;
    setUp(() async {
      tempDir = await Directory.systemTemp.createTemp('wav_writer_test_');
    });
    tearDown(() async {
      if (await tempDir.exists()) await tempDir.delete(recursive: true);
    });

    test('writes PCM data and finalizes header on close', () async {
      final file = File('${tempDir.path}/chunk_000.wav');
      final writer = WavChunkFileWriter(file: file, flushIntervalBytes: 1024);
      await writer.open();
      final pcm = Uint8List.fromList(List<int>.generate(6400, (i) => i & 0xFF));
      await writer.appendPcm(pcm);
      await writer.finalizeAndClose();
      final bytes = await file.readAsBytes();
      expect(bytes.length, 44 + 6400);
      final info = WavHeader.parse(bytes.sublist(0, 44));
      expect(info?.dataSize, 6400);
      expect(bytes.sublist(44), pcm);
    });

    test('repairs unfinished WAV header and odd trailing byte after crash', () async {
      final file = File('${tempDir.path}/crashed.wav');
      final placeholder = WavHeader.build(pcmDataBytes: 0);
      final pcm = Uint8List.fromList(List<int>.generate(1001, (i) => (i + 1) & 0xFF));
      await file.writeAsBytes([...placeholder, ...pcm], flush: true);
      final result = await repairWavFileHeader(file);
      expect(result.exists, isTrue);
      expect(result.repaired, isTrue);
      expect(result.pcmBytes, 1000);
      final repairedBytes = await file.readAsBytes();
      expect(repairedBytes.length, 44 + 1000);
      final info = WavHeader.parse(repairedBytes.sublist(0, 44));
      expect(info?.dataSize, 1000);
      expect(info?.riffSize, 1036);
    });
  });
}
