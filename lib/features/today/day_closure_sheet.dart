import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/app_state.dart';
import 'task_tile.dart';

enum DayClosureChoice { closeWithoutReflection, reflect }

class DayClosureSheet extends ConsumerWidget {
  const DayClosureSheet({required this.day, super.key});
  final String day;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pending = ref
        .watch(appProvider)
        .forDay(day)
        .where((t) => t.pending)
        .toList();
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: .75,
      builder: (context, controller) => ListView(
        controller: controller,
        padding: const EdgeInsets.all(20),
        children: [
          Text(
            'Close your day with kindness',
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 8),
          const Text(
            'Complete, reschedule, cancel, or leave each unfinished intention as it is.',
          ),
          const SizedBox(height: 12),
          Text(
            pending.isEmpty
                ? 'No unfinished tasks remain.'
                : '${pending.length} unfinished tasks remain.',
          ),
          ...pending.map((task) => TaskTile(task)),
          const SizedBox(height: 16),
          const Text(
            'Reflection is optional. Closing the day preserves unfinished tasks and their actual outcomes.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context, DayClosureChoice.reflect),
            child: const Text('Reflect and close day'),
          ),
          TextButton(
            onPressed: () =>
                Navigator.pop(context, DayClosureChoice.closeWithoutReflection),
            child: const Text('Close day without reflection'),
          ),
        ],
      ),
    );
  }
}
