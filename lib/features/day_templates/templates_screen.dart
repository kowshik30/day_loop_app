import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/growth_repository.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class TemplatesScreen extends ConsumerStatefulWidget {
  const TemplatesScreen({super.key});
  @override
  ConsumerState<TemplatesScreen> createState() => _TemplatesState();
}

class _TemplatesState extends ConsumerState<TemplatesScreen> {
  bool applying = false;
  Future<void> _edit({Map<String, dynamic>? template}) async {
    final app = ref.read(appProvider);
    final title = TextEditingController(text: template?['title'] ?? '');
    final tasks = TextEditingController(
      text: template == null
          ? ''
          : (template['tasks'] as List).map((t) => t['title']).join('\n'),
    );
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(
          template == null ? 'New day template' : 'Edit day template',
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: title,
                decoration: const InputDecoration(
                  labelText: 'Name',
                  hintText: 'Workday, study day…',
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: tasks,
                maxLines: 7,
                decoration: const InputDecoration(
                  labelText: 'One task per line',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => guard(c, () async {
              final old = (template?['tasks'] as List? ?? [])
                  .map((t) => Task.fromMap(Map<String, dynamic>.from(t)))
                  .toList();
              final seeds = tasks.text
                  .split('\n')
                  .where((t) => t.trim().isNotEmpty)
                  .map(
                    (t) =>
                        old.where((s) => s.title == t.trim()).firstOrNull ??
                        Task(id: uuid.v4(), title: t.trim(), day: todayKey),
                  )
                  .toList();
              await app.repository.saveDayTemplate(
                title.text,
                seeds,
                id: template?['id'],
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
    return Scaffold(
      appBar: AppBar(title: const Text('Day templates')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(),
        icon: const Icon(Icons.add),
        label: const Text('New template'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          const Text('Start a familiar day with a reusable set of tasks.'),
          TextButton.icon(
            onPressed: () => guard(context, () async {
              final tasks = app
                  .forDay(todayKey)
                  .where((t) => !t.deleted)
                  .toList();
              if (tasks.isEmpty) {
                throw StateError(
                  'Plan a task before saving today as a template.',
                );
              }
              final name = await askText(context, 'Save today as a template');
              if (name != null) {
                await app.repository.saveDayTemplate(name, tasks);
              }
            }),
            icon: const Icon(Icons.bookmark_add_outlined),
            label: const Text('Save today’s tasks as a template'),
          ),
          if (app.templates.isEmpty)
            const EmptyState(
              'Your familiar days, ready to reuse',
              'Create a workday or study-day template. Nothing is added until you apply it.',
              icon: Icons.dashboard_customize_outlined,
            ),
          ...app.templates.map(
            (template) => Card(
              child: ListTile(
                title: Text(template['title']),
                subtitle: Text('${(template['tasks'] as List).length} tasks'),
                onTap: applying
                    ? null
                    : () => guard(context, () async {
                        final date = await pickDay(context);
                        if (date == null || !context.mounted) return;
                        final tasks = (template['tasks'] as List)
                            .map((t) => t['title'])
                            .join('\n');
                        if (!await confirm(
                          context,
                          'Apply to ${friendlyDate(date)}?',
                          '$tasks\n\nEach task and checklist will be independent. Only available Top 3 slots are used.',
                        )) {
                          return;
                        }
                        setState(() => applying = true);
                        try {
                          await app.repository.applyDayTemplate(template, date);
                          if (context.mounted) {
                            showFeedback(
                              context,
                              'Template applied. Your tasks are ready.',
                            );
                          }
                        } finally {
                          if (mounted) setState(() => applying = false);
                        }
                      }),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) => guard(context, () async {
                    if (v == 'edit' && context.mounted) {
                      await _edit(template: template);
                    }
                    if (v == 'duplicate') {
                      await app.repository.saveDayTemplate(
                        '${template['title']} (copy)',
                        (template['tasks'] as List)
                            .map(
                              (t) => Task.fromMap(Map<String, dynamic>.from(t)),
                            )
                            .toList(),
                      );
                    }
                    if (v == 'delete' &&
                        context.mounted &&
                        await confirm(
                          context,
                          'Delete template?',
                          'Tasks previously created from this template are preserved.',
                        )) {
                      await app.run(
                        () => app.db.remove('day_templates', template['id']),
                      );
                    }
                  }),
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'duplicate', child: Text('Duplicate')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
