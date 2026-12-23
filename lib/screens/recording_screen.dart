import 'package:flutter/material.dart';

import '../models/meeting.dart';
import '../state/meeting_store.dart';
import 'meeting_screen.dart';

class RecordingScreen extends StatefulWidget {
  final MeetingStore store;

  const RecordingScreen({super.key, required this.store});

  @override
  State<RecordingScreen> createState() => _RecordingScreenState();
}

class _RecordingScreenState extends State<RecordingScreen> {
  bool _stopping = false;

  Future<void> _onStopPressed() async {
    if (_stopping) return;
    setState(() => _stopping = true);
    try {
      final meeting = await widget.store.stopRecording();
      if (!mounted) return;
      if (meeting != null) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute<void>(
            builder: (_) => MeetingScreen(store: widget.store, meetingId: meeting.id),
          ),
        );
      } else {
        Navigator.of(context).pop();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _stopping = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error stopping recording: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Tap Stop to finish recording.')),
        );
      },
      child: ListenableBuilder(
        listenable: widget.store,
        builder: (context, _) {
          final theme = Theme.of(context);
          final elapsed = Duration(milliseconds: widget.store.recordingElapsedMs);
          final chunkDuration = Duration(milliseconds: widget.store.activeChunkMs);
          final activeMeeting = widget.store.activeRecordingMeeting;
          final closedCount = activeMeeting?.chunks.length ?? 0;
          final transcribedCount = activeMeeting?.chunks
                  .where((c) => c.status == ChunkStatus.done)
                  .length ??
              0;
          return Scaffold(
            appBar: AppBar(
              automaticallyImplyLeading: false,
              title: const Text('Recording Meeting'),
            ),
            body: SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: [
                    const Spacer(),
                    Text(
                      _formatDuration(elapsed),
                      style: theme.textTheme.displayLarge?.copyWith(
                        fontFeatures: const [FontFeature.tabularFigures()],
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Chunk ${widget.store.activeChunkIndex + 1} • ${_formatDuration(chunkDuration)}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(height: 32),
                    _InputLevelMeter(level: widget.store.inputLevel),
                    if (closedCount > 0) ...[
                      const SizedBox(height: 20),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.secondaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Background transcription: $transcribedCount of $closedCount closed chunks done',
                          style: TextStyle(
                            color: theme.colorScheme.onSecondaryContainer,
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                    if (widget.store.recordingError != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        widget.store.recordingError!,
                        style: TextStyle(color: theme.colorScheme.error),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const Spacer(),
                    SizedBox(
                      width: double.infinity,
                      height: 64,
                      child: FilledButton.icon(
                        onPressed: _stopping ? null : _onStopPressed,
                        style: FilledButton.styleFrom(
                          backgroundColor: theme.colorScheme.error,
                          foregroundColor: theme.colorScheme.onError,
                        ),
                        icon: _stopping
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.stop_rounded, size: 30),
                        label: Text(
                          _stopping ? 'Stopping...' : 'Stop',
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  static String _formatDuration(Duration d) {
    final hours = d.inHours;
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    if (hours > 0) {
      return '${hours.toString().padLeft(2, '0')}:$mins:$secs';
    }
    return '$mins:$secs';
  }
}

class _InputLevelMeter extends StatelessWidget {
  final double level;

  const _InputLevelMeter({required this.level});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const barCount = 24;
    final activeBars = (level * barCount).round().clamp(0, barCount);
    return Semantics(
      label: 'Microphone input level ${(level * 100).round()} percent',
      child: Column(
        children: [
          Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(barCount, (i) {
            final isActive = i < activeBars;
            final Color color;
            if (!isActive) {
              color = theme.colorScheme.surfaceContainerHighest;
            } else if (i > barCount * 0.8) {
              color = theme.colorScheme.error;
            } else if (i > barCount * 0.55) {
              color = Colors.amber.shade700;
            } else {
              color = theme.colorScheme.primary;
            }
            return AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              margin: const EdgeInsets.symmetric(horizontal: 2),
              width: 8,
              height: 16 + (i % 4 == 0 ? 12 : 4).toDouble(),
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(4),
              ),
            );
          }),
        ),
        const SizedBox(height: 8),
        Text(
          'Input level',
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        ],
      ),
    );
  }
}
