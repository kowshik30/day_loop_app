import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../../core/utilities/analytics.dart';
import '../goals/goals_screen.dart';
import '../weekly_review/weekly_review_screen.dart';
import '../focus/focus_screen.dart';
import 'detailed_insights_screen.dart';

class InsightsScreen extends ConsumerWidget {
  const InsightsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider), now = DateTime.now();
    final a = Analytics(app.tasks, app.days, app.settings);
    final tasks = a.range(
      weekStart(now),
      DateTime(now.year, now.month, now.day + 7 - now.weekday),
    );
    final focus = app.focusSessions
        .where(
          (s) =>
              (s['day'] as String).compareTo(dayKey(weekStart(now))) >= 0 &&
              (s['day'] as String).compareTo(todayKey) <= 0,
        )
        .fold<int>(0, (n, s) => n + (s['focusedSeconds'] as int? ?? 0));
    return Scaffold(
      appBar: AppBar(title: const Text('Insights')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Small steps add up.',
            style: Theme.of(context).textTheme.headlineMedium
                ?.copyWith(fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text('A little perspective on your week.'),
          const SizedBox(height: 20),
          Row(
            children: [
              Metric(
                'Completed',
                '${tasks.where((t) => t.status == 'completed').length}',
              ),
              Metric('Streak', '${a.currentStreak} days'),
              Metric('Focus', '${focus ~/ 60} min'),
            ],
          ),
          const SectionTitle('Last seven days'),
          SizedBox(
            height: 180,
            child: BarChart(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 200),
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
                        DateFormat('E').format(
                          DateTime(
                            now.year,
                            now.month,
                            now.day - 6 + v.toInt(),
                          ),
                        ),
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
                  ),
                ),
                barGroups: List.generate(7, (i) {
                  final s = app.summary(
                    dayKey(DateTime(now.year, now.month, now.day - 6 + i)),
                  );
                  return BarChartGroupData(
                    x: i,
                    barRods: [
                      BarChartRodData(
                        toY: s.completed.toDouble(),
                        color: Theme.of(context).colorScheme.primary,
                        width: 18,
                      ),
                    ],
                  );
                }),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.flag_outlined),
                  title: const Text('Weekly goals'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const GoalsScreen()),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.auto_stories_outlined),
                  title: const Text('Review your week'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const WeeklyReviewScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: const Text('Focus history'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const FocusHistoryScreen(),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.analytics_outlined),
                  title: const Text('Detailed insights & achievements'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const DetailedInsightsScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text(a.insight),
        ],
      ),
    );
  }
}
