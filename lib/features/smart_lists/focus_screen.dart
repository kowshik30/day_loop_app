import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({this.listId, this.taskId, super.key});
  final String? listId, taskId;
  @override
  ConsumerState<FocusScreen> createState() => _FocusState();
}

class _FocusState extends ConsumerState<FocusScreen> {
  bool hide = false, group = false;
  String query = '';
  Future<void> _save(AppState app, Map<String, dynamic> list) async {
    if (widget.taskId != null) {
      final task = app.tasks.firstWhere((t) => t.id == widget.taskId);
      await app.repository.saveTask(
        task.copy({'checklist': list}),
        editing: true,
      );
    } else {
      await app.repository.saveList(list);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final task = app.tasks.where((t) => t.id == widget.taskId).firstOrNull;
    final list = widget.taskId != null
        ? task?.checklist
        : app.lists.where((l) => l['id'] == widget.listId).firstOrNull;
    if (list == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const EmptyState(
          'List unavailable',
          'This list may have been removed.',
        ),
      );
    }
    final locked = task != null && !task.pending;
    final all = (list['items'] as List? ?? [])
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final items = all
        .where(
          (i) =>
              i['archived'] != true &&
              (!hide || i['done'] != true) &&
              (i['title'] as String).toLowerCase().contains(
                query.toLowerCase(),
              ),
        )
        .toList();
    final active = all.where((i) => i['archived'] != true).toList();
    final done = active.where((i) => i['done'] == true).length;
    return Scaffold(
      appBar: AppBar(
        title: Text(list['title']),
        actions: [
          PopupMenuButton<String>(
            onSelected: (v) => guard(context, () async {
              if (v == 'bulk') {
                final text = await askText(
                  context,
                  'Add several items',
                  label: 'One item per line',
                  multiline: true,
                );
                if (text != null) {
                  await _save(app, {
                    ...list,
                    'items': [
                      ...all,
                      ...text
                          .split('\n')
                          .where((s) => s.trim().isNotEmpty)
                          .map((s) => _item(s.trim())),
                    ],
                  });
                }
              }
              if (v == 'archive') {
                await _save(app, {
                  ...list,
                  'items': all
                      .map(
                        (e) => e['done'] == true ? {...e, 'archived': true} : e,
                      )
                      .toList(),
                });
              }
              if (v == 'reset') {
                await _save(app, {
                  ...list,
                  'items': all
                      .map(
                        (e) => {
                          ...e,
                          'done': false,
                          'archived': false,
                          'available': true,
                        },
                      )
                      .toList(),
                });
              }
              if (v == 'group') {
                setState(() => group = !group);
              }
            }),
            itemBuilder: (_) => [
              if (!locked) ...[
                const PopupMenuItem(
                  value: 'bulk',
                  child: Text('Bulk add items'),
                ),
                const PopupMenuItem(
                  value: 'archive',
                  child: Text('Archive completed items'),
                ),
                const PopupMenuItem(
                  value: 'reset',
                  child: Text('Reuse: reset checks'),
                ),
              ],
              PopupMenuItem(
                value: 'group',
                child: Text(group ? 'Use list order' : 'Group by category'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: locked
          ? null
          : FloatingActionButton(
              onPressed: () => _edit(context, app, list, all),
              tooltip: 'Quick add item',
              child: const Icon(Icons.add),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton.icon(
            onPressed: locked
                ? () => Navigator.pop(context)
                : () => guard(context, () async {
                    final remaining = active
                        .where(
                          (i) => i['done'] != true && i['available'] != false,
                        )
                        .length;
                    if (remaining > 0 &&
                        !await confirm(
                          context,
                          'Finish with remaining items?',
                          '$remaining available items remain. Unavailable items are retained for next time.',
                        )) {
                      return;
                    }
                    if (task != null && context.mounted) {
                      if (await confirm(
                        context,
                        'Complete the parent task?',
                        'Checklist items count together as one daily task. Your checklist snapshot will be preserved.',
                      )) {
                        await app.repository.status(task, 'completed');
                      }
                    }
                    if (context.mounted) {
                      Navigator.pop(context);
                    }
                  }),
            icon: const Icon(Icons.check_circle_outline),
            label: Text(locked ? 'Back to history' : 'Finish activity'),
          ),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 90),
        children: [
          Text(
            locked ? 'A preserved moment' : 'One item at a time.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: active.isEmpty ? 0 : done / active.length,
            minHeight: 8,
            borderRadius: BorderRadius.circular(8),
          ),
          const SizedBox(height: 8),
          Text(
            '$done of ${active.length} completed · ${active.length - done} remaining',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Hide completed items'),
            value: hide,
            onChanged: (v) => setState(() => hide = v),
          ),
          TextField(
            onChanged: (v) => setState(() => query = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Find an item',
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty)
            const EmptyState(
              'A clear little list',
              'Add what you need, then take it one item at a time.',
              icon: Icons.shopping_basket_outlined,
            ),
          if (group) ...[
            for (final category
                in items.map((i) => i['category'] ?? 'General').toSet()) ...[
              SectionTitle(category),
              ...items
                  .where((i) => (i['category'] ?? 'General') == category)
                  .map((i) => _tile(context, app, list, all, i, locked)),
            ],
          ] else
            ReorderableListView(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              onReorderItem: locked
                  ? (_, _) {}
                  : (old, next) => guard(context, () async {
                      final selected = items.removeAt(old);
                      items.insert(next, selected);
                      final visible = items.map((i) => i['id']).toSet();
                      await _save(app, {
                        ...list,
                        'items': [
                          ...items,
                          ...all.where((i) => !visible.contains(i['id'])),
                        ],
                      });
                    }),
              children: items
                  .map(
                    (i) => KeyedSubtree(
                      key: ValueKey(i['id']),
                      child: _tile(context, app, list, all, i, locked),
                    ),
                  )
                  .toList(),
            ),
        ],
      ),
    );
  }

  Map<String, dynamic> _item(String title) => {
    'id': uuid.v4(),
    'title': title,
    'quantity': '',
    'unit': '',
    'category': 'General',
    'notes': '',
    'done': false,
    'available': true,
  };
  Widget _tile(
    BuildContext context,
    AppState app,
    Map<String, dynamic> list,
    List<Map<String, dynamic>> all,
    Map<String, dynamic> item,
    bool locked,
  ) => Card(
    child: ListTile(
      leading: Transform.scale(
        scale: 1.2,
        child: Checkbox(
          value: item['done'] == true,
          onChanged: locked
              ? null
              : (v) => guard(context, () async {
                  await _save(app, {
                    ...list,
                    'items': all
                        .map(
                          (i) => i['id'] == item['id'] ? {...i, 'done': v} : i,
                        )
                        .toList(),
                  });
                  app.haptic();
                  if (widget.taskId != null &&
                      v == true &&
                      all.every(
                        (i) =>
                            i['id'] == item['id'] ||
                            i['done'] == true ||
                            i['available'] == false,
                      )) {
                    if (context.mounted &&
                        await confirm(
                          context,
                          'Everything is gathered',
                          'Complete the linked daily task? Unavailable items stay on the reusable list.',
                        )) {
                      final task = app.tasks.firstWhere(
                        (t) => t.id == widget.taskId,
                      );
                      await app.repository.status(task, 'completed');
                      if (context.mounted) {
                        Navigator.pop(context);
                      }
                    }
                  }
                }),
        ),
      ),
      title: Text(
        item['title'],
        style: TextStyle(
          decoration: item['done'] == true ? TextDecoration.lineThrough : null,
        ),
      ),
      subtitle: Text(
        [
          if ('${item['quantity'] ?? ''} ${item['unit'] ?? ''}'
              .trim()
              .isNotEmpty)
            '${item['quantity']} ${item['unit']}',
          item['category'] ?? 'General',
          if (item['available'] == false) 'Unavailable — next visit',
          if ((item['notes'] ?? '').isNotEmpty) item['notes'],
        ].join(' · '),
      ),
      onTap: locked ? null : () => _edit(context, app, list, all, item: item),
      trailing: locked
          ? null
          : PopupMenuButton<String>(
              onSelected: (v) => guard(context, () async {
                if (v == 'edit') {
                  await _edit(context, app, list, all, item: item);
                } else if (v == 'delete') {
                  if (await confirm(
                    context,
                    'Remove item?',
                    'Remove this item from the current checklist?',
                  )) {
                    await _save(app, {
                      ...list,
                      'items': all.where((i) => i['id'] != item['id']).toList(),
                    });
                  }
                } else {
                  await _save(app, {
                    ...list,
                    'items': all
                        .map(
                          (i) => i['id'] == item['id']
                              ? {...i, 'available': i['available'] == false}
                              : i,
                        )
                        .toList(),
                  });
                }
              }),
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'edit', child: Text('Edit item')),
                PopupMenuItem(
                  value: 'available',
                  child: Text(
                    item['available'] == false
                        ? 'Mark available'
                        : 'Unavailable this visit',
                  ),
                ),
                const PopupMenuItem(
                  value: 'delete',
                  child: Text('Delete item'),
                ),
              ],
            ),
    ),
  );
  Future<void> _edit(
    BuildContext context,
    AppState app,
    Map<String, dynamic> list,
    List<Map<String, dynamic>> all, {
    Map<String, dynamic>? item,
  }) async {
    final fields = {
      for (final k in ['title', 'quantity', 'unit', 'category', 'notes'])
        k: TextEditingController(
          text: item?[k]?.toString() ?? (k == 'category' ? 'General' : ''),
        ),
    };
    await showDialog(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(item == null ? 'Add an item' : 'Edit item'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: fields.entries
                .map(
                  (e) => Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: TextField(
                      controller: e.value,
                      decoration: InputDecoration(labelText: e.key),
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => guard(c, () async {
              if (fields['title']!.text.trim().isEmpty) {
                return;
              }
              final next = {
                ...?item,
                ..._item(fields['title']!.text.trim()),
                if (item != null) 'id': item['id'],
                if (item != null) 'done': item['done'],
                if (item != null) 'available': item['available'],
                for (final e in fields.entries) e.key: e.value.text.trim(),
              };
              await _save(app, {
                ...list,
                'items': item == null
                    ? [...all, next]
                    : all.map((i) => i['id'] == item['id'] ? next : i).toList(),
              });
              if (c.mounted) {
                Navigator.pop(c);
              }
            }),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}
