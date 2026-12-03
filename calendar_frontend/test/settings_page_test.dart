import 'package:calendar_frontend/settings_page.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets(
    'Delete Account password input avoids browser zoom and clears keyboard inset',
    (tester) async {
      tester.view.physicalSize = const Size(390, 844);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(
        MaterialApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showCupertinoDialog<String>(
                    context: context,
                    builder: (_) => const SettingsDeleteAccountPasswordDialog(
                      isJapanese: false,
                      textColor: Colors.black,
                      secondaryLabelColor: Colors.grey,
                      accentColor: Colors.red,
                    ),
                  ),
                  child: const Text('Open Delete Account'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open Delete Account'));
      await tester.pumpAndSettle();

      final passwordInput = find.byKey(
        const ValueKey('delete-account-password-input'),
      );
      final input = tester.widget<CupertinoTextField>(passwordInput);
      expect(input.style?.fontSize, greaterThanOrEqualTo(16));

      const keyboardHeight = 320.0;
      tester.view.viewInsets = const FakeViewPadding(bottom: keyboardHeight);
      await tester.pumpAndSettle();

      final keyboardTop = tester.view.physicalSize.height - keyboardHeight;
      expect(
        tester.getRect(passwordInput).bottom,
        lessThanOrEqualTo(keyboardTop),
      );
    },
  );
}
