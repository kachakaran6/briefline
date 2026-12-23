import 'package:flutter/material.dart';

import '../config.dart';
import '../models/meeting.dart';
import '../state/meeting_store.dart';
import '../widgets/status_chip.dart';

class HomeScreen extends StatelessWidget {
  final MeetingStore store;

  const HomeScreen({super.key, required this.store});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final meetings = store.meetings;
        final colorScheme = Theme.of(context).colorScheme;
        return Scaffold(
          appBar: AppBar(title: const Text('Briefline')),
          body: Column(
            children: [
              if (!Config.hasApiKey)
                MaterialBanner(
                  backgroundColor: colorScheme.errorContainer,
                  content: Text(
                    'OPENROUTER_API_KEY is not set. Run with --dart-define=OPENROUTER_API_KEY=...',
                    style: TextStyle(color: colorScheme.onErrorContainer),
                  ),
                  actions: const [SizedBox.shrink()],
                ),
              Expanded(
                child: store.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : meetings.isEmpty
                        ? _EmptyMeetings(colorScheme: colorScheme)
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                            itemCount: meetings.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final meeting = meetings[index];
                              return _MeetingCard(
                                meeting: meeting,
                                onDelete: () => store.deleteMeeting(meeting.id),
                              );
                            },
                          ),
              ),
              SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  child: SizedBox(
                    width: double.infinity,
                    height: 60,
                    child: FilledButton.icon(
                      onPressed: () {},
                      icon: const Icon(Icons.mic_rounded, size: 26),
                      label: const Text(
                        'Start',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _EmptyMeetings extends StatelessWidget {
  final ColorScheme colorScheme;

  const _EmptyMeetings({required this.colorScheme});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.mic_none_rounded, size: 64, color: colorScheme.outline),
            const SizedBox(height: 16),
            Text('No meetings yet', style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(
              'Tap Start below when a meeting begins. Audio is recorded in chunks and processed automatically.',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: colorScheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _MeetingCard extends StatelessWidget {
  final Meeting meeting;
  final VoidCallback onDelete;

  const _MeetingCard({required this.meeting, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final local = meeting.createdAt.toLocal();
    final dateStr =
        '${local.year}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')} '
        '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    meeting.displayTitle,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    dateStr,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 8),
                  StatusChip(meeting: meeting),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Delete meeting',
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
