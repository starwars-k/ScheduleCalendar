import 'package:calendar_frontend/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('restores the persisted app theme mode', (tester) async {
    SharedPreferences.setMockInitialValues({'app_theme_mode': 'dark'});

    await tester.pumpWidget(const ScheduleCalendarApp());
    await tester.pump();
    await tester.pump();

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp).first);
    expect(app.themeMode, ThemeMode.dark);
    expect(app.darkTheme?.brightness, Brightness.dark);
  });
}
