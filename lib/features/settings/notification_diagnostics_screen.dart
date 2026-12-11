import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class NotificationDiagnosticsScreen extends ConsumerStatefulWidget {
  const NotificationDiagnosticsScreen({super.key});
  @override
  ConsumerState<NotificationDiagnosticsScreen> createState() =>
      _DiagnosticsState();
}

class _DiagnosticsState extends ConsumerState<NotificationDiagnosticsScreen> {
  late Future<Map<String, dynamic>> details;
  bool loading = false;

  @override
  void initState() {
    super.initState();
    details = _load();
  }

  Future<Map<String, dynamic>> _load({bool recalculate = false}) async {
    final app = ref.read(appProvider);
    if (recalculate) await app.reconcileReminders();
    final permissions = await app.notifications.diagnostics();
    final records = await app.db.objects('notification_records');
    final logs = await app.db.objects('notification_logs');
    logs.sort((a, b) => (b['at'] as String).compareTo(a['at'] as String));
    return {
      'permissions': permissions,
      'records': records,
      'logs': logs.take(20).toList(),
    };
  }

  Future<void> _recalculate() async {
    final next = _load(recalculate: true);
    setState(() {
      loading = true;
      details = next;
    });
    try {
      await next;
    } catch (_) {
      /* FutureBuilder presents the error. */
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final summary = app.summary(todayKey);
    return Scaffold(
      appBar: AppBar(title: const Text('Notification diagnostics')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: details,
        builder: (context, snapshot) {
          if (!snapshot.hasData && !snapshot.hasError) {
            return const Center(child: CircularProgressIndicator());
          }
          final data = snapshot.data;
          final records = (data?['records'] as List? ?? [])
              .cast<Map<String, dynamic>>();
          final health = records
              .where((r) => r['id'] == 'scheduler-health')
              .firstOrNull;
          final failure = records
              .where((r) => r['id'] == 'scheduler-error')
              .firstOrNull;
          final alarms =
              records
                  .where(
                    (r) =>
                        (r['id'] as String).startsWith('scheduled:') &&
                        r['at'] is num,
                  )
                  .toList()
                ..sort((a, b) => (a['at'] as num).compareTo(b['at'] as num));
          const names = {
            'morning': 'Morning planning',
            'afternoon': 'Afternoon check-in',
            'evening': 'Evening check-in',
            'review': 'End-of-day review',
            'reflection': 'Daily reflection',
            'weekly': 'Weekly summary',
          };
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (loading) const LinearProgressIndicator(),
              if (snapshot.hasError)
                Text('Could not read diagnostics: ${snapshot.error}'),
              Text(
                health?['status'] ??
                    'Recalculate reminders to check their status.',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              if (failure != null)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text('Last scheduling error: ${failure['error']}'),
                  ),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: loading ? null : _recalculate,
                icon: const Icon(Icons.refresh),
                label: const Text('Recalculate reminders'),
              ),
              const SectionTitle('Android permissions'),
              ...Map<String, dynamic>.from(data?['permissions'] ?? {}).entries
                  .map(
                    (e) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(e.key),
                      subtitle: Text(e.value.toString()),
                    ),
                  ),
              TextButton(
                onPressed: () =>
                    guard(context, app.notifications.openNotificationSettings),
                child: const Text('Open Android notification settings'),
              ),
              const SectionTitle('Scheduled reminders'),
              if (alarms.isEmpty)
                const Text(
                  'No routine alarms are recorded. Check notification permission, enabled check-ins, active days and vacation mode, then recalculate.',
                ),
              ...alarms.map((alarm) {
                final date = DateTime.fromMillisecondsSinceEpoch(
                  (alarm['at'] as num).toInt(),
                );
                return ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.alarm),
                  title: Text(
                    names[alarm['kind']] ?? alarm['kind'] ?? 'Reminder',
                  ),
                  subtitle: Text(
                    '${DateFormat('EEE, d MMM · h:mm a').format(date)}\n${alarm['mode'] ?? ''}${date.isBefore(DateTime.now()) ? '\nWaiting for Android delivery — recalculate if it stays overdue.' : ''}',
                  ),
                );
              }),
              const SectionTitle('Today’s reminder rules'),
              Text(
                '${summary.planned} planned · ${summary.pending} pending · ${summary.completed} completed',
              ),
              const SizedBox(height: 8),
              const Text(
                'Morning planning repeats only when no tasks are planned. Afternoon and evening check-ins require pending tasks. End-of-day review uses your actual progress. Rest days, quiet hours, active days and vacation mode are respected.',
              ),
              const SectionTitle('Recent activity'),
              ...((data?['logs'] as List?) ?? []).map(
                (log) => ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(log['event'] ?? ''),
                  subtitle: Text(log['at'] ?? ''),
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Android may delay inexact alarms. Force-stop prevents delivery until DayLoop is reopened. Battery restrictions and Doze can also delay notifications.',
              ),
            ],
          );
        },
      ),
    );
  }
}
