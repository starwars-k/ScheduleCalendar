import 'package:calendar_frontend/login_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'LoginPage renders language toggle and switches between English and Japanese',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: LoginPage(
            backendBaseUrl: 'http://localhost:8080',
            onLoginSuccess: (token, username, settings, isRegister) {},
          ),
        ),
      );

      // Verify initial English state
      expect(find.text('English'), findsOneWidget);
      expect(find.text('Schedule Calendar'), findsOneWidget);

      // Tap language toggle
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      // Verify action sheet shows both options
      expect(find.text('日本語 (Japanese)'), findsOneWidget);

      // Select Japanese
      await tester.tap(find.text('日本語 (Japanese)'));
      await tester.pumpAndSettle();

      // Verify switched to Japanese UI
      expect(find.text('日本語 (Japanese)'), findsOneWidget);
      expect(find.text('ログイン'), findsAtLeastNWidgets(1));
    },
  );
}
