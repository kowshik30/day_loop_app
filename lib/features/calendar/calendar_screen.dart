import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../today/task_tile.dart';
import '../today/task_editor.dart';
import '../reflections/reflection_screen.dart';
import '../../core/export/export_screen.dart';

class CalendarScreen extends ConsumerStatefulWidget {
  const CalendarScreen({super.key});
  @override
  ConsumerState<CalendarScreen> createState() => _CalendarState();
}

class _CalendarState extends ConsumerState<CalendarScreen> {
  DateTime month = DateTime(DateTime.now().year, DateTime.now().month),
      selected = dayDate(DateTime.now());
  String search = '', filter = 'All';
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final first = DateTime(month.year, month.month);
    final count = DateTime(month.year, month.month + 1, 0).day;
    final offset = first.weekday - 1;
    final summary = app.summary(dayKey(selected));
    var tasks =
        (search.isEmpty
                ? summary.tasks
                : app.tasks
                      .where(
                        (t) => '${t.title} ${t.notes} ${t.category}'
                            .toLowerCase()
                            .contains(search.toLowerCase()),
                      )
                      .toList())
            .where((t) => filter == 'All' || t.status == filter)
            .toList();
    final reflection = app.reflections
        .where((r) => r['id'] == dayKey(selected))
        .firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your days'),
        actions: [
          IconButton(
            tooltip: 'Export history',
            icon: const Icon(Icons.ios_share),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    ExportScreen(initialFrom: selected, initialTo: selected),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Jump to today',
            icon: const Icon(Icons.today),
            onPressed: () => setState(() {
              selected = dayDate(DateTime.now());
              month = DateTime(selected.year, selected.month);
            }),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton(
        onPressed: () => editTask(context, day: dayKey(selected)),
        tooltip: 'Plan for selected date',
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 100),
        children: [
          Text(
            'Every day tells a story.',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
          const SizedBox(height: 16),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  Row(
                    children: [
                      IconButton(
                        tooltip: 'Previous month',
                        onPressed: () => setState(
                          () => month = DateTime(month.year, month.month - 1),
                        ),
                        icon: const Icon(Icons.chevron_left),
                      ),
                      Expanded(
                        child: TextButton(
                          onPressed: () async {
                            final d = await showDatePicker(
                              context: context,
                              initialDate: month,
                              firstDate: DateTime(2000),
                              lastDate: DateTime(2100),
                              initialDatePickerMode: DatePickerMode.year,
                            );
                            if (d != null) {
                              setState(() {
                                month = DateTime(d.year, d.month);
                                selected = d;
                              });
                            }
                          },
                          child: Text(
                            DateFormat('MMMM yyyy').format(month),
                            style: Theme.of(context).textTheme.titleLarge,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Next month',
                        onPressed: () => setState(
                          () => month = DateTime(month.year, month.month + 1),
                        ),
                        icon: const Icon(Icons.chevron_right),
                      ),
                    ],
                  ),
                  Row(
                    children: ['M', 'T', 'W', 'T', 'F', 'S', 'S']
                        .map((s) => Expanded(child: Center(child: Text(s))))
                        .toList(),
                  ),
                  const SizedBox(height: 8),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 7,
                          mainAxisSpacing: 4,
                          crossAxisSpacing: 4,
                          childAspectRatio: .78,
                        ),
                    itemCount: offset + count,
                    itemBuilder: (_, i) {
                      if (i < offset) {
                        return const SizedBox();
                      }
                      final d = DateTime(
                        month.year,
                        month.month,
                        i - offset + 1,
                      );
                      final key = dayKey(d);
                      final s = app.summary(key);
                      final future = key.compareTo(todayKey) > 0;
                      final color = s.skipped
                          ? Colors.grey
                          : future
                          ? Theme.of(context).colorScheme.outline
                          : s.perfect
                          ? const Color(0xFF16805D)
                          : s.completed > 0
                          ? const Color(0xFFE8B44C)
                          : s.planned > 0
                          ? const Color(0xFFC56B5C)
                          : Theme.of(context).colorScheme.outline;
                      return Semantics(
                        label:
                            '${friendlyDate(key)}, ${s.completed} of ${s.planned}, ${s.status}',
                        selected: key == dayKey(selected),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => setState(() => selected = d),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: key == dayKey(selected)
                                  ? Theme.of(context)
                                        .colorScheme
                                        .primaryContainer
                                  : color.withValues(alpha: .08),
                              border: Border.all(
                                color: key == todayKey
                                    ? Theme.of(context).colorScheme.primary
                                    : Colors.transparent,
                                width: 2,
                              ),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  '${d.day}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                Text(
                                  '${s.completed}/${s.planned}',
                                  style: TextStyle(fontSize: 10, color: color),
                                ),
                                if (s.skipped)
                                  const Text(
                                    'Rest',
                                    style: TextStyle(fontSize: 8),
                                  )
                                else if (s.status == 'Missed')
                                  const Text(
                                    'Missed',
                                    style: TextStyle(fontSize: 8),
                                  )
                                else if (s.status == 'Partial')
                                  const Text(
                                    'Partial',
                                    style: TextStyle(fontSize: 8),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'Green · complete   Gold · partial   Clay · missed\nGray · rest   Outline · today',
            style: TextStyle(fontSize: 12),
          ),
          SectionTitle(friendlyDate(dayKey(selected))),
          Text(
            '${summary.status} · ${(summary.rate * 100).round()}% completed · ${(summary.weighted * 100).round()}% weighted',
          ),
          Row(
            children: [
              Metric('Planned', '${summary.planned}'),
              Metric('Done', '${summary.completed}'),
              Metric('Pending', '${summary.pending}'),
            ],
          ),
          Text(
            '${summary.cancelled} cancelled · ${summary.rescheduled} rescheduled',
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (v) => setState(() => search = v),
            decoration: const InputDecoration(
              prefixIcon: Icon(Icons.search),
              hintText: 'Search all task history',
            ),
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children:
                  ['All', 'pending', 'completed', 'cancelled', 'rescheduled']
                      .map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ChoiceChip(
                            label: Text(s),
                            selected: filter == s,
                            onSelected: (_) => setState(() => filter = s),
                          ),
                        ),
                      )
                      .toList(),
            ),
          ),
          ...tasks.map(
            (t) => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (search.isNotEmpty) Text(friendlyDate(t.day)),
                TaskTile(t, historical: true),
              ],
            ),
          ),
          if (tasks.isEmpty)
            const EmptyState(
              'A page of your story',
              'Plan something for this date, or take a moment to rest.',
            ),
          SectionTitle(
            'Daily reflection',
            trailing: IconButton(
              tooltip: 'Write reflection',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => ReflectionScreen(dayKey(selected)),
                ),
              ),
              icon: const Icon(Icons.edit_outlined),
            ),
          ),
          if (reflection == null)
            const Text('No reflection yet. A few kind words can be enough.')
          else
            ...['mood', 'well', 'incomplete', 'improve', 'grateful']
                .where((k) => (reflection[k] ?? '').isNotEmpty)
                .map(
                  (k) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(
                      '${{'mood': 'My day', 'well': 'What went well', 'incomplete': 'What got in the way', 'improve': 'Tomorrow', 'grateful': 'Grateful for'}[k]}: ${reflection[k]}',
                    ),
                  ),
                ),
          TextButton.icon(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ExportScreen(
                  initialFrom: month,
                  initialTo: DateTime(month.year, month.month + 1, 0),
                ),
              ),
            ),
            icon: const Icon(Icons.download_outlined),
            label: const Text('Export this month'),
          ),
        ],
      ),
    );
  }
}
