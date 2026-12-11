import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/settings_page.dart';
import 'package:calendar_frontend/seasonal_events_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('seasonal event country labels follow the selected language', () {
    expect(SeasonalEventsService.countryLabel('JP', 'ja'), '日本');
    expect(SeasonalEventsService.countryLabel('US', 'ja'), 'アメリカ');
    expect(SeasonalEventsService.countryLabel('GB', 'ja'), 'イギリス');
    expect(SeasonalEventsService.countryLabel('KR', 'ja'), '韓国');
    expect(SeasonalEventsService.countryLabel('AU', 'ja'), 'オーストラリア');
    expect(SeasonalEventsService.countryLabel('JP', 'en'), 'Japan');
    expect(SeasonalEventsService.countryLabel('US', 'en'), 'United States');
    expect(SeasonalEventsService.countryLabel('GB', 'en'), 'United Kingdom');
    expect(SeasonalEventsService.countryLabel('KR', 'en'), 'South Korea');
    expect(SeasonalEventsService.countryLabel('AU', 'en'), 'Australia');
  });

  test(
    'new app color themes have English and Japanese labels and preferences',
    () {
      const cases = <AppThemePreset, String>{
        AppThemePreset.blue: 'Blue',
        AppThemePreset.indigo: 'Indigo',
        AppThemePreset.coral: 'Coral',
        AppThemePreset.lavender: 'Lavender',
        AppThemePreset.amber: 'Amber',
      };

      for (final entry in cases.entries) {
        expect(entry.key.label(false), entry.value);
        expect(
          AppThemePresetSettings.fromPreference(entry.key.name),
          entry.key,
        );
      }

      expect(AppThemePreset.blue.label(true), 'ブルー');
      expect(AppThemePreset.indigo.label(true), 'インディゴ');
      expect(AppThemePreset.coral.label(true), 'コーラル');
      expect(AppThemePreset.lavender.label(true), 'ラベンダー');
      expect(AppThemePreset.amber.label(true), 'アンバー');

      expect(
        AppThemePalette.forPreset(AppThemePreset.blue),
        isA<AppThemePalette>()
            .having((palette) => palette.primary, 'primary', const Color(0xFF2563EB))
            .having((palette) => palette.surface, 'surface', const Color(0xFFF8FAFC))
            .having((palette) => palette.accent, 'accent', const Color(0xFF1D4ED8))
            .having((palette) => palette.text, 'text', const Color(0xFF0F172A)),
      );
      expect(
        AppThemePalette.forPreset(AppThemePreset.indigo),
        isA<AppThemePalette>()
            .having((palette) => palette.primary, 'primary', const Color(0xFF6366F1))
            .having((palette) => palette.surface, 'surface', const Color(0xFF0F172A))
            .having((palette) => palette.accent, 'accent', const Color(0xFF818CF8))
            .having((palette) => palette.text, 'text', const Color(0xFFF8FAFC)),
      );
    },
  );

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
