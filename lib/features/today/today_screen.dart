import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../inbox/inbox_screen.dart';
import '../day_templates/templates_screen.dart';
import '../focus/focus_screen.dart';
import '../settings/notification_diagnostics_screen.dart';
import '../reflections/reflection_screen.dart';
import 'task_tile.dart';
import 'task_editor.dart';
import 'day_closure_sheet.dart';
import 'workload.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});
  @override
  ConsumerState<TodayScreen> createState() => _TodayState();
}

class _TodayState extends ConsumerState<TodayScreen> {
  String search = '', sort = 'My order';
  bool tools = false;
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider),
        summary = ref.watch(appProvider).summary(todayKey);
    final hour = DateTime.now().hour,
        greeting = DateTime.now().hour < 12
            ? 'Good morning'
            : DateTime.now().hour < 17
            ? 'Good afternoon'
            : DateTime.now().hour < 21
            ? 'Good evening'
            : 'Time to unwind';
    final motivation = summary.skipped
        ? 'Rest is also part of growth.'
        : summary.perfect
        ? 'You showed up for yourself today.'
        : hour < 12
        ? 'One small step is a good beginning.'
        : 'Progress is better than perfection.';
    final filter = app.taskFilter;
    final tasks = app
        .forDay(todayKey)
        .where(
          (t) =>
              !t.deleted &&
              '${t.title} ${t.category} ${t.notes}'.toLowerCase().contains(
                search.toLowerCase(),
              ) &&
              (filter == 'All' ||
                  filter == 'Pending' && t.pending ||
                  filter == 'Completed' && t.status == 'completed' ||
                  t.priority == filter),
        )
        .toList();
    tasks.sort((a, b) {
      final top = (b.top ? 1 : 0) - (a.top ? 1 : 0);
      if (top != 0) return top;
      if (sort == 'Priority') {
        return priorityPoints(b.priority).compareTo(priorityPoints(a.priority));
      }
      if (sort == 'Title') return a.title.compareTo(b.title);
      return a.rank.compareTo(b.rank);
    });
    final unread = app.inbox
        .where((i) => i['archived'] != true && i['convertedTaskId'] == null)
        .length;
    final workload = workloadLabel(app, todayKey);
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'DayLoop',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          IconButton(
            tooltip: 'Inbox',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const InboxScreen()),
            ),
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.inbox_outlined),
            ),
          ),
          IconButton(
            tooltip: 'Focus timer',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FocusScreen()),
            ),
            icon: const Icon(Icons.timer_outlined),
          ),
          PopupMenuButton<String>(
            tooltip: 'Day options',
            onSelected: (v) => guard(context, () async {
              switch (v) {
                case 'template':
                  await Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const TemplatesScreen()),
                  );
                case 'capacity':
                  await configureCapacity(context, app, todayKey);
                case 'reflection':
                  await Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ReflectionScreen(todayKey),
                    ),
                  );
                case 'closure':
                  await _closure(context, app);
                case 'skip':
                  await app.repository.skip(todayKey, !summary.skipped);
                case 'carry':
                  for (final t
                      in app.tasks
                          .where(
                            (t) => t.pending && t.day.compareTo(todayKey) < 0,
                          )
                          .toList()) {
                    await app.repository.move(t, todayKey);
                  }
              }
            }),
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'template',
                child: Text('Use a day template'),
              ),
              const PopupMenuItem(
                value: 'capacity',
                child: Text('Set available time'),
              ),
              const PopupMenuItem(
                value: 'reflection',
                child: Text('Daily reflection'),
              ),
              const PopupMenuItem(
                value: 'closure',
                child: Text('Close my day'),
              ),
              PopupMenuItem(
                value: 'skip',
                child: Text(summary.skipped ? 'Resume today' : 'Skip today'),
              ),
              const PopupMenuItem(
                value: 'carry',
                child: Text('Bring unfinished tasks to today'),
              ),
            ],
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => editTask(context),
        icon: const Icon(Icons.add),
        label: const Text('Add task'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          Text(
            DateFormat('EEEE, d MMMM').format(DateTime.now()),
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 8),
          Text(
            '$greeting.',
            style: Theme.of(context).textTheme.headlineLarge
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(motivation),
          const SizedBox(height: 20),
          if (app.error?.contains('reminder reconciliation') == true)
            Card(
              child: ListTile(
                leading: const Icon(Icons.notifications_paused_outlined),
                title: const Text('Reminders need attention'),
                subtitle: const Text(
                  'Your tasks are saved. Tap to check reminders.',
                ),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const NotificationDiagnosticsScreen(),
                  ),
                ),
              ),
            ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Semantics(
                        label: 'Daily progress',
                        value:
                            '${summary.completed} of ${summary.planned} tasks completed',
                        child: ExcludeSemantics(
                          child: SizedBox(
                            width: 108,
                            height: 108,
                            child: Stack(
                              alignment: Alignment.center,
                              children: [
                                SizedBox.expand(
                                  child: CircularProgressIndicator(
                                    value: summary.rate,
                                    strokeWidth: 9,
                                    strokeCap: StrokeCap.round,
                                    backgroundColor: Theme.of(context)
                                        .colorScheme
                                        .surfaceContainerHigh,
                                  ),
                                ),
                                Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      '${(summary.rate * 100).round()}%',
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.bold,
                                          ),
                                    ),
                                    Text(
                                      'today',
                                      style: Theme.of(context)
                                          .textTheme
                                          .bodySmall,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              summary.skipped
                                  ? 'Rest day'
                                  : 'Today’s progress',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${summary.completed} of ${summary.planned} tasks completed',
                            ),
                            const SizedBox(height: 6),
                            Text(
                              summary.skipped
                                  ? 'Make room to recharge.'
                                  : summary.planned == 0
                                  ? 'Start with one small task.'
                                  : summary.perfect
                                  ? 'A little moment to celebrate.'
                                  : 'One small step at a time.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (workload.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    InkWell(
                      onTap: () => configureCapacity(context, app, todayKey),
                      child: Text(
                        workload,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (summary.skipped)
            TextButton(
              onPressed: () =>
                  guard(context, () => app.repository.skip(todayKey, false)),
              child: const Text('Resume today’s reminders'),
            ),
          SectionTitle(
            'Today’s tasks',
            trailing: IconButton(
              tooltip: 'Search and filter tasks',
              onPressed: () => setState(() => tools = !tools),
              icon: Icon(tools ? Icons.close : Icons.tune),
            ),
          ),
          if (tools) ...[
            TextField(
              onChanged: (v) => setState(() => search = v),
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Find a task',
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children:
                    ['All', 'Pending', 'Completed', 'High', 'Medium', 'Low']
                        .map(
                          (s) => Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              label: Text(s),
                              selected: s == filter,
                              onSelected: (_) =>
                                  setState(() => app.taskFilter = s),
                            ),
                          ),
                        )
                        .toList(),
              ),
            ),
            DropdownButton<String>(
              value: sort,
              items: [
                'My order',
                'Priority',
                'Title',
              ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
              onChanged: (v) => setState(() => sort = v!),
            ),
          ] else if (filter != 'All' || search.isNotEmpty)
            TextButton(
              onPressed: () => setState(() {
                search = '';
                app.taskFilter = 'All';
              }),
              child: const Text('Clear task filters'),
            ),
          if (tasks.isEmpty)
            const EmptyState(
              'Make room for one small step',
              'Add something manageable for today. Unscheduled ideas can wait in your Inbox.',
            ),
          if (sort == 'My order' && search.isEmpty && filter == 'All')
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tasks.length,
              onReorderItem: (old, next) => guard(context, () async {
                final moved = tasks.removeAt(old);
                tasks.insert(next, moved);
                await app.run(
                  () => app.db.transaction(() async {
                    for (var i = 0; i < tasks.length; i++) {
                      await app.db.writeTask(tasks[i].copy({'rank': i}));
                    }
                  }),
                );
              }),
              itemBuilder: (_, i) =>
                  TaskTile(tasks[i], key: ValueKey(tasks[i].id)),
            )
          else
            ...tasks.map((t) => TaskTile(t)),
        ],
      ),
    );
  }

  Future<void> _closure(BuildContext context, AppState app) async {
    final day = todayKey;
    final choice = await showModalBottomSheet<DayClosureChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => DayClosureSheet(day: day),
    );
    if (!context.mounted || choice == null) return;
    if (choice == DayClosureChoice.reflect) {
      await Navigator.push<bool>(
        context,
        MaterialPageRoute(
          builder: (_) => ReflectionScreen(day, closeDayOnSave: true),
        ),
      );
    } else {
      await app.repository.closeDay(day);
      if (context.mounted) {
        showFeedback(context, 'Day closed. Your progress is saved.');
      }
    }
  }
}
