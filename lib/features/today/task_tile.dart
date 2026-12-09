import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../smart_lists/focus_screen.dart';
import 'task_editor.dart';

class TaskTile extends ConsumerWidget {
  const TaskTile(this.task, {super.key, this.historical = false});
  final Task task;
  final bool historical;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return Card(
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 6,
            ),
            leading: Checkbox(
              value: task.status == 'completed',
              onChanged: task.pending || task.status == 'completed'
                  ? (v) => guard(context, () async {
                      await app.repository.status(
                        task,
                        v! ? 'completed' : 'pending',
                      );
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              v
                                  ? 'A small win. Well done.'
                                  : 'Intention reopened',
                            ),
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () => guard(
                                context,
                                () => app.repository.restoreTask(task),
                              ),
                            ),
                          ),
                        );
                      }
                    })
                  : null,
            ),
            title: Text(
              task.title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                decoration: task.status == 'completed'
                    ? TextDecoration.lineThrough
                    : null,
              ),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    '● ${task.priority}',
                    style: TextStyle(
                      color: priorityColor(task.priority),
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(task.category, style: const TextStyle(fontSize: 12)),
                  if (task.deleted)
                    const Text(
                      'Deleted · history preserved',
                      style: TextStyle(fontSize: 12),
                    ),
                  if (task.top)
                    const Text('★ Top 3', style: TextStyle(fontSize: 12)),
                  if (task.status != 'pending')
                    Text(task.status, style: const TextStyle(fontSize: 12)),
                  if (task.recurrenceId != null)
                    const Icon(Icons.repeat, size: 14),
                ],
              ),
            ),
            trailing: PopupMenuButton<String>(
              tooltip: 'Task actions',
              onSelected: (action) => guard(context, () async {
                switch (action) {
                  case 'edit':
                    await editTask(context, task: task);
                  case 'top':
                    await app.repository.saveTask(
                      task.copy({'top': !task.top}),
                      editing: true,
                    );
                  case 'complete':
                    await app.repository.status(
                      task,
                      task.status == 'completed' ? 'pending' : 'completed',
                    );
                  case 'cancel':
                    await app.repository.status(task, 'cancelled');
                  case 'reopen':
                    await app.repository.status(task, 'pending');
                  case 'duplicate':
                    final d = await pickDay(context);
                    if (d != null) {
                      await app.repository.duplicate(task, d);
                    }
                  case 'move':
                    final d = await pickDay(
                      context,
                      initial: dayKey(
                        DateTime.now().add(const Duration(days: 1)),
                      ),
                    );
                    if (d != null) {
                      await app.repository.move(task, d);
                    }
                  case 'tomorrow':
                    await app.repository.move(
                      task,
                      dayKey(DateTime.now().add(const Duration(days: 1))),
                    );
                  case 'delete':
                    if (await confirm(
                      context,
                      'Delete task?',
                      'The task is hidden, while its planned history and actual outcome are preserved.',
                    )) {
                      await app.repository.deleteTask(task);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: const Text(
                              'Task removed; history retained',
                            ),
                            action: SnackBarAction(
                              label: 'Undo',
                              onPressed: () => guard(
                                context,
                                () => app.repository.restoreTask(task),
                              ),
                            ),
                          ),
                        );
                      }
                    }
                }
              }),
              itemBuilder: (_) => [
                if (task.pending) ...[
                  const PopupMenuItem(value: 'edit', child: Text('Edit task')),
                  PopupMenuItem(
                    value: 'top',
                    child: Text(
                      task.top ? 'Remove from Top 3' : 'Make a Top 3 priority',
                    ),
                  ),
                  const PopupMenuItem(
                    value: 'move',
                    child: Text('Reschedule…'),
                  ),
                  const PopupMenuItem(
                    value: 'tomorrow',
                    child: Text('Move to tomorrow'),
                  ),
                  const PopupMenuItem(
                    value: 'cancel',
                    child: Text('Cancel task'),
                  ),
                ],
                if (task.status == 'completed')
                  const PopupMenuItem(
                    value: 'complete',
                    child: Text('Reopen task'),
                  ),
                if (task.status == 'cancelled')
                  const PopupMenuItem(
                    value: 'reopen',
                    child: Text('Reopen task'),
                  ),
                const PopupMenuItem(
                  value: 'duplicate',
                  child: Text('Recreate on another day'),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete task'),
                ),
              ],
            ),
          ),
          if (task.description.isNotEmpty ||
              task.notes.isNotEmpty ||
              task.completed != null ||
              task.movedTo != null ||
              task.subtasks.isNotEmpty ||
              task.checklist != null)
            ExpansionTile(
              title: const Text('Details', style: TextStyle(fontSize: 13)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              children: [
                if (task.description.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(task.description),
                  ),
                if (task.notes.isNotEmpty)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('Notes: ${task.notes}'),
                  ),
                if (task.completed != null)
                  Text(
                    'Completed ${DateTime.parse(task.completed!).toLocal()}',
                  ),
                if (task.movedTo != null)
                  Text('Rescheduled to ${friendlyDate(task.movedTo!)}'),
                ...task.subtasks.asMap().entries.map(
                  (e) => CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(e.value['title']),
                    value: e.value['done'] == true,
                    onChanged: !task.pending
                        ? null
                        : (v) => guard(context, () async {
                            final items = task.subtasks
                                .map((s) => Map<String, dynamic>.from(s))
                                .toList();
                            items[e.key]['done'] = v;
                            await app.repository.saveTask(
                              task.copy({'subtasks': items}),
                              editing: true,
                            );
                          }),
                  ),
                ),
                if (task.checklist != null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.checklist),
                    label: Text(task.checklist!['title'] ?? 'Open checklist'),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            FocusScreen(taskId: task.id, listId: null),
                      ),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
