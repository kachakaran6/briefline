import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Lightweight Android MediaPlayer wrapper for playing recorded WAV chunks.
class WavPlayer extends ChangeNotifier {
  static const MethodChannel _channel = MethodChannel('com.briefline.app/audio_player');

  String? _playingFileName;
  String? get playingFileName => _playingFileName;

  WavPlayer() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onComplete') {
        _playingFileName = null;
        notifyListeners();
      }
    });
  }

  Future<void> togglePlay({required String fileName, required String filePath}) async {
    if (_playingFileName == fileName) {
      await stop();
      return;
    }
    try {
      await _channel.invokeMethod<void>('play', {'path': filePath});
      _playingFileName = fileName;
      notifyListeners();
    } on MissingPluginException {
      _playingFileName = null;
      notifyListeners();
    }
  }

  Future<void> stop() async {
    try {
      await _channel.invokeMethod<void>('stop');
    } on MissingPluginException {
      // Ignore in widget tests / unsupported platforms.
    }
    if (_playingFileName != null) {
      _playingFileName = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }
}
