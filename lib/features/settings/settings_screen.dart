import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/models/models.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../recurring_tasks/recurring_screen.dart';
import '../today/workload.dart';
import 'notification_diagnostics_screen.dart';
import 'backup_screen.dart';
import 'sheets_sync_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key, this.setup = false});
  final bool setup;
  @override
  Widget build(BuildContext context) {
    if (setup) {
      return const SettingsDetailScreen(group: 'reminders', embedded: true);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text('Make DayLoop fit your rhythm.'),
          const SizedBox(height: 20),
          ...<({String title, String subtitle, IconData icon, Widget screen})>[
            (
              title: 'Reminders',
              subtitle: 'Daily check-ins and notification health',
              icon: Icons.notifications_outlined,
              screen: const SettingsDetailScreen(group: 'reminders'),
            ),
            (
              title: 'Planning',
              subtitle: 'Defaults, categories and recurring tasks',
              icon: Icons.event_note_outlined,
              screen: const SettingsDetailScreen(group: 'planning'),
            ),
            (
              title: 'Appearance',
              subtitle: 'Theme, feedback and motion',
              icon: Icons.palette_outlined,
              screen: const SettingsDetailScreen(group: 'appearance'),
            ),
            (
              title: 'Google Sheets',
              subtitle: 'Optional one-way sync',
              icon: Icons.table_chart_outlined,
              screen: const SheetsSyncScreen(),
            ),
            (
              title: 'Backup & data',
              subtitle: 'Encrypted backups and reports',
              icon: Icons.lock_outline,
              screen: const BackupScreen(),
            ),
            (
              title: 'About & privacy',
              subtitle: 'Your data and app information',
              icon: Icons.info_outline,
              screen: const SettingsDetailScreen(group: 'about'),
            ),
          ].map(
            (item) => Card(
              child: ListTile(
                leading: Icon(item.icon),
                title: Text(item.title),
                subtitle: Text(item.subtitle),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => item.screen),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class SettingsDetailScreen extends ConsumerWidget {
  const SettingsDetailScreen({
    required this.group,
    this.embedded = false,
    super.key,
  });
  final String group;
  final bool embedded;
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
        final t = await showTimePicker(
          context: context,
          initialTime: TimeOfDay(
            hour: s.number(key) ~/ 60,
            minute: s.number(key) % 60,
          ),
        );
        if (t != null) await app.setSetting(key, t.hour * 60 + t.minute);
      }),
    );
    Widget interval(String key, String title) => ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(title),
      subtitle: Text('${s.number(key)} minutes'),
      onTap: () => guard(context, () async {
        final text = await askText(
          context,
          title,
          initial: '${s.number(key)}',
          label: 'Minutes (1–1440)',
        );
        if (text != null) {
          final n = int.tryParse(text) ?? 0;
          if (n < 1 || n > 1440) throw StateError('Choose 1–1440 minutes.');
          await app.setSetting(key, n);
        }
      }),
    );
    final content = ListView(
      padding: const EdgeInsets.all(20),
      children: [
        if (group == 'reminders') ...[
          const Text('Choose when you would like a gentle check-in.'),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.notifications_outlined),
            title: const Text('Allow notifications'),
            onTap: () => guard(context, () async {
              final granted = await app.notifications.requestPermission();
              if (!granted) {
                if (context.mounted) {
                  showFeedback(
                    context,
                    'Notifications are off. Allow them in Android settings.',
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
                      ? 'Notifications allowed. Enabled reminders follow your schedule.'
                      : 'Reminders need attention. Open notification diagnostics.',
                );
              }
            }),
          ),
          time('morning', 'Morning planning', enabled: 'morningEnabled'),
          time('afternoon', 'Afternoon check-in', enabled: 'afternoonEnabled'),
          time('evening', 'Evening check-in', enabled: 'eveningEnabled'),
          time('review', 'End-of-day review', enabled: 'reviewEnabled'),
          ExpansionTile(
            tilePadding: EdgeInsets.zero,
            title: const Text('More reminder options'),
            children: [
              interval('noTaskInterval', 'No-task reminder interval'),
              interval('pendingInterval', 'Pending-task reminder interval'),
              interval('snooze', 'Snooze duration'),
              time('quietStart', 'Quiet hours begin'),
              time('quietEnd', 'Quiet hours end'),
              const Text('Matching quiet-hour times disable quiet hours.'),
              const SizedBox(height: 12),
              const Text('Active days'),
              Wrap(
                spacing: 4,
                children: List.generate(
                  7,
                  (i) => FilterChip(
                    label: Text(
                      ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][i],
                    ),
                    selected: (s.data['activeDays'] as List).contains(i + 1),
                    onSelected: (v) => guard(context, () async {
                      final days = List<int>.from(s.data['activeDays']);
                      v ? days.add(i + 1) : days.remove(i + 1);
                      await app.setSetting('activeDays', days);
                    }),
                  ),
                ),
              ),
              toggle('weekends', 'Weekend reminders'),
              toggle('vacation', 'Vacation mode'),
              toggle('sound', 'Notification sound'),
              toggle('vibration', 'Vibration'),
              toggle('motivation', 'Motivational messages'),
              toggle('weeklyReport', 'Weekly summary notification'),
              toggle('reflectionReminder', 'Daily reflection reminder'),
            ],
          ),
          const SectionTitle('Delivery settings'),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.alarm),
            title: const Text('Precise reminder access'),
            subtitle: const Text(
              'Optional. Android may delay reminders without it.',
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
        ],
        if (group == 'planning') ...[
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
            key: ValueKey(s.text('defaultCategory')),
            initialValue:
                app.categories.any(
                  (c) => c['name'] == s.text('defaultCategory'),
                )
                ? s.text('defaultCategory')
                : null,
            decoration: const InputDecoration(labelText: 'Default category'),
            items: app.categories
                .map(
                  (c) => DropdownMenuItem(
                    value: c['name'] as String,
                    child: Text(c['name']),
                  ),
                )
                .toList(),
            onChanged: (v) =>
                guard(context, () => app.setSetting('defaultCategory', v)),
          ),
          const SizedBox(height: 12),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Manage categories'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const CategoriesScreen()),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Recurring tasks'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const RecurringScreen()),
            ),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Today’s available time'),
            onTap: () => configureCapacity(context, app, todayKey),
          ),
          toggle(
            'autoCarry',
            'Automatically carry unfinished tasks',
            subtitle: 'Keep source history and create a linked task for today.',
          ),
        ],
        if (group == 'appearance') ...[
          DropdownButtonFormField<String>(
            key: ValueKey(s.text('theme')),
            initialValue: s.text('theme'),
            decoration: const InputDecoration(labelText: 'Theme'),
            items: [
              'system',
              'light',
              'dark',
            ].map((v) => DropdownMenuItem(value: v, child: Text(v))).toList(),
            onChanged: (v) => guard(context, () => app.setSetting('theme', v)),
          ),
          toggle('haptics', 'Gentle haptic feedback'),
          toggle('reducedMotion', 'Reduce animations'),
        ],
        if (group == 'about') ...[
          Text('DayLoop', style: Theme.of(context).textTheme.headlineMedium),
          const SizedBox(height: 8),
          const Text(
            'Small steps. Better days. A better you.\n\nCore tasks, lists, reflections and reminders work offline without an account. Google Sheets is an optional connection that uploads only the data you choose, while the app is open. There are no ads, remote analytics, location tracking or external AI services.\n\nEncrypted backups protect exported backup files. Google Sheets cells remain readable. Uninstalling can remove local data; keep a backup somewhere safe.\n\nVersion 1.1.0',
          ),
          TextButton(
            onPressed: () =>
                showLicensePage(context: context, applicationName: 'DayLoop'),
            child: const Text('Open-source licenses'),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
    return embedded
        ? content
        : Scaffold(
            appBar: AppBar(
              title: Text(
                {
                  'reminders': 'Reminders',
                  'planning': 'Planning',
                  'appearance': 'Appearance',
                  'about': 'About & privacy',
                }[group]!,
              ),
            ),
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
