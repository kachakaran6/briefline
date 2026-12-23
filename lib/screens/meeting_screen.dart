import 'package:flutter/material.dart';

import '../models/meeting.dart';
import '../services/extraction_validator.dart';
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

  Future<void> _confirmDelete(Meeting meeting) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete meeting?'),
        content: Text(
          'This will permanently delete "${meeting.displayTitle}" and all recorded audio chunks.',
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
      if (mounted) Navigator.of(context).pop();
    }
  }

  Future<void> _editTask(Meeting meeting, TaskItem task) async {
    final updated = await showModalBottomSheet<TaskItem>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _EditTaskSheet(task: task),
    );
    if (updated != null) {
      await widget.store.updateTask(meeting.id, updated);
    }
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
              actions: [
                IconButton(
                  icon: const Icon(Icons.share_outlined),
                  tooltip: 'Share as text',
                  onPressed: () => widget.store.shareMeetingText(meeting),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete meeting',
                  onPressed: () => _confirmDelete(meeting),
                ),
              ],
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
                        onToggleDone: (task) => widget.store.toggleTaskDone(meeting.id, task.id),
                        onEdit: (task) => _editTask(meeting, task),
                        onShare: () => widget.store.shareMeetingText(meeting),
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
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: SelectableText(
                            d.text,
                            style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (d.needsReview) const _NeedsReviewBadge(),
                      ],
                    ),
                    if (d.evidence.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      _EvidenceBox(evidence: d.evidence),
                    ],
                  ],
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
  final ValueChanged<TaskItem> onToggleDone;
  final ValueChanged<TaskItem> onEdit;
  final VoidCallback onShare;
  final VoidCallback onRetry;

  const _TasksTab({
    required this.meeting,
    required this.onToggleDone,
    required this.onEdit,
    required this.onShare,
    required this.onRetry,
  });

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
                Text(meeting.errorMessage ?? 'Tasks not extracted.', textAlign: TextAlign.center),
                const SizedBox(height: 12),
                FilledButton(onPressed: onRetry, child: const Text('Retry')),
              ] else ...[
                const CircularProgressIndicator(),
                const SizedBox(height: 16),
                const Text('Tasks will appear once extraction completes.'),
              ],
            ],
          ),
        ),
      );
    }
    if (ext.tasks.isEmpty) {
      return const Center(child: Text('No action items were extracted from this meeting.'));
    }
    final doneCount = ext.tasks.where((t) => t.isDone).length;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: Row(
            children: [
              Text(
                '$doneCount of ${ext.tasks.length} completed',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: onShare,
                icon: const Icon(Icons.share_outlined, size: 18),
                label: const Text('Share as text'),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
      itemCount: ext.tasks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final task = ext.tasks[index];
        final dueDisplay = task.dueDate ?? task.dueText;
        return Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: theme.colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 10, 12, 12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  value: task.isDone,
                  onChanged: (_) => onToggleDone(task),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.only(top: 10),
                              child: Text(
                                task.title,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  decoration: task.isDone ? TextDecoration.lineThrough : null,
                                  color: task.isDone ? theme.colorScheme.onSurfaceVariant : null,
                                ),
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.edit_outlined, size: 20),
                            tooltip: 'Edit task',
                            onPressed: () => onEdit(task),
                          ),
                        ],
                      ),
                if (task.details.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(task.details, style: theme.textTheme.bodySmall),
                ],
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _PriorityBadge(priority: task.priority),
                    _MetaChip(icon: Icons.person_outline, label: task.owner ?? 'Unassigned'),
                    _MetaChip(icon: Icons.event_outlined, label: dueDisplay ?? 'No due date'),
                    if (task.needsReview) const _NeedsReviewBadge(),
                  ],
                ),
                if (task.evidence.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  _EvidenceBox(evidence: task.evidence),
                ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    ),
        ),
      ],
    );
  }
}

class _PriorityBadge extends StatelessWidget {
  final String priority;

  const _PriorityBadge({required this.priority});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (priority) {
      'high' => (Colors.red.shade100, Colors.red.shade900),
      'low' => (Colors.grey.shade200, Colors.grey.shade800),
      _ => (Colors.amber.shade100, Colors.amber.shade900),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(12)),
      child: Text(
        priority.toUpperCase(),
        style: TextStyle(color: fg, fontSize: 11, fontWeight: FontWeight.w700),
      ),
    );
  }
}

class _MetaChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _MetaChip({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 11, color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

class _EditTaskSheet extends StatefulWidget {
  final TaskItem task;

  const _EditTaskSheet({required this.task});

  @override
  State<_EditTaskSheet> createState() => _EditTaskSheetState();
}

class _EditTaskSheetState extends State<_EditTaskSheet> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _detailsCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _dueDateCtrl;
  late final TextEditingController _dueTextCtrl;
  late String _priority;
  String? _dateError;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.task.title);
    _detailsCtrl = TextEditingController(text: widget.task.details);
    _ownerCtrl = TextEditingController(text: widget.task.owner ?? '');
    _dueDateCtrl = TextEditingController(text: widget.task.dueDate ?? '');
    _dueTextCtrl = TextEditingController(text: widget.task.dueText ?? '');
    _priority = widget.task.priority;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _detailsCtrl.dispose();
    _ownerCtrl.dispose();
    _dueDateCtrl.dispose();
    _dueTextCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final dueDateText = _dueDateCtrl.text.trim();
    if (dueDateText.isNotEmpty && !ExtractionValidator.isValidIsoDate(dueDateText)) {
      setState(() => _dateError = 'Enter YYYY-MM-DD or leave empty');
      return;
    }
    final title = _titleCtrl.text.trim();
    if (title.isEmpty) return;
    final owner = _ownerCtrl.text.trim();
    final dueText = _dueTextCtrl.text.trim();
    Navigator.of(context).pop(
      widget.task.copyWith(
        title: title,
        details: _detailsCtrl.text.trim(),
        owner: owner.isEmpty ? null : owner,
        clearOwner: owner.isEmpty,
        dueDate: dueDateText.isEmpty ? null : dueDateText,
        clearDueDate: dueDateText.isEmpty,
        dueText: dueText.isEmpty ? null : dueText,
        clearDueText: dueText.isEmpty,
        priority: _priority,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 16, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Edit Task', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _titleCtrl,
              decoration: const InputDecoration(labelText: 'Title', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _detailsCtrl,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Details', border: OutlineInputBorder()),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _ownerCtrl,
              decoration: const InputDecoration(
                labelText: 'Owner (leave empty if unassigned)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _dueDateCtrl,
                    decoration: InputDecoration(
                      labelText: 'Due date (YYYY-MM-DD)',
                      errorText: _dateError,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    initialValue: _priority,
                    decoration: const InputDecoration(labelText: 'Priority', border: OutlineInputBorder()),
                    items: const [
                      DropdownMenuItem(value: 'high', child: Text('High')),
                      DropdownMenuItem(value: 'medium', child: Text('Medium')),
                      DropdownMenuItem(value: 'low', child: Text('Low')),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _priority = v);
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _dueTextCtrl,
              decoration: const InputDecoration(
                labelText: 'Spoken due text (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
                const SizedBox(width: 8),
                FilledButton(onPressed: _save, child: const Text('Save')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EvidenceBox extends StatelessWidget {
  final String evidence;

  const _EvidenceBox({required this.evidence});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border(left: BorderSide(color: theme.colorScheme.primary, width: 3)),
      ),
      child: Text(
        '"$evidence"',
        style: theme.textTheme.bodySmall?.copyWith(
          fontStyle: FontStyle.italic,
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _NeedsReviewBadge extends StatelessWidget {
  const _NeedsReviewBadge();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.orange.shade100,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        'Needs review',
        style: TextStyle(
          color: Colors.orange.shade900,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}
