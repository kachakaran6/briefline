import 'package:flutter/material.dart';

import '../state/meeting_store.dart';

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
      await widget.store.stopRecording();
      if (!mounted) return;
      Navigator.of(context).pop();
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
                    Text('Recording in progress...', style: theme.textTheme.titleMedium),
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
}
