import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class ReflectionScreen extends ConsumerStatefulWidget {
  const ReflectionScreen(this.day, {this.closeDayOnSave = false, super.key});
  final bool closeDayOnSave;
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
  bool saving = false;
  bool empty = false;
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
    appBar: AppBar(
      title: Text(
        widget.closeDayOnSave
            ? 'Reflect and close your day'
            : 'A moment to reflect',
      ),
    ),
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
        if (empty)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Semantics(
              liveRegion: true,
              child: const Text(
                'Write a little in at least one field, or go back to close without a reflection.',
              ),
            ),
          ),
        FilledButton(
          onPressed: saving
              ? null
              : () => guard(context, () async {
                  if (!controllers.values.any(
                    (c) => c.text.trim().isNotEmpty,
                  )) {
                    setState(() => empty = true);
                    return;
                  }
                  setState(() {
                    saving = true;
                    empty = false;
                  });
                  try {
                    await ref.read(appProvider).repository.saveReflection(
                      widget.day,
                      {
                        for (final e in controllers.entries)
                          e.key: e.value.text.trim(),
                        'reason': reason,
                      },
                      closeDay: widget.closeDayOnSave,
                    );
                    if (context.mounted) {
                      Navigator.pop(context, true);
                    }
                  } finally {
                    if (mounted) setState(() => saving = false);
                  }
                }),
          child: Text(
            saving
                ? 'Saving…'
                : widget.closeDayOnSave
                ? 'Save reflection and close day'
                : 'Save reflection',
          ),
        ),
      ],
    ),
  );
}
