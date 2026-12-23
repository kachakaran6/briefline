import 'package:flutter/material.dart';

import '../config.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Briefline'),
      ),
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
          const Expanded(child: SizedBox.expand()),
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
  }
}
