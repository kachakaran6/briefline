import 'package:flutter/material.dart';
import 'package:flutter_foreground_task/flutter_foreground_task.dart';

import 'routes.dart';
import 'screens/home_screen.dart';
import 'state/meeting_store.dart';
import 'theme/app_theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterForegroundTask.initCommunicationPort();
  runApp(const BrieflineApp());
}

class BrieflineApp extends StatefulWidget {
  final MeetingStore? store;

  const BrieflineApp({super.key, this.store});

  @override
  State<BrieflineApp> createState() => _BrieflineAppState();
}

class _BrieflineAppState extends State<BrieflineApp> {
  late final MeetingStore _store = widget.store ?? MeetingStore();

  @override
  void initState() {
    super.initState();
    _store.initialize();
  }

  @override
  void dispose() {
    if (widget.store == null) {
      _store.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return WithForegroundTask(
      child: MaterialApp(
        title: 'Briefline',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        darkTheme: AppTheme.dark,
        themeMode: ThemeMode.system,
        initialRoute: AppRoutes.home,
        routes: {
          AppRoutes.home: (_) => HomeScreen(store: _store),
        },
      ),
    );
  }
}
