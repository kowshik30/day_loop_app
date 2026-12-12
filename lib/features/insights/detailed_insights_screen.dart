import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../../core/utilities/analytics.dart';
import '../../core/export/export_screen.dart';

class DetailedInsightsScreen extends ConsumerStatefulWidget {
  const DetailedInsightsScreen({super.key});
  @override
  ConsumerState<DetailedInsightsScreen> createState() => _InsightsState();
}

class _InsightsState extends ConsumerState<DetailedInsightsScreen> {
  String period = 'Month';
  DateTime? customFrom, customTo;
  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final a = Analytics(app.tasks, app.days, app.settings);
    final now = DateTime.now();
    final to = customTo ?? dayDate(now);
    final from = period == 'Week'
        ? dayDate(now).subtract(Duration(days: now.weekday - 1))
        : period == 'Year'
        ? DateTime(now.year)
        : period == 'Custom'
        ? customFrom ?? DateTime(now.year, now.month)
        : DateTime(now.year, now.month);
    final subset = a.range(from, to);
    final done = subset.where((t) => t.status == 'completed').length;
    final summaries = a.summaries
        .where(
          (s) =>
              s.day.compareTo(dayKey(from)) >= 0 &&
              s.day.compareTo(dayKey(to)) <= 0,
        )
        .toList();
    final high = subset.where((t) => t.priority == 'High').toList(),
        top = subset.where((t) => t.top).toList();
    final week = a.range(now.subtract(Duration(days: now.weekday - 1)), now),
        month = a.range(DateTime(now.year, now.month), now);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your growth'),
        actions: [
          IconButton(
            tooltip: 'Export insights',
            icon: const Icon(Icons.ios_share),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => ExportScreen(initialFrom: from, initialTo: to),
              ),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Small steps add up.',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          Text(a.insight),
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            children: ['Week', 'Month', 'Year', 'Custom']
                .map(
                  (s) => ChoiceChip(
                    label: Text(s),
                    selected: period == s,
                    onSelected: (_) async {
                      if (s == 'Custom') {
                        final range = await showDateRangePicker(
                          context: context,
                          firstDate: DateTime(2000),
                          lastDate: DateTime(2100),
                        );
                        if (range == null) {
                          return;
                        }
                        customFrom = range.start;
                        customTo = range.end;
                      } else {
                        customTo = null;
                      }
                      setState(() => period = s);
                    },
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          Text('${friendlyDate(dayKey(from))} — ${friendlyDate(dayKey(to))}'),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Row(
                    children: [
                      Metric('Completed', '$done'),
                      Metric(
                        'Completion',
                        '${(a.rate(subset) * 100).round()}%',
                      ),
                      Metric(
                        'Weighted',
                        '${(a.weighted(subset) * 100).round()}%',
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      Metric('Current streak', '${a.currentStreak}'),
                      Metric('Longest streak', '${a.longestStreak}'),
                      Metric(
                        'Daily average',
                        (done /
                                (to.difference(from).inDays + 1).clamp(
                                  1,
                                  999999,
                                ))
                            .toStringAsFixed(1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          Row(
            children: [
              Metric('This week', '${(a.rate(week) * 100).round()}%'),
              Metric('This month', '${(a.rate(month) * 100).round()}%'),
              Metric(
                'All-time wins',
                '${app.tasks.where((t) => t.status == 'completed').length}',
              ),
            ],
          ),
          Row(
            children: [
              Metric('High priority', '${(a.rate(high) * 100).round()}%'),
              Metric('Top 3 focus', '${(a.rate(top) * 100).round()}%'),
              Metric(
                'Rescheduled',
                '${subset.where((t) => t.status == 'rescheduled').length}',
              ),
            ],
          ),
          Row(
            children: [
              Metric(
                'Productive days',
                '${summaries.where((s) => s.perfect).length}',
              ),
              Metric(
                'Missed days',
                '${summaries.where((s) => s.status == 'Missed' || s.status == 'Partial' && s.day.compareTo(todayKey) < 0).length}',
              ),
              Metric(
                'Rest days',
                '${summaries.where((s) => s.skipped).length}',
              ),
            ],
          ),
          const SectionTitle('Your last seven days'),
          const Text('Green · completed     Gold · unresolved'),
          const SizedBox(height: 16),
          SizedBox(
            height: 180,
            child: BarChart(
              BarChartData(
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  rightTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  leftTitles: const AxisTitles(
                    sideTitles: SideTitles(showTitles: false),
                  ),
                  bottomTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      getTitlesWidget: (v, _) => Text(
                        DateFormat(
                          'E',
                        ).format(now.subtract(Duration(days: 6 - v.toInt()))),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                ),
                barGroups: List.generate(7, (i) {
                  final s = app.summary(
                    dayKey(now.subtract(Duration(days: 6 - i))),
                  );
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: s.completed.toDouble(),
                        color: const Color(0xFF16805D),
                        width: 10,
                      ),
                      BarChartRodData(
                        toY: (s.planned - s.completed).toDouble(),
                        color: const Color(0xFFE8B44C),
                        width: 10,
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SectionTitle('Monthly momentum'),
          SizedBox(
            height: 160,
            child: LineChart(
              LineChartData(
                minY: 0,
                maxY: 100,
                gridData: const FlGridData(show: false),
                borderData: FlBorderData(show: false),
                titlesData: const FlTitlesData(show: false),
                lineBarsData: [
                  LineChartBarData(
                    isCurved: false,
                    color: Theme.of(context).colorScheme.primary,
                    dotData: const FlDotData(show: false),
                    spots: List.generate(
                      DateTime(now.year, now.month + 1, 0).day,
                      (i) => FlSpot(
                        (i + 1).toDouble(),
                        app
                                .summary(
                                  dayKey(DateTime(now.year, now.month, i + 1)),
                                )
                                .rate *
                            100,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SectionTitle('Where your energy goes'),
          ...a
              .distribution('category', subset)
              .entries
              .map(
                (e) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(e.key),
                  subtitle: LinearProgressIndicator(
                    value: subset.isEmpty ? 0 : e.value / subset.length,
                  ),
                  trailing: Text('${e.value}'),
                ),
              ),
          const SectionTitle('Priority completion'),
          ...priorities.map((p) {
            final ts = subset.where((t) => t.priority == p).toList();
            return ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(
                '$p priority',
                style: TextStyle(color: priorityColor(p)),
              ),
              subtitle: LinearProgressIndicator(
                value: a.rate(ts),
                color: priorityColor(p),
              ),
              trailing: Text(
                '${ts.where((t) => t.status == 'completed').length}/${ts.length}',
              ),
            );
          }),
          const SectionTitle('A garden of consistent days'),
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: List.generate(84, (i) {
              final d = now.subtract(Duration(days: 83 - i));
              final s = app.summary(dayKey(d));
              return Tooltip(
                message:
                    '${friendlyDate(s.day)} · ${s.status} · ${s.completed}/${s.planned}',
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(4),
                    color: s.skipped
                        ? Colors.grey
                        : s.perfect
                        ? const Color(0xFF16805D)
                        : s.planned > 0
                        ? const Color(0xFFE8B44C)
                              .withValues(alpha: .3 + s.rate * .7)
                        : Theme.of(context).colorScheme.outlineVariant,
                  ),
                ),
              );
            }),
          ),
          const SectionTitle('Streak history'),
          ...a.past
              .where((s) => s.perfect)
              .toList()
              .reversed
              .take(14)
              .map(
                (s) => ListTile(
                  dense: true,
                  leading: const Icon(Icons.local_fire_department_outlined),
                  title: Text(friendlyDate(s.day)),
                  trailing: Text('${s.completed} wins'),
                ),
              ),
          const SectionTitle('Often postponed'),
          if (a.postponed.isEmpty)
            const Text(
              'No repeated postponements. Keep planning with kindness.',
            ),
          ...a.postponed
              .take(10)
              .map(
                (e) => ListTile(
                  title: Text(e.key),
                  trailing: Text('${e.value} moves'),
                ),
              ),
          const SectionTitle('Milestones, earned by you'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children:
                [
                  'First Step',
                  'Perfect Day',
                  'Momentum',
                  'Consistency',
                  'Commitment',
                  'Focus Master',
                  'Century Club',
                  'Growth Journey',
                ].map((name) {
                  final earned = app.achievements.any((e) => e['id'] == name);
                  return Chip(
                    avatar: Icon(
                      earned ? Icons.emoji_events_outlined : Icons.lock_outline,
                      color: earned ? const Color(0xFFE8B44C) : Colors.grey,
                      size: 20,
                    ),
                    label: Text(name),
                  );
                }).toList(),
          ),
          const SizedBox(height: 32),
        ],
      ),
    );
  }
}
