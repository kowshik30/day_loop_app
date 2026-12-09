import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class ReflectionScreen extends ConsumerStatefulWidget {
  const ReflectionScreen(this.day, {super.key});
  final String day;
  @override
  ConsumerState<ReflectionScreen> createState() => _ReflectionState();
}

class _ReflectionState extends ConsumerState<ReflectionScreen> {
  static const fields = {
    'mood': 'How was your day?',
    'well': 'What went well?',
    'incomplete': 'Why were some tasks incomplete?',
    'improve': 'What can you improve tomorrow?',
    'grateful': 'What are you grateful for today?',
  };
  late Map<String, TextEditingController> controllers;
  String reason = 'Other';
  @override
  void initState() {
    super.initState();
    final old =
        ref
            .read(appProvider)
            .reflections
            .where((r) => r['id'] == widget.day)
            .firstOrNull ??
        {};
    controllers = {
      for (final f in fields.keys) f: TextEditingController(text: old[f] ?? ''),
    };
    reason = old['reason'] ?? 'Other';
  }

  @override
  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('A moment to reflect')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Text(
          friendlyDate(widget.day),
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 8),
        const Text(
          'Progress still counts. These reflections are just for you.',
        ),
        ...fields.entries.map(
          (e) => Padding(
            padding: const EdgeInsets.only(top: 16),
            child: TextField(
              controller: controllers[e.key],
              maxLines: 3,
              decoration: InputDecoration(labelText: e.value),
            ),
          ),
        ),
        const SizedBox(height: 16),
        DropdownButtonFormField<String>(
          initialValue: reason,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'A reason, if it helps'),
          items: [
            'Not enough time',
            'Unexpected work',
            'Procrastination',
            'Low energy',
            'Planned too many tasks',
            'Lack of clarity',
            'Task no longer necessary',
            'Other',
          ].map((s) => DropdownMenuItem(value: s, child: Text(s))).toList(),
          onChanged: (v) => reason = v!,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: () => guard(context, () async {
            await ref.read(appProvider).repository.saveReflection(widget.day, {
              for (final e in controllers.entries) e.key: e.value.text.trim(),
              'reason': reason,
            });
            if (context.mounted) {
              Navigator.pop(context);
            }
          }),
          child: const Text('Save reflection'),
        ),
      ],
    ),
  );
}
