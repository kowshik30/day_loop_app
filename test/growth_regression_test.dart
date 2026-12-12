import 'dart:convert';
import 'dart:typed_data';

import 'package:day_loop/core/backup/encrypted_backup.dart';
import 'package:day_loop/core/database/database.dart';
import 'package:day_loop/core/database/growth_repository.dart';
import 'package:day_loop/core/sync/sheet_projection.dart';
import 'package:day_loop/core/sync/sheets_sync.dart';
import 'package:day_loop/shared/models/models.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('v1 migration preserves tasks and queues existing records', () async {
    final original = Task(id: 'old', title: 'Keep me', day: '2026-12-07');
    final db = DayLoopDatabase.executor(
      NativeDatabase.memory(
        setup: (raw) {
          for (final sql in DayLoopDatabase.schema) {
            raw.execute(sql);
          }
          raw.execute(
            'INSERT INTO tasks(id,day,status,data) VALUES (?,?,?,?)',
            [
              original.id,
              original.day,
              original.status,
              jsonEncode(original.toMap()),
            ],
          );
          raw.userVersion = 1;
        },
      ),
    );
    addTearDown(db.close);
    expect((await db.objects('tasks')).single['title'], 'Keep me');
    expect(await db.objects('inbox'), isEmpty);
    expect((await db.objects('preferences')).single['uuid'], isNotEmpty);
    final changes = await db.customSelect('SELECT * FROM sync_outbox').get();
    expect(changes.any((r) => r.read<String>('entity_id') == 'old'), isTrue);
  });

  test(
    'outbox captures direct native-style SQL and rolls back atomically',
    () async {
      final app = await memoryApp();
      addTearDown(app.db.close);
      final before = await app.db.outboxRevision();
      await expectLater(
        app.db.transaction(() async {
          await app.db.customStatement(
            'INSERT INTO inbox(id,data) VALUES (?,?)',
            [
              'rolled-back',
              jsonEncode({'title': 'No phantom upload'}),
            ],
          );
          throw StateError('rollback');
        }),
        throwsStateError,
      );
      expect(await app.db.objects('inbox'), isEmpty);
      expect(await app.db.outboxRevision(), before);
      await app.db.customStatement('INSERT INTO inbox(id,data) VALUES (?,?)', [
        'native',
        jsonEncode({'title': 'From background'}),
      ]);
      expect(await app.db.outboxRevision(), greaterThan(before));
      await app.db.remove('inbox', 'native');
      final last = await app.db
          .customSelect(
            'SELECT operation FROM sync_outbox ORDER BY seq DESC LIMIT 1',
          )
          .getSingle();
      expect(last.read<String>('operation'), 'delete');
    },
  );

  test(
    'inbox stays outside planned counts until converted to a task',
    () async {
      final app = await memoryApp();
      addTearDown(app.db.close);
      await app.repository.capture('A thought');
      expect(app.summary(todayKey).planned, 0);
      final capture = app.inbox.single;
      await app.repository.saveTask(
        Task(
          id: 'planned',
          title: 'A thought',
          day: todayKey,
          inboxId: capture['id'],
        ),
      );
      expect(app.summary(todayKey).planned, 1);
      expect(app.inbox.single['convertedTaskId'], 'planned');
    },
  );

  test('templates cap Top 3 and create independent task snapshots', () async {
    final app = await memoryApp();
    addTearDown(app.db.close);
    await app.repository.saveTask(
      Task(id: 'existing', title: 'Existing', day: todayKey, top: true),
    );
    final seed = Task(
      id: 'seed',
      title: 'Practice',
      day: todayKey,
      top: true,
      estimatedMinutes: 25,
      checklist: {
        'title': 'Practice list',
        'items': [
          {'id': 'item', 'title': 'Step', 'done': true},
        ],
      },
    );
    await app.repository.saveDayTemplate('Study', [seed, seed, seed]);
    await app.repository.applyDayTemplate(app.templates.single, todayKey);
    expect(app.tasks.where((t) => t.top).length, 3);
    expect(app.tasks.map((t) => t.id).toSet().length, 4);
    final copies = app.tasks.where((t) => t.title == 'Practice').toList();
    expect(copies.every((t) => t.estimatedMinutes == 25), isTrue);
    expect(copies.first.checklist!['items'][0]['done'], isFalse);
    await app.repository.status(copies.first, 'completed');
    expect(app.tasks.where((t) => t.status == 'completed').length, 1);
    expect(
      app.templates.single['tasks'][0]['checklist']['items'][0]['done'],
      isTrue,
    );
  });

  test(
    'goal progress follows reopening and cross-week moves clear links',
    () async {
      final app = await memoryApp();
      addTearDown(app.db.close);
      await app.repository.saveGoal('Read', 3, '2026-12-07', id: 'g');
      await app.repository.saveTask(
        Task(id: 'read', title: 'Read', day: '2026-12-08', goalId: 'g'),
      );
      await app.repository.status(app.tasks.single, 'completed');
      expect(goalProgress(app.goals.single, app.tasks), 1);
      await app.repository.status(app.tasks.single, 'pending');
      expect(goalProgress(app.goals.single, app.tasks), 0);
      await app.repository.move(app.tasks.single, '2026-12-14');
      expect(app.tasks.singleWhere((t) => t.source == 'read').goalId, isNull);
    },
  );

  test(
    'weekly review and selected carry-forward share one transaction',
    () async {
      final app = await memoryApp();
      addTearDown(app.db.close);
      await app.repository.saveTask(
        Task(id: 'keep', title: 'Carry', day: '2026-12-08'),
      );
      await expectLater(
        app.repository.completeWeeklyReview(
          '2026-12-07',
          {'priorities': <String>[]},
          {'keep', 'missing'},
        ),
        throwsStateError,
      );
      expect(app.tasks.single.status, 'pending');
      expect(app.weeklyReviews, isEmpty);
      await app.repository.completeWeeklyReview(
        '2026-12-07',
        {
          'priorities': ['Read'],
        },
        {'keep'},
      );
      expect(app.weeklyReviews.single['priorities'], ['Read']);
      expect(
        app.tasks.singleWhere((t) => t.source == 'keep').day,
        '2026-12-14',
      );
    },
  );

  test('projection excludes private text by default and retains user text literally', () {
    final input = <String, dynamic>{
      'settings': AppSettings().data,
      'tasks': [
        Task(
          id: 'literal',
          title: '=IMPORTXML("private")',
          day: '2026-12-07',
          notes: 'secret note',
          description: 'secret description',
        ).toMap(),
      ],
      'reflections': [
        {'id': '2026-12-07', 'well': 'secret reflection'},
      ],
      'weekly_reviews': [
        {
          'id': '2026-12-07',
          'wins': 'secret win',
          'priorities': ['secret priority'],
        },
      ],
      'generated': '2026-12-11T00:00:00Z',
      'revision': 3,
      'dataset': 'dataset',
    };
    final sheets = buildSheetProjection(input);
    final text = sheets.values
        .expand((rows) => rows.expand((cells) => cells))
        .whereType<String>()
        .join('|');
    expect(text, isNot(contains('secret')));
    expect(sheets['Tasks']![1][2], isA<String>());
    expect(sheets['Tasks']![1][2], startsWith('='));
    expect(
      sheets['Dashboard']!.expand((r) => r).whereType<SheetFormula>(),
      isNotEmpty,
    );
    final enabled = buildSheetProjection({
      ...input,
      'includeNotes': true,
      'includeReflections': true,
    });
    expect(enabled['Tasks']![1], contains('secret note'));
    expect(enabled['Reflections']!.length, 2);
    expect(
      affectedSheets({'tasks', 'focus_sessions'}),
      containsAll(['Tasks', 'Goals', 'Daily History', 'Focus Sessions']),
    );
    expect(sheetColumn(52), 'AZ');
  });

  test(
    'encrypted backup rejects wrong passwords and modified ciphertext',
    () async {
      final bytes = await encryptBackup({
        'plain': Uint8List.fromList(utf8.encode('private backup')),
        'password': 'a long backup password',
      });
      final envelope = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
      expect(
        await decryptBackup({
          'envelope': envelope,
          'password': 'a long backup password',
        }),
        'private backup',
      );
      await expectLater(
        decryptBackup({'envelope': envelope, 'password': 'wrong password'}),
        throwsFormatException,
      );
      final cipher = base64Decode(envelope['ciphertext'] as String);
      cipher[0] ^= 1;
      await expectLater(
        decryptBackup({
          'envelope': {...envelope, 'ciphertext': base64Encode(cipher)},
          'password': 'a long backup password',
        }),
        throwsFormatException,
      );
    },
  );
}
