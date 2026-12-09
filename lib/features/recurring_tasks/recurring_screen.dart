import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/app_state.dart';
import '../../shared/models/models.dart';
import '../../shared/widgets/common.dart';

class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(appProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Recurring intentions')),
      body: app.recurrence.isEmpty
          ? const EmptyState(
              'Build a gentle rhythm',
              'Choose Repeat when creating a task to start a recurring intention.',
              icon: Icons.repeat,
            )
          : ListView(
              children: app.recurrence
                  .map(
                    (r) => Card(
                      child: ListTile(
                        title: Text(r['task']['title']),
                        subtitle: Text(
                          '${r['rule']['kind']} · ${r['paused'] == true ? 'Paused' : 'Active'}\n${r['start']} → ${r['rule']['end'] ?? 'Ongoing'}',
                        ),
                        trailing: Switch(
                          value: r['paused'] != true,
                          onChanged: (v) => guard(context, () async {
                            await app.run(
                              () => app.db.put('recurrence', r['id'], {
                                ...r,
                                'paused': !v,
                                if (v) 'resumeStart': todayKey,
                              }),
                            );
                            await app.repository.maintenance();
                          }),
                        ),
                        onTap: () => guard(context, () async {
                          final end = await pickDay(
                            context,
                            initial: r['rule']['end'],
                          );
                          if (end != null) {
                            await app.run(
                              () => app.db.put('recurrence', r['id'], {
                                ...r,
                                'rule': {
                                  ...Map<String, dynamic>.from(r['rule']),
                                  'end': end,
                                },
                              }),
                            );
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
