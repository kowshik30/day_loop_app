import '../../shared/models/models.dart';
import '../utilities/analytics.dart';

class SheetFormula {
  SheetFormula(this.value);
  final String value;
}

Map<String, List<List<dynamic>>> buildSheetProjection(
  Map<String, dynamic> snapshot,
) {
  List<Map<String, dynamic>> data(String table) =>
      (snapshot[table] as List? ?? []).cast<Map<String, dynamic>>();
  final notes = snapshot['includeNotes'] == true,
      reflections = snapshot['includeReflections'] == true;
  final tasks = data('tasks').map(Task.fromMap).toList()
    ..sort((a, b) => a.day.compareTo(b.day));
  final settings = AppSettings(Map<String, dynamic>.from(snapshot['settings']));
  final days = data('days'), a = Analytics(tasks, days, settings);
  final capacities = {
    for (final r in data('daily_capacity')) r['id']: r['minutes'],
  };
  final keys = {
    ...tasks.map((t) => t.day),
    ...days.map((d) => d['id'] as String),
    ...capacities.keys.cast<String>(),
    ...data('focus_sessions').map((s) => s['day'] as String),
  }.toList()..sort();
  DateTime date(String value) => DateTime.parse(value);
  final tables = <String, List<List<dynamic>>>{
    'Tasks': [
      [
        'ID',
        'Planned date',
        'Task',
        'Priority',
        'Category',
        'Status',
        'Top 3',
        'Estimate (min)',
        'Goal ID',
        'Created (UTC)',
        'Completed (UTC)',
        'Rescheduled date',
        'Recurring ID',
        'Source task ID',
        'Smart List',
        'Deleted',
        if (notes) 'Description',
        if (notes) 'Private notes',
      ],
      ...tasks.map(
        (t) => [
          t.id,
          date(t.day),
          t.title,
          t.priority,
          t.category,
          t.status,
          t.top,
          t.estimatedMinutes ?? '',
          t.goalId ?? '',
          t.created,
          t.completed ?? '',
          t.movedTo == null ? '' : date(t.movedTo!),
          t.recurrenceId ?? '',
          t.source ?? '',
          t.checklist?['title'] ?? '',
          t.deleted,
          if (notes) t.description,
          if (notes) t.notes,
        ],
      ),
    ],
    'Inbox': [
      [
        'ID',
        'Capture',
        'Created (UTC)',
        'Archived',
        'Converted task ID',
        if (notes) 'Notes',
      ],
      ...data('inbox').map(
        (r) => [
          r['id'],
          r['title'],
          r['created'],
          r['archived'] == true,
          r['convertedTaskId'] ?? '',
          if (notes) r['notes'] ?? '',
        ],
      ),
    ],
    'Daily History': [
      [
        'ID',
        'Date',
        'Planned',
        'Completed',
        'Pending',
        'Cancelled',
        'Rescheduled',
        'Completion %',
        'Weighted %',
        'Status',
        'Planned points',
        'Completed points',
        'Capacity (min)',
        'Estimated pending (min)',
        'Unknown estimates',
        'Focus minutes',
      ],
      ...keys.map((key) {
        final ts = tasks.where((t) => t.day == key).toList(),
            record = days.where((d) => d['id'] == key).firstOrNull;
        final s = DaySummary(
          key,
          ts,
          skipped: record?['skipped'] == true,
          active: record?['active'] as bool? ?? settings.active(date(key)),
        );
        return [
          key,
          date(key),
          s.planned,
          s.completed,
          s.pending,
          s.cancelled,
          s.rescheduled,
          s.rate,
          s.weighted,
          s.status,
          ts.fold<int>(0, (n, t) => n + priorityPoints(t.priority)),
          ts
              .where((t) => t.status == 'completed')
              .fold<int>(0, (n, t) => n + priorityPoints(t.priority)),
          capacities[key] ?? '',
          ts
              .where((t) => t.pending)
              .fold<int>(0, (n, t) => n + (t.estimatedMinutes ?? 0)),
          ts.where((t) => t.pending && t.estimatedMinutes == null).length,
          data('focus_sessions')
                  .where((s) => s['day'] == key)
                  .fold<int>(
                    0,
                    (n, s) => n + (s['focusedSeconds'] as int? ?? 0),
                  ) /
              60,
        ];
      }),
    ],
    'Goals': [
      [
        'ID',
        'Goal',
        'Week starting',
        'Target tasks',
        'Completed',
        'Progress %',
      ],
      ...data('weekly_goals').map(
        (g) => [
          g['id'],
          g['title'],
          date(g['week']),
          g['target'],
          goalProgress(g, tasks),
          goalProgress(g, tasks) / (g['target'] as int),
        ],
      ),
    ],
    'Focus Sessions': [
      [
        'ID',
        'Task ID',
        'Session',
        'Date',
        'Phase',
        'Target minutes',
        'Focused minutes',
        'Status',
        'Started (UTC)',
        'Ended (UTC)',
      ],
      ...data('focus_sessions').map(
        (s) => [
          s['id'],
          s['taskId'] ?? '',
          s['title'],
          date(s['day']),
          s['phase'],
          (s['targetSeconds'] as int) / 60,
          (s['focusedSeconds'] as int) / 60,
          s['status'],
          s['startedAt'],
          s['endedAt'] ?? '',
        ],
      ),
    ],
    'Day Templates': [
      [
        'ID',
        'Template ID',
        'Template',
        'Task',
        'Priority',
        'Category',
        'Estimate (min)',
        'Subtasks',
        if (notes) 'Notes',
      ],
      ...data('day_templates').expand(
        (t) => (t['tasks'] as List).map(
          (r) => [
            '${t['id']}:${r['id']}',
            t['id'],
            t['title'],
            r['title'],
            r['priority'],
            r['category'],
            r['estimatedMinutes'] ?? '',
            (r['subtasks'] as List? ?? []).map((s) => s['title']).join('\n'),
            if (notes) r['notes'] ?? '',
          ],
        ),
      ),
    ],
    'Smart Lists': [
      ['ID', 'List', 'Archived', 'Pinned', 'Template', 'Icon', 'Color'],
      ...data('lists').map(
        (r) => [
          r['id'],
          r['title'],
          r['archived'] == true,
          r['pinned'] == true,
          r['template'] == true,
          r['icon'] ?? '',
          r['color'] ?? '',
        ],
      ),
    ],
    'List Items': [
      [
        'ID',
        'List ID',
        'List',
        'Item',
        'Quantity',
        'Unit',
        'Category',
        'Completed',
        'Available',
        'Archived',
        if (notes) 'Notes',
      ],
      ...data('lists').expand(
        (l) => (l['items'] as List? ?? []).map(
          (i) => [
            '${l['id']}:${i['id']}',
            l['id'],
            l['title'],
            i['title'],
            num.tryParse(i['quantity']?.toString() ?? '') ??
                i['quantity'] ??
                '',
            i['unit'] ?? '',
            i['category'] ?? '',
            i['done'] == true,
            i['available'] != false,
            i['archived'] == true,
            if (notes) i['notes'] ?? '',
          ],
        ),
      ),
    ],
    'Task History': [
      [
        'ID',
        'Task ID',
        'Event (UTC)',
        'Action',
        'Planned date',
        'Task',
        'Status',
        if (notes) 'Notes',
      ],
      ...data('history').map((h) {
        final t = Map<String, dynamic>.from(h['task']);
        return [
          h['id'],
          t['id'],
          h['_eventAt'] ?? t['updated'] ?? '',
          h['action'],
          date(t['day']),
          t['title'],
          t['status'],
          if (notes) t['notes'] ?? '',
        ];
      }),
    ],
    'Checklist History': [
      [
        'ID',
        'Snapshot ID',
        'Task',
        'Activity date',
        'List',
        'Item',
        'Quantity',
        'Unit',
        'Completed',
        'Available',
        if (notes) 'Notes',
      ],
      ...data('checklist_snapshots').expand(
        (s) => ((s['list'] as Map)['items'] as List? ?? []).map(
          (i) => [
            '${s['id']}:${i['id']}',
            s['id'],
            s['task'],
            date(s['day']),
            s['list']['title'],
            i['title'],
            i['quantity'] ?? '',
            i['unit'] ?? '',
            i['done'] == true,
            i['available'] != false,
            if (notes) i['notes'] ?? '',
          ],
        ),
      ),
    ],
    'Categories': [
      ['ID', 'Category'],
      ...data('categories').map((r) => [r['id'], r['name']]),
    ],
    'Recurrence': [
      [
        'ID',
        'Task',
        'Start',
        'Rule',
        'Interval (days)',
        'Weekdays',
        'End',
        'Paused',
      ],
      ...data('recurrence').map(
        (r) => [
          r['id'],
          r['task']['title'],
          date(r['start']),
          r['rule']['kind'],
          r['rule']['interval'] ?? '',
          (r['rule']['weekdays'] as List? ?? []).join(','),
          r['rule']['end'] ?? '',
          r['paused'] == true,
        ],
      ),
    ],
    'Achievements': [
      ['ID', 'Achievement', 'Earned (UTC)'],
      ...data('achievements').map((r) => [r['id'], r['name'], r['at']]),
    ],
    'Weekly Reviews': [
      [
        'ID',
        'Week starting',
        'Completed tasks',
        'Focus minutes',
        if (reflections) 'Wins',
        if (reflections) 'Learnings',
        if (reflections) 'Next priorities',
      ],
      ...data('weekly_reviews').map(
        (r) => [
          r['id'],
          date(r['id']),
          r['completed'] ?? 0,
          r['focusMinutes'] ?? 0,
          if (reflections) r['wins'] ?? '',
          if (reflections) r['learned'] ?? '',
          if (reflections) (r['priorities'] as List? ?? []).join('\n'),
        ],
      ),
    ],
    'Reflections': [
      [
        'ID',
        'Date',
        'How was your day?',
        'What went well?',
        'What got in the way?',
        'Improve tomorrow',
        'Grateful for',
        'Reason',
      ],
      if (reflections)
        ...data('reflections').map(
          (r) => [
            r['id'],
            date(r['id']),
            r['mood'] ?? '',
            r['well'] ?? '',
            r['incomplete'] ?? '',
            r['improve'] ?? '',
            r['grateful'] ?? '',
            r['reason'] ?? '',
          ],
        ),
    ],
  };
  final week = weekStart(DateTime.now()),
      end = DateTime(week.year, week.month, week.day + 6);
  tables['Dashboard'] = [
    ['ID', 'DayLoop · Small steps. Better days.', 'Value'],
    ['week', 'Week starting', week],
    ['end', 'Week ending', end],
    [
      'planned',
      'Planned this week',
      SheetFormula(
        '=SUMIFS(\'Daily History\'!C2:C${tables['Daily History']!.length + 1},\'Daily History\'!B2:B${tables['Daily History']!.length + 1},">="&C2,\'Daily History\'!B2:B${tables['Daily History']!.length + 1},"<="&C3)',
      ),
    ],
    [
      'completed',
      'Completed this week',
      SheetFormula(
        '=SUMIFS(\'Daily History\'!D2:D${tables['Daily History']!.length + 1},\'Daily History\'!B2:B${tables['Daily History']!.length + 1},">="&C2,\'Daily History\'!B2:B${tables['Daily History']!.length + 1},"<="&C3)',
      ),
    ],
    ['rate', 'Completion rate', SheetFormula('=IF(C4=0,0,C5/C4)')],
    ['streak', 'Current streak', a.currentStreak],
    ['longest', 'Longest streak', a.longestStreak],
    ['sync', 'Last synchronized (UTC)', snapshot['generated']],
    [
      'policy',
      'Spreadsheet behavior',
      'One-way mirror. Make changes in DayLoop; app-managed cells may be replaced.',
    ],
    [
      'privacy',
      'Private data',
      'Notes: ${notes ? 'included' : 'excluded'} · Reflections: ${reflections ? 'included' : 'excluded'}',
    ],
  ];
  tables['_Sync'] = [
    ['ID', 'Value'],
    ['dataset', snapshot['dataset']],
    ['schema', 2],
    ['revision', snapshot['revision']],
    ['updated', snapshot['generated']],
  ];
  return {'Dashboard': tables.remove('Dashboard')!, ...tables};
}
