import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

import '../config.dart';
import '../models/meeting.dart';
import 'wav_writer.dart';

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
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<Directory> meetingDir(String meetingId) async {
    final root = await getRootDir();
    final dir = Directory('${root.path}${Platform.pathSeparator}$meetingId');
    if (!await dir.exists()) await dir.create(recursive: true);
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
    final tmpFile = File('${dir.path}${Platform.pathSeparator}meeting.json.tmp');
    final encoded = const JsonEncoder.withIndent('  ').convert(meeting.toJson());
    await tmpFile.writeAsString(encoded, flush: true);
    await tmpFile.rename(jsonFile.path);
  }

  Future<void> deleteMeeting(String meetingId) async {
    final root = await getRootDir();
    final dir = Directory('${root.path}${Platform.pathSeparator}$meetingId');
    if (await dir.exists()) await dir.delete(recursive: true);
  }

  Future<Meeting?> loadMeeting(String meetingId) async {
    final dir = await meetingDir(meetingId);
    return _loadFromDir(dir);
  }

  Future<List<Meeting>> loadAllMeetings() => loadAllMeetingsWithRepair();

  Future<List<Meeting>> loadAllMeetingsWithRepair() async {
    final root = await getRootDir();
    final entities = await root.list().toList();
    final meetings = <Meeting>[];
    for (final entity in entities) {
      if (entity is! Directory) continue;
      final meeting = await _loadAndRepairSingle(entity);
      if (meeting != null) meetings.add(meeting);
    }
    meetings.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return meetings;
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

  Future<Meeting?> _loadAndRepairSingle(Directory dir) async {
    final meeting = await _loadFromDir(dir);
    if (meeting == null) return null;
    final files = await dir.list().toList();
    for (final f in files) {
      if (f is File && f.path.endsWith('.repair.tmp')) {
        try { await f.delete(); } catch (_) {}
      }
    }
    final chunkPattern = RegExp(r'^chunk_(\d+)\.wav$');
    final existingByIndex = {for (final c in meeting.chunks) c.index: c};
    final wavFiles = <({int index, File file})>[];
    for (final entity in files) {
      if (entity is! File) continue;
      final match = chunkPattern.firstMatch(entity.uri.pathSegments.last);
      if (match != null) {
        wavFiles.add((index: int.parse(match.group(1)!), file: entity));
      }
    }
    wavFiles.sort((a, b) => a.index.compareTo(b.index));
    var changed = false;
    final repairedChunks = <AudioChunk>[];
    for (final entry in wavFiles) {
      final repair = await repairWavFileHeader(
        entry.file,
        sampleRate: Config.sampleRate,
        numChannels: Config.numChannels,
        bitsPerSample: Config.bitsPerSample,
      );
      if (repair.repaired) changed = true;
      if (repair.pcmBytes <= 0) {
        try { await entry.file.delete(); } catch (_) {}
        if (existingByIndex.containsKey(entry.index)) changed = true;
        continue;
      }
      final fileName = entry.file.uri.pathSegments.last;
      final existing = existingByIndex[entry.index];
      if (existing == null) {
        repairedChunks.add(AudioChunk(
          index: entry.index,
          fileName: fileName,
          durationMs: repair.durationMs,
          byteCount: repair.pcmBytes,
          status: ChunkStatus.pending,
        ));
        changed = true;
      } else {
        var nextStatus = existing.status;
        if (nextStatus == ChunkStatus.recording || nextStatus == ChunkStatus.transcribing) {
          nextStatus = ChunkStatus.pending;
          changed = true;
        }
        if (existing.byteCount != repair.pcmBytes || existing.durationMs != repair.durationMs) {
          changed = true;
        }
        repairedChunks.add(existing.copyWith(
          byteCount: repair.pcmBytes,
          durationMs: repair.durationMs,
          status: nextStatus,
        ));
      }
    }
    var nextStatus = meeting.status;
    var nextErrorMessage = meeting.errorMessage;
    var nextErrorKind = meeting.errorKind;
    var clearError = false;
    if (meeting.status == MeetingStatus.recording) {
      changed = true;
      if (repairedChunks.isEmpty) {
        nextStatus = MeetingStatus.failed;
        nextErrorMessage = 'Recording stopped unexpectedly before any audio was saved.';
        nextErrorKind = ErrorKind.unknown;
      } else {
        nextStatus = MeetingStatus.transcribing;
        clearError = true;
        nextErrorKind = ErrorKind.none;
      }
    }
    final updated = meeting.copyWith(
      status: nextStatus,
      chunks: repairedChunks,
      errorMessage: clearError ? null : nextErrorMessage,
      clearErrorMessage: clearError,
      errorKind: nextErrorKind,
    );
    if (changed) await saveMeeting(updated);
    return updated;
  }
}
