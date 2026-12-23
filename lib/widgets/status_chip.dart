import 'package:flutter/material.dart';

import '../models/meeting.dart';

class StatusChip extends StatelessWidget {
  final Meeting meeting;

  const StatusChip({super.key, required this.meeting});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    late final String label;
    late final Color bg;
    late final Color fg;

    switch (meeting.status) {
      case MeetingStatus.recording:
        label = 'Recording';
        bg = scheme.errorContainer;
        fg = scheme.onErrorContainer;
      case MeetingStatus.transcribing:
        label =
            'Transcribing (${meeting.completedChunksCount}/${meeting.chunks.length})';
        bg = scheme.tertiaryContainer;
        fg = scheme.onTertiaryContainer;
      case MeetingStatus.transcribed:
        label = 'Transcribed';
        bg = scheme.secondaryContainer;
        fg = scheme.onSecondaryContainer;
      case MeetingStatus.extracting:
        label = 'Extracting minutes & tasks';
        bg = scheme.primaryContainer;
        fg = scheme.onPrimaryContainer;
      case MeetingStatus.done:
        label = 'Done';
        bg = Colors.green.withValues(alpha: 0.14);
        fg = Colors.green.shade800;
      case MeetingStatus.failed:
        label = meeting.errorKind == ErrorKind.dailyCapReached
            ? 'Daily limit reached'
            : 'Failed';
        bg = scheme.errorContainer;
        fg = scheme.onErrorContainer;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: fg,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
