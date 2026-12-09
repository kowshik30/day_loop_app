import 'dart:convert';

import '../../shared/models/models.dart';

String encodeTask(Task task) => jsonEncode(task.toMap());
bool recurrenceMatches(
  DateTime day,
  DateTime start,
  Map<String, dynamic> rule,
) {
  if (day.isBefore(start)) {
    return false;
  }
  final days = DateTime.utc(
    day.year,
    day.month,
    day.day,
  ).difference(DateTime.utc(start.year, start.month, start.day)).inDays;
  return switch (rule['kind']) {
    'Weekly' => day.weekday == start.weekday,
    'Selected weekdays' => (rule['weekdays'] as List? ?? []).contains(
      day.weekday,
    ),
    'Monthly' =>
      day.day == start.day.clamp(1, DateTime(day.year, day.month + 1, 0).day),
    'Custom' => days % ((rule['interval'] as int? ?? 1).clamp(1, 365)) == 0,
    _ => true,
  };
}

class Analytics {
  Analytics(this.tasks, this.days, this.settings);
  final List<Task> tasks;
  final List<Map<String, dynamic>> days;
  final AppSettings settings;
  List<DaySummary> get summaries {
    final grouped = <String, List<Task>>{};
    for (final task in tasks) {
      grouped.putIfAbsent(task.day, () => []).add(task);
    }
    final dayRecords = {for (final d in days) d['id'] as String: d};
    final keys = {...grouped.keys, ...dayRecords.keys}.toList()..sort();
    return keys
        .map(
          (d) => DaySummary(
            d,
            grouped[d] ?? [],
            skipped: dayRecords[d]?['skipped'] == true,
            active:
                dayRecords[d]?['active'] as bool? ??
                settings.active(DateTime.parse(d)),
          ),
        )
        .toList();
  }

  List<Task> range(DateTime from, DateTime to) => tasks
      .where(
        (t) =>
            t.day.compareTo(dayKey(from)) >= 0 &&
            t.day.compareTo(dayKey(to)) <= 0,
      )
      .toList();
  double rate(List<Task> subset) => subset.isEmpty
      ? 0
      : subset.where((t) => t.status == 'completed').length / subset.length;
  double weighted(List<Task> subset) => DaySummary('', subset).weighted;
  List<DaySummary> get past =>
      summaries.where((d) => d.day.compareTo(todayKey) <= 0).toList();
  int get longestStreak {
    var best = 0, run = 0;
    for (final s in past) {
      if (s.skipped || !s.active || s.planned == 0) {
        continue;
      }
      if (s.perfect) {
        run++;
        if (run > best) {
          best = run;
        }
      } else if (s.day != todayKey) {
        run = 0;
      }
    }
    return best;
  }

  int get currentStreak {
    var run = 0;
    for (final s in past.reversed) {
      if (s.skipped || !s.active || s.planned == 0) {
        continue;
      }
      if (s.perfect) {
        run++;
      } else if (s.day != todayKey) {
        break;
      }
    }
    return run;
  }

  Map<String, int> distribution(String field, List<Task> subset) {
    final out = <String, int>{};
    for (final t in subset) {
      final key = field == 'priority' ? t.priority : t.category;
      out[key] = (out[key] ?? 0) + 1;
    }
    return out;
  }

  List<MapEntry<String, int>> get postponed {
    final counts = <String, int>{};
    for (final t in tasks.where((t) => t.status == 'rescheduled')) {
      counts[t.title] = (counts[t.title] ?? 0) + 1;
    }
    return counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value));
  }

  String get insight {
    if (tasks.isEmpty) {
      return 'Your story begins with one small step. Plan something meaningful today.';
    }
    if (postponed.isNotEmpty && postponed.first.value > 1) {
      return '“${postponed.first.key}” has moved ${postponed.first.value} times. A smaller first step might help.';
    }
    if (currentStreak >= 3) {
      return 'You have built $currentStreak successful days. Keep giving yourself room to grow.';
    }
    return 'Plan a manageable day. Small, completed steps build lasting momentum.';
  }
}
