import 'dart:async';
import 'dart:typed_data';

import 'package:record/record.dart';

import '../config.dart';

class RecorderService {
  AudioRecorder? _recorder;
  StreamSubscription<Uint8List>? _streamSub;

  Future<Stream<Uint8List>> openPcmStream() async {
    final recorder = AudioRecorder();
    _recorder = recorder;
    final hasPerm = await recorder.hasPermission(request: false);
    if (!hasPerm) {
      await recorder.dispose();
      _recorder = null;
      throw StateError('Microphone permission not granted.');
    }
    return recorder.startStream(
      const RecordConfig(
        encoder: AudioEncoder.pcm16bits,
        sampleRate: Config.sampleRate,
        numChannels: Config.numChannels,
        autoGain: false,
        echoCancel: false,
        noiseSuppress: false,
      ),
    );
  }

  Future<void> disposeStream() async {
    await _streamSub?.cancel();
    _streamSub = null;
    await _recorder?.stop();
    await _recorder?.dispose();
    _recorder = null;
  }
}
