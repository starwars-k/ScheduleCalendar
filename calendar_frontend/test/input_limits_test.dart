import 'package:calendar_frontend/input_limits.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sanitizes control characters while preserving notes line breaks', () {
    expect(sanitizeInputText('  event\u0000 title  '), 'event title');
    expect(sanitizeInputText('line one\nline two'), 'line one\nline two');
    expect(isWithinInputLimit('😀😀', 2), isTrue);
    expect(isWithinInputLimit('😀😀😀', 2), isFalse);
  });

  testWidgets('safe text input formatter drops control characters', (
    tester,
  ) async {
    final controller = TextEditingController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: TextField(
            inputFormatters: const [SafeTextInputFormatter()],
            controller: controller,
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'safe\u0000 text');

    expect(controller.text, 'safe text');
    expect(find.byType(TextField), findsOneWidget);
  });

  test(
    'code point formatter enforces the same length basis as the backend',
    () {
      const formatter = CodePointLengthFormatter(2);
      const oldValue = TextEditingValue(text: '😀');
      const accepted = TextEditingValue(text: '😀😀');
      const rejected = TextEditingValue(text: '😀😀😀');

      expect(formatter.formatEditUpdate(oldValue, accepted), accepted);
      expect(formatter.formatEditUpdate(oldValue, rejected), oldValue);
    },
  );
}
