import 'package:flutter/foundation.dart';

import '../models/meeting.dart';
import '../services/meeting_storage.dart';

class MeetingStore extends ChangeNotifier {
  final MeetingStorage _storage;

  List<Meeting> _meetings = [];
  bool _initialized = false;
  bool _isLoading = true;

  MeetingStore({MeetingStorage? storage})
      : _storage = storage ?? MeetingStorage();

  List<Meeting> get meetings => List.unmodifiable(_meetings);
  bool get isLoading => _isLoading;

  Meeting? getMeetingById(String id) {
    for (final m in _meetings) {
      if (m.id == id) return m;
    }
    return null;
  }

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;
    _isLoading = true;
    notifyListeners();
    try {
      _meetings = await _storage.loadAllMeetings();
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> saveMeeting(Meeting updated) async {
    await _storage.saveMeeting(updated);
    final idx = _meetings.indexWhere((m) => m.id == updated.id);
    if (idx >= 0) {
      _meetings = [..._meetings]..[idx] = updated;
    } else {
      _meetings = [updated, ..._meetings];
    }
    notifyListeners();
  }

  Future<void> deleteMeeting(String meetingId) async {
    await _storage.deleteMeeting(meetingId);
    _meetings = _meetings.where((m) => m.id != meetingId).toList();
    notifyListeners();
  }
}
