import 'package:flutter/material.dart';

import '../models/meeting.dart';
import '../state/meeting_store.dart';

class MeetingScreen extends StatelessWidget {
  final MeetingStore store;
  final String meetingId;

  const MeetingScreen({
    super.key,
    required this.store,
    required this.meetingId,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final meeting = store.getMeetingById(meetingId);
        if (meeting == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Meeting')),
            body: const Center(child: Text('Meeting not found.')),
          );
        }
        return Scaffold(
          appBar: AppBar(
            title: Text(meeting.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          body: Column(
            children: [
              _PipelineBanner(
                meeting: meeting,
                onRetry: () => store.retryMeeting(meeting.id),
              ),
              Expanded(child: _TranscriptTab(meeting: meeting)),
            ],
          ),
        );
      },
    );
  }
}

class _TranscriptTab extends StatelessWidget {
  final Meeting meeting;

  const _TranscriptTab({required this.meeting});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ordered = [...meeting.chunks]..sort((a, b) => a.index.compareTo(b.index));
    if (ordered.isEmpty) {
      return const Center(child: Text('No audio chunks recorded.'));
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (meeting.combinedTranscript.isNotEmpty) ...[
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: SelectableText(
                meeting.combinedTranscript,
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.5),
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        for (final chunk in ordered) ...[
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Chunk ${chunk.index + 1}', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 6),
                  SelectableText(chunk.transcript?.trim() ?? 'Waiting...'),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
        ],
      ],
    );
  }
}

class _PipelineBanner extends StatelessWidget {
  final Meeting meeting;
  final VoidCallback onRetry;

  const _PipelineBanner({required this.meeting, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (meeting.status == MeetingStatus.transcribing) {
      final total = meeting.chunks.length;
      final done = meeting.completedChunksCount;
      final progress = total > 0 ? done / total : null;
      return Container(
        width: double.infinity,
        color: scheme.surfaceContainerHigh,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Transcribing: $done of $total', style: Theme.of(context).textTheme.labelLarge),
            const SizedBox(height: 6),
            LinearProgressIndicator(value: progress),
          ],
        ),
      );
    }
    if (meeting.status == MeetingStatus.failed) {
      final isDailyCap = meeting.errorKind == ErrorKind.dailyCapReached;
      return Container(
        width: double.infinity,
        color: scheme.errorContainer,
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        child: Row(
          children: [
            Icon(
              isDailyCap ? Icons.hourglass_bottom : Icons.error_outline,
              color: scheme.onErrorContainer,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                meeting.errorMessage ?? 'Processing failed. Audio is saved.',
                style: TextStyle(color: scheme.onErrorContainer, fontSize: 13),
              ),
            ),
            const SizedBox(width: 8),
            FilledButton.tonal(onPressed: onRetry, child: const Text('Retry')),
          ],
        ),
      );
    }
    return const SizedBox.shrink();
  }
}
