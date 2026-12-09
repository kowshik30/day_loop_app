import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../shared/providers/app_state.dart';
import '../../shared/widgets/common.dart';
import '../settings/settings_screen.dart';

class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});
  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingState();
}

class _OnboardingState extends ConsumerState<OnboardingScreen> {
  final controller = PageController();
  int page = 0;
  static const titles = [
    'Build better days, one small step at a time.',
    'Start every morning with intention.',
    'Friendly reminders to keep you moving.',
    'Remember what matters, wherever you go.',
    'Your progress tells a story.',
  ];
  static const descriptions = [
    'Welcome to DayLoop. Small steps. Better days. A better you.',
    'Capture your thoughts, plan what matters, and give your Top 3 a little extra focus.',
    'Gentle, state-aware check-ins meet you where you are. You choose your rhythm.',
    'From supermarket trips to personal routines, your reusable checklists are ready.',
    'Reflect, celebrate small wins, and keep your history entirely on your device.',
  ];
  static const icons = [
    Icons.spa_outlined,
    Icons.wb_sunny_outlined,
    Icons.notifications_active_outlined,
    Icons.checklist,
    Icons.insights_outlined,
  ];
  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  Future<void> finish() =>
      guard(context, () => ref.read(appProvider).setSetting('onboarded', true));
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('DayLoop'),
      actions: [TextButton(onPressed: finish, child: const Text('Skip'))],
    ),
    body: Column(
      children: [
        Expanded(
          child: PageView(
            controller: controller,
            onPageChanged: (v) => setState(() => page = v),
            children: [
              ...List.generate(
                5,
                (i) => Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(40),
                          decoration: BoxDecoration(
                            color: Theme.of(context)
                                .colorScheme
                                .primaryContainer,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            icons[i],
                            size: 80,
                            color: Theme.of(context).colorScheme.primary,
                          ),
                        ),
                        const SizedBox(height: 40),
                        Text(
                          titles[i],
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineMedium
                              ?.copyWith(fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 20),
                        Text(
                          descriptions[i],
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodyLarge,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SettingsScreen(setup: true),
            ],
          ),
        ),
        SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(
                    6,
                    (i) => Container(
                      width: page == i ? 24 : 7,
                      height: 7,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        color: page == i
                            ? Theme.of(context).colorScheme.primary
                            : Theme.of(context).colorScheme.outlineVariant,
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: page == 5
                        ? finish
                        : () => controller.nextPage(
                            duration: const Duration(milliseconds: 250),
                            curve: Curves.easeOut,
                          ),
                    child: Text(page == 5 ? 'Begin my DayLoop' : 'Continue'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    ),
  );
}
