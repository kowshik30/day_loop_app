import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utilities/analytics.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class WeeklyReviewScreen extends ConsumerStatefulWidget {
  const WeeklyReviewScreen({super.key});
  @override
  ConsumerState<WeeklyReviewScreen> createState() => _ReviewState();
}

class _ReviewState extends ConsumerState<WeeklyReviewScreen> {
  String week = dayKey(weekStart(DateTime.now()));
  final wins = TextEditingController(),
      learned = TextEditingController(),
      next = TextEditingController();
  final selected = <String>{};
  bool saving = false;
  @override
  void initState() {
    super.initState();
    _load();
  }

  void _load() {
    final old =
        ref
            .read(appProvider)
            .weeklyReviews
            .where((r) => r['id'] == week)
            .firstOrNull ??
        {};
    wins.text = old['wins'] ?? '';
    learned.text = old['learned'] ?? '';
    next.text = (old['priorities'] as List? ?? []).join('\n');
    selected.clear();
  }

  @override
  void dispose() {
    wins.dispose();
    learned.dispose();
    next.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final from = DateTime.parse(week),
        to = DateTime(from.year, from.month, from.day + 6);
    final analytics = Analytics(app.tasks, app.days, app.settings);
    final tasks = analytics.range(from, to);
    final pending = tasks.where((t) => t.pending && !t.deleted).toList();
    final seconds = app.focusSessions
        .where(
          (s) =>
              (s['day'] as String).compareTo(week) >= 0 &&
              (s['day'] as String).compareTo(dayKey(to)) <= 0,
        )
        .fold<int>(0, (n, s) => n + (s['focusedSeconds'] as int? ?? 0));
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly review')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Week of ${friendlyDate(week)}'),
            trailing: const Icon(Icons.date_range),
            onTap: saving
                ? null
                : () async {
                    final date = await pickDay(context, initial: week);
                    if (date != null) {
                      setState(() {
                        week = dayKey(weekStart(DateTime.parse(date)));
                        _load();
                      });
                    }
                  },
          ),
          Row(
            children: [
              Metric(
                'Completed',
                '${tasks.where((t) => t.status == 'completed').length}',
              ),
              Metric('Completion', '${(analytics.rate(tasks) * 100).round()}%'),
              Metric('Focus', '${seconds ~/ 60} min'),
            ],
          ),
          ...app.goals
              .where((g) => g['week'] == week)
              .map(
                (g) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(g['title']),
                  trailing: Text(
                    '${goalProgress(g, app.tasks)}/${g['target']}',
                  ),
                ),
              ),
          const SectionTitle('A moment to look back'),
          TextField(
            controller: wins,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'What went well?'),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: learned,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'What would you change?',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: next,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Next week’s priorities',
              hintText: 'Up to three, one per line',
            ),
          ),
          const SectionTitle('Unfinished steps'),
          const Text(
            'Select only the tasks you want to move to next Monday. Unselected tasks keep their original outcome.',
          ),
          ...pending.map(
            (t) => CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(t.title),
              subtitle: Text(t.day),
              value: selected.contains(t.id),
              onChanged: saving
                  ? null
                  : (v) => setState(
                      () => v! ? selected.add(t.id) : selected.remove(t.id),
                    ),
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: saving
                ? null
                : () => guard(context, () async {
                    final priorities = next.text
                        .split('\n')
                        .map((s) => s.trim())
                        .where((s) => s.isNotEmpty)
                        .toList();
                    if (priorities.length > 3) {
                      throw StateError('Choose up to three priorities.');
                    }
                    if (selected.isNotEmpty &&
                        !await confirm(
                          context,
                          'Move ${selected.length} tasks?',
                          'Selected tasks will be rescheduled to ${friendlyDate(dayKey(DateTime(from.year, from.month, from.day + 7)))}. Source history is preserved.',
                        )) {
                      return;
                    }
                    setState(() => saving = true);
                    try {
                      await app.repository.completeWeeklyReview(week, {
                        'wins': wins.text.trim(),
                        'learned': learned.text.trim(),
                        'priorities': priorities,
                        'completed': tasks
                            .where((t) => t.status == 'completed')
                            .length,
                        'focusMinutes': seconds ~/ 60,
                      }, selected);
                      if (context.mounted) Navigator.pop(context);
                    } finally {
                      if (mounted) setState(() => saving = false);
                    }
                  }),
            child: Text(saving ? 'Saving…' : 'Save weekly review'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
