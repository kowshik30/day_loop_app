import 'package:day_loop/features/reflections/reflection_screen.dart';
import 'package:day_loop/features/today/day_closure_sheet.dart';
import 'package:day_loop/features/today/today_screen.dart';
import 'package:day_loop/shared/models/models.dart';
import 'package:day_loop/shared/providers/app_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support.dart';

Future<void> host(WidgetTester tester, AppState app, Widget screen) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [appProvider.overrideWith((ref) => app)],
      child: MaterialApp(home: screen),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'task feedback expires with Undo still available during its duration',
    (tester) async {
      final app = await memoryApp();
      app.settings.data['haptics'] = false;
      await app.repository.saveTask(
        Task(id: 'one', title: 'Read a page', day: todayKey),
      );
      await host(tester, app, const TodayScreen());
      await tester.tap(find.byType(Checkbox).first);
      await tester.pumpAndSettle();
      expect(find.text('A small win. Well done.'), findsOneWidget);
      expect(find.text('Undo'), findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('A small win. Well done.'), findsNothing);
      expect(app.tasks.single.status, 'completed');
      await tester.pumpWidget(const SizedBox());
      await app.db.close();
    },
  );

  testWidgets('dismissing the closure sheet does not close the day', (
    tester,
  ) async {
    final app = await memoryApp();
    await host(tester, app, const TodayScreen());
    await tester.tap(find.byType(PopupMenuButton<String>).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Close my day'));
    await tester.pumpAndSettle();
    expect(find.byType(DayClosureSheet), findsOneWidget);
    Navigator.of(tester.element(find.byType(DayClosureSheet))).pop();
    await tester.pumpAndSettle();
    expect(
      app.days.where((d) => d['id'] == todayKey).firstOrNull?['closedAt'],
      isNull,
    );
    await tester.pumpWidget(const SizedBox());
    await app.db.close();
  });

  testWidgets('empty reflection cannot save or close the day', (tester) async {
    final app = await memoryApp();
    await host(tester, app, ReflectionScreen(todayKey, closeDayOnSave: true));
    final save = find.text('Save reflection and close day');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(app.reflections, isEmpty);
    expect(
      app.days.where((d) => d['id'] == todayKey).firstOrNull?['closedAt'],
      isNull,
    );
    expect(
      find.textContaining('Write a little in at least one field'),
      findsOneWidget,
    );
    await tester.pumpWidget(const SizedBox());
    await app.db.close();
  });
}
