import 'package:flutter_test/flutter_test.dart';
import 'package:day_loop/shared/models/models.dart';
import 'package:day_loop/core/utilities/analytics.dart';

Task task(
  String id,
  String date, {
  String status = 'pending',
  String priority = 'Medium',
  Map<String, dynamic>? checklist,
}) => Task(
  id: id,
  title: id,
  day: date,
  status: status,
  priority: priority,
  checklist: checklist,
);
void main() {
  group('One shared analytics denominator', () {
    test('cancelled and rescheduled are planned, never completed', () {
      final s = DaySummary('2026-01-01', [
        task('a', '2026-01-01', status: 'completed'),
        task('b', '2026-01-01', status: 'cancelled'),
        task('c', '2026-01-01', status: 'rescheduled'),
      ]);
      expect(s.planned, 3);
      expect(s.completed, 1);
      expect(s.rate, closeTo(1 / 3, .00001));
      expect(s.perfect, false);
    });
    test('zero planned tasks are not a perfect day', () {
      final s = DaySummary('2026-01-01', []);
      expect(s.perfect, false);
      expect(s.rate, 0);
      expect(s.weighted, 0);
    });
    test('checklist items never inflate task counts', () {
      final s = DaySummary('2026-01-01', [
        task(
          'a',
          '2026-01-01',
          checklist: {
            'items': List.generate(50, (i) => {'title': '$i', 'done': true}),
          },
        ),
      ]);
      expect(s.planned, 1);
      expect(s.completed, 0);
    });
    test('priority weights are 5, 3 and 1', () {
      final s = DaySummary('2026-01-01', [
        task('h', '2026-01-01', status: 'completed', priority: 'High'),
        task('m', '2026-01-01'),
        task('l', '2026-01-01', priority: 'Low'),
      ]);
      expect(s.weighted, closeTo(5 / 9, .00001));
    });
    test('skipped, inactive and zero-task days pause a streak', () {
      final a = Analytics(
        [
          task('a', '2026-01-01', status: 'completed'),
          task('b', '2026-01-02'),
          task('c', '2026-01-04', status: 'completed'),
        ],
        [
          {'id': '2026-01-02', 'skipped': true},
          {'id': '2026-01-03'},
        ],
        AppSettings(),
      );
      expect(a.currentStreak, 2);
      expect(a.longestStreak, 2);
    });
    test('a missed active day breaks a streak', () {
      final a = Analytics(
        [
          task('a', '2026-01-01', status: 'completed'),
          task('b', '2026-01-02'),
          task('c', '2026-01-03', status: 'completed'),
        ],
        [],
        AppSettings(),
      );
      expect(a.currentStreak, 1);
      expect(a.longestStreak, 1);
    });
    test('completion timestamp and planned date round-trip independently', () {
      final t = task(
        'a',
        '2026-01-01',
      ).copy({'completed': '2026-01-03T05:00:00Z', 'status': 'completed'});
      final read = Task.fromMap(t.toMap());
      expect(read.day, '2026-01-01');
      expect(read.completed, '2026-01-03T05:00:00Z');
    });
  });
  group('Recurrence rules', () {
    final start = DateTime(2026, 1, 31);
    test('monthly clamps to last valid day', () {
      expect(
        recurrenceMatches(DateTime(2026, 2, 28), start, {'kind': 'Monthly'}),
        true,
      );
      expect(
        recurrenceMatches(DateTime(2026, 2, 27), start, {'kind': 'Monthly'}),
        false,
      );
    });
    test('selected weekdays use ISO weekdays', () {
      expect(
        recurrenceMatches(DateTime(2026, 2, 2), start, {
          'kind': 'Selected weekdays',
          'weekdays': [1, 3],
        }),
        true,
      );
      expect(
        recurrenceMatches(DateTime(2026, 2, 3), start, {
          'kind': 'Selected weekdays',
          'weekdays': [1, 3],
        }),
        false,
      );
    });
    test('custom day interval is anchored to original date', () {
      expect(
        recurrenceMatches(DateTime(2026, 2, 2), start, {
          'kind': 'Custom',
          'interval': 2,
        }),
        true,
      );
      expect(
        recurrenceMatches(DateTime(2026, 2, 1), start, {
          'kind': 'Custom',
          'interval': 2,
        }),
        false,
      );
    });
    test('dates before template start are excluded', () {
      expect(
        recurrenceMatches(DateTime(2026, 1, 30), start, {'kind': 'Daily'}),
        false,
      );
    });
  });
}
