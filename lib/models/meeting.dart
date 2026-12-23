import 'meeting_status.dart';
import 'task.dart';

export 'meeting_status.dart';
export 'task.dart';

class AudioChunk {
  final int index;
  final String fileName;
  final int durationMs;
  final int byteCount;
  final ChunkStatus status;
  final String? transcript;
  final String? error;

  const AudioChunk({
    required this.index,
    required this.fileName,
    required this.durationMs,
    required this.byteCount,
    required this.status,
    this.transcript,
    this.error,
  });

  AudioChunk copyWith({
    int? index,
    String? fileName,
    int? durationMs,
    int? byteCount,
    ChunkStatus? status,
    String? transcript,
    bool clearTranscript = false,
    String? error,
    bool clearError = false,
  }) {
    return AudioChunk(
      index: index ?? this.index,
      fileName: fileName ?? this.fileName,
      durationMs: durationMs ?? this.durationMs,
      byteCount: byteCount ?? this.byteCount,
      status: status ?? this.status,
      transcript: clearTranscript ? null : (transcript ?? this.transcript),
      error: clearError ? null : (error ?? this.error),
    );
  }

  Map<String, dynamic> toJson() => {
        'index': index,
        'fileName': fileName,
        'durationMs': durationMs,
        'byteCount': byteCount,
        'status': status.name,
        'transcript': transcript,
        'error': error,
      };

  factory AudioChunk.fromJson(Map<String, dynamic> json) {
    return AudioChunk(
      index: (json['index'] as num).toInt(),
      fileName: json['fileName'] as String,
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      byteCount: (json['byteCount'] as num?)?.toInt() ?? 0,
      status: ChunkStatus.fromJson(json['status'] as String?),
      transcript: json['transcript'] as String?,
      error: json['error'] as String?,
    );
  }
}

class Meeting {
  final String id;
  final DateTime createdAt;
  final String timeZoneName;
  final int timeZoneOffsetMinutes;
  final MeetingStatus status;
  final List<AudioChunk> chunks;
  final ExtractionResult? extraction;
  final String? errorMessage;
  final ErrorKind errorKind;
  final MeetingStatus? failedStage;

  const Meeting({
    required this.id,
    required this.createdAt,
    required this.timeZoneName,
    required this.timeZoneOffsetMinutes,
    required this.status,
    required this.chunks,
    this.extraction,
    this.errorMessage,
    this.errorKind = ErrorKind.none,
    this.failedStage,
  });

  String get displayTitle {
    final extractedTitle = extraction?.title.trim();
    if (extractedTitle != null && extractedTitle.isNotEmpty) {
      return extractedTitle;
    }
    final local = createdAt.toLocal();
    final y = local.year.toString().padLeft(4, '0');
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    final hh = local.hour.toString().padLeft(2, '0');
    final mm = local.minute.toString().padLeft(2, '0');
    return 'Meeting $y-$m-$d $hh:$mm';
  }

  int get totalDurationMs =>
      chunks.fold(0, (sum, chunk) => sum + chunk.durationMs);

  int get completedChunksCount =>
      chunks.where((c) => c.status == ChunkStatus.done).length;

  bool get allChunksTranscribed =>
      chunks.isNotEmpty &&
      chunks.every((c) => c.status == ChunkStatus.done);

  String get combinedTranscript {
    final ordered = [...chunks]..sort((a, b) => a.index.compareTo(b.index));
    return ordered
        .map((c) => c.transcript?.trim() ?? '')
        .where((t) => t.isNotEmpty)
        .join('\n\n');
  }

  Meeting copyWith({
    String? id,
    DateTime? createdAt,
    String? timeZoneName,
    int? timeZoneOffsetMinutes,
    MeetingStatus? status,
    List<AudioChunk>? chunks,
    ExtractionResult? extraction,
    bool clearExtraction = false,
    String? errorMessage,
    bool clearErrorMessage = false,
    ErrorKind? errorKind,
    MeetingStatus? failedStage,
    bool clearFailedStage = false,
  }) {
    return Meeting(
      id: id ?? this.id,
      createdAt: createdAt ?? this.createdAt,
      timeZoneName: timeZoneName ?? this.timeZoneName,
      timeZoneOffsetMinutes:
          timeZoneOffsetMinutes ?? this.timeZoneOffsetMinutes,
      status: status ?? this.status,
      chunks: chunks ?? this.chunks,
      extraction: clearExtraction ? null : (extraction ?? this.extraction),
      errorMessage:
          clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      errorKind: errorKind ?? this.errorKind,
      failedStage:
          clearFailedStage ? null : (failedStage ?? this.failedStage),
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'createdAt': createdAt.toIso8601String(),
        'timeZoneName': timeZoneName,
        'timeZoneOffsetMinutes': timeZoneOffsetMinutes,
        'status': status.name,
        'chunks': chunks.map((e) => e.toJson()).toList(),
        'extraction': extraction?.toJson(),
        'errorMessage': errorMessage,
        'errorKind': errorKind.name,
        'failedStage': failedStage?.name,
      };

  factory Meeting.fromJson(Map<String, dynamic> json) {
    return Meeting(
      id: json['id'] as String,
      createdAt: DateTime.parse(json['createdAt'] as String),
      timeZoneName: json['timeZoneName'] as String? ?? 'UTC',
      timeZoneOffsetMinutes:
          (json['timeZoneOffsetMinutes'] as num?)?.toInt() ?? 0,
      status: MeetingStatus.fromJson(json['status'] as String?),
      chunks: (json['chunks'] as List<dynamic>? ?? const [])
          .map((e) => AudioChunk.fromJson(e as Map<String, dynamic>))
          .toList()
        ..sort((a, b) => a.index.compareTo(b.index)),
      extraction: json['extraction'] == null
          ? null
          : ExtractionResult.fromJson(
              json['extraction'] as Map<String, dynamic>,
            ),
      errorMessage: json['errorMessage'] as String?,
      errorKind: ErrorKind.fromJson(json['errorKind'] as String?),
      failedStage: json['failedStage'] == null
          ? null
          : MeetingStatus.fromJson(json['failedStage'] as String?),
    );
  }
}
