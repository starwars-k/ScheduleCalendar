// This is a basic Flutter widget test.
//
// To perform an interaction with a widget in your test, use the WidgetTester
// utility in the flutter_test package. For example, you can send tap and scroll
// gestures. You can also use WidgetTester to find child widgets in the widget
// tree, read text, and verify that the values of widget properties are correct.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:calendar_frontend/login_page.dart';

void main() {
  testWidgets(
    'LoginPage language toggle renders, switches en/ja, and has top Y coordinate at least 44.0',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LoginPage(
            backendBaseUrl: 'http://localhost:8080',
            onLoginSuccess: (_, __, ___, ____) {},
          ),
        ),
      );

      // Verify language toggle renders initially as English
      final toggleFinder = find.text('English');
      expect(toggleFinder, findsOneWidget);

      // Verify top Y coordinate is >= 44.0
      final topLeft = tester.getTopLeft(toggleFinder);
      expect(topLeft.dy, greaterThanOrEqualTo(44.0));

      // Tap to switch language to Japanese
      await tester.tap(toggleFinder);
      await tester.pumpAndSettle();

      final japaneseOption = find.text('日本語 (Japanese)');
      expect(japaneseOption, findsWidgets);

      await tester.tap(japaneseOption.first);
      await tester.pumpAndSettle();

      // Verify language switched to Japanese
      expect(find.text('日本語 (Japanese)'), findsOneWidget);
    },
  );
}
