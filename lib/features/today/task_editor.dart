import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

Future<void> editTask(
  BuildContext context, {
  Task? task,
  String? day,
  Map<String, dynamic>? capture,
}) => Navigator.push(
  context,
  MaterialPageRoute(
    builder: (_) => TaskEditor(task: task, day: day, capture: capture),
  ),
);

class TaskEditor extends ConsumerStatefulWidget {
  const TaskEditor({this.task, this.day, this.capture, super.key});
  final Map<String, dynamic>? capture;
  final Task? task;
  final String? day;
  @override
  ConsumerState<TaskEditor> createState() => _TaskEditorState();
}

class _TaskEditorState extends ConsumerState<TaskEditor> {
  final form = GlobalKey<FormState>();
  late TextEditingController title, description, notes, subtasks;
  late String priority, category, day;
  String? listId, goalId;
  late TextEditingController estimate;
  String recurrence = 'None';
  int interval = 2;
  List<int> weekdays = [1, 3, 5];
  String? end;
  bool top = false, saving = false;
  @override
  void initState() {
    super.initState();
    final t = widget.task;
    final settings = ref.read(appProvider).settings;
    title = TextEditingController(text: t?.title ?? widget.capture?['title']);
    estimate = TextEditingController(
      text: t?.estimatedMinutes?.toString() ?? '',
    );
    goalId = t?.goalId;
    description = TextEditingController(text: t?.description);
    notes = TextEditingController(text: t?.notes ?? widget.capture?['notes']);
    subtasks = TextEditingController(
      text: t?.subtasks.map((e) => e['title']).join('\n'),
    );
    priority = t?.priority ?? settings.text('defaultPriority');
    category = t?.category ?? settings.text('defaultCategory');
    day = t?.day ?? widget.day ?? todayKey;
    top = t?.top ?? false;
    listId = t?.checklist?['sourceId'];
  }

  @override
  void dispose() {
    estimate.dispose();
    title.dispose();
    description.dispose();
    notes.dispose();
    subtasks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final names = {...app.categories.map((e) => e['name'] as String), category};
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.task == null ? 'Add task' : 'Edit task'),
      ),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'What matters next?',
              style: Theme.of(context).textTheme.headlineMedium,
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: title,
              decoration: const InputDecoration(
                labelText: 'Task title *',
                hintText: 'One clear, achievable step',
              ),
              validator: (v) => v == null || v.trim().isEmpty
                  ? 'Give your task a title'
                  : null,
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today_outlined),
              title: const Text('Planned date'),
              subtitle: Text(friendlyDate(day)),
              onTap: () async {
                final d = await pickDay(context, initial: day);
                if (d != null) {
                  setState(() => day = d);
                }
              },
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: category,
              decoration: const InputDecoration(labelText: 'Category'),
              items: names
                  .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                  .toList(),
              onChanged: (v) => category = v!,
            ),
            const SizedBox(height: 16),
            DropdownButtonFormField<String>(
              initialValue: priority,
              decoration: const InputDecoration(labelText: 'Priority'),
              items: priorities
                  .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                  .toList(),
              onChanged: (v) => priority = v!,
            ),
            const SizedBox(height: 16),
            ExpansionTile(
              title: const Text('More options'),
              maintainState: true,
              children: [
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('One of my Top 3'),
                  subtitle: const Text(
                    'Your daily focus, independent of priority',
                  ),
                  value: top,
                  onChanged: (v) => setState(() => top = v),
                ),
                TextFormField(
                  controller: description,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Description'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: notes,
                  maxLines: 3,
                  decoration: const InputDecoration(labelText: 'Private notes'),
                ),
                const SizedBox(height: 16),
                TextFormField(
                  controller: subtasks,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Subtasks',
                    hintText: 'One small step per line',
                  ),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('attachment:$listId'),
                  initialValue: app.lists.any((l) => l['id'] == listId)
                      ? listId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Attach a Smart List',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('No attachment'),
                    ),
                    ...app.lists
                        .where((l) => l['archived'] != true)
                        .map(
                          (l) => DropdownMenuItem(
                            value: l['id'] as String,
                            child: Text(l['title']),
                          ),
                        ),
                  ],
                  onChanged: (v) => setState(() => listId = v),
                ),
                TextButton.icon(
                  onPressed: () async {
                    final name = await askText(
                      context,
                      'Create an attached Smart List',
                    );
                    if (name != null) {
                      final id = uuid.v4();
                      await app.repository.saveList({
                        'id': id,
                        'title': name,
                        'items': [],
                        'color': 0xFF16805D,
                        'icon': 'shopping',
                        'rank': app.lists.length,
                      });
                      if (mounted) {
                        setState(() => listId = id);
                      }
                    }
                  },
                  icon: const Icon(Icons.add),
                  label: const Text('Create a Smart List'),
                ),
                if (widget.task?.recurrenceId == null) ...[
                  DropdownButtonFormField<String>(
                    initialValue: recurrence,
                    decoration: const InputDecoration(labelText: 'Repeat'),
                    items:
                        [
                              'None',
                              'Daily',
                              'Weekly',
                              'Selected weekdays',
                              'Monthly',
                              'Custom',
                            ]
                            .map(
                              (v) => DropdownMenuItem(value: v, child: Text(v)),
                            )
                            .toList(),
                    onChanged: (v) => setState(() => recurrence = v!),
                  ),
                  if (recurrence == 'Selected weekdays')
                    Wrap(
                      children: List.generate(
                        7,
                        (i) => FilterChip(
                          label: Text(['M', 'T', 'W', 'T', 'F', 'S', 'S'][i]),
                          selected: weekdays.contains(i + 1),
                          onSelected: (v) => setState(
                            () => v
                                ? weekdays.add(i + 1)
                                : weekdays.remove(i + 1),
                          ),
                        ),
                      ),
                    ),
                  if (recurrence == 'Custom')
                    TextFormField(
                      initialValue: '2',
                      decoration: const InputDecoration(
                        labelText: 'Repeat every N days',
                      ),
                      keyboardType: TextInputType.number,
                      validator: (v) => (int.tryParse(v ?? '') ?? 0) > 0
                          ? null
                          : 'Enter a positive interval',
                      onChanged: (v) => interval = int.tryParse(v) ?? 2,
                    ),
                  if (recurrence != 'None')
                    ListTile(
                      title: const Text('Optional end date'),
                      subtitle: Text(end ?? 'No end date'),
                      trailing: IconButton(
                        onPressed: () => setState(() => end = null),
                        icon: const Icon(Icons.clear),
                      ),
                      onTap: () async {
                        final d = await pickDay(context, initial: end ?? day);
                        if (d != null) {
                          setState(() => end = d);
                        }
                      },
                    ),
                ],

                const SizedBox(height: 16),
                TextFormField(
                  controller: estimate,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Estimated minutes',
                    hintText: 'Optional · 5, 15, 30, 60…',
                  ),
                  validator: (v) =>
                      v == null ||
                          v.trim().isEmpty ||
                          ((int.tryParse(v) ?? 0) >= 1 &&
                              (int.tryParse(v) ?? 0) <= 1440)
                      ? null
                      : 'Enter 1–1440 minutes',
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('goal:$day:$goalId'),
                  initialValue:
                      app.goals.any(
                        (g) => g['id'] == goalId && goalContains(g, day),
                      )
                      ? goalId
                      : null,
                  decoration: const InputDecoration(labelText: 'Weekly goal'),
                  items: [
                    const DropdownMenuItem<String>(
                      value: null,
                      child: Text('No linked goal'),
                    ),
                    ...app.goals
                        .where((g) => goalContains(g, day))
                        .map(
                          (g) => DropdownMenuItem(
                            value: g['id'] as String,
                            child: Text(g['title']),
                          ),
                        ),
                  ],
                  onChanged: (v) => goalId = v,
                ),
              ],
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: saving
                  ? null
                  : () => guard(context, () async {
                      if (!form.currentState!.validate()) {
                        return;
                      }
                      if (end != null && end!.compareTo(day) < 0) {
                        throw StateError(
                          'End date must follow the start date.',
                        );
                      }
                      if (recurrence == 'Selected weekdays' &&
                          weekdays.isEmpty) {
                        throw StateError('Choose at least one weekday.');
                      }
                      setState(() => saving = true);
                      try {
                        final old = widget.task;
                        final list = app.lists
                            .where((l) => l['id'] == listId)
                            .firstOrNull;
                        final checklist = listId == old?.checklist?['sourceId']
                            ? old?.checklist
                            : list == null
                            ? null
                            : {
                                ...list,
                                'sourceId': listId,
                                'items': (list['items'] as List? ?? [])
                                    .map(
                                      (e) => {
                                        ...Map<String, dynamic>.from(e),
                                        'done': false,
                                      },
                                    )
                                    .toList(),
                              };
                        final t = Task(
                          id: old?.id ?? uuid.v4(),
                          title: title.text.trim(),
                          day: day,
                          priority: priority,
                          category: category,
                          description: description.text.trim(),
                          notes: notes.text.trim(),
                          top: top,
                          rank: old?.rank ?? app.tasks.length,
                          created: old?.created ?? timestamp,
                          recurrenceId: old?.recurrenceId,
                          occurrence: old?.occurrence,
                          source: old?.source,
                          estimatedMinutes: int.tryParse(estimate.text),
                          goalId: goalId,
                          inboxId: old?.inboxId ?? widget.capture?['id'],
                          checklist: checklist,
                          subtasks: subtasks.text
                              .split('\n')
                              .where((s) => s.trim().isNotEmpty)
                              .map(
                                (s) => {
                                  'title': s.trim(),
                                  'done':
                                      old?.subtasks.any(
                                        (e) =>
                                            e['title'] == s.trim() &&
                                            e['done'] == true,
                                      ) ??
                                      false,
                                },
                              )
                              .toList(),
                        );
                        await app.repository.saveTask(t, editing: old != null);
                        if (recurrence != 'None') {
                          await app.repository.saveRecurrence(t, {
                            'kind': recurrence,
                            'interval': interval,
                            'weekdays': weekdays,
                            'end': end,
                          });
                          await app.repository.maintenance();
                        }
                        if (context.mounted) {
                          Navigator.pop(context);
                        }
                      } finally {
                        if (mounted) {
                          setState(() => saving = false);
                        }
                      }
                    }),
              icon: const Icon(Icons.check),
              label: Text(saving ? 'Saving…' : 'Save task'),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }
}
