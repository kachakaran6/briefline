import 'dart:typed_data';

import 'package:briefline/services/audio_chunker.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _makePcmTone({
  required int durationMs,
  required int amplitude,
  int sampleRate = 16000,
}) {
  final sampleCount = (sampleRate * durationMs) ~/ 1000;
  final bytes = ByteData(sampleCount * 2);
  for (var i = 0; i < sampleCount; i++) {
    final val = (i.isEven ? amplitude : -amplitude).clamp(-32768, 32767);
    bytes.setInt16(i * 2, val, Endian.little);
  }
  return bytes.buffer.asUint8List();
}

List<Uint8List> _collectChunks(AudioChunker chunker, List<Uint8List> inputs) {
  final chunks = <Uint8List>[];
  final current = BytesBuilder(copy: false);
  for (final input in inputs) {
    final out = chunker.addBytes(input);
    for (final action in out.actions) {
      switch (action) {
        case WriteChunkBytes(:final bytes):
          current.add(bytes);
        case CloseCurrentChunk():
          chunks.add(current.takeBytes());
      }
    }
  }
  final tail = current.takeBytes();
  if (tail.isNotEmpty) chunks.add(tail);
  return chunks;
}

void main() {
  group('AudioChunker', () {
    test('cuts at first quiet moment after 150s without losing or duplicating samples', () {
      final chunker = AudioChunker(softCutSeconds: 150, hardCutSeconds: 210);
      final part1 = _makePcmTone(durationMs: 160000, amplitude: 8000);
      final part2 = _makePcmTone(durationMs: 1000, amplitude: 0);
      final part3 = _makePcmTone(durationMs: 20000, amplitude: 8000);
      final allInput = Uint8List.fromList([...part1, ...part2, ...part3]);

      final slices = <Uint8List>[];
      for (var offset = 0; offset < allInput.length; offset += 3333) {
        final end = (offset + 3333).clamp(0, allInput.length);
        slices.add(allInput.sublist(offset, end));
      }
      final chunks = _collectChunks(chunker, slices);
      expect(chunks.length, 2);
      expect(chunks[0].length, (160 * 32000) + (200 * 32));
      expect(Uint8List.fromList([...chunks[0], ...chunks[1]]), allInput);
    });

    test('does not cut before 150s even during silence', () {
      final chunker = AudioChunker(softCutSeconds: 150, hardCutSeconds: 210);
      final silent = _makePcmTone(durationMs: 149000, amplitude: 0);
      final chunks = _collectChunks(chunker, [silent]);
      expect(chunks.length, 1);
      expect(chunks[0].length, silent.length);
    });

    test('forces hard cut at 210s when no quiet moment occurs', () {
      final chunker = AudioChunker(softCutSeconds: 150, hardCutSeconds: 210);
      final loud = _makePcmTone(durationMs: 220000, amplitude: 10000);
      final chunks = _collectChunks(chunker, [loud]);
      expect(chunks.length, 2);
      expect(chunks[0].length, 210 * 32000);
      expect(chunks[1].length, 10 * 32000);
      expect(Uint8List.fromList([...chunks[0], ...chunks[1]]), loud);
    });

    test('10-minute continuous stream preserves 100% of samples', () {
      final chunker = AudioChunker(softCutSeconds: 150, hardCutSeconds: 210);
      final tenMinLoud = _makePcmTone(durationMs: 600000, amplitude: 6000);
      final slices = <Uint8List>[];
      for (var i = 0; i < tenMinLoud.length; i += 6400) {
        slices.add(tenMinLoud.sublist(i, (i + 6400).clamp(0, tenMinLoud.length)));
      }
      final chunks = _collectChunks(chunker, slices);
      expect(chunks.length, 3);
      expect(Uint8List.fromList(chunks.expand((c) => c).toList()), tenMinLoud);
    });
  });
}
