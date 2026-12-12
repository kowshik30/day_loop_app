import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/notifications/notification_scheduler.dart';
import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';

class FocusScreen extends ConsumerStatefulWidget {
  const FocusScreen({this.taskId, super.key});
  final String? taskId;
  @override
  ConsumerState<FocusScreen> createState() => _FocusState();
}

class _FocusState extends ConsumerState<FocusScreen>
    with WidgetsBindingObserver {
  Timer? ticker, checkpoint;
  bool working = false;
  int minutes = 25, breakMinutes = 5;
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _command('state');
      _timers();
    });
  }

  void _timers() {
    ticker?.cancel();
    checkpoint?.cancel();
    ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    checkpoint = Timer.periodic(const Duration(seconds: 15), (_) {
      if (!working) _command('checkpoint');
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _command('state');
      _timers();
    } else {
      ticker?.cancel();
      checkpoint?.cancel();
    }
  }

  @override
  void dispose() {
    ticker?.cancel();
    checkpoint?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  Future<void> _command(
    String action, {
    String phase = 'focus',
    int? duration,
  }) async {
    if (working || !mounted) return;
    setState(() => working = true);
    try {
      await guard(context, () async {
        await NotificationScheduler.channel.invokeMethod<String>('focus', {
          'action': action,
          'taskId': phase == 'break' ? null : widget.taskId,
          'phase': phase,
          'minutes': duration ?? minutes,
        });
        await ref.read(appProvider).refresh();
        ref.read(appProvider).onProductChanged?.call();
      });
    } finally {
      if (mounted) setState(() => working = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(appProvider);
    final runtime = app.focusRuntime;
    final status = runtime?['status'];
    final active = status == 'running' || status == 'paused';
    final target = runtime?['targetSeconds'] as int? ?? minutes * 60;
    final remaining = status == 'running'
        ? (((runtime!['deadline'] as num).toInt() -
                      DateTime.now().millisecondsSinceEpoch) /
                  1000)
              .ceil()
              .clamp(0, target)
        : status == 'paused'
        ? target - (runtime?['elapsedSeconds'] as int? ?? 0)
        : 0;
    final task = app.tasks.where((t) => t.id == widget.taskId).firstOrNull;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Focus timer'),
        actions: [
          IconButton(
            tooltip: 'Focus history',
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const FocusHistoryScreen()),
            ),
            icon: const Icon(Icons.history),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          Text(
            active
                ? runtime!['title']
                : task?.title ?? 'One small step at a time',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall,
          ),
          const SizedBox(height: 32),
          SizedBox(
            height: 230,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 220,
                  height: 220,
                  child: CircularProgressIndicator(
                    strokeWidth: 8,
                    value: active
                        ? 1 - remaining / target
                        : status == 'completed'
                        ? 1
                        : 0,
                    backgroundColor: Theme.of(context)
                        .colorScheme
                        .outlineVariant,
                  ),
                ),
                Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      active
                          ? '${(remaining ~/ 60).toString().padLeft(2, '0')}:${(remaining % 60).toString().padLeft(2, '0')}'
                          : status == 'completed'
                          ? 'Well done'
                          : '${minutes.toString().padLeft(2, '0')}:00',
                      style: Theme.of(context).textTheme.displaySmall,
                    ),
                    Text(
                      active
                          ? (runtime!['phase'] == 'break' ? 'Break' : 'Focus')
                          : 'Choose a manageable session',
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 32),
          if (!active) ...[
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              children: [15, 25, 45, 60]
                  .map(
                    (n) => ChoiceChip(
                      label: Text('$n min'),
                      selected: minutes == n,
                      onSelected: (_) => setState(() => minutes = n),
                    ),
                  )
                  .toList(),
            ),
            TextButton(
              onPressed: working
                  ? null
                  : () => guard(context, () async {
                      final text = await askText(
                        context,
                        'Custom focus duration',
                        initial: '$minutes',
                        label: 'Minutes (1–180)',
                      );
                      if (text != null) {
                        final value = int.tryParse(text) ?? 0;
                        if (value < 1 || value > 180) {
                          throw StateError('Choose 1–180 minutes.');
                        }
                        setState(() => minutes = value);
                      }
                    }),
              child: const Text('Custom duration'),
            ),
            FilledButton(
              onPressed: working ? null : () => _command('start'),
              child: const Text('Start focus'),
            ),
            if (status == 'completed' && runtime?['phase'] == 'focus')
              OutlinedButton(
                onPressed: working
                    ? null
                    : () => _command(
                        'start',
                        phase: 'break',
                        duration: breakMinutes,
                      ),
                child: Text('Take a $breakMinutes-minute break'),
              ),
            TextButton(
              onPressed: working
                  ? null
                  : () => guard(context, () async {
                      final text = await askText(
                        context,
                        'Break duration',
                        initial: '$breakMinutes',
                        label: 'Minutes (1–60)',
                      );
                      if (text != null) {
                        final value = int.tryParse(text) ?? 0;
                        if (value < 1 || value > 60) {
                          throw StateError('Choose 1–60 minutes.');
                        }
                        setState(() => breakMinutes = value);
                      }
                    }),
              child: const Text('Change break duration'),
            ),
          ] else ...[
            FilledButton(
              onPressed: working
                  ? null
                  : () => _command(status == 'running' ? 'pause' : 'resume'),
              child: Text(status == 'running' ? 'Pause' : 'Resume'),
            ),
            TextButton(
              onPressed: working
                  ? null
                  : () => guard(context, () async {
                      if (await confirm(
                        context,
                        'Stop this session?',
                        'Focused time so far will be saved.',
                      )) {
                        await _command('stop');
                      }
                    }),
              child: const Text('Stop and save'),
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            'Breaks do not count as focus time. Finishing a session leaves your task unchanged. Android may delay the completion notification when precise alarm access is unavailable.',
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

class FocusHistoryScreen extends ConsumerWidget {
  const FocusHistoryScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final sessions = [...ref.watch(appProvider).focusSessions]
      ..sort(
        (a, b) => (b['created'] as String).compareTo(a['created'] as String),
      );
    return Scaffold(
      appBar: AppBar(title: const Text('Focus history')),
      body: sessions.isEmpty
          ? const EmptyState(
              'A little time, well spent',
              'Your saved focus sessions will appear here.',
              icon: Icons.timer_outlined,
            )
          : ListView(
              padding: const EdgeInsets.all(20),
              children: sessions
                  .map(
                    (s) => Card(
                      child: ListTile(
                        leading: Icon(
                          s['phase'] == 'break'
                              ? Icons.coffee_outlined
                              : Icons.timer_outlined,
                        ),
                        title: Text(s['title']),
                        subtitle: Text(
                          '${friendlyDate(s['day'])} · ${s['status']}',
                        ),
                        trailing: Text(
                          '${(s['focusedSeconds'] as int? ?? 0) ~/ 60} min',
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
    );
  }
}
