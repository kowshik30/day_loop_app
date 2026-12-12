import 'dart:convert';

import 'package:flutter/foundation.dart';

import 'encrypted_backup.dart';

import '../database/database.dart';
import '../notifications/notification_scheduler.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';

class BackupService {
  BackupService(this.app);
  final AppState app;
  Future<bool> backup(String password) async {
    final tables = <String, dynamic>{};
    await app.db.transaction(() async {
      for (final name in DayLoopDatabase.backupTables) {
        tables[name] = await app.db.rows(name);
      }
    });
    final bytes = Uint8List.fromList(
      utf8.encode(
        jsonEncode({
          'format': 'dayloop-backup',
          'schema': 2,
          'created': timestamp,
          'tables': tables,
        }),
      ),
    );
    final result = await NotificationScheduler.channel.invokeMethod<String>(
      'saveFile',
      {
        'name': 'DayLoop_Backup_$todayKey.dayloop',
        'mime': 'application/octet-stream',
        'bytes': await compute(encryptBackup, {
          'plain': bytes,
          'password': password,
        }),
      },
    );
    return result != null;
  }

  Future<Map<String, dynamic>?> chooseRestore({
    Future<String?> Function()? password,
  }) async {
    final text = await NotificationScheduler.channel.invokeMethod<String>(
      'readBackup',
    );
    if (text == null) {
      return null;
    }
    if (utf8.encode(text).length > 96 * 1024 * 1024) {
      throw const FormatException('Backup file is too large.');
    }
    var data = objectJson(text);
    if (data['format'] != backupMagic &&
        utf8.encode(text).length > 64 * 1024 * 1024) {
      throw const FormatException('Backup exceeds the 64 MB limit.');
    }
    if (data['format'] == backupMagic) {
      final secret = await password?.call();
      if (secret == null) return null;
      data = objectJson(
        await compute(decryptBackup, {'envelope': data, 'password': secret}),
      );
    }
    if (data['schema'] == 1) {
      final tables = Map<String, dynamic>.from(data['tables'] as Map);
      for (final table in DayLoopDatabase.newProductTables) {
        tables[table] = <dynamic>[];
      }
      data = {...data, 'schema': 2, 'tables': tables};
    }
    validate(data);
    return data;
  }

  static void validate(Map<String, dynamic> data) {
    if (data['format'] != 'dayloop-backup' ||
        ![1, 2].contains(data['schema']) ||
        data['tables'] is! Map) {
      throw const FormatException('This is not a supported DayLoop backup.');
    }
    final tables = Map<String, dynamic>.from(data['tables']);
    if (tables['categories'] is! List ||
        (tables['categories'] as List).isEmpty ||
        tables['preferences'] is! List ||
        !(tables['preferences'] as List).any(
          (r) => r is Map && r['id'] == 'settings',
        )) {
      throw const FormatException('Missing categories or settings');
    }
    for (final name in DayLoopDatabase.backupTables) {
      if (data['schema'] == 1 &&
          DayLoopDatabase.newProductTables.contains(name)) {
        continue;
      }
      if (tables[name] is! List) {
        throw FormatException('Missing table $name');
      }
      final ids = <String>{};
      final occurrences = <String>{};
      for (final row in tables[name]) {
        if (row is! Map ||
            row['id'] is! String ||
            row['data'] is! String ||
            !ids.add(row['id'])) {
          throw FormatException('Invalid $name row');
        }
        final obj = objectJson(row['data']);
        if (DayLoopDatabase.newProductTables.contains(name)) {
          if (name == 'inbox' &&
              (obj['title'] is! String || obj['created'] is! String)) {
            throw const FormatException('Invalid inbox item');
          }
          if (name == 'day_templates') {
            if (obj['title'] is! String || obj['tasks'] is! List) {
              throw const FormatException('Invalid day template');
            }
            for (final seed in obj['tasks']) {
              Task.fromMap(Map<String, dynamic>.from(seed));
            }
          }
          if (name == 'weekly_goals') {
            _validateDay(obj['week']);
            if (obj['title'] is! String ||
                obj['target'] is! int ||
                obj['target'] < 1) {
              throw const FormatException('Invalid goal');
            }
          }
          if (name == 'focus_sessions') {
            _validateDay(obj['day']);
            if (obj['focusedSeconds'] is! int ||
                obj['focusedSeconds'] < 0 ||
                ![
                  'running',
                  'paused',
                  'completed',
                  'stopped',
                  'interrupted',
                ].contains(obj['status'])) {
              throw const FormatException('Invalid focus session');
            }
          }
          if (name == 'daily_capacity' &&
              (obj['minutes'] is! int ||
                  obj['minutes'] < 1 ||
                  obj['minutes'] > 1440)) {
            throw const FormatException('Invalid capacity');
          }
          if (name == 'weekly_reviews' &&
              (obj['priorities'] is! List ||
                  (obj['priorities'] as List).any((p) => p is! String))) {
            throw const FormatException('Invalid weekly review');
          }
        }
        if (name == 'categories' &&
            (obj['name'] is! String ||
                (obj['name'] as String).trim().isEmpty)) {
          throw const FormatException('Invalid category');
        }
        if (name == 'lists') {
          _validateChecklist(obj);
        }
        if (name == 'days') {
          _validateDay(row['id']);
          for (final key in ['skipped', 'active']) {
            if (obj.containsKey(key) && obj[key] is! bool) {
              throw const FormatException('Invalid daily state');
            }
          }
        }
        if (name == 'reflections') {
          _validateDay(row['id']);
          for (final key in [
            'mood',
            'well',
            'incomplete',
            'improve',
            'grateful',
            'reason',
          ]) {
            if (obj.containsKey(key) && obj[key] is! String) {
              throw const FormatException('Invalid reflection');
            }
          }
        }
        if (name == 'achievements' &&
            (obj['name'] is! String ||
                DateTime.tryParse(obj['at']?.toString() ?? '') == null)) {
          throw const FormatException('Invalid achievement');
        }
        if (name == 'recurrence') {
          if (obj['task'] is! Map ||
              obj['rule'] is! Map ||
              obj['paused'] is! bool) {
            throw const FormatException('Invalid recurring template');
          }
          _validateDay(obj['start']);
          for (final key in ['generatedThrough', 'resumeStart']) {
            if (obj[key] != null) {
              _validateDay(obj[key]);
            }
          }
          final template = Task.fromMap(Map<String, dynamic>.from(obj['task']));
          if (template.title.trim().isEmpty) {
            throw const FormatException('Invalid recurring task');
          }
          final rule = obj['rule'] as Map;
          if (![
            'Daily',
            'Weekly',
            'Selected weekdays',
            'Monthly',
            'Custom',
          ].contains(rule['kind'])) {
            throw const FormatException('Invalid recurrence rule');
          }
          if (rule['end'] != null) {
            _validateDay(rule['end']);
          }
          if (rule['kind'] == 'Custom' &&
              (rule['interval'] is! int || rule['interval'] < 1)) {
            throw const FormatException('Invalid recurrence interval');
          }
          if (rule['kind'] == 'Selected weekdays' &&
              (rule['weekdays'] is! List ||
                  (rule['weekdays'] as List).isEmpty ||
                  (rule['weekdays'] as List).any(
                    (d) => d is! int || d < 1 || d > 7,
                  ))) {
            throw const FormatException('Invalid recurrence weekdays');
          }
        }
        if (name == 'tasks') {
          final t = Task.fromMap(obj);
          if (t.id != row['id'] ||
              t.day != row['day'] ||
              t.status != row['status'] ||
              t.title.trim().isEmpty ||
              (t.estimatedMinutes != null &&
                  (t.estimatedMinutes! < 1 || t.estimatedMinutes! > 1440)) ||
              ![
                'pending',
                'completed',
                'cancelled',
                'rescheduled',
              ].contains(t.status) ||
              !priorities.contains(t.priority) ||
              dayKey(DateTime.parse(t.day)) != t.day) {
            throw const FormatException('Invalid task identity or status');
          }
          if (t.checklist != null) {
            _validateChecklist(t.checklist!);
          }
          for (final subtask in t.subtasks) {
            if (subtask['title'] is! String || subtask['done'] is! bool) {
              throw const FormatException('Invalid subtask');
            }
          }
          if (t.occurrence != null && !occurrences.add(t.occurrence!)) {
            throw const FormatException('Duplicate occurrence');
          }
        }
        if (name == 'history' &&
            (row['task_id'] is! String || row['at'] is! String)) {
          throw const FormatException('Invalid task history');
        }
        if (name == 'preferences' && row['id'] == 'settings') {
          final settings = AppSettings(obj);
          for (final entry in AppSettings.defaults.entries) {
            if (entry.value is bool && settings.data[entry.key] is! bool) {
              throw const FormatException('Invalid preference toggle');
            }
          }
          if (!priorities.contains(settings.text('defaultPriority')) ||
              !['system', 'light', 'dark'].contains(settings.text('theme')) ||
              settings.data['activeDays'] is! List ||
              (settings.data['activeDays'] as List).any(
                (d) => d is! int || d < 1 || d > 7,
              )) {
            throw const FormatException('Invalid application preferences');
          }
          for (final key in [
            'morning',
            'afternoon',
            'evening',
            'review',
            'quietStart',
            'quietEnd',
          ]) {
            if (settings.data[key] is! int ||
                settings.number(key) < 0 ||
                settings.number(key) > 1439) {
              throw const FormatException('Invalid reminder time');
            }
          }
          for (final key in ['noTaskInterval', 'pendingInterval', 'snooze']) {
            if (settings.data[key] is! int ||
                settings.number(key) < 1 ||
                settings.number(key) > 1440) {
              throw const FormatException('Invalid reminder interval');
            }
          }
        }
      }
    }
  }

  static void _validateDay(dynamic value) {
    if (value is! String ||
        DateTime.tryParse(value) == null ||
        dayKey(DateTime.parse(value)) != value) {
      throw const FormatException('Invalid local day');
    }
  }

  static void _validateChecklist(Map<String, dynamic> list) {
    if (list['title'] is! String ||
        (list['title'] as String).trim().isEmpty ||
        list['items'] is! List) {
      throw const FormatException('Invalid checklist');
    }
    if (list['color'] != null && list['color'] is! int ||
        list['rank'] != null && list['rank'] is! int) {
      throw const FormatException('Invalid list appearance');
    }
    final ids = <String>{};
    for (final item in list['items']) {
      if (item is! Map ||
          item['id'] is! String ||
          !ids.add(item['id']) ||
          item['title'] is! String ||
          item['done'] is! bool ||
          item['available'] != null && item['available'] is! bool) {
        throw const FormatException('Invalid checklist item');
      }
      for (final key in ['quantity', 'unit', 'category', 'notes']) {
        if (item[key] != null && item[key] is! String) {
          throw const FormatException('Invalid checklist item field');
        }
      }
    }
  }

  Future<void> restore(Map<String, dynamic> data) async {
    validate(data);
    final tables = Map<String, dynamic>.from(data['tables']);
    await app.run(() async {
      await app.db.transaction(() async {
        await app.db.customStatement('DELETE FROM focus_runtime');
        await app.db.customStatement('DELETE FROM sync_state');
        await app.db.customStatement('DELETE FROM sync_outbox');
        for (final name in DayLoopDatabase.backupTables) {
          await app.db.customStatement('DELETE FROM $name');
          for (final row in tables[name] ?? []) {
            if (name == 'tasks') {
              await app.db.writeTask(Task.fromMap(objectJson(row['data'])));
            } else if (name == 'history') {
              await app.db.customStatement(
                'INSERT INTO history(id,task_id,at,data) VALUES (?,?,?,?)',
                [row['id'], row['task_id'], row['at'], row['data']],
              );
            } else {
              var object = objectJson(row['data']);
              if (name == 'focus_sessions' &&
                  ['running', 'paused'].contains(object['status'])) {
                object = {...object, 'status': 'interrupted'};
              }
              await app.db.put(name, row['id'], object);
            }
          }
        }
      });
    });
    await app.db.put('sync_state', 'connection', {
      'enabled': false,
      'restoreRequiresNewSheet': true,
    });
    if ((await app.db.objects('preferences'))
        .every((p) => p['id'] != 'dataset')) {
      await app.db.put('preferences', 'dataset', {'uuid': uuid.v4()});
    }
    await app.repository.maintenance();
  }
}
