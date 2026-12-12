import '../../shared/models/models.dart';
import 'repository.dart';

extension GrowthRepository on Repository {
  Future<void> capture(String title, {String notes = ''}) => app.run(() async {
    if (title.trim().isEmpty) throw StateError('Give this capture a title.');
    await app.db.put('inbox', uuid.v4(), {
      'title': title.trim(),
      'notes': notes.trim(),
      'created': timestamp,
      'updated': timestamp,
      'archived': false,
    });
  });
  Future<void> archiveCapture(Map<String, dynamic> item, bool archived) =>
      app.run(
        () => app.db.put('inbox', item['id'], {
          ...item,
          'archived': archived,
          'updated': timestamp,
        }),
      );
  Future<void> saveDayTemplate(String title, List<Task> tasks, {String? id}) =>
      app.run(() async {
        if (title.trim().isEmpty || tasks.isEmpty) {
          throw StateError('Choose a template name and at least one task.');
        }
        await app.db.put('day_templates', id ?? uuid.v4(), {
          'title': title.trim(),
          'tasks': tasks.map((t) => t.toMap()).toList(),
          'updated': timestamp,
        });
      });
  Future<void> applyDayTemplate(Map<String, dynamic> template, String date) =>
      app.run(
        () => app.db.transaction(() async {
          var remaining =
              3 - app.forDay(date).where((t) => t.top && !t.deleted).length;
          for (final seed in template['tasks'] as List) {
            final task = Task.fromMap(Map<String, dynamic>.from(seed));
            final top = task.top && remaining > 0;
            if (top) remaining--;
            final list = task.checklist == null
                ? null
                : {
                    ...task.checklist!,
                    'items': (task.checklist!['items'] as List? ?? [])
                        .map(
                          (i) => {
                            ...Map<String, dynamic>.from(i),
                            'done': false,
                            'available': true,
                            'archived': false,
                          },
                        )
                        .toList(),
                  };
            final next = task.copy({
              'id': uuid.v4(),
              'day': date,
              'status': 'pending',
              'completed': null,
              'deleted': false,
              'top': top,
              'source': null,
              'inboxId': null,
              'goalId': null,
              'recurrenceId': null,
              'occurrence': null,
              'movedTo': null,
              'created': timestamp,
              'updated': timestamp,
              'checklist': list,
              'subtasks': task.subtasks
                  .map((s) => {...s, 'done': false})
                  .toList(),
            });
            await app.db.writeTask(next);
            await app.db.event(next, 'template_applied');
          }
        }),
      );
  Future<void> saveGoal(String title, int target, String week, {String? id}) =>
      app.run(() async {
        if (title.trim().isEmpty || target < 1 || target > 10000) {
          throw StateError(
            'Enter a title and a target from 1 to 10,000 tasks.',
          );
        }
        await app.db.put('weekly_goals', id ?? uuid.v4(), {
          'title': title.trim(),
          'target': target,
          'week': dayKey(weekStart(DateTime.parse(week))),
          'updated': timestamp,
        });
      });
  Future<void> setCapacity(String date, int? minutes) => app.run(() async {
    if (minutes == null) {
      await app.db.remove('daily_capacity', date);
      return;
    }
    if (minutes < 1 || minutes > 1440) {
      throw StateError('Available time must be 1–1440 minutes.');
    }
    await app.db.put('daily_capacity', date, {
      'minutes': minutes,
      'updated': timestamp,
    });
  });
  Future<void> saveWeeklyReview(String week, Map<String, dynamic> review) =>
      app.run(
        () => app.db.put('weekly_reviews', week, {
          ...review,
          'updated': timestamp,
        }),
      );
}
