import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/growth_repository.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class GoalsScreen extends ConsumerStatefulWidget {
  const GoalsScreen({super.key});
  @override
  ConsumerState<GoalsScreen> createState() => _GoalsState();
}

class _GoalsState extends ConsumerState<GoalsScreen> {
  String week = dayKey(weekStart(DateTime.now()));
  Future<void> _edit({Map<String, dynamic>? goal}) async {
    final title = TextEditingController(text: goal?['title'] ?? '');
    final target = TextEditingController(text: '${goal?['target'] ?? 3}');
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(goal == null ? 'New weekly goal' : 'Edit goal'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: const InputDecoration(
                labelText: 'Goal',
                hintText: 'Exercise three times',
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: target,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Number of completed tasks',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => guard(c, () async {
              await ref
                  .read(appProvider)
                  .repository
                  .saveGoal(
                    title.text,
                    int.tryParse(target.text) ?? 0,
                    week,
                    id: goal?['id'],
                  );
              if (c.mounted) Navigator.pop(c);
            }),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final goals = app.goals.where((g) => g['week'] == week).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Weekly goals')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('New goal'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('Week of ${friendlyDate(week)}'),
            trailing: const Icon(Icons.date_range),
            onTap: () async {
              final date = await pickDay(context, initial: week);
              if (date != null) {
                setState(() => week = dayKey(weekStart(DateTime.parse(date))));
              }
            },
          ),
          const Text(
            'Link daily tasks to a goal in More options when adding or editing a task. Completed tasks planned within this week count once.',
          ),
          const SizedBox(height: 16),
          if (goals.isEmpty)
            const EmptyState(
              'Give your week a little direction',
              'Choose a manageable goal, then connect small daily steps.',
              icon: Icons.flag_outlined,
            ),
          ...goals.map((g) {
            final progress = goalProgress(g, app.tasks);
            final target = g['target'] as int;
            return Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            g['title'],
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        PopupMenuButton<String>(
                          onSelected: (v) => guard(context, () async {
                            if (v == 'edit' && context.mounted) {
                              await _edit(goal: g);
                            }
                            if (v == 'delete' &&
                                context.mounted &&
                                await confirm(
                                  context,
                                  'Remove this goal?',
                                  'Task history will be preserved.',
                                )) {
                              await app.run(
                                () => app.db.remove('weekly_goals', g['id']),
                              );
                            }
                          }),
                          itemBuilder: (_) => const [
                            PopupMenuItem(value: 'edit', child: Text('Edit')),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Remove'),
                            ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    LinearProgressIndicator(
                      value: (progress / target).clamp(0, 1),
                    ),
                    const SizedBox(height: 8),
                    Text('$progress of $target tasks completed'),
                    ...app.tasks
                        .where(
                          (t) => t.goalId == g['id'] && goalContains(g, t.day),
                        )
                        .map(
                          (t) => ListTile(
                            contentPadding: EdgeInsets.zero,
                            dense: true,
                            leading: Icon(
                              t.status == 'completed'
                                  ? Icons.check_circle_outline
                                  : Icons.radio_button_unchecked,
                              size: 20,
                            ),
                            title: Text(t.title),
                            subtitle: Text(
                              '${friendlyDate(t.day)} · ${t.status}',
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
