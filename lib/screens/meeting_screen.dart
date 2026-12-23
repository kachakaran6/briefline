import 'package:flutter/material.dart';

import '../models/meeting.dart';
import '../services/wav_player.dart';
import '../state/meeting_store.dart';

class MeetingScreen extends StatefulWidget {
  final MeetingStore store;
  final String meetingId;

  const MeetingScreen({
    super.key,
    required this.store,
    required this.meetingId,
  });

  @override
  State<MeetingScreen> createState() => _MeetingScreenState();
}

class _MeetingScreenState extends State<MeetingScreen> {
  final WavPlayer _player = WavPlayer();

  @override
  void dispose() {
    _player.stop();
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggleChunkAudio(Meeting meeting, AudioChunk chunk) async {
    final path = await widget.store.chunkFilePath(meeting.id, chunk.fileName);
    await _player.togglePlay(fileName: chunk.fileName, filePath: path);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.store, _player]),
      builder: (context, _) {
        final meeting = widget.store.getMeetingById(widget.meetingId);
        if (meeting == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Meeting')),
            body: const Center(child: Text('Meeting not found.')),
          );
        }
        return DefaultTabController(
          length: 3,
          child: Scaffold(
            appBar: AppBar(
              title: Text(meeting.displayTitle, maxLines: 1, overflow: TextOverflow.ellipsis),
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Transcript'),
                  Tab(text: 'Minutes'),
                  Tab(text: 'Tasks'),
                ],
              ),
            ),
            body: Column(
              children: [
                _PipelineBanner(
                  meeting: meeting,
                  onRetry: () => widget.store.retryMeeting(meeting.id),
                ),
                Expanded(
                  child: TabBarView(
                    children: [
                      _TranscriptTab(
                        meeting: meeting,
                        playingFileName: _player.playingFileName,
                        onTogglePlay: (chunk) => _toggleChunkAudio(meeting, chunk),
                      ),
                      _MinutesTab(
                        meeting: meeting,
                        onRetry: () => widget.store.retryMeeting(meeting.id),
                      ),
                      _TasksTab(
                        meeting: meeting,
                        onRetry: () => widget.store.retryMeeting(meeting.id),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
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
    if (meeting.status == MeetingStatus.transcribed ||
        meeting.status == MeetingStatus.extracting) {
      return Container(
        width: double.infinity,
        color: scheme.surfaceContainerHigh,
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Extracting minutes, decisions, and tasks...',
              style: Theme.of(context).textTheme.labelLarge,
            ),
            const SizedBox(height: 6),
            const LinearProgressIndicator(),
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

class _TranscriptTab extends StatelessWidget {
  final Meeting meeting;
  final String? playingFileName;
  final ValueChanged<AudioChunk> onTogglePlay;

  const _TranscriptTab({
    required this.meeting,
    required this.playingFileName,
    required this.onTogglePlay,
  });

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
                  Row(
                    children: [
                      IconButton(
                        icon: Icon(
                          playingFileName == chunk.fileName
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline,
                        ),
                        tooltip: playingFileName == chunk.fileName ? 'Stop audio' : 'Play audio',
                        onPressed: () => onTogglePlay(chunk),
                      ),
                      Text('Chunk ${chunk.index + 1}', style: theme.textTheme.labelLarge),
                      const Spacer(),
                      Text(chunk.status.name, style: theme.textTheme.labelSmall),
                    ],
                  ),
                  const SizedBox(height: 6),
                  SelectableText(chunk.transcript?.trim() ?? (chunk.error ?? 'Waiting...')),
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

class _MinutesTab extends StatelessWidget {
  final Meeting meeting;
  final VoidCallback onRetry;

  const _MinutesTab({required this.meeting, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final ext = meeting.extraction;
    if (ext == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (meeting.status == MeetingStatus.failed) ...[
                Text(meeting.errorMessage ?? 'Extraction failed.', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ] else ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                const Text('Minutes will appear once extraction completes.'),
              ],
            ],
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (ext.summary.isNotEmpty) ...[
          Card(
            elevation: 0,
            color: theme.colorScheme.surfaceContainerLow,
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Summary',
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 8),
                  SelectableText(ext.summary, style: theme.textTheme.bodyMedium),
                  if (ext.modelUsed != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      'Model: ${ext.modelUsed}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (ext.minutes.isNotEmpty) ...[
          Text('Minutes', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final topic in ext.minutes) ...[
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
                    Text(topic.topic, style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    for (final pt in topic.points)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [const Text('• '), Expanded(child: SelectableText(pt))],
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
        ],
        if (ext.decisions.isNotEmpty) ...[
          Text('Decisions', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          for (final d in ext.decisions) ...[
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: theme.colorScheme.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: SelectableText(
                  d.text,
                  style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],
          const SizedBox(height: 8),
        ],
        if (ext.openQuestions.isNotEmpty) ...[
          Text('Open Questions', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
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
                  for (final q in ext.openQuestions)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [const Text('? '), Expanded(child: SelectableText(q))],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _TasksTab extends StatelessWidget {
  final Meeting meeting;
  final VoidCallback onRetry;

  const _TasksTab({required this.meeting, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (meeting.extraction == null) {
      return Center(
        child: meeting.status == MeetingStatus.failed
            ? FilledButton(onPressed: onRetry, child: const Text('Retry'))
            : const Text('Tasks will appear once extraction completes.'),
      );
    }
    return const SizedBox.shrink();
  }
}
