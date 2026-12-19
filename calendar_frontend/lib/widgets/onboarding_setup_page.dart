import 'dart:convert';

import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/initialSetupPage.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class OnboardingSetupPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String username;
  final UserAppSettings initialSettings;
  final AppThemePreset themePreset;
  final Future<void> Function(AppThemePreset preset)? onThemePresetChanged;
  final void Function(UserAppSettings settings) onSetupComplete;

  const OnboardingSetupPage({
    super.key,
    required this.backendBaseUrl,
    required this.authToken,
    required this.username,
    required this.initialSettings,
    required this.onSetupComplete,
    this.themePreset = AppThemePreset.system,
    this.onThemePresetChanged,
  });

  @override
  State<OnboardingSetupPage> createState() => _OnboardingSetupPageState();
}

const String kPendingOnboardingSettingsSyncKey =
    'pending_onboarding_settings_sync';

Future<bool> syncPendingOnboardingSettings({
  required String backendBaseUrl,
  required String authToken,
}) async {
  final prefs = await SharedPreferences.getInstance();
  if (!(prefs.getBool(kPendingOnboardingSettingsSyncKey) ?? false)) {
    return false;
  }

  final language = prefs.getString('onboarding_language');
  final timezone = prefs.getString('onboarding_timezone');
  if (language == null || timezone == null) return false;

  final todo = prefs.getBool('onboarding_todo') ?? false;
  final payroll = prefs.getBool('onboarding_payroll') ?? false;
  final currency = prefs.getString('onboarding_currency') ??
      (payroll ? 'JPY' : 'USD');

  try {
    final response = await http.put(
      Uri.parse('$backendBaseUrl/api/user/settings'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $authToken',
        'Accept-Language': language,
      },
      body: jsonEncode({
        'timezone': timezone,
        'language': language,
        'currency': payroll
            ? currency
            : (prefs.getString('onboarding_base_currency') ?? 'USD'),
        'seasonalEventCountries':
            UserAppSettings.defaultSeasonalEventCountries(timezone, language),
        'enableTodoList': todo,
        'enablePayroll': payroll,
        'setupComplete': true,
        'convertExistingEvents': true,
      }),
    ).timeout(const Duration(seconds: 5));
    if (response.statusCode >= 200 && response.statusCode < 300) {
      await prefs.setBool(kPendingOnboardingSettingsSyncKey, false);
      return true;
    }
  } catch (_) {}
  return false;
}

class _OnboardingSetupPageState extends State<OnboardingSetupPage> {
  late String _language;
  late String _timezone;
  bool _todo = false;
  bool _payroll = false;
  bool _none = false;
  String _currency = 'JPY';
  bool _saving = false;

  bool get _isJapanese => _language == 'ja';

  @override
  void initState() {
    super.initState();
    _language =
        widget.initialSettings.language == 'ja' ? 'ja' : 'en';
    _timezone = kSupportedTimezones.contains(widget.initialSettings.timezone)
        ? widget.initialSettings.timezone
        : 'Asia/Tokyo';
    _todo = widget.initialSettings.enableTodoList;
    _payroll = widget.initialSettings.enablePayroll;
    _currency = widget.initialSettings.currency;
  }

  void _setTodo(bool value) {
    setState(() {
      _todo = value;
      if (value) _none = false;
      if (!_todo && !_payroll) _none = false;
    });
  }

  void _setPayroll(bool value) {
    setState(() {
      _payroll = value;
      if (value) _none = false;
      if (!_todo && !_payroll) _none = false;
    });
  }

  void _setNone(bool value) {
    setState(() {
      _none = value;
      if (value) {
        _todo = false;
        _payroll = false;
      }
    });
  }

  Future<void> _finish() async {
    if (_saving) return;
    if (!_todo && !_payroll && !_none) return;

    setState(() => _saving = true);

    final updated = widget.initialSettings.copyWith(
      timezone: _timezone,
      language: _language,
      currency: _payroll ? _currency : widget.initialSettings.currency,
      enableTodoList: _todo,
      enablePayroll: _payroll,
      setupComplete: true,
      seasonalEventCountries: UserAppSettings.defaultSeasonalEventCountries(
        _timezone,
        _language,
      ),
    );

    try {
      await updated.saveToCache();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('onboarding_language', _language);
      await prefs.setString('onboarding_timezone', _timezone);
      await prefs.setBool('onboarding_todo', _todo);
      await prefs.setBool('onboarding_payroll', _payroll);
      await prefs.setString('onboarding_currency', _currency);
      await prefs.setString(
        'onboarding_base_currency',
        widget.initialSettings.currency,
      );
      await prefs.setBool(kPendingOnboardingSettingsSyncKey, true);
      await prefs.setBool('onboarding_completed', true);
    } catch (_) {
      if (mounted) setState(() => _saving = false);
      return;
    }

    await Future<void>.delayed(const Duration(milliseconds: 900));

    try {
      final response = await http.put(
        Uri.parse('${widget.backendBaseUrl}/api/user/settings'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.authToken}',
          'Accept-Language': _language,
        },
        body: jsonEncode({
          'timezone': _timezone,
          'language': _language,
          'currency': _payroll ? _currency : widget.initialSettings.currency,
          'seasonalEventCountries':
              UserAppSettings.defaultSeasonalEventCountries(_timezone, _language),
          'enableTodoList': _todo,
          'enablePayroll': _payroll,
          'setupComplete': true,
          'convertExistingEvents': true,
        }),
      ).timeout(const Duration(seconds: 10));
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setBool(kPendingOnboardingSettingsSyncKey, false);
      }
    } catch (_) {}

    if (!mounted) return;
    widget.onSetupComplete(updated);
  }

  Widget _option({
    required String label,
    required bool value,
    required bool enabled,
    required ValueChanged<bool> onChanged,
  }) {
    final palette = AppThemePalette.of(context);
    return Opacity(
      opacity: enabled ? 1 : 0.45,
      child: CheckboxListTile(
        value: value,
        onChanged: enabled ? (selected) => onChanged(selected ?? false) : null,
        title: Text(label, style: TextStyle(color: palette.text)),
        activeColor: palette.accent,
        checkColor: palette.onAccent,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: EdgeInsets.zero,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    if (_saving) {
      return Scaffold(
        backgroundColor: palette.pageBackground,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: palette.accent),
              const SizedBox(height: 18),
              Text(
                _isJapanese
                    ? 'あなたに合うアプリを準備中…'
                    : 'Preparing an app tailored to you...',
                style: TextStyle(
                  color: palette.text,
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final canContinue = _todo || _payroll || _none;
    return Scaffold(
      backgroundColor: palette.pageBackground,
      appBar: AppBar(
        backgroundColor: palette.pageBackground,
        elevation: 0,
        centerTitle: true,
        title: Text(
          _isJapanese ? 'はじめに設定' : 'Personalize your app',
          style: TextStyle(color: palette.text),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  _isJapanese ? '言語' : 'Language',
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                SegmentedButton<String>(
                  segments: const [
                    ButtonSegment(value: 'ja', label: Text('日本語')),
                    ButtonSegment(value: 'en', label: Text('English')),
                  ],
                  selected: {_language},
                  onSelectionChanged: (values) {
                    setState(() => _language = values.first);
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  _isJapanese ? 'タイムゾーン' : 'Timezone',
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: kSupportedTimezones.contains(_timezone)
                      ? _timezone
                      : kSupportedTimezones.first,
                  decoration: const InputDecoration(border: OutlineInputBorder()),
                  items: kSupportedTimezones
                      .map(
                        (timezone) => DropdownMenuItem(
                          value: timezone,
                          child: Text(timezone),
                        ),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value != null) setState(() => _timezone = value);
                  },
                ),
                const SizedBox(height: 24),
                Text(
                  _isJapanese ? '何をしたいですか？' : 'What would you like to use?',
                  style: TextStyle(
                    color: palette.text,
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                _option(
                  label: _isJapanese ? 'タスク管理をしたい' : 'I want task management',
                  value: _todo,
                  enabled: !_none,
                  onChanged: _setTodo,
                ),
                _option(
                  label: _isJapanese ? '給与管理をしたい' : 'I want payroll management',
                  value: _payroll,
                  enabled: !_none,
                  onChanged: _setPayroll,
                ),
                _option(
                  label: _isJapanese ? 'どちらでもない' : 'Neither',
                  value: _none,
                  enabled: !_todo && !_payroll,
                  onChanged: _setNone,
                ),
                if (_payroll) ...[
                  const SizedBox(height: 16),
                  Text(
                    '通貨は？',
                    style: TextStyle(
                      color: palette.text,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    initialValue: _currency,
                    decoration: const InputDecoration(border: OutlineInputBorder()),
                    items: const ['JPY', 'USD', 'EUR', 'GBP']
                        .map(
                          (currency) => DropdownMenuItem(
                            value: currency,
                            child: Text(currency),
                          ),
                        )
                        .toList(),
                    onChanged: (value) {
                      if (value != null) setState(() => _currency = value);
                    },
                  ),
                ],
                const SizedBox(height: 28),
                SizedBox(
                  height: 52,
                  child: FilledButton(
                    onPressed: canContinue ? _finish : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: palette.accent,
                      foregroundColor: palette.onAccent,
                    ),
                    child: Text(_isJapanese ? '完了' : 'Continue'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
