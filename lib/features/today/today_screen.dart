import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utilities/analytics.dart';
import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../reflections/reflection_screen.dart';
import 'task_editor.dart';
import 'task_tile.dart';

class TodayScreen extends ConsumerStatefulWidget {
  const TodayScreen({super.key});
  @override
  ConsumerState<TodayScreen> createState() => _TodayState();
}

class _TodayState extends ConsumerState<TodayScreen> {
  String search = '', filter = 'All', sort = 'My order';
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    filter = app.taskFilter;
    final summary = app.summary(todayKey);
    final hour = DateTime.now().hour;
    final greeting = hour < 12
        ? 'Good morning'
        : hour < 17
        ? 'Good afternoon'
        : hour < 21
        ? 'Good evening'
        : 'Time to unwind';
    final analytics = Analytics(app.tasks, app.days, app.settings);
    final messages = hour < 12
        ? [
            'Start with intention. Make today meaningful.',
            'A small beginning can shape a beautiful day.',
          ]
        : hour < 17
        ? [
            'Keep your momentum. Every small action counts.',
            'One step at a time is still moving forward.',
          ]
        : hour < 21
        ? [
            'Finish what matters. Progress is better than perfection.',
            'There is still room for one meaningful step.',
          ]
        : [
            'Celebrate how far you’ve come today.',
            'Give yourself credit for showing up.',
          ];
    final message = summary.skipped
        ? 'Rest is also part of growth.'
        : summary.perfect
        ? 'You showed up for yourself today. Be proud of your progress.'
        : messages[DateTime.now().day % messages.length];
    var tasks = app
        .forDay(todayKey)
        .where(
          (t) =>
              !t.deleted &&
              ('${t.title} ${t.category} ${t.notes}').toLowerCase().contains(
                search.toLowerCase(),
              ) &&
              (filter == 'All' ||
                  filter == 'Pending' && t.pending ||
                  filter == 'Completed' && t.status == 'completed' ||
                  t.priority == filter),
        )
        .toList();
    if (sort == 'Priority') {
      tasks.sort(
        (a, b) =>
            priorityPoints(b.priority).compareTo(priorityPoints(a.priority)),
      );
    }
    if (sort == 'Title') {
      tasks.sort((a, b) => a.title.compareTo(b.title));
    }
    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'DayLoop',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
        actions: [
          IconButton(
            tooltip: 'Daily reflection',
            icon: const Icon(Icons.auto_stories_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => ReflectionScreen(todayKey)),
            ),
          ),
          PopupMenuButton<String>(
            onSelected: (v) => guard(context, () async {
              if (v == 'skip') {
                await app.repository.skip(todayKey, !summary.skipped);
              }
              if (v == 'closure' && context.mounted) {
                await _closure(context, app);
              }
              if (v == 'carry') {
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
              PopupMenuItem(
                value: 'skip',
                child: Text(
                  summary.skipped ? 'Resume today' : 'Skip today intentionally',
                ),
              ),
              const PopupMenuItem(
                value: 'closure',
                child: Text('Close my day'),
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
        label: const Text('New intention'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          Text(
            DateFormat('EEEE, d MMMM').format(DateTime.now()).toUpperCase(),
            style: TextStyle(
              letterSpacing: 1.5,
              color: Theme.of(context).colorScheme.primary,
              fontSize: 12,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            '$greeting.',
            style: Theme.of(context).textTheme.headlineLarge
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(message, style: Theme.of(context).textTheme.bodyLarge),
          const SizedBox(height: 18),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Your day, taking shape',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              summary.skipped
                                  ? 'A little space to rest'
                                  : '${summary.completed} small wins. Keep growing.',
                            ),
                            const SizedBox(height: 12),
                            Chip(
                              avatar: const Icon(
                                Icons.local_fire_department_outlined,
                                size: 18,
                              ),
                              label: Text(
                                '${analytics.currentStreak} day streak',
                              ),
                            ),
                          ],
                        ),
                      ),
                      SizedBox(
                        width: 96,
                        height: 96,
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            SizedBox(
                              width: 88,
                              height: 88,
                              child: CircularProgressIndicator(
                                value: summary.rate,
                                strokeWidth: 8,
                                backgroundColor: Theme.of(context)
                                    .colorScheme
                                    .outlineVariant,
                              ),
                            ),
                            Text(
                              '${(summary.rate * 100).round()}%',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Metric('Planned', '${summary.planned}'),
                      Metric('Completed', '${summary.completed}'),
                      Metric('Pending', '${summary.pending}'),
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (summary.skipped)
            Card(
              child: ListTile(
                leading: const Icon(Icons.spa_outlined),
                title: const Text('Today is a rest day'),
                subtitle: const Text(
                  'Routine reminders are paused. Your history is preserved.',
                ),
                trailing: TextButton(
                  onPressed: () => guard(
                    context,
                    () => app.repository.skip(todayKey, false),
                  ),
                  child: const Text('Resume'),
                ),
              ),
            ),
          const SectionTitle('My Top 3'),
          if (!app.forDay(todayKey).any((t) => t.top && !t.deleted))
            const Text(
              'Choose up to three tasks to give your day a little focus.',
            ),
          ...app
              .forDay(todayKey)
              .where((t) => t.top && !t.deleted)
              .map((t) => TaskTile(t)),
          SectionTitle(
            'Today’s intentions',
            trailing: Text('${summary.pending} remaining'),
          ),
          TextField(
            onChanged: (v) => setState(() => search = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Find an intention',
            ),
          ),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: ['All', 'Pending', 'Completed', 'High', 'Medium', 'Low']
                  .map(
                    (f) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(f),
                        selected: f == filter,
                        onSelected: (_) => setState(() {
                          filter = f;
                          app.taskFilter = f;
                        }),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          Align(
            alignment: Alignment.centerRight,
            child: DropdownButton<String>(
              value: sort,
              items: [
                'My order',
                'Priority',
                'Title',
              ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
              onChanged: (v) => setState(() => sort = v!),
            ),
          ),
          if (tasks.isEmpty)
            const EmptyState(
              'A little space for possibility',
              'Capture one thing you would like to make time for.',
            ),
          if (sort == 'My order' && search.isEmpty && filter == 'All')
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: tasks.length,
              onReorderItem: (old, next) => guard(context, () async {
                final reordered = [...tasks];
                final t = reordered.removeAt(old);
                reordered.insert(next, t);
                await app.run(() async {
                  for (var i = 0; i < reordered.length; i++) {
                    await app.db.writeTask(reordered[i].copy({'rank': i}));
                  }
                });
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
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (c) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: .75,
        builder: (c, controller) => ListView(
          controller: controller,
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Close your day with kindness',
              style: Theme.of(c).textTheme.headlineSmall,
            ),
            const SizedBox(height: 8),
            const Text(
              'Complete, reschedule, cancel, or leave each unfinished intention as it is.',
            ),
            ...app
                .forDay(todayKey)
                .where((t) => t.pending)
                .map((t) => TaskTile(t)),
            FilledButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('Leave unfinished & close'),
            ),
            TextButton(
              onPressed: () {
                Navigator.pop(c);
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => ReflectionScreen(todayKey)),
                );
              },
              child: const Text('Reflect on today'),
            ),
          ],
        ),
      ),
    );
    await app.run(
      () => app.db.put('days', todayKey, {
        ...?app.days.where((d) => d['id'] == todayKey).firstOrNull,
        'closedAt': timestamp,
        'skipped': app.skipped(todayKey),
      }),
    );
  }
}
