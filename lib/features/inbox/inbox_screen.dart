import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/database/growth_repository.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../today/task_editor.dart';

Future<void> quickCapture(BuildContext context, WidgetRef ref) async {
  final text = await askText(
    context,
    'Quick capture',
    label: 'What do you want to remember?',
  );
  if (text != null && context.mounted) {
    await guard(context, () => ref.read(appProvider).repository.capture(text));
  }
}

class InboxScreen extends ConsumerStatefulWidget {
  const InboxScreen({super.key});
  @override
  ConsumerState<InboxScreen> createState() => _InboxState();
}

class _InboxState extends ConsumerState<InboxScreen> {
  bool archived = false;
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final items =
        app.inbox
            .where(
              (i) =>
                  (i['archived'] == true) == archived &&
                  i['convertedTaskId'] == null,
            )
            .toList()
          ..sort(
            (a, b) =>
                (b['created'] as String).compareTo(a['created'] as String),
          );
    return Scaffold(
      appBar: AppBar(
        title: const Text('Inbox'),
        actions: [
          IconButton(
            tooltip: archived ? 'Active captures' : 'Archived captures',
            onPressed: () => setState(() => archived = !archived),
            icon: Icon(
              archived ? Icons.unarchive_outlined : Icons.archive_outlined,
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => quickCapture(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Capture'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          const Text(
            'Save it now. Plan it when you’re ready. Captures do not count as daily tasks.',
          ),
          const SizedBox(height: 16),
          if (items.isEmpty)
            const EmptyState(
              'A little room in your mind',
              'Capture ideas here without choosing a date.',
              icon: Icons.inbox_outlined,
            ),
          ...items.map(
            (item) => Card(
              child: ListTile(
                title: Text(item['title']),
                subtitle: (item['notes'] ?? '').isEmpty
                    ? null
                    : Text(item['notes']),
                onTap: () => editTask(context, capture: item),
                trailing: PopupMenuButton<String>(
                  onSelected: (v) => guard(context, () async {
                    if (v == 'plan') {
                      await editTask(context, capture: item);
                    }
                    if (v == 'archive') {
                      await app.repository.archiveCapture(item, !archived);
                    }
                    if (v == 'edit' && context.mounted) {
                      final notes = await askText(
                        context,
                        'Edit capture',
                        initial: item['title'],
                        label: 'Title',
                      );
                      if (notes != null) {
                        await app.run(
                          () => app.db.put('inbox', item['id'], {
                            ...item,
                            'title': notes,
                          }),
                        );
                      }
                    }
                  }),
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'plan',
                      child: Text('Plan as a task'),
                    ),
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(
                      value: 'archive',
                      child: Text(archived ? 'Restore' : 'Archive'),
                    ),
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
