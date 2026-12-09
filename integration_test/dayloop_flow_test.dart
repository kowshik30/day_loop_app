import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:day_loop/main.dart' as application;

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  testWidgets('onboard, create an intention, then visit history', (
    tester,
  ) async {
    await application.main();
    await tester.pumpAndSettle();
    final skip = find.text('Skip');
    if (skip.evaluate().isNotEmpty) {
      await tester.tap(skip);
      await tester.pumpAndSettle();
    }
    await tester.tap(find.text('New intention'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'A meaningful small step',
    );
    await tester.ensureVisible(find.text('Save intention'));
    await tester.tap(find.text('Save intention'));
    await tester.pumpAndSettle();
    expect(find.text('A meaningful small step'), findsWidgets);
    await tester.tap(find.text('Calendar'));
    await tester.pumpAndSettle();
    expect(find.text('Every day tells a story.'), findsOneWidget);
  });
}
