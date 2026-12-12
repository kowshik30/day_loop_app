import 'package:flutter/material.dart';

import '../../core/database/growth_repository.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

Future<void> configureCapacity(
  BuildContext context,
  AppState app,
  String day,
) async {
  final old = app.capacities.where((c) => c['id'] == day).firstOrNull;
  final controller = TextEditingController(
    text: old?['minutes']?.toString() ?? '',
  );
  await showDialog(
    context: context,
    builder: (c) => AlertDialog(
      title: const Text('Available time'),
      content: TextField(
        controller: controller,
        keyboardType: TextInputType.number,
        decoration: const InputDecoration(
          labelText: 'Minutes available for tasks',
          hintText: 'For example, 120',
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => guard(c, () async {
            await app.repository.setCapacity(day, null);
            if (c.mounted) Navigator.pop(c);
          }),
          child: const Text('Clear'),
        ),
        FilledButton(
          onPressed: () => guard(c, () async {
            await app.repository.setCapacity(
              day,
              int.tryParse(controller.text) ?? 0,
            );
            if (c.mounted) Navigator.pop(c);
          }),
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

String workloadLabel(AppState app, String day) {
  final capacity = app.capacities.where((c) => c['id'] == day).firstOrNull;
  if (capacity == null) return '';
  final tasks = app.forDay(day).where((t) => t.pending && !t.deleted).toList();
  final minutes = tasks.fold<int>(0, (v, t) => v + (t.estimatedMinutes ?? 0)),
      available = capacity['minutes'] as int;
  final unknown = tasks.where((t) => t.estimatedMinutes == null).length;
  return '$minutes of $available min planned${minutes > available ? ' · A smaller plan may help' : ''}${unknown > 0 ? ' · $unknown without an estimate' : ''}';
}
