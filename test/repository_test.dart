import 'package:flutter_test/flutter_test.dart';
import 'package:day_loop/shared/models/models.dart';
import 'package:day_loop/shared/providers/app_state.dart';

import 'support.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late AppState app;
  setUp(() async {
    app = await memoryApp();
  });
  tearDown(() async {
    await app.db.close();
    app.dispose();
  });
  test(
    'carry-forward retains source history and never counts completion',
    () async {
      final t = Task(id: 'a', title: 'Read', day: '2026-01-01');
      await app.repository.saveTask(t);
      await app.repository.move(t, '2026-01-02');
      expect(app.tasks.length, 2);
      expect(app.tasks.firstWhere((e) => e.id == 'a').status, 'rescheduled');
      expect(app.tasks.firstWhere((e) => e.id != 'a').source, 'a');
      expect(app.tasks.where((t) => t.status == 'completed'), isEmpty);
      expect((await app.db.rows('history')).length, 3);
    },
  );
  test(
    'recurrence generation is idempotent and instances independent',
    () async {
      final t = Task(
        id: 'a',
        title: 'Read',
        day: dayKey(DateTime.now().subtract(const Duration(days: 2))),
      );
      await app.repository.saveTask(t);
      await app.repository.saveRecurrence(t, {'kind': 'Daily'});
      await app.repository.maintenance();
      await app.repository.maintenance();
      expect(app.tasks.length, 3);
      await app.repository.status(app.tasks.first, 'completed');
      expect(app.tasks.where((t) => t.status == 'completed').length, 1);
    },
  );
  test('list changes cannot rewrite completed task snapshot', () async {
    await app.repository.saveList({
      'id': 'list',
      'title': 'Shop',
      'items': [
        {'id': 'i', 'title': 'Milk', 'done': false},
      ],
    });
    final t = Task(
      id: 'a',
      title: 'Shop',
      day: todayKey,
      checklist: {
        'sourceId': 'list',
        'title': 'Shop',
        'items': [
          {'id': 'i', 'title': 'Milk', 'done': true},
        ],
      },
    );
    await app.repository.saveTask(t);
    await app.repository.status(t, 'completed');
    await app.repository.saveList({
      'id': 'list',
      'title': 'Renamed',
      'items': [],
    });
    expect(app.tasks.single.checklist!['title'], 'Shop');
    expect(
      (await app.db.objects('checklist_snapshots'))
          .single['list']['items']
          .length,
      1,
    );
  });
  test('soft delete keeps original planned denominator', () async {
    final t = Task(id: 'a', title: 'Read', day: todayKey);
    await app.repository.saveTask(t);
    await app.repository.deleteTask(t);
    expect(app.summary(todayKey).planned, 1);
    expect(app.summary(todayKey).completed, 0);
    expect(app.tasks.single.deleted, true);
  });
  test('Top 3 is independent and bounded', () async {
    for (var i = 0; i < 3; i++) {
      await app.repository.saveTask(
        Task(id: '$i', title: '$i', day: todayKey, top: true, priority: 'Low'),
      );
    }
    await expectLater(
      app.repository.saveTask(
        Task(id: '4', title: '4', day: todayKey, top: true),
      ),
      throwsStateError,
    );
    expect(app.tasks.length, 3);
  });
  test('reopening keeps completion event in history', () async {
    final t = Task(id: 'a', title: 'Read', day: todayKey);
    await app.repository.saveTask(t);
    await app.repository.status(t, 'completed');
    await app.repository.status(app.tasks.single, 'pending');
    expect(app.tasks.single.completed, null);
    expect((await app.db.rows('history')).length, 3);
  });
  test('reflection and closure are saved together without changing unfinished outcomes', () async {
    await app.repository.saveTask(
      Task(id: 'unfinished', title: 'Read', day: todayKey),
    );
    await app.repository.saveReflection(todayKey, {
      'well': 'I made time to pause.',
    }, closeDay: true);
    expect(app.reflections.single['well'], 'I made time to pause.');
    expect(
      app.days.firstWhere((d) => d['id'] == todayKey)['closedAt'],
      isNotNull,
    );
    expect(app.tasks.single.status, 'pending');
  });
  test('a blank reflection never creates history or closes the day', () async {
    await expectLater(
      app.repository.saveReflection(todayKey, {
        'mood': '  ',
        'reason': 'Other',
      }, closeDay: true),
      throwsStateError,
    );
    expect(app.reflections, isEmpty);
    expect(
      app.days.where((d) => d['id'] == todayKey).firstOrNull?['closedAt'],
      isNull,
    );
  });
}
