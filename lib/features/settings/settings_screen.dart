import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../../core/backup/backup_service.dart';
import '../../core/export/export_screen.dart';
import '../recurring_tasks/recurring_screen.dart';
import 'notification_diagnostics_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key, this.setup = false});
  final bool setup;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider), s = ref.watch(appProvider).settings;
    Widget toggle(String key, String title, {String? subtitle}) =>
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: subtitle == null ? null : Text(subtitle),
          value: s.flag(key),
          onChanged: (v) => guard(context, () => app.setSetting(key, v)),
        );
    Widget time(String key, String title, {String? enabled}) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text(
        TimeOfDay(
          hour: s.number(key) ~/ 60,
          minute: s.number(key) % 60,
        ).format(context),
      ),
      trailing: enabled == null
          ? const Icon(Icons.schedule)
          : Switch(
              value: s.flag(enabled),
              onChanged: (v) =>
                  guard(context, () => app.setSetting(enabled, v)),
            ),
      onTap: () => guard(context, () async {
        final value = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(
            hour: s.number(key) ~/ 60,
            minute: s.number(key) % 60,
          ),
        );
        if (value != null) {
          await app.setSetting(key, value.hour * 60 + value.minute);
        }
      }),
    );
    Widget interval(String key, String title) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text('${s.number(key)} minutes'),
      trailing: const Icon(Icons.tune),
      onTap: () => guard(context, () async {
        final value = await askText(
          context,
          title,
          initial: '${s.number(key)}',
          label: 'Minutes (1–1440)',
        );
        if (value == null) {
          return;
        }
        final n = int.tryParse(value);
        if (n == null || n < 1 || n > 1440) {
          throw StateError('Enter a value from 1 to 1440 minutes.');
        }
        await app.setSetting(key, n);
      }),
    );
    final content = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          'Make room for your rhythm.',
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SectionTitle('Your daily check-ins'),
        time('morning', 'Morning planning', enabled: 'morningEnabled'),
        time('afternoon', 'Afternoon check-in', enabled: 'afternoonEnabled'),
        time('evening', 'Evening check-in', enabled: 'eveningEnabled'),
        time('review', 'End-of-day review', enabled: 'reviewEnabled'),
        const SectionTitle('Gentle reminders'),
        interval('noTaskInterval', 'No-task reminder interval'),
        interval('pendingInterval', 'Pending-task reminder interval'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Snooze duration'),
          subtitle: Text('${s.number('snooze')} minutes'),
          onTap: () => showDialog(
            context: context,
            builder: (c) => SimpleDialog(
              title: const Text('Snooze for…'),
              children: [
                ...[15, 30, 60].map(
                  (n) => SimpleDialogOption(
                    onPressed: () {
                      Navigator.pop(c);
                      guard(context, () => app.setSetting('snooze', n));
                    },
                    child: Text('$n minutes'),
                  ),
                ),
                SimpleDialogOption(
                  onPressed: () {
                    Navigator.pop(c);
                    guard(context, () async {
                      final v = await askText(
                        context,
                        'Custom snooze',
                        label: 'Minutes',
                      );
                      if (v != null) {
                        final n = int.tryParse(v);
                        if (n == null || n < 1 || n > 1440) {
                          throw StateError('Choose 1–1440 minutes');
                        }
                        await app.setSetting('snooze', n);
                      }
                    });
                  },
                  child: const Text('Custom…'),
                ),
              ],
            ),
          ),
        ),
        time('quietStart', 'Quiet hours begin'),
        time('quietEnd', 'Quiet hours end'),
        const Text(
          'When start and end match, quiet hours are disabled.',
          style: TextStyle(fontSize: 12),
        ),
        const SizedBox(height: 8),
        const Text('Active days'),
        Wrap(
          spacing: 4,
          children: List.generate(
            7,
            (i) => FilterChip(
              label: Text(['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i]),
              selected: (s.data['activeDays'] as List).contains(i + 1),
              onSelected: (v) => guard(context, () async {
                final list = List<int>.from(s.data['activeDays']);
                v ? list.add(i + 1) : list.remove(i + 1);
                await app.setSetting('activeDays', list);
              }),
            ),
          ),
        ),
        toggle('weekends', 'Weekend reminders'),
        toggle(
          'vacation',
          'Vacation mode',
          subtitle: 'Pause routine reminders while you take a break',
        ),
        toggle(
          'sound',
          'Notification sound',
          subtitle: 'Applies to newly created notification channels',
        ),
        toggle('vibration', 'Vibration'),
        toggle('motivation', 'Motivational messages'),
        toggle('weeklyReport', 'Weekly report notification'),
        toggle('reflectionReminder', 'Daily reflection reminder'),
        if (!setup) ...[
          const SectionTitle('Plan your way'),
          DropdownButtonFormField<String>(
            key: ValueKey(s.text('defaultPriority')),
            initialValue: s.text('defaultPriority'),
            decoration: const InputDecoration(labelText: 'Default priority'),
            items: priorities
                .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                .toList(),
            onChanged: (v) =>
                guard(context, () => app.setSetting('defaultPriority', v)),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue:
                app.categories.any(
                  (c) => c['name'] == s.text('defaultCategory'),
                )
                ? s.text('defaultCategory')
                : null,
            decoration: const InputDecoration(labelText: 'Default category'),
            items: app.categories
                .map(
                  (p) => DropdownMenuItem(
                    value: p['name'] as String,
                    child: Text(p['name']),
                  ),
                )
                .toList(),
            onChanged: (v) =>
                guard(context, () => app.setSetting('defaultCategory', v)),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.category_outlined),
            title: const Text('Manage categories'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CategoriesScreen()),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.repeat),
            title: const Text('Recurring intentions'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecurringScreen()),
            ),
          ),
          toggle(
            'autoCarry',
            'Automatically carry unfinished tasks',
            subtitle: 'Creates a linked task and preserves the source outcome',
          ),
          const SectionTitle('A comfortable space'),
          DropdownButtonFormField<String>(
            key: ValueKey(s.text('theme')),
            initialValue: s.text('theme'),
            decoration: const InputDecoration(labelText: 'Appearance'),
            items: [
              'system',
              'light',
              'dark',
            ].map((p) => DropdownMenuItem(value: p, child: Text(p))).toList(),
            onChanged: (v) => guard(context, () => app.setSetting('theme', v)),
          ),
          toggle('haptics', 'Gentle haptic feedback'),
          toggle('reducedMotion', 'Reduce animations'),
          const SectionTitle('Your data, in your hands'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.ios_share),
            title: const Text('Export history · PDF & Excel'),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ExportScreen()),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.save_outlined),
            title: const Text('Create local backup'),
            subtitle: const Text(
              'A complete versioned copy, separate from reports',
            ),
            onTap: () => guard(context, () async {
              final saved = await BackupService(app).backup();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(saved ? 'Backup saved' : 'Backup cancelled'),
                  ),
                );
              }
            }),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.settings_backup_restore),
            title: const Text('Restore local backup'),
            onTap: () => guard(context, () async {
              final service = BackupService(app);
              final data = await service.chooseRestore();
              if (data == null || !context.mounted) {
                return;
              }
              if (await confirm(
                context,
                'Replace local DayLoop data?',
                'This validated backup replaces your tasks, checklists, history and preferences. Create a backup of the current data first if you need to keep it.',
              )) {
                await service.restore(data);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Backup restored. Reminders recalculated.'),
                    ),
                  );
                }
              }
            }),
          ),
        ],
        const SectionTitle('Notification reliability'),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Allow notifications'),
          subtitle: const Text(
            'Friendly check-ins need Android notification permission.',
          ),
          onTap: () => guard(context, () async {
            final granted = await app.notifications.requestPermission();
            if (!granted) {
              if (context.mounted) {
                showFeedback(
                  context,
                  'Notifications are off. You can allow them in Android settings.',
                  action: SnackBarAction(
                    label: 'Settings',
                    onPressed: () => guard(
                      context,
                      app.notifications.openNotificationSettings,
                    ),
                  ),
                );
              }
              return;
            }
            final scheduled = await app.reconcileReminders();
            if (context.mounted) {
              showFeedback(
                context,
                scheduled
                    ? 'Notifications allowed. Enabled reminders will follow your daily schedule.'
                    : 'Notifications allowed, but reminders need attention. Open notification diagnostics.',
              );
            }
          }),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.alarm),
          title: const Text('Precise reminder access'),
          subtitle: const Text(
            'Optional. Without access, Android may deliver reminders later.',
          ),
          onTap: () => guard(context, app.notifications.requestExactAccess),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.fact_check_outlined),
          title: const Text('Notification diagnostics'),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => const NotificationDiagnosticsScreen(),
            ),
          ),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.notification_add_outlined),
          title: const Text('Send test notification'),
          onTap: () => guard(context, app.notifications.testNotification),
        ),
        if (!setup) ...[
          const SectionTitle('Privacy & about'),
          const Card(
            child: Padding(
              padding: EdgeInsets.all(20),
              child: Text(
                'DayLoop works fully offline. No accounts, advertising, tracking, location access, backend or external AI services. Your tasks, reflections and checklists stay in app-private storage. Reports and backups leave the app only when you choose to save or share them.\n\nUninstalling DayLoop can remove local data. Keep a local backup somewhere safe.\n\nDayLoop 1.0.0\nSmall steps. Better days. A better you.',
              ),
            ),
          ),
        ],
        const SizedBox(height: 32),
      ],
    );
    return setup
        ? content
        : Scaffold(
            appBar: AppBar(title: const Text('Your rhythm')),
            body: content,
          );
  }
}

class CategoriesScreen extends ConsumerWidget {
  const CategoriesScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Categories')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => guard(context, () async {
          final name = await askText(context, 'New category');
          if (name == null) {
            return;
          }
          if (app.categories.any((c) => c['name'] == name)) {
            throw StateError('Category already exists');
          }
          await app.run(
            () => app.db.put('categories', uuid.v4(), {'name': name}),
          );
        }),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        children: app.categories
            .map(
              (category) => ListTile(
                title: Text(category['name']),
                onTap: () => guard(context, () async {
                  final name = await askText(
                    context,
                    'Rename category',
                    initial: category['name'],
                  );
                  if (name != null) {
                    if (app.categories.any(
                      (c) => c['id'] != category['id'] && c['name'] == name,
                    )) {
                      throw StateError('Category already exists');
                    }
                    await app.run(() async {
                      await app.db.put('categories', category['id'], {
                        'name': name,
                      });
                      if (app.settings.text('defaultCategory') ==
                          category['name']) {
                        app.settings.data['defaultCategory'] = name;
                        await app.db.put(
                          'preferences',
                          'settings',
                          app.settings.data,
                        );
                      }
                    });
                  }
                }),
                trailing: IconButton(
                  tooltip: 'Remove category',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => guard(context, () async {
                    if (app.categories.length == 1) {
                      throw StateError('Keep at least one category');
                    }
                    if (await confirm(
                      context,
                      'Remove category?',
                      'Historical task categories remain unchanged.',
                    )) {
                      await app.run(() async {
                        await app.db.remove('categories', category['id']);
                        if (app.settings.text('defaultCategory') ==
                            category['name']) {
                          app.settings.data['defaultCategory'] = app.categories
                              .firstWhere(
                                (c) => c['id'] != category['id'],
                              )['name'];
                          await app.db.put(
                            'preferences',
                            'settings',
                            app.settings.data,
                          );
                        }
                      });
                    }
                  }),
                ),
              ),
            )
            .toList(),
      ),
    );
  }
}
