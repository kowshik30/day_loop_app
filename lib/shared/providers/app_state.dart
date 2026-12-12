import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/database.dart';
import '../../core/notifications/notification_scheduler.dart';
import '../models/models.dart';
import '../../core/database/repository.dart';

final appProvider = ChangeNotifierProvider<AppState>(
  (ref) => throw StateError('AppState must be supplied by bootstrap'),
);

// Riverpod 3 keeps ChangeNotifier integrations in its legacy library.
class AppState extends ChangeNotifier {
  AppState(this.db, this.notifications);
  final DayLoopDatabase db;
  final NotificationScheduler notifications;
  late final Repository repository = Repository(this);
  AppSettings settings = AppSettings();
  List<Task> tasks = [];
  List<Map<String, dynamic>> lists = [],
      categories = [],
      recurrence = [],
      days = [],
      reflections = [],
      achievements = [],
      inbox = [],
      templates = [],
      goals = [],
      focusSessions = [],
      weeklyReviews = [],
      capacities = [];
  Map<String, dynamic>? focusRuntime;
  VoidCallback? onProductChanged;
  String? error;
  bool busy = false;
  String taskFilter = "All";
  void showPending() {
    taskFilter = "Pending";
    notifyListeners();
  }

  Future<void> initialize() async {
    await db.customSelect('SELECT 1').get();
    final prefs = await SharedPreferences.getInstance();
    final stored = await db.objects('preferences');
    settings = AppSettings(
      stored.where((e) => e['id'] == 'settings').firstOrNull,
    );
    if (prefs.getBool('onboarded') == true) {
      settings.data['onboarded'] = true;
    }
    await db.put('preferences', 'settings', settings.data);

    await notifications.initialize();
    await refresh();
    await repository.maintenance();
  }

  Future<void> refresh() async {
    tasks = (await db.rows('tasks'))
        .map((r) => Task.fromMap(objectJson(r['data'])))
        .toList();
    lists = await db.objects('lists');
    categories = await db.objects('categories');
    recurrence = await db.objects('recurrence');
    days = await db.objects('days');
    reflections = await db.objects('reflections');
    achievements = await db.objects('achievements');
    inbox = await db.objects('inbox');
    templates = await db.objects('day_templates');
    goals = await db.objects('weekly_goals');
    focusSessions = await db.objects('focus_sessions');
    weeklyReviews = await db.objects('weekly_reviews');
    capacities = await db.objects('daily_capacity');
    focusRuntime = (await db.objects('focus_runtime'))
        .where((r) => r['id'] == 'active')
        .firstOrNull;
    final stored = await db.objects('preferences');
    settings = AppSettings(
      stored.where((e) => e['id'] == 'settings').firstOrNull,
    );
    notifyListeners();
  }

  Future<void> run(Future<void> Function() work) async {
    if (busy) {
      throw StateError('A change is already being saved. Please try again.');
    }
    busy = true;
    try {
      error = null;
      await work();
      await refresh();
      await repository.awardAchievements();
      await refresh();
      await reconcileReminders();
    } catch (e) {
      error = 'Could not save this change: $e';
      notifyListeners();
      rethrow;
    } finally {
      busy = false;
      onProductChanged?.call();
    }
  }

  Future<bool> reconcileReminders() async {
    try {
      await notifications.reconcile();
      error = null;
      await db.remove('notification_records', 'scheduler-error');
      await refresh();
      return true;
    } catch (e) {
      // A deferred reminder failure must not prevent access to saved local data.
      error =
          'Your data is available, but reminder reconciliation needs attention: $e';
      try {
        await db.put('notification_records', 'scheduler-error', {
          'at': DateTime.now().millisecondsSinceEpoch,
          'error': e.toString(),
        });
      } catch (_) {
        // Keep the original scheduling error if the database is also unavailable.
      }
      notifyListeners();
      return false;
    }
  }

  Future<void> setSetting(String key, dynamic value) => run(() async {
    settings.data[key] = value;
    for (final kind in ['morning', 'afternoon', 'evening', 'review']) {
      if (key == kind || key == '${kind}Enabled') {
        await db.remove('notification_records', '$todayKey:$kind');
        if (kind == 'review') {
          await db.remove('notification_records', '$todayKey:reflection');
        }
        if (kind == 'morning') {
          await db.remove('notification_records', '$todayKey:weekly');
        }
      }
    }
    await db.put('preferences', 'settings', settings.data);
    if (key == 'activeDays' || key == 'weekends') {
      await db.queueFullSync();
    }
    await (await SharedPreferences.getInstance()).setString(
      'settingsCache',
      jsonEncode(settings.data),
    );
    if (key == 'onboarded') {
      await (await SharedPreferences.getInstance()).setBool(
        'onboarded',
        value as bool,
      );
    }
  });
  List<Task> forDay(String day) =>
      tasks.where((t) => t.day == day).toList()
        ..sort((a, b) => a.rank.compareTo(b.rank));
  bool skipped(String day) =>
      days.any((d) => d['id'] == day && d['skipped'] == true);
  DaySummary summary(String day) => DaySummary(
    day,
    forDay(day),
    skipped: skipped(day),
    active:
        days.where((e) => e['id'] == day).firstOrNull?['active'] as bool? ??
        settings.active(DateTime.parse(day)),
  );
  void haptic() {
    if (settings.flag('haptics')) {
      HapticFeedback.lightImpact();
    }
  }
}
