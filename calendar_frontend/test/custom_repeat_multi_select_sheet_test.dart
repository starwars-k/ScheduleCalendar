import 'package:calendar_frontend/custom_repeat_multi_select_sheet.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('multi-selects month options and confirms the selection', (
    tester,
  ) async {
    Set<int>? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: CupertinoButton(
              onPressed: () async {
                result = await showCustomRepeatMultiSelectSheet(
                  context: context,
                  title: 'Select Months',
                  values: List<int>.generate(12, (index) => index + 1),
                  labels: const [
                    'January',
                    'February',
                    'March',
                    'April',
                    'May',
                    'June',
                    'July',
                    'August',
                    'September',
                    'October',
                    'November',
                    'December',
                  ],
                  initialSelection: {3},
                  columns: 3,
                  isJapanese: false,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('March'), findsOneWidget);
    expect(find.text('January'), findsOneWidget);
    expect(find.byType(CupertinoPicker), findsNothing);

    await tester.tap(find.text('May'));
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(result, {3, 5});
  });

  testWidgets('day options support selection, cancellation, and both themes', (
    tester,
  ) async {
    Set<int>? result;
    final initialSelection = {14};
    late BuildContext pageContext;

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.light().copyWith(
          cupertinoOverrideTheme: const CupertinoThemeData(
            brightness: Brightness.light,
          ),
        ),
        home: Builder(
          builder: (context) {
            pageContext = context;
            return Scaffold(
              body: CupertinoButton(
                onPressed: () async {
                  result = await showCustomRepeatMultiSelectSheet(
                    context: pageContext,
                    title: 'Select Days',
                    values: List<int>.generate(31, (index) => index + 1),
                    labels: List<String>.generate(
                      31,
                      (index) => '${index + 1}',
                    ),
                    initialSelection: initialSelection,
                    columns: 7,
                    isJapanese: false,
                  );
                },
                child: const Text('Open'),
              ),
            );
          },
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('1'), findsWidgets);
    expect(find.text('31'), findsOneWidget);
    expect(find.byType(CupertinoPicker), findsNothing);
    await tester.tap(find.text('23'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(result, isNull);
    expect(initialSelection, {14});

    await tester.pumpWidget(
      MaterialApp(
        theme: ThemeData.dark().copyWith(
          cupertinoOverrideTheme: const CupertinoThemeData(
            brightness: Brightness.dark,
          ),
        ),
        home: Builder(
          builder: (context) => Scaffold(
            body: CupertinoButton(
              onPressed: () async {
                result = await showCustomRepeatMultiSelectSheet(
                  context: context,
                  title: '日付を選択',
                  values: [1, 2],
                  labels: ['1', '2'],
                  initialSelection: const {},
                  columns: 2,
                  isJapanese: true,
                );
              },
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    expect(find.text('日付を選択'), findsOneWidget);
    expect(find.text('キャンセル'), findsOneWidget);
    expect(find.byType(CupertinoPicker), findsNothing);
  });
}
