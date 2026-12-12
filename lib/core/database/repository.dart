import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../utilities/analytics.dart';

class Repository {
  Repository(this.app);
  final AppState app;
  Future<void>? _maintenance;
  Future<void> saveTask(Task task, {bool editing = false}) => app.run(() async {
    final previous = app.tasks.where((t) => t.id == task.id).firstOrNull;
    if (previous != null && previous.status != 'pending' && editing) {
      throw StateError(
        'Reopen or recreate a resolved task before editing. History is preserved.',
      );
    }
    if (task.top &&
        app
                .forDay(task.day)
                .where((t) => t.top && t.id != task.id && !t.deleted)
                .length >=
            3) {
      throw StateError('Choose up to three daily priorities.');
    }
    final goal = app.goals.where((g) => g['id'] == task.goalId).firstOrNull;
    if (task.estimatedMinutes != null &&
        (task.estimatedMinutes! < 1 || task.estimatedMinutes! > 1440)) {
      throw StateError('Estimate must be 1–1440 minutes.');
    }
    var next = task.copy({
      'goalId': goal != null && goalContains(goal, task.day)
          ? goal['id']
          : null,
      'created': previous?.created ?? timestamp,
      'updated': timestamp,
    });
    await app.db.transaction(() async {
      if (previous != null && previous.day != task.day) {
        final source = previous.copy({
          'status': 'rescheduled',
          'movedTo': task.day,
          'updated': timestamp,
        });
        await app.db.writeTask(source);
        await app.db.event(source, 'rescheduled');
        next = next.copy({
          'id': uuid.v4(),
          'source': previous.id,
          'occurrence': null,
          'recurrenceId': null,
          'created': timestamp,
        });
      }
      await app.db.writeTask(next);
      if (next.inboxId != null) {
        final item = app.inbox
            .where((i) => i['id'] == next.inboxId)
            .firstOrNull;
        if (item != null) {
          await app.db.put('inbox', item['id'], {
            ...item,
            'convertedTaskId': next.id,
            'updated': timestamp,
          });
        }
      }
      await app.db.event(next, editing ? 'edited' : 'created');
      final record =
          app.days.where((d) => d['id'] == next.day).firstOrNull ??
          <String, dynamic>{};
      await app.db.put('days', next.day, {
        ...record,
        'active':
            record['active'] ?? app.settings.active(DateTime.parse(next.day)),
      });
    });
    app.haptic();
  });
  Future<void> status(Task task, String status) => app.run(() async {
    final current = app.tasks.where((t) => t.id == task.id).firstOrNull ?? task;
    if (current.status == status) {
      return;
    }
    final next = current.copy({
      'status': status,
      'completed': status == 'completed' ? timestamp : null,
      'updated': timestamp,
    });
    await app.db.transaction(() async {
      await app.db.writeTask(next);
      await app.db.event(next, status);
      if (status == 'completed' && next.checklist != null) {
        await app.db.put('checklist_snapshots', uuid.v4(), {
          'day': task.day,
          'taskId': task.id,
          'task': task.title,
          'list': next.checklist,
          'at': timestamp,
        });
      }
    });
    app.haptic();
  });
  Future<void> deleteTask(Task task) => app.run(() async {
    final next = task.copy({
      'deleted': true,
      'status': task.pending ? 'cancelled' : task.status,
      'updated': timestamp,
    });
    await app.db.transaction(() async {
      await app.db.writeTask(next);
      await app.db.event(next, 'deleted');
    });
  });
  Future<void> restoreTask(Task previous) => app.run(() async {
    final restored = previous.copy({'updated': timestamp});
    await app.db.transaction(() async {
      await app.db.writeTask(restored);
      await app.db.event(restored, 'undo');
    });
  });
  Future<void> duplicate(Task task, String date) => saveTask(
    task.copy({
      'id': uuid.v4(),
      'day': date,
      'goalId':
          app.goals.any((g) => g['id'] == task.goalId && goalContains(g, date))
          ? task.goalId
          : null,
      'inboxId': null,
      'status': 'pending',
      'completed': null,
      'source': task.id,
      'occurrence': null,
      'recurrenceId': null,
      'created': timestamp,
      'updated': timestamp,
      'deleted': false,
      'top': false,
      'movedTo': null,
      'subtasks': task.subtasks.map((e) => {...e, 'done': false}).toList(),
      'checklist': task.checklist == null
          ? null
          : {
              ...task.checklist!,
              'items': (task.checklist!['items'] as List)
                  .map((e) => {...Map<String, dynamic>.from(e), 'done': false})
                  .toList(),
            },
    }),
  );
  Future<void> move(Task task, String date) => app.run(() => _move(task, date));
  Future<void> _move(Task task, String date) async {
    if (!task.pending || date == task.day) {
      throw StateError('Select another date for an unfinished task.');
    }
    final source = task.copy({
      'status': 'rescheduled',
      'movedTo': date,
      'updated': timestamp,
    });
    final next = task.copy({
      'id': uuid.v4(),
      'day': date,
      'goalId':
          app.goals.any((g) => g['id'] == task.goalId && goalContains(g, date))
          ? task.goalId
          : null,
      'source': task.id,
      'occurrence': null,
      'recurrenceId': null,
      'top': false,
      'created': timestamp,
      'updated': timestamp,
    });
    await app.db.transaction(() async {
      await app.db.writeTask(source);
      await app.db.event(source, 'rescheduled');
      await app.db.writeTask(next);
      await app.db.event(next, 'carried_forward');
    });
  }

  Future<void> completeWeeklyReview(
    String week,
    Map<String, dynamic> review,
    Set<String> carryIds,
  ) => app.run(
    () => app.db.transaction(() async {
      final start = weekStart(DateTime.parse(week));
      final end = dayKey(DateTime(start.year, start.month, start.day + 7));
      for (final id in carryIds) {
        final row = (await app.db.objects('tasks'))
            .where((t) => t['id'] == id)
            .firstOrNull;
        if (row == null) {
          throw StateError('A selected task is no longer available.');
        }
        final task = Task.fromMap(row);
        if (task.deleted ||
            !task.pending ||
            task.day.compareTo(dayKey(start)) < 0 ||
            task.day.compareTo(end) >= 0) {
          throw StateError(
            'A selected task has changed. Please review it again.',
          );
        }
        await _move(task, end);
      }
      await app.db.put('weekly_reviews', dayKey(start), {
        ...review,
        'updated': timestamp,
      });
    }),
  );

  Future<void> skip(String day, bool value) => app.run(
    () => app.db.put('days', day, {
      ...?app.days.where((d) => d['id'] == day).firstOrNull,
      'skipped': value,
      'updated': timestamp,
      'active': app.settings.active(DateTime.parse(day)),
    }),
  );
  Future<void> saveList(Map<String, dynamic> list) => app.run(
    () => app.db.put('lists', list['id'], {...list, 'updated': timestamp}),
  );
  Future<void> deleteList(String id) =>
      app.run(() => app.db.remove('lists', id));
  Future<void> closeDay(String day) => app.run(() => _closeDay(day));

  Future<void> _closeDay(String day) => app.db.put('days', day, {
    ...?app.days.where((record) => record['id'] == day).firstOrNull,
    'closedAt': timestamp,
    'skipped': app.skipped(day),
  });

  Future<void> saveReflection(
    String day,
    Map<String, dynamic> value, {
    bool closeDay = false,
  }) => app.run(() async {
    if (!['mood', 'well', 'incomplete', 'improve', 'grateful'].any(
      (key) => value[key] is String && (value[key] as String).trim().isNotEmpty,
    )) {
      throw StateError('Write at least one reflection before saving.');
    }
    await app.db.transaction(() async {
      await app.db.put('reflections', day, {...value, 'updated': timestamp});
      if (closeDay) await _closeDay(day);
    });
  });
  Future<void> saveRecurrence(Task task, Map<String, dynamic> rule) => app.run(
    () => app.db.transaction(() async {
      final target =
          app.tasks.where((t) => t.id == task.id && t.pending).firstOrNull ??
          app.tasks
              .where(
                (t) => t.source == task.id && t.day == task.day && t.pending,
              )
              .firstOrNull ??
          task;
      final id = uuid.v4();
      await app.db.put('recurrence', id, {
        'id': id,
        'task': target.toMap(),
        'rule': rule,
        'paused': false,
        'start': target.day,
        'created': timestamp,
      });
      final next = target.copy({
        'recurrenceId': id,
        'occurrence': '$id:${target.day}',
      });
      await app.db.writeTask(next);
    }),
  );
  Future<void> maintenance() => _maintenance ??= _performMaintenance()
      .whenComplete(() => _maintenance = null);

  Future<void> _performMaintenance() async {
    await app.db.transaction(() async {
      // Native background maintenance uses the same recurrence matching contract.
      for (final template in app.recurrence) {
        if (template['paused'] == true) {
          continue;
        }
        final rule = Map<String, dynamic>.from(template['rule']);
        final start = DateTime.parse(template['start']);
        final end = dayDate(DateTime.now());
        var cursor = template['resumeStart'] == null
            ? start
            : DateTime.parse(template['resumeStart']);
        if (template['generatedThrough'] != null) {
          final through = DateTime.parse(template['generatedThrough']);
          final nextDay = DateTime(
            through.year,
            through.month,
            through.day + 1,
          );
          if (nextDay.isAfter(cursor)) {
            cursor = nextDay;
          }
        }
        final last = rule['end'] == null ? end : DateTime.parse(rule['end']);
        final existing = app.tasks.map((t) => t.occurrence).toSet();
        while (!cursor.isAfter(end) && !cursor.isAfter(last)) {
          final occurrence = '${template['id']}:${dayKey(cursor)}';
          if (recurrenceMatches(cursor, start, rule) &&
              !existing.contains(occurrence)) {
            final task =
                Task.fromMap(Map<String, dynamic>.from(template['task'])).copy({
                  'id': uuid.v4(),
                  'day': dayKey(cursor),
                  'status': 'pending',
                  'completed': null,
                  'top': false,
                  'source': null,
                  'goalId': null,
                  'inboxId': null,
                  'subtasks': (template['task']['subtasks'] as List? ?? [])
                      .map(
                        (e) => {...Map<String, dynamic>.from(e), 'done': false},
                      )
                      .toList(),
                  'checklist': template['task']['checklist'] == null
                      ? null
                      : {
                          ...Map<String, dynamic>.from(
                            template['task']['checklist'],
                          ),
                          'items':
                              (template['task']['checklist']['items']
                                          as List? ??
                                      [])
                                  .map(
                                    (e) => {
                                      ...Map<String, dynamic>.from(e),
                                      'done': false,
                                      'available': true,
                                      'archived': false,
                                    },
                                  )
                                  .toList(),
                        },
                  'recurrenceId': template['id'],
                  'occurrence': occurrence,
                  'created': timestamp,
                  'updated': timestamp,
                });
            await app.db.customStatement(
              'INSERT OR IGNORE INTO tasks(id,day,status,occurrence,data) VALUES (?,?,?,?,?)',
              [
                task.id,
                task.day,
                task.status,
                task.occurrence,
                encodeTask(task),
              ],
            );
            final changed = await app.db
                .customSelect('SELECT changes() AS count')
                .getSingle();
            if (changed.read<int>('count') == 1) {
              await app.db.event(task, 'generated');
            }
          }
          cursor = DateTime(cursor.year, cursor.month, cursor.day + 1);
        }
        if (template['generatedThrough'] != todayKey) {
          await app.db.put('recurrence', template['id'], {
            ...template,
            'generatedThrough': todayKey,
          });
        }
      }
      if (app.settings.flag('autoCarry')) {
        for (final task in app.tasks.where(
          (t) => t.pending && t.day.compareTo(todayKey) < 0,
        )) {
          await _move(task, todayKey);
        }
      }
    });
    await app.refresh();
    await awardAchievements();
    await app.refresh();
    await app.reconcileReminders();
  }

  Future<void> awardAchievements() async {
    final analytics = Analytics(app.tasks, app.days, app.settings);
    final total = app.tasks.where((t) => t.status == 'completed').length;
    final focus = analytics.summaries.any(
      (s) =>
          s.tasks.where((t) => t.top).length == 3 &&
          s.tasks.where((t) => t.top).every((t) => t.status == 'completed'),
    );
    final eligible = <String, bool>{
      'First Step': total >= 1,
      'Perfect Day': analytics.summaries.any((s) => s.perfect),
      'Momentum': analytics.longestStreak >= 3,
      'Consistency': analytics.longestStreak >= 7,
      'Commitment': analytics.longestStreak >= 30,
      'Focus Master': focus,
      'Century Club': total >= 100,
      'Growth Journey': total >= 500,
    };
    for (final e in eligible.entries) {
      if (e.value && !app.achievements.any((a) => a['id'] == e.key)) {
        await app.db.put('achievements', e.key, {
          'name': e.key,
          'at': timestamp,
        });
      }
    }
  }
}
