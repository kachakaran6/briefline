import 'package:flutter/material.dart';

import 'package:permission_handler/permission_handler.dart';

import '../config.dart';
import '../models/meeting.dart';
import '../state/meeting_store.dart';
import '../widgets/status_chip.dart';
import 'meeting_screen.dart';
import 'recording_screen.dart';

class HomeScreen extends StatefulWidget {
  final MeetingStore store;

  const HomeScreen({super.key, required this.store});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool _starting = false;

  Future<void> _confirmDelete(Meeting meeting) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete meeting?'),
        content: Text(
          'This will permanently delete "${meeting.displayTitle}", its audio files, transcript, minutes, and tasks.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await widget.store.deleteMeeting(meeting.id);
    }
  }

  Future<void> _onStartPressed() async {
    if (widget.store.isRecording) {
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => RecordingScreen(store: widget.store)),
      );
      return;
    }
    setState(() => _starting = true);
    try {
      await widget.store.startRecording();
      if (!mounted) return;
      Navigator.of(context).push(
        MaterialPageRoute<void>(builder: (_) => RecordingScreen(store: widget.store)),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString();
      final permanent = msg.toLowerCase().contains('permanently denied');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          action: permanent
              ? const SnackBarAction(label: 'Settings', onPressed: openAppSettings)
              : null,
        ),
      );
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.store,
      builder: (context, _) {
        final meetings = widget.store.meetings;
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
                child: widget.store.isLoading
                    ? const Center(child: CircularProgressIndicator())
                    : meetings.isEmpty
                        ? _EmptyMeetings(colorScheme: colorScheme)
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                            itemCount: meetings.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final meeting = meetings[index];
                              return _MeetingCard(
                                meeting: meeting,
                                onTap: () {
                                  if (meeting.status == MeetingStatus.recording) {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => RecordingScreen(store: widget.store),
                                      ),
                                    );
                                  } else {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(
                                        builder: (_) => MeetingScreen(
                                          store: widget.store,
                                          meetingId: meeting.id,
                                        ),
                                      ),
                                    );
                                  }
                                },
                                onDelete: () => _confirmDelete(meeting),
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
                    child: Semantics(
                      button: true,
                      label: widget.store.isRecording
                          ? 'Return to active recording'
                          : 'Start new meeting recording',
                      child: FilledButton.icon(
                        onPressed: _starting ? null : _onStartPressed,
                      icon: Icon(
                        widget.store.isRecording ? Icons.graphic_eq : Icons.mic_rounded,
                        size: 26,
                      ),
                      label: Text(
                        _starting
                            ? 'Starting...'
                            : (widget.store.isRecording
                                ? 'Return to Active Recording'
                                : 'Start'),
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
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
  final VoidCallback onTap;
  final VoidCallback onDelete;

  const _MeetingCard({
    required this.meeting,
    required this.onTap,
    required this.onDelete,
  });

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
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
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
                    style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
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
            if (meeting.status != MeetingStatus.recording)
              IconButton(
                icon: const Icon(Icons.delete_outline),
                tooltip: 'Delete meeting',
                onPressed: onDelete,
              ),
          ],
        ),
        ),
      ),
    );
  }
}
