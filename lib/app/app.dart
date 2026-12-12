import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../shared/providers/app_state.dart';
import '../core/sync/sheets_sync.dart';
import '../features/inbox/inbox_screen.dart';
import '../features/focus/focus_screen.dart';
import '../features/onboarding/onboarding_screen.dart';
import '../features/today/today_screen.dart';
import '../features/today/task_editor.dart';
import '../features/calendar/calendar_screen.dart';
import '../features/smart_lists/lists_screen.dart';
import '../features/insights/insights_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/reflections/reflection_screen.dart';
import '../shared/models/models.dart';
import 'theme.dart';

class DayLoopApp extends ConsumerWidget {
  const DayLoopApp({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appProvider).settings;
    return MaterialApp(
      title: 'DayLoop',
      debugShowCheckedModeBanner: false,
      theme: DayLoopTheme.create(Brightness.light),
      darkTheme: DayLoopTheme.create(Brightness.dark),
      themeMode: switch (settings.text('theme')) {
        'light' => ThemeMode.light,
        'dark' => ThemeMode.dark,
        _ => ThemeMode.system,
      },
      themeAnimationDuration: settings.flag('reducedMotion')
          ? Duration.zero
          : const Duration(milliseconds: 250),
      builder: (context, child) {
        final media = MediaQuery.of(context);
        return MediaQuery(
          data: media.copyWith(
            disableAnimations:
                media.disableAnimations || settings.flag('reducedMotion'),
          ),
          child: child!,
        );
      },
      home: settings.flag('onboarded')
          ? const HomeShell()
          : const OnboardingScreen(),
    );
  }
}

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key});
  @override
  ConsumerState<HomeShell> createState() => _HomeState();
}

class _HomeState extends ConsumerState<HomeShell> with WidgetsBindingObserver {
  int tab = 0;
  Timer? rollover;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    ref.read(appProvider).notifications.onLinkAvailable = _checkLink;
    WidgetsBinding.instance.addPostFrameCallback((_) => _resume());
    _scheduleRollover();
    ref.read(sheetsSyncProvider).resume();
  }

  void _scheduleRollover() {
    rollover?.cancel();
    final now = DateTime.now();
    rollover = Timer(
      DateTime(now.year, now.month, now.day + 1).difference(now),
      () {
        _resume();
        _scheduleRollover();
      },
    );
  }

  Future<void> _resume() async {
    final app = ref.read(appProvider);
    try {
      await app.refresh();
      await app.repository.maintenance();
      await _checkLink();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not reconcile reminders: $e')),
        );
      }
    }
  }

  Future<void> _checkLink() async {
    final app = ref.read(appProvider);
    final link = await app.notifications.consumeLink();
    if (!mounted || link == null) {
      return;
    }
    switch (link) {
      case 'capture':
        await quickCapture(context, ref);
      case 'focus':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const FocusScreen()),
        );
      case 'create':
        await editTask(context);
      case 'reflection':
        await Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ReflectionScreen(todayKey)),
        );
      case 'pending':
      case 'complete':
        app.showPending();
        setState(() => tab = 0);
      case 'insights':
        setState(() => tab = 3);
      default:
        setState(() => tab = 0);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _resume();
      _scheduleRollover();
      ref.read(sheetsSyncProvider).resume();
    } else {
      ref.read(sheetsSyncProvider).pause();
    }
  }

  @override
  void dispose() {
    rollover?.cancel();
    ref.read(sheetsSyncProvider).pause();
    ref.read(appProvider).notifications.onLinkAvailable = null;
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    body: IndexedStack(
      index: tab,
      children: const [
        TodayScreen(),
        CalendarScreen(),
        ListsScreen(),
        InsightsScreen(),
        SettingsScreen(),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: tab,
      onDestinationSelected: (v) => setState(() => tab = v),
      destinations: const [
        NavigationDestination(
          icon: Icon(Icons.wb_sunny_outlined),
          selectedIcon: Icon(Icons.wb_sunny),
          label: 'Today',
        ),
        NavigationDestination(
          icon: Icon(Icons.calendar_month_outlined),
          selectedIcon: Icon(Icons.calendar_month),
          label: 'Calendar',
        ),
        NavigationDestination(
          icon: Icon(Icons.checklist_outlined),
          selectedIcon: Icon(Icons.checklist),
          label: 'Smart Lists',
        ),
        NavigationDestination(
          icon: Icon(Icons.insights_outlined),
          selectedIcon: Icon(Icons.insights),
          label: 'Insights',
        ),
        NavigationDestination(
          icon: Icon(Icons.tune_outlined),
          selectedIcon: Icon(Icons.tune),
          label: 'Settings',
        ),
      ],
    ),
  );
}
