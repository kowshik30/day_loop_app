import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';
import 'package:drift_flutter/drift_flutter.dart';
import 'package:sqlite3/common.dart';

import '../../shared/models/models.dart';

/// Explicit SQL is shared with the native background receiver. No generated files.
class DayLoopDatabase extends GeneratedDatabase {
  DayLoopDatabase()
    : super(
        driftDatabase(
          name: 'dayloop',
          native: const DriftNativeOptions(
            shareAcrossIsolates: true,
            setup: configureDayLoopConnection,
          ),
        ),
      );
  DayLoopDatabase.executor(super.executor);
  @override
  int get schemaVersion => 2;
  @override
  Iterable<TableInfo<Table, Object?>> get allTables => const [];
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => const [];
  static const schema = [
    'CREATE TABLE tasks (id TEXT PRIMARY KEY, day TEXT NOT NULL, status TEXT NOT NULL, occurrence TEXT UNIQUE, data TEXT NOT NULL)',
    'CREATE INDEX tasks_day_status ON tasks(day,status)',
    'CREATE TABLE history (id TEXT PRIMARY KEY, task_id TEXT NOT NULL, at TEXT NOT NULL, data TEXT NOT NULL)',
    'CREATE INDEX history_task ON history(task_id,at)',
    'CREATE TABLE categories (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE lists (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE recurrence (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE days (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE reflections (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE achievements (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE preferences (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE notification_records (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE notification_logs (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
    'CREATE TABLE checklist_snapshots (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
  ];
  @override
  MigrationStrategy get migration => MigrationStrategy(
    onCreate: (m) async {
      for (final sql in schema) {
        await customStatement(sql);
      }
      await _installV2();
      for (final name in defaultCategories) {
        await put('categories', name, {'name': name});
      }
    },
    onUpgrade: (m, from, to) async {
      if (from == 1 && to == 2) {
        await transaction(_installV2);
      } else if (from != to) {
        throw StateError('Unsupported database migration $from → $to');
      }
    },
    beforeOpen: (_) async {
      // Also configure injected executors used by the in-memory source tests.
      // Disk journal configuration must run in setup, BEFORE schema migration.
      await customStatement('PRAGMA busy_timeout=10000');
      await customStatement('PRAGMA foreign_keys=ON');
    },
  );
  static const backupTables = [
    'tasks',
    'history',
    'categories',
    'lists',
    'recurrence',
    'days',
    'reflections',
    'achievements',
    'preferences',
    'notification_records',
    'notification_logs',
    'checklist_snapshots',
    ...newProductTables,
  ];
  static const newProductTables = [
    'inbox',
    'day_templates',
    'weekly_goals',
    'focus_sessions',
    'weekly_reviews',
    'daily_capacity',
  ];
  static const productTables = [
    'tasks',
    'history',
    'categories',
    'lists',
    'recurrence',
    'days',
    'reflections',
    'achievements',
    'checklist_snapshots',
    ...newProductTables,
  ];
  static const allObjectTables = [
    ...backupTables,
    'focus_runtime',
    'sync_state',
  ];

  Future<void> _installV2() async {
    for (final name in [...newProductTables, 'focus_runtime', 'sync_state']) {
      await customStatement(
        'CREATE TABLE IF NOT EXISTS $name (id TEXT PRIMARY KEY, data TEXT NOT NULL)',
      );
    }
    await customStatement(
      'CREATE TABLE IF NOT EXISTS sync_outbox (seq INTEGER PRIMARY KEY AUTOINCREMENT, entity TEXT NOT NULL, entity_id TEXT NOT NULL, operation TEXT NOT NULL, data TEXT NOT NULL)',
    );
    await customStatement(
      'CREATE INDEX IF NOT EXISTS sync_outbox_entity ON sync_outbox(entity,entity_id,seq)',
    );
    for (final name in productTables) {
      for (final entry in {
        'insert': 'NEW',
        'update': 'NEW',
        'delete': 'OLD',
      }.entries) {
        final op = entry.key == 'delete' ? 'delete' : 'upsert';
        await customStatement(
          "CREATE TRIGGER IF NOT EXISTS sync_${name}_${entry.key} AFTER ${entry.key.toUpperCase()} ON $name BEGIN INSERT INTO sync_outbox(entity,entity_id,operation,data) VALUES ('$name',${entry.value}.id,'$op',${entry.value}.data); END",
        );
      }
      await customStatement(
        "INSERT INTO sync_outbox(entity,entity_id,operation,data) SELECT '$name',id,'upsert',data FROM $name",
      );
    }
    final dataset = await customSelect(
      "SELECT id FROM preferences WHERE id='dataset'",
    ).get();
    if (dataset.isEmpty) {
      await put('preferences', 'dataset', {'uuid': uuid.v4()});
    }
  }

  Future<int> outboxRevision() async => (await customSelect(
    'SELECT COALESCE(MAX(seq),0) AS revision FROM sync_outbox',
  ).getSingle()).read<int>('revision');
  Future<void> queueFullSync() async {
    await transaction(() async {
      for (final table in productTables) {
        await customStatement(
          "INSERT INTO sync_outbox(entity,entity_id,operation,data) SELECT '$table',id,'upsert',data FROM $table",
        );
      }
    });
  }

  Future<List<Map<String, dynamic>>> rows(String table) async {
    if (!allObjectTables.contains(table)) {
      throw ArgumentError('Unknown table');
    }
    return (await customSelect(
      'SELECT * FROM $table',
    ).get()).map((r) => r.data).toList();
  }

  Future<List<Map<String, dynamic>>> objects(String table) async =>
      (await rows(table))
          .map((r) => {...objectJson(r['data'] as String), 'id': r['id']})
          .toList();
  Future<void> put(String table, String id, Map<String, dynamic> data) async {
    if (!allObjectTables.contains(table) ||
        table == 'tasks' ||
        table == 'history') {
      throw ArgumentError('Unsupported object table');
    }
    await customStatement(
      'INSERT INTO $table(id,data) VALUES (?,?) ON CONFLICT(id) DO UPDATE SET data=excluded.data',
      [id, jsonEncode(data)],
    );
  }

  Future<void> remove(String table, String id) async {
    if (!allObjectTables.contains(table)) {
      throw ArgumentError('Unknown table');
    }
    await customStatement('DELETE FROM $table WHERE id=?', [id]);
  }

  Future<void> writeTask(Task t) => customStatement(
    'INSERT INTO tasks(id,day,status,occurrence,data) VALUES (?,?,?,?,?) ON CONFLICT(id) DO UPDATE SET day=excluded.day,status=excluded.status,occurrence=excluded.occurrence,data=excluded.data',
    [t.id, t.day, t.status, t.occurrence, jsonEncode(t.toMap())],
  );
  Future<void> event(Task t, String action) => customStatement(
    'INSERT INTO history(id,task_id,at,data) VALUES (?,?,?,?)',
    [
      uuid.v4(),
      t.id,
      timestamp,
      jsonEncode({'action': action, 'task': t.toMap()}),
    ],
  );
}

/// Runs on Drift's database isolate before any migrations or application queries.
void configureDayLoopConnection(CommonDatabase database) {
  database.execute('PRAGMA busy_timeout=10000');
  final mode = database.select('PRAGMA journal_mode').single.values.single;
  if (mode.toString().toLowerCase() != 'wal') {
    database.execute('PRAGMA journal_mode=WAL');
  }
  database.execute('PRAGMA foreign_keys=ON');
}
