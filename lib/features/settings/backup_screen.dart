import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/backup/backup_service.dart';
import '../../core/sync/sheets_sync.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../../core/export/export_screen.dart';

Future<String?> backupPassword(
  BuildContext context, {
  bool creating = false,
}) async {
  final first = TextEditingController(), second = TextEditingController();
  String? error;
  return showDialog<String>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: Text(creating ? 'Protect your backup' : 'Unlock backup'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (creating)
                const Padding(
                  padding: EdgeInsets.only(bottom: 16),
                  child: Text(
                    'Use at least 12 characters. Keep this password safe; it cannot be recovered.',
                  ),
                ),
              TextField(
                controller: first,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                decoration: const InputDecoration(labelText: 'Password'),
              ),
              if (creating) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: second,
                  obscureText: true,
                  autocorrect: false,
                  enableSuggestions: false,
                  decoration: const InputDecoration(
                    labelText: 'Confirm password',
                  ),
                ),
              ],
              if (error != null) Text(error!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (first.text.isEmpty ||
                  first.text.length > 1024 ||
                  creating &&
                      (first.text.length < 12 || first.text != second.text)) {
                set(
                  () => error = creating
                      ? 'Use 12–1024 characters and matching passwords.'
                      : 'Enter your password.',
                );
                return;
              }
              Navigator.pop(c, first.text);
            },
            child: Text(creating ? 'Create backup' : 'Unlock'),
          ),
        ],
      ),
    ),
  );
}

class BackupScreen extends ConsumerStatefulWidget {
  const BackupScreen({super.key});
  @override
  ConsumerState<BackupScreen> createState() => _BackupState();
}

class _BackupState extends ConsumerState<BackupScreen> {
  bool busy = false;
  Future<void> _work(Future<void> Function() action) async {
    setState(() => busy = true);
    try {
      await guard(context, action);
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Backup & data')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Encrypted backups contain your full local history. PDF and Excel are readable reports, separate from backups.',
          ),
          const SizedBox(height: 16),
          if (busy) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            const Text('Preparing your data securely…'),
          ],
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.lock_outline),
            title: const Text('Create encrypted backup'),
            onTap: busy
                ? null
                : () => _work(() async {
                    final password = await backupPassword(
                      context,
                      creating: true,
                    );
                    if (password == null) return;
                    final saved = await BackupService(app).backup(password);
                    if (context.mounted) {
                      showFeedback(
                        context,
                        saved ? 'Encrypted backup saved.' : 'Backup cancelled.',
                      );
                    }
                  }),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.restore_outlined),
            title: const Text('Restore a backup'),
            subtitle: const Text('Encrypted backups and previous JSON backups'),
            onTap: busy
                ? null
                : () => _work(() async {
                    final service = BackupService(app);
                    final data = await service.chooseRestore(
                      password: () => backupPassword(context),
                    );
                    if (data == null || !context.mounted) return;
                    if (await confirm(
                      context,
                      'Replace local data?',
                      'This backup replaces local tasks and history. Google Sheets sync will be disconnected until you reconnect.',
                    )) {
                      await ref.read(sheetsSyncProvider).disconnect();
                      await service.restore(data);
                      if (context.mounted) {
                        showFeedback(
                          context,
                          'Backup restored. Sheets sync is disconnected.',
                        );
                      }
                    }
                  }),
          ),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.ios_share),
            title: const Text('Export PDF or Excel'),
            onTap: busy
                ? null
                : () => Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const ExportScreen()),
                  ),
          ),
          const SizedBox(height: 24),
          const Text(
            'Backups stay at the destination you select. Passwords and Google credentials are never included. Uninstalling DayLoop can remove local data, so keep a backup somewhere safe.',
          ),
        ],
      ),
    );
  }
}
