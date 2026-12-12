import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/sync/sheets_sync.dart';
import '../../shared/widgets/common.dart';

class SheetsSyncScreen extends ConsumerWidget {
  const SheetsSyncScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sync = ref.watch(sheetsSyncProvider);
    final working = sync.status == SyncStatus.syncing;
    return Scaffold(
      appBar: AppBar(title: const Text('Google Sheets')),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Your progress, in a spreadsheet.',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 12),
          const Text(
            'Optional one-way sync from this phone. Make changes in DayLoop; edits in app-managed sheet tabs can be replaced. Your app keeps working offline.',
          ),
          const SizedBox(height: 20),
          Card(
            child: ListTile(
              leading: Icon(
                sync.connected
                    ? Icons.cloud_done_outlined
                    : Icons.cloud_off_outlined,
              ),
              title: Text(sync.label),
              subtitle: Text(
                '${sync.pending} queued changes${sync.connection['lastSync'] == null ? '' : '\nLast success: ${DateTime.tryParse(sync.connection['lastSync'])?.toLocal()}'}',
              ),
            ),
          ),
          if (working) ...[
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            Text('${(sync.progress * 100).round()}%'),
          ],
          if (sync.error != null)
            ExpansionTile(
              title: const Text('Connection details'),
              children: [SelectableText(sync.error!)],
            ),
          const SizedBox(height: 16),
          if (!sync.connected || sync.status == SyncStatus.needsAuthorization)
            FilledButton(
              onPressed: working
                  ? null
                  : () => guard(context, () => sync.connect()),
              child: Text(
                sync.connection['spreadsheetId'] == null
                    ? 'Connect and create spreadsheet'
                    : 'Reconnect Google Sheets',
              ),
            ),
          if (sync.connected) ...[
            FilledButton.icon(
              onPressed: working ? null : () => sync.syncNow(interactive: true),
              icon: const Icon(Icons.sync),
              label: const Text('Sync now'),
            ),
            OutlinedButton.icon(
              onPressed: working
                  ? null
                  : () => guard(context, sync.openSpreadsheet),
              icon: const Icon(Icons.open_in_new),
              label: const Text('Open spreadsheet'),
            ),
          ],
          const SectionTitle('What gets copied'),
          const Text(
            'Tasks, checklists, history, goals, templates and focus sessions. Notification configuration and credentials stay on your phone.',
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include private notes'),
            subtitle: const Text(
              'Also includes descriptions and checklist notes',
            ),
            value: sync.connection['includeNotes'] == true,
            onChanged: working
                ? null
                : (v) => guard(context, () => sync.privacy('includeNotes', v)),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Include reflections'),
            subtitle: const Text(
              'Daily reflections and written weekly reviews',
            ),
            value: sync.connection['includeReflections'] == true,
            onChanged: working
                ? null
                : (v) => guard(
                    context,
                    () => sync.privacy('includeReflections', v),
                  ),
          ),
          const Text(
            'Turning a switch off clears those fields during the next successful sync. Copies already shared or retained in Google version history cannot be recalled.',
          ),
          const SectionTitle('Sync behavior'),
          const Text(
            'Updates upload while DayLoop is open. Changes made from a widget or notification upload when you next open the app. Offline changes stay safely queued.',
          ),
          if (sync.connection['spreadsheetId'] != null) ...[
            TextButton(
              onPressed: working
                  ? null
                  : () => guard(context, () async {
                      if (await confirm(
                        context,
                        'Create a new spreadsheet?',
                        'Your previous spreadsheet is kept. A new one will receive the current local dataset.',
                      )) {
                        await sync.connect(newSpreadsheet: true);
                      }
                    }),
              child: const Text('Create another spreadsheet'),
            ),
            TextButton(
              onPressed: working ? null : () => guard(context, sync.disconnect),
              child: const Text('Disconnect'),
            ),
          ],
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
