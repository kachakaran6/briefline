enum MeetingStatus {
  recording,
  transcribing,
  transcribed,
  extracting,
  done,
  failed;

  static MeetingStatus fromJson(String? value) {
    return MeetingStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => MeetingStatus.failed,
    );
  }
}

enum ChunkStatus {
  recording,
  pending,
  transcribing,
  done,
  failed;

  static ChunkStatus fromJson(String? value) {
    return ChunkStatus.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ChunkStatus.pending,
    );
  }
}

enum ErrorKind {
  none,
  network,
  dailyCapReached,
  modelUnavailable,
  validation,
  unknown;

  static ErrorKind fromJson(String? value) {
    return ErrorKind.values.firstWhere(
      (e) => e.name == value,
      orElse: () => ErrorKind.none,
    );
  }
}
