import 'package:permission_handler/permission_handler.dart';

class PermissionDeniedException implements Exception {
  final String message;
  final bool isPermanent;

  const PermissionDeniedException(this.message, {required this.isPermanent});

  @override
  String toString() => message;
}

class PermissionService {
  Future<PermissionStatus> requestMicrophone() {
    return Permission.microphone.request();
  }

  Future<bool> openSettings() => openAppSettings();

  Future<String?> ensureMicrophonePermission() async {
    final status = await requestMicrophone();
    if (status.isGranted) return null;
    if (status.isPermanentlyDenied) {
      return 'Microphone permission was permanently denied. Enable it in Settings.';
    }
    return 'Microphone permission is required to record meetings.';
  }
}
