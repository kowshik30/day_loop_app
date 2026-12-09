import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/database/database.dart';
import 'core/notifications/notification_scheduler.dart';
import 'shared/providers/app_state.dart';
import 'app/app.dart';

bool _starting = false;

Future<void> main() async {
  if (_starting) return;
  _starting = true;
  WidgetsFlutterBinding.ensureInitialized();
  final state = AppState(DayLoopDatabase(), NotificationScheduler());
  try {
    await state.initialize();
    runApp(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => state)],
        child: const DayLoopApp(),
      ),
    );
  } catch (error) {
    // A retry must not leave an earlier SQLite connection or isolate open.
    try {
      await state.db.close();
    } catch (closeError) {
      debugPrint('Could not close failed startup database: $closeError');
    }
    state.dispose();
    runApp(
      MaterialApp(
        home: Scaffold(
          body: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.spa_outlined, size: 64),
                    const SizedBox(height: 16),
                    const Text('DayLoop could not open your local data.'),
                    const SizedBox(height: 8),
                    SelectableText('$error'),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: main,
                      child: const Text('Try again'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  } finally {
    _starting = false;
  }
}
