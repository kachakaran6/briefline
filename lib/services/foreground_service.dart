import 'dart:io';

import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'permission_service.dart';

@pragma('vm:entry-point')
void _recordingTaskCallback() {
  FlutterForegroundTask.setTaskHandler(_RecordingTaskHandler());
}

class _RecordingTaskHandler extends TaskHandler {
  @override
  Future<void> onStart(DateTime timestamp, TaskStarter starter) async {}

  @override
  void onRepeatEvent(DateTime timestamp) {}

  @override
  Future<void> onDestroy(DateTime timestamp, bool isTimeout) async {}
}

class ForegroundRecordingService {
  final PermissionService _permissions;
  bool _initialized = false;

  ForegroundRecordingService({PermissionService? permissions})
      : _permissions = permissions ?? PermissionService();

  void init() {
    if (_initialized) return;
    _initialized = true;
    FlutterForegroundTask.init(
      androidNotificationOptions: AndroidNotificationOptions(
        channelId: 'meeting_recording_channel',
        channelName: 'Meeting Recording',
        channelDescription:
            'Keeps microphone recording active while the screen is off.',
        onlyAlertOnce: true,
      ),
      iosNotificationOptions: const IOSNotificationOptions(
        showNotification: false,
        playSound: false,
      ),
      foregroundTaskOptions: ForegroundTaskOptions(
        eventAction: ForegroundTaskEventAction.nothing(),
        autoRunOnBoot: false,
        autoRunOnMyPackageReplaced: false,
        allowWakeLock: true,
        allowWifiLock: true,
      ),
    );
  }

  Future<String?> ensurePermissions() async {
    final micErr = await _permissions.ensureMicrophonePermission();
    if (micErr != null) return micErr;
    if (Platform.isAndroid) {
      final notifPerm =
          await FlutterForegroundTask.checkNotificationPermission();
      if (notifPerm != NotificationPermission.granted) {
        await FlutterForegroundTask.requestNotificationPermission();
      }
    }
    return null;
  }

  Future<void> start({String title = 'Recording meeting'}) async {
    init();
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.restartService();
      return;
    }
    final result = await FlutterForegroundTask.startService(
      serviceId: 401,
      serviceTypes: const [ForegroundServiceTypes.microphone],
      notificationTitle: title,
      notificationText: '00:00 • Tap to return to app',
      notificationInitialRoute: '/',
      callback: _recordingTaskCallback,
    );
    if (result is ServiceRequestFailure) {
      throw StateError(
        'Failed to start microphone foreground service: ${result.error}',
      );
    }
  }

  Future<void> updateNotification({
    required String title,
    required String text,
  }) async {
    if (!await FlutterForegroundTask.isRunningService) return;
    await FlutterForegroundTask.updateService(
      notificationTitle: title,
      notificationText: text,
    );
  }

  Future<void> stop() async {
    if (await FlutterForegroundTask.isRunningService) {
      await FlutterForegroundTask.stopService();
    }
  }
}
