import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('migrates the legacy dark theme preference', (tester) async {
    SharedPreferences.setMockInitialValues({'app_theme_mode': 'dark'});

    await tester.pumpWidget(const ScheduleCalendarApp());
    await tester.pump();
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp).first);
    expect(app.themeMode, ThemeMode.dark);
    expect(app.darkTheme?.brightness, Brightness.dark);
  });

  testWidgets('restores a curated theme preset', (tester) async {
    SharedPreferences.setMockInitialValues({'app_theme_preset': 'slate'});

    await tester.pumpWidget(const ScheduleCalendarApp());
    await tester.pump();
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp).first);
    final palette = app.darkTheme!.extension<AppThemePalette>()!;
    expect(app.themeMode, ThemeMode.dark);
    expect(palette.pageBackground, const Color(0xFF101722));
    expect(palette.accent, const Color(0xFF71B7F2));
  });
}
