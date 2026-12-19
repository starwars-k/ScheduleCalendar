import 'dart:async';
import 'dart:convert';

import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/user_app_settings.dart';
import 'package:calendar_frontend/settings_page.dart';
import 'package:calendar_frontend/seasonal_events_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

void _useTallViewport(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(800, 4000);
  addTearDown(tester.view.reset);
}

void main() {
  testWidgets('Japanese timezone labels preserve IANA values in settings', (
    tester,
  ) async {
    _useTallViewport(tester);
    SharedPreferences.setMockInitialValues({});
    Map<String, dynamic>? requestBody;
    final client = MockClient((request) async {
      requestBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({...requestBody!, 'username': 'test-user'}),
        200,
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          backendBaseUrl: 'https://example.test',
          authToken: 'test-token',
          username: 'test-user',
          httpClient: client,
          initialSettings: const UserAppSettings(
            timezone: 'Asia/Tokyo',
            language: 'ja',
            seasonalEventCountries: ['JP'],
          ),
          onSettingsUpdated: (_) async {},
          onLogout: () {},
        ),
      ),
    );

    final timezoneTile = find.ancestor(
      of: find.text('タイムゾーン'),
      matching: find.byType(ListTile),
    );
    await tester.ensureVisible(timezoneTile);
    await tester.tap(timezoneTile);
    await tester.pumpAndSettle();

    expect(
      find.text('日本標準時間 / 東京'),
      findsNWidgets(2),
    );
    for (final label in [
      '東部標準時 / ニューヨーク',
      '中部標準時 / シカゴ',
      '山岳部標準時 / デンバー',
      '太平洋標準時 / ロサンゼルス',
      'イギリス標準時 / ロンドン',
      '韓国標準時 / ソウル',
      'オーストラリア東部標準時 / シドニー',
      '協定世界時 / UTC',
    ]) {
      expect(find.text(label), findsOneWidget);
    }

    await tester.tap(find.text('東部標準時 / ニューヨーク'));
    await tester.pumpAndSettle();
    expect(requestBody?['timezone'], 'America/New_York');
    expect(find.text('東部標準時 / ニューヨーク'), findsOneWidget);
  });

  testWidgets('English timezone labels preserve IANA values in settings', (
    tester,
  ) async {
    _useTallViewport(tester);
    SharedPreferences.setMockInitialValues({});
    final client = MockClient(
      (request) async => http.Response(request.body, 200),
    );
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          backendBaseUrl: 'https://example.test',
          authToken: 'test-token',
          username: 'test-user',
          httpClient: client,
          initialSettings: const UserAppSettings(
            timezone: 'Asia/Tokyo',
            language: 'en',
            seasonalEventCountries: ['JP'],
          ),
          onSettingsUpdated: (_) async {},
          onLogout: () {},
        ),
      ),
    );

    final timezoneTile = find.ancestor(
      of: find.text('Timezone'),
      matching: find.byType(ListTile),
    );
    await tester.ensureVisible(timezoneTile);
    await tester.tap(timezoneTile);
    await tester.pumpAndSettle();

    expect(find.text('Japan / Tokyo'), findsNWidgets(2));
    for (final label in [
      'Eastern Time / New York',
      'Central Time / Chicago',
      'Pacific Time / Los Angeles',
      'UK / London',
      'Korea / Seoul',
      'Australia / Sydney',
      'UTC',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
  });

  testWidgets('language labels show Japanese and English names', (
    tester,
  ) async {
    _useTallViewport(tester);
    SharedPreferences.setMockInitialValues({});
    Map<String, dynamic>? requestBody;
    final client = MockClient((request) async {
      requestBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({...requestBody!, 'username': 'test-user'}),
        200,
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          backendBaseUrl: 'https://example.test',
          authToken: 'test-token',
          username: 'test-user',
          httpClient: client,
          initialSettings: const UserAppSettings(
            timezone: 'Asia/Tokyo',
            language: 'ja',
            seasonalEventCountries: ['JP'],
          ),
          onSettingsUpdated: (_) async {},
          onLogout: () {},
        ),
      ),
    );

    final languageTile = find.ancestor(
      of: find.text('言語'),
      matching: find.byType(ListTile),
    );
    await tester.ensureVisible(languageTile);
    expect(find.text('日本語 (Japanese)'), findsOneWidget);
    await tester.tap(languageTile);
    await tester.pumpAndSettle();

    expect(find.text('日本語 (Japanese)'), findsNWidgets(2));
    expect(find.text('英語 (English)'), findsOneWidget);

    await tester.tap(find.text('英語 (English)'));
    await tester.pumpAndSettle();
    expect(requestBody?['language'], 'en');
    expect(find.text('英語 (English)'), findsOneWidget);
  });

  testWidgets('shows loading indicator until country settings sync completes', (
    tester,
  ) async {
    _useTallViewport(tester);
    SharedPreferences.setMockInitialValues({});
    final settingsUpdated = Completer<void>();
    final callbackStarted = Completer<void>();
    Map<String, dynamic>? requestBody;
    final client = MockClient((request) async {
      requestBody = jsonDecode(request.body) as Map<String, dynamic>;
      return http.Response(
        jsonEncode({...requestBody!, 'username': 'test-user'}),
        200,
      );
    });
    addTearDown(client.close);

    await tester.pumpWidget(
      MaterialApp(
        home: SettingsPage(
          backendBaseUrl: 'https://example.test',
          authToken: 'test-token',
          username: 'test-user',
          httpClient: client,
          initialSettings: const UserAppSettings(
            timezone: 'Asia/Tokyo',
            language: 'ja',
            seasonalEventCountries: ['JP'],
          ),
          onSettingsUpdated: (_) async {
            if (!callbackStarted.isCompleted) callbackStarted.complete();
            await settingsUpdated.future;
          },
          onLogout: () {},
        ),
      ),
    );

    final eventsSubtitle = find.text('表示する国を選択');
    await tester.ensureVisible(eventsSubtitle);
    await tester.tap(eventsSubtitle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('アメリカ'));
    await tester.pump();
    await tester.tap(find.text('完了'));
    await tester.pump();
    await callbackStarted.future;

    expect(requestBody?['seasonalEventCountries'], ['JP', 'US']);
    expect(find.byKey(const ValueKey('seasonal-countries-loading')), findsOneWidget);

    settingsUpdated.complete();
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('seasonal-countries-loading')), findsNothing);
  });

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
