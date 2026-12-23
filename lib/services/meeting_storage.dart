import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../models/meeting.dart';

class MeetingStorage {
  final Directory? _overrideBaseDir;

  MeetingStorage({Directory? baseDirectory}) : _overrideBaseDir = baseDirectory;

  Future<Directory> getRootDir() async {
    if (_overrideBaseDir != null) {
      if (!await _overrideBaseDir.exists()) {
        await _overrideBaseDir.create(recursive: true);
      }
      return _overrideBaseDir;
    }
    final appDocs = await getApplicationDocumentsDirectory();
    final dir = Directory('${appDocs.path}${Platform.pathSeparator}meetings');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<Directory> meetingDir(String meetingId) async {
    final root = await getRootDir();
    final dir = Directory('${root.path}${Platform.pathSeparator}$meetingId');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<File> chunkFile(String meetingId, String fileName) async {
    final dir = await meetingDir(meetingId);
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  static String chunkFileName(int index) =>
      'chunk_${index.toString().padLeft(3, '0')}.wav';

  Future<void> saveMeeting(Meeting meeting) async {
    final dir = await meetingDir(meeting.id);
    final jsonFile = File('${dir.path}${Platform.pathSeparator}meeting.json');
    final tmpFile =
        File('${dir.path}${Platform.pathSeparator}meeting.json.tmp');
    final encoded = const JsonEncoder.withIndent('  ').convert(meeting.toJson());
    await tmpFile.writeAsString(encoded, flush: true);
    await tmpFile.rename(jsonFile.path);
  }

  Future<List<Meeting>> loadAllMeetings() async {
    final root = await getRootDir();
    final entities = await root.list().toList();
    final meetings = <Meeting>[];
    for (final entity in entities) {
      if (entity is! Directory) continue;
      final meeting = await _loadFromDir(entity);
      if (meeting != null) meetings.add(meeting);
    }
    meetings.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return meetings;
  }

  Future<void> deleteMeeting(String meetingId) async {
    final root = await getRootDir();
    final dir = Directory('${root.path}${Platform.pathSeparator}$meetingId');
    if (await dir.exists()) {
      await dir.delete(recursive: true);
    }
  }

  Future<Meeting?> loadMeeting(String meetingId) async {
    final dir = await meetingDir(meetingId);
    return _loadFromDir(dir);
  }

  Future<Meeting?> _loadFromDir(Directory dir) async {
    final jsonFile = File('${dir.path}${Platform.pathSeparator}meeting.json');
    if (!await jsonFile.exists()) return null;
    try {
      final raw = await jsonFile.readAsString();
      return Meeting.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }
}
