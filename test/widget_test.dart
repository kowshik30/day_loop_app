import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:day_loop/app/app.dart';
import 'package:day_loop/shared/providers/app_state.dart';

import 'support.dart';

void main() {
  testWidgets('first launch shows welcome without authentication', (
    tester,
  ) async {
    final app = await memoryApp();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => app)],
        child: const DayLoopApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('Build better days, one small step at a time.'),
      findsOneWidget,
    );
    expect(find.text('Skip'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await app.db.close();
  });
  testWidgets('onboarded app has exactly five main destinations', (
    tester,
  ) async {
    final app = await memoryApp();
    app.settings.data['onboarded'] = true;
    await app.db.put('preferences', 'settings', app.settings.data);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [appProvider.overrideWith((ref) => app)],
        child: const DayLoopApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(NavigationDestination), findsNWidgets(5));
    expect(find.text('New intention'), findsOneWidget);
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    expect(find.text('Every day tells a story.'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    await app.db.close();
  });
}
