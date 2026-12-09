import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import 'focus_screen.dart';

const listIcons = {
  'shopping': Icons.shopping_basket_outlined,
  'travel': Icons.luggage_outlined,
  'work': Icons.work_outline,
  'health': Icons.favorite_outline,
  'learning': Icons.menu_book_outlined,
  'routine': Icons.wb_sunny_outlined,
};
const templates = {
  'Supermarket shopping': ['Milk', 'Rice', 'Eggs', 'Toothpaste'],
  'Travel packing': ['Passport', 'Charger', 'Clothes', 'Toiletries'],
  'Personal routine': ['Drink water', 'Stretch', 'Read', 'Reflect'],
  'Learning topics': [
    'Choose a topic',
    'Read a chapter',
    'Practice',
    'Review notes',
  ],
};

class ListsScreen extends ConsumerStatefulWidget {
  const ListsScreen({super.key});
  @override
  ConsumerState<ListsScreen> createState() => _ListsState();
}

class _ListsState extends ConsumerState<ListsScreen> {
  String search = '';
  bool archived = false;
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final lists =
        app.lists
            .where(
              (l) =>
                  (l['archived'] == true) == archived &&
                  (l['title'] as String).toLowerCase().contains(
                    search.toLowerCase(),
                  ),
            )
            .toList()
          ..sort((a, b) {
            final p =
                (b['pinned'] == true ? 1 : 0) - (a['pinned'] == true ? 1 : 0);
            return p != 0
                ? p
                : ((a['rank'] ?? 0) as int).compareTo(b['rank'] ?? 0);
          });
    return Scaffold(
      appBar: AppBar(
        title: const Text('Smart Lists'),
        actions: [
          IconButton(
            tooltip: archived ? 'Active lists' : 'Archived lists',
            onPressed: () => setState(() => archived = !archived),
            icon: Icon(
              archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            ),
          ),
          PopupMenuButton<String>(
            tooltip: 'Use a template',
            onSelected: (s) => guard(context, () async {
              final id = uuid.v4();
              await app.repository.saveList({
                'id': id,
                'title': s,
                'icon': 'routine',
                'color': 0xFF16805D,
                'rank': app.lists.length,
                'template': true,
                'items': templates[s]!
                    .map(
                      (t) => {
                        'id': uuid.v4(),
                        'title': t,
                        'quantity': '',
                        'unit': '',
                        'category': 'General',
                        'notes': '',
                        'done': false,
                        'available': true,
                      },
                    )
                    .toList(),
              });
            }),
            itemBuilder: (_) => templates.keys
                .map(
                  (s) => PopupMenuItem(value: s, child: Text('Template: $s')),
                )
                .toList(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _create(context, app),
        icon: const Icon(Icons.add),
        label: const Text('New list'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          Text(
            'Remember what matters.',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('Reusable little lists for wherever life takes you.'),
          const SizedBox(height: 20),
          TextField(
            onChanged: (v) => setState(() => search = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search your lists',
            ),
          ),
          const SizedBox(height: 16),
          if (lists.isEmpty)
            const EmptyState(
              'Make room in your mind',
              'Start a list or choose a reusable template from the menu.',
              icon: Icons.checklist,
            ),
          ReorderableListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: lists.length,
            onReorderItem: (old, next) => guard(context, () async {
              final moved = lists.removeAt(old);
              lists.insert(next, moved);
              await app.run(() async {
                for (var i = 0; i < lists.length; i++) {
                  await app.db.put('lists', lists[i]['id'], {
                    ...lists[i],
                    'rank': i,
                  });
                }
              });
            }),
            itemBuilder: (_, i) {
              final l = lists[i];
              final items = (l['items'] as List? ?? [])
                  .where((e) => e['archived'] != true)
                  .toList();
              final done = items.where((e) => e['done'] == true).length;
              return Card(
                key: ValueKey(l['id']),
                child: ListTile(
                  contentPadding: const EdgeInsets.all(16),
                  leading: CircleAvatar(
                    backgroundColor: Color(l['color'] ?? 0xFF16805D)
                        .withValues(alpha: .12),
                    child: Icon(
                      listIcons[l['icon']] ?? Icons.checklist,
                      color: Color(l['color'] ?? 0xFF16805D),
                    ),
                  ),
                  title: Text(
                    '${l['pinned'] == true ? '★ ' : ''}${l['title']}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 8),
                      Text('$done of ${items.length} gathered'),
                      const SizedBox(height: 8),
                      LinearProgressIndicator(
                        value: items.isEmpty ? 0 : done / items.length,
                      ),
                    ],
                  ),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => FocusScreen(listId: l['id']),
                    ),
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (v) => guard(context, () async {
                      switch (v) {
                        case 'rename':
                          final title = await askText(
                            context,
                            'Rename list',
                            initial: l['title'],
                          );
                          if (title != null) {
                            await app.repository.saveList({
                              ...l,
                              'title': title,
                            });
                          }
                        case 'pin':
                          await app.repository.saveList({
                            ...l,
                            'pinned': l['pinned'] != true,
                          });
                        case 'archive':
                          await app.repository.saveList({
                            ...l,
                            'archived': l['archived'] != true,
                          });
                        case 'duplicate':
                          await app.repository.saveList({
                            ...l,
                            'id': uuid.v4(),
                            'title': '${l['title']} (copy)',
                            'items': items
                                .map(
                                  (e) => {
                                    ...Map<String, dynamic>.from(e),
                                    'id': uuid.v4(),
                                    'done': false,
                                  },
                                )
                                .toList(),
                          });
                        case 'template':
                          await app.repository.saveList({
                            ...l,
                            'template': l['template'] != true,
                          });
                        case 'style':
                          await _style(context, app, l);
                        case 'delete':
                          if (await confirm(
                            context,
                            'Delete list?',
                            'Attached task snapshots are preserved. This reusable list will be removed.',
                          )) {
                            await app.repository.deleteList(l['id']);
                          }
                      }
                    }),
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'rename',
                        child: Text('Rename'),
                      ),
                      PopupMenuItem(
                        value: 'pin',
                        child: Text(l['pinned'] == true ? 'Unpin' : 'Pin'),
                      ),
                      const PopupMenuItem(
                        value: 'style',
                        child: Text('Icon & color'),
                      ),
                      const PopupMenuItem(
                        value: 'duplicate',
                        child: Text('Duplicate independently'),
                      ),
                      PopupMenuItem(
                        value: 'template',
                        child: Text(
                          l['template'] == true
                              ? 'Remove template flag'
                              : 'Keep as template',
                        ),
                      ),
                      PopupMenuItem(
                        value: 'archive',
                        child: Text(archived ? 'Unarchive' : 'Archive'),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete'),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Future<void> _create(BuildContext context, AppState app) async {
    final name = await askText(
      context,
      'A little list for…',
      label: 'List title',
    );
    if (name != null && context.mounted) {
      await guard(context, () async {
        final id = uuid.v4();
        await app.repository.saveList({
          'id': id,
          'title': name,
          'items': [],
          'icon': 'shopping',
          'color': 0xFF16805D,
          'rank': app.lists.length,
        });
        if (context.mounted) {
          await Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => FocusScreen(listId: id)),
          );
        }
      });
    }
  }

  Future<void> _style(
    BuildContext context,
    AppState app,
    Map<String, dynamic> list,
  ) async {
    String icon = list['icon'] ?? 'shopping';
    int color = list['color'] ?? 0xFF16805D;
    await showDialog(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, set) => AlertDialog(
          title: const Text('Make it yours'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                children: listIcons.entries
                    .map(
                      (e) => IconButton(
                        isSelected: icon == e.key,
                        onPressed: () => set(() => icon = e.key),
                        icon: Icon(e.value),
                      ),
                    )
                    .toList(),
              ),
              Wrap(
                children:
                    [0xFF16805D, 0xFF182C3B, 0xFFE8B44C, 0xFFC56B5C, 0xFF7867A7]
                        .map(
                          (v) => IconButton(
                            onPressed: () => set(() => color = v),
                            icon: Icon(
                              color == v ? Icons.check_circle : Icons.circle,
                              color: Color(v),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ],
          ),
          actions: [
            FilledButton(
              onPressed: () async {
                await app.repository.saveList({
                  ...list,
                  'icon': icon,
                  'color': color,
                });
                if (c.mounted) {
                  Navigator.pop(c);
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }
}
