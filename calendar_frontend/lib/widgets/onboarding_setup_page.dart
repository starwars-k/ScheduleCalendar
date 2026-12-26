import 'dart:convert';

import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/user_app_settings.dart';
import 'package:calendar_frontend/timezone_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calendar_frontend/backend_availability_service.dart';

class OnboardingSetupPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String username;
  final String password;
  final bool deferredRegistration;
  final String language;
  final UserAppSettings initialSettings;
  final AppThemePreset themePreset;
  final Future<void> Function(AppThemePreset preset)? onThemePresetChanged;
  final void Function(UserAppSettings settings) onSetupComplete;
  final void Function(String token, String username, UserAppSettings settings)?
      onRegistrationSuccess;

  const OnboardingSetupPage({
    super.key,
    required this.backendBaseUrl,
    this.authToken = '',
    this.username = '',
    this.password = '',
    this.deferredRegistration = false,
    this.language = 'en',
    required this.initialSettings,
    required this.onSetupComplete,
    this.themePreset = AppThemePreset.system,
    this.onThemePresetChanged,
    this.onRegistrationSuccess,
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
  if (!(prefs.getBool(kPendingOnboardingSettingsSyncKey) ?? false)) return false;
  final language = prefs.getString('onboarding_language');
  final timezone = prefs.getString('onboarding_timezone');
  if (language == null || timezone == null) return false;
  final todo = prefs.getBool('onboarding_todo') ?? false;
  final payroll = prefs.getBool('onboarding_payroll') ?? false;
  final currency = prefs.getString('onboarding_currency') ?? 'USD';
  try {
    final response = await BackendHttpClient.put(
      Uri.parse('$backendBaseUrl/api/user/settings'),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $authToken',
        'Accept-Language': language,
      },
      body: jsonEncode({
        'timezone': timezone,
        'language': language,
        'currency': payroll ? currency : (language == 'ja' ? 'JPY' : 'USD'),
        'seasonalEventCountries':
            UserAppSettings.defaultSeasonalEventCountries(timezone, language),
        'enableTodoList': todo,
        'enablePayroll': payroll,
        'setupComplete': true,
        'convertExistingEvents': true,
      }),
      timeout: const Duration(seconds: 5),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      await prefs.setBool(kPendingOnboardingSettingsSyncKey, false);
      return true;
    }
  } catch (_) {}
  return false;
}

class _OnboardingSetupPageState extends State<OnboardingSetupPage> {
  int _step = 0;
  late String _language;
  late String _timezone;
  final _emailController = TextEditingController();
  bool _todo = false;
  bool _payroll = false;
  bool _none = false;
  String _previewFeature = 'todo';
  String _currency = 'JPY';
  bool _saving = false;
  String? _error;

  bool get _isJapanese => _language == 'ja';
  bool get _emailValid =>
      RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
          .hasMatch(_emailController.text.trim());

  @override
  void initState() {
    super.initState();
    _language = widget.language.isNotEmpty
        ? widget.language
        : (widget.initialSettings.language == 'ja' ? 'ja' : 'en');
    _timezone = kSupportedTimezones.contains(widget.initialSettings.timezone)
        ? widget.initialSettings.timezone
        : (_isJapanese ? 'Asia/Tokyo' : 'America/Chicago');
    _currency = _isJapanese ? 'JPY' : 'USD';
  }

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (_saving) return;
    setState(() {
      _saving = true;
      _step = 3;
      _error = null;
    });

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('onboarding_language', _language);
    await prefs.setString('onboarding_timezone', _timezone);
    await prefs.setBool('onboarding_todo', _todo);
    await prefs.setBool('onboarding_payroll', _payroll);
    await prefs.setString('onboarding_currency', _currency);

    String? token = widget.authToken;
    if (widget.deferredRegistration) {
      try {
        final response = await BackendHttpClient.post(
          Uri.parse('${widget.backendBaseUrl}/api/auth/register'),
          headers: {
            'Content-Type': 'application/json',
            'Accept-Language': _language,
          },
          body: jsonEncode({
            'username': widget.username.trim(),
            'email': _emailController.text.trim(),
            'password': widget.password,
            'language': _language,
          }),
          timeout: const Duration(seconds: 15),
        );
        Map<String, dynamic> data = {};
        if (response.body.isNotEmpty) {
          try {
            final decoded = jsonDecode(response.body);
            if (decoded is Map<String, dynamic>) data = decoded;
          } catch (_) {}
        }
        if (response.statusCode == 201) {
          token = data['token']?.toString();
          if (token == null || token.isEmpty) {
            _returnNetworkError();
            return;
          }
        } else {
          final code =
              data['code']?.toString().toUpperCase() ?? '';
          final error =
              data['error']?.toString().toLowerCase() ?? '';
          if (response.statusCode == 429) {
            if (!mounted) return;
            setState(() {
              _saving = false;
              _step = 2;
              _error = _isJapanese
                  ? '試行回数の上限に達しました。しばらく待ってから再度お試しください。'
                  : 'Too many attempts. Please wait a moment and try again.';
            });
          } else if (response.statusCode >= 500 ||
              error.contains('network') || error.contains('timeout')) {
            _returnNetworkError();
          } else if ((response.statusCode == 409 &&
                  code == 'EMAIL_TAKEN') ||
              (response.statusCode == 409 &&
                  error.contains('registered')) ||
              (error.contains('email') &&
                  (error.contains('registered') ||
                      error.contains('taken') ||
                      error.contains('already')))) {
            if (!mounted) return;
            setState(() {
              _saving = false;
              _step = 0;
              _error = _isJapanese
                  ? 'このメールアドレスは既にアカウント登録されています。\n別のメールアドレスを入力して再度お試しください。既にお持ちの場合はログイン画面からログインしてください。'
                  : 'This email address is already registered to an account.\nPlease enter a different email address and try again, or go back to log in.';
            });
          } else if (code == 'INVALID_EMAIL' ||
              error.contains('valid email') ||
              error.contains('email') ||
              error.contains('mail')) {
            if (!mounted) return;
            setState(() {
              _saving = false;
              _step = 0;
              _error = _isJapanese
                  ? 'メールアドレスの形式が正しくありません。\n「example@domain.com」のような形式で入力し直してください。'
                  : 'The email address format is invalid.\nPlease re-enter it in a format like example@domain.com.';
            });
          } else if (code == 'USERNAME_TAKEN' ||
              (error.contains('username') && error.contains('taken'))) {
            if (!mounted) return;
            final message = _isJapanese
                ? 'このユーザー名は既に使用されています。別のユーザー名を入力して再度登録してください。'
                : 'This username is already taken. Please enter a different username and try again.';
            Navigator.of(context).pop(message);
          } else if (code == 'INVALID_USERNAME') {
            if (!mounted) return;
            final message = _isJapanese
                ? 'ユーザー名は3文字以上で入力してください。修正して再度登録してください。'
                : 'Username must be at least 3 characters. Please update it and try again.';
            Navigator.of(context).pop(message);
          } else if (code == 'INVALID_PASSWORD') {
            if (!mounted) return;
            final message = _isJapanese
                ? 'パスワードは6文字以上で入力してください。修正して再度登録してください。'
                : 'Password must be at least 6 characters. Please update it and try again.';
            Navigator.of(context).pop(message);
          } else {
            if (!mounted) return;
            final message = _isJapanese
                ? '入力内容を確認できませんでした。入力内容をご確認のうえ、時間をおいて再度お試しください。'
                : 'Could not complete registration. Please check your entries and try again.';
            Navigator.of(context).pop(message);
          }
          return;
        }
      } catch (_) {
        _returnNetworkError();
        return;
      }
    }

    final currency = _payroll ? _currency : (_isJapanese ? 'JPY' : 'USD');
    final updated = widget.initialSettings.copyWith(
      timezone: _timezone,
      language: _language,
      email: _emailController.text.trim(),
      currency: currency,
      enableTodoList: _todo,
      enablePayroll: _payroll,
      setupComplete: true,
      seasonalEventCountries:
          UserAppSettings.defaultSeasonalEventCountries(_timezone, _language),
    );

    await prefs.setString('onboarding_currency', currency);
    await prefs.setBool(kPendingOnboardingSettingsSyncKey, true);
    await updated.saveToCache();
    await prefs.setString('auth_token', token);
    await prefs.setString('auth_username', widget.deferredRegistration
        ? widget.username.trim()
        : widget.username);

    try {
      final response = await BackendHttpClient.put(
        Uri.parse('${widget.backendBaseUrl}/api/user/settings'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $token',
          'Accept-Language': _language,
        },
        body: jsonEncode({
          'timezone': _timezone,
          'currency': currency,
          'language': _language,
          'seasonalEventCountries':
              UserAppSettings.defaultSeasonalEventCountries(_timezone, _language),
          'enableTodoList': _todo,
          'enablePayroll': _payroll,
          'setupComplete': true,
          'convertExistingEvents': true,
        }),
        timeout: const Duration(seconds: 10),
      );
      if (response.statusCode >= 200 && response.statusCode < 300) {
        await prefs.setBool(kPendingOnboardingSettingsSyncKey, false);
      }
    } catch (_) {}

    if (!mounted) return;
    widget.onSetupComplete(updated);
    if (widget.deferredRegistration) {
      widget.onRegistrationSuccess?.call(
        token,
        widget.username.trim(),
        updated,
      );
      Navigator.of(context).pop();
    }
  }

  void _returnNetworkError() {
    if (!mounted) return;
    setState(() {
      _saving = false;
      _step = 2;
      _error = _isJapanese
          ? '通信エラーが発生しました。しばらくしてから再試行してください。'
          : 'Network error or too many requests. Please try again.';
    });
  }

  String get _title {
    if (_step == 0) return _isJapanese ? 'メールアドレス' : 'Email';
    if (_step == 1) return _isJapanese ? 'タイムゾーン' : 'Timezone';
    if (_step == 2) return _isJapanese ? '機能と通貨' : 'Features & Currency';
    return _isJapanese ? '準備中' : 'Preparing';
  }

  void _back() {
    if (_step == 0) {
      if (Navigator.of(context).canPop()) {
        Navigator.of(context).pop();
      }
    } else {
      setState(() {
        _step--;
        _error = null;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    return Scaffold(
      backgroundColor: palette.pageBackground,
      appBar: AppBar(
        backgroundColor: palette.pageBackground,
        elevation: 0,
        centerTitle: true,
        title: Text(_title, style: TextStyle(color: palette.text)),
      ),
      body: SafeArea(
        child: _step == 3
            ? Center(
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
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: _buildStep(palette)),
                        if (_error != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Text(
                              _error!,
                              style: TextStyle(
                                color: CupertinoColors.systemRed,
                                fontSize: 13,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: _saving ? null : _back,
                                child: Text(_isJapanese ? '戻る' : 'Back'),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: FilledButton(
                                onPressed: _canNext ? _next : null,
                                child: Text(_step == 2
                                    ? (_isJapanese ? '準備を開始' : 'Start preparing')
                                    : (_isJapanese ? '次へ' : 'Next')),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  bool get _canNext {
    if (_step == 0) return _emailValid;
    if (_step == 2) return _todo || _payroll || _none;
    return true;
  }

  void _next() {
    if (_step < 2) {
      setState(() => _step++);
    } else {
      _finish();
    }
  }

  Widget _buildStep(AppThemePalette palette) {
    if (_step == 0) {
      return ListView(
        children: [
          Text(
            _isJapanese ? 'メールアドレスを入力' : 'Enter your email address',
            style: TextStyle(
              color: palette.text,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _emailController,
            keyboardType: TextInputType.emailAddress,
            onChanged: (_) => setState(() => _error = null),
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              hintText: _isJapanese ? 'メールアドレス' : 'Email address',
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Icon(
                _emailValid ? Icons.check_circle_outline : Icons.close,
                size: 17,
                color: _emailValid
                    ? CupertinoColors.systemGreen
                    : CupertinoColors.systemRed,
              ),
              const SizedBox(width: 6),
              Text(
                _isJapanese ? '有効なメールアドレス' : 'Valid email format',
                style: TextStyle(color: palette.secondaryText, fontSize: 12),
              ),
            ],
          ),
        ],
      );
    }
    if (_step == 1) {
      return ListView(
        children: [
          Text(
            _isJapanese ? 'タイムゾーンを選択' : 'Select a timezone',
            style: TextStyle(
              color: palette.text,
              fontSize: 20,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 16),
          OutlinedButton(
            onPressed: () async {
              final selected = await showAppleTimezonePicker(
                context,
                currentTimezone: _timezone,
                isJapanese: _isJapanese,
                language: _language,
              );
              if (selected != null) setState(() => _timezone = selected);
            },
            child: Text(formatTimezoneCityCountry(
              _timezone,
              isJapanese: _isJapanese,
            )),
          ),
        ],
      );
    }
    return ListView(
      children: [
        Text(
          _isJapanese ? '何をしたいですか？' : 'What would you like to use?',
          style: TextStyle(
            color: palette.text,
            fontSize: 20,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        LayoutBuilder(
          builder: (context, constraints) {
            Widget buildTodoPreview() {
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: palette.groupedBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          for (final label in [
                            (_isJapanese ? '有効' : 'Active'),
                            (_isJapanese ? 'お気に入り' : 'Favorite'),
                            (_isJapanese ? '完了' : 'Completed'),
                          ])
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 7),
                                decoration: BoxDecoration(
                                  color: label == (_isJapanese ? '有効' : 'Active')
                                      ? palette.surface
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(7),
                                ),
                                child: Text(
                                  label,
                                  textAlign: TextAlign.center,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: label == (_isJapanese ? '有効' : 'Active')
                                        ? palette.accent
                                        : palette.secondaryText,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _isJapanese ? '今日' : 'Today',
                      style: TextStyle(
                        color: palette.secondaryText,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (final row in [
                      (_isJapanese ? '資料を準備' : 'Prepare notes', '12/27', false, true),
                      (_isJapanese ? '提出期限を確認' : 'Check deadline', '12/28', true, false),
                    ])
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: palette.groupedBackground,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              row.$3
                                  ? CupertinoIcons.checkmark_circle_fill
                                  : CupertinoIcons.circle,
                              size: 21,
                              color: row.$3 ? palette.accent : palette.secondaryText,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                row.$1,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: palette.text,
                                  decoration: row.$3 ? TextDecoration.lineThrough : null,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                              decoration: BoxDecoration(
                                color: palette.surface,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                row.$2,
                                style: TextStyle(color: palette.secondaryText, fontSize: 10),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              row.$4 ? CupertinoIcons.star_fill : CupertinoIcons.star,
                              size: 16,
                              color: row.$4 ? const Color(0xFFFFB800) : palette.secondaryText,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              );
            }

            Widget buildPayrollPreview() {
              final symbol = switch (_currency) {
                'JPY' => '¥',
                'EUR' => '€',
                'GBP' => '£',
                _ => '\$',
              };
              return Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: palette.hairline),
                ),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: palette.groupedBackground,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '$symbol${_currency == 'JPY' ? '100,000' : '1,000'}',
                            style: TextStyle(
                              color: palette.text,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const Spacer(),
                        Icon(CupertinoIcons.gear_alt, size: 20, color: palette.secondaryText),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: palette.groupedBackground,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              decoration: BoxDecoration(
                                color: palette.surface,
                                borderRadius: BorderRadius.circular(7),
                              ),
                              child: Text(
                                _isJapanese ? '年別' : 'Yearly',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: palette.secondaryText, fontSize: 11),
                              ),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 6),
                              child: Text(
                                _isJapanese ? '月別' : 'Monthly',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: palette.accent, fontSize: 11, fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: 116,
                      height: 116,
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          SizedBox(
                            width: 116,
                            height: 116,
                            child: CircularProgressIndicator(
                              value: 0.68,
                              strokeWidth: 10,
                              backgroundColor: palette.hairline,
                              color: palette.accent,
                            ),
                          ),
                          Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$symbol${_currency == 'JPY' ? '48,000' : '480'}',
                                style: TextStyle(
                                  color: palette.text,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                _isJapanese ? '稼働時間 32h' : '32h worked',
                                style: TextStyle(color: palette.secondaryText, fontSize: 10),
                              ),
                              Text(
                                '${_isJapanese ? '見込' : 'Projected'} $symbol${_currency == 'JPY' ? '68,000' : '680'}',
                                style: TextStyle(color: palette.secondaryText, fontSize: 9),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                      decoration: BoxDecoration(
                        color: palette.groupedBackground,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 8,
                            height: 30,
                            decoration: BoxDecoration(
                              color: palette.accent,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _isJapanese ? 'カフェショップ' : 'Cafe Shop',
                              style: TextStyle(color: palette.text, fontSize: 11, fontWeight: FontWeight.w600),
                            ),
                          ),
                          Text(
                            '$symbol${_currency == 'JPY' ? '48,000' : '480'}',
                            style: TextStyle(color: palette.text, fontSize: 11, fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              );
            }

            return ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 220),
              child: _previewFeature == 'todo' ? buildTodoPreview() : buildPayrollPreview(),
            );
          },
        ),
        const SizedBox(height: 12),
        for (final feature in ['todo', 'payroll'])
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _previewFeature == feature ? palette.accent : palette.hairline,
                width: _previewFeature == feature ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: () => setState(() => _previewFeature = feature),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          feature == 'todo'
                              ? (_isJapanese ? 'タスク管理をしたい' : 'Manage tasks (To-Do)')
                              : (_isJapanese ? '給与管理をしたい' : 'Manage payroll'),
                          style: TextStyle(color: palette.text, fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          feature == 'todo'
                              ? (_isJapanese
                                  ? '期限管理・完了チェック・カレンダー連携でタスクを整理できます。'
                                  : 'Organize tasks with due dates, completion checks, and calendar sync.')
                              : (_isJapanese
                                  ? '勤務先ごとの時給・交通費・休憩時間からシフト給与と目標を自動計算します。'
                                  : 'Automatically calculate shift pay, allowances, and goals from your job rates.'),
                          style: TextStyle(color: palette.secondaryText, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                ),
                CupertinoSwitch(
                  value: feature == 'todo' ? _todo : _payroll,
                  onChanged: _none
                      ? null
                      : (value) => setState(() {
                          if (feature == 'todo') {
                            _todo = value;
                          } else {
                            _payroll = value;
                          }
                          if (value) _none = false;
                        }),
                ),
              ],
            ),
          ),
        CheckboxListTile(
          value: _none,
          enabled: !_todo && !_payroll,
          onChanged: (value) => setState(() {
            _none = value ?? false;
            if (_none) {
              _todo = false;
              _payroll = false;
            }
          }),
          title: Text(_isJapanese ? 'どちらでもない' : 'Neither',
              style: TextStyle(color: palette.text)),
        ),
        if (_payroll) ...[
          const SizedBox(height: 16),
          Text(
            _isJapanese ? '通貨は？' : 'Preferred currency?',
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
            items: [
              DropdownMenuItem(
                value: 'JPY',
                child: Text(_isJapanese ? '日本円（¥）' : 'Japanese Yen (JPY)'),
              ),
              DropdownMenuItem(
                value: 'USD',
                child: Text(_isJapanese ? '米ドル（\$）' : 'US Dollar (USD)'),
              ),
              DropdownMenuItem(
                value: 'EUR',
                child: Text(_isJapanese ? 'ユーロ（€）' : 'Euro (EUR)'),
              ),
              DropdownMenuItem(
                value: 'GBP',
                child: Text(_isJapanese ? '英ポンド（£）' : 'British Pound (GBP)'),
              ),
            ],
            onChanged: (value) {
              if (value != null) setState(() => _currency = value);
            },
          ),
        ],
      ],
    );
  }
}
