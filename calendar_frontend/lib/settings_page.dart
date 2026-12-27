import 'dart:async';
import 'dart:convert';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'package:calendar_frontend/user_app_settings.dart';
import 'package:calendar_frontend/notification_service.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/input_limits.dart';
import 'package:calendar_frontend/app_icon_service.dart';
import 'package:calendar_frontend/app_icon_picker_page.dart';
import 'package:calendar_frontend/backend_availability_service.dart';
import 'package:calendar_frontend/inline_calendar_date_picker.dart';
import 'package:calendar_frontend/trial_mode_service.dart';
import 'package:calendar_frontend/seasonal_events_service.dart';
import 'package:calendar_frontend/timezone_picker.dart';
import 'package:calendar_frontend/main.dart' as app;
import 'package:calendar_frontend/widgets/onboarding_setup_page.dart';
import 'package:calendar_frontend/widgets/guide_page.dart';
import 'package:calendar_frontend/calendar_settings_page.dart';

class _PullDownRefresh extends StatefulWidget {
  final Widget child;
  final Future<void> Function() onRefresh;

  const _PullDownRefresh({required this.child, required this.onRefresh});

  @override
  State<_PullDownRefresh> createState() => _PullDownRefreshState();
}

class _PullDownRefreshState extends State<_PullDownRefresh> {
  bool _isRefreshing = false;

  void _handleNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification ||
        notification.metrics.axis != Axis.vertical ||
        _isRefreshing ||
        notification.metrics.pixels > -56) {
      return;
    }
    _isRefreshing = true;
    app.globalLoading.value = true;
    () async {
      try {
        await widget.onRefresh();
      } finally {
        app.globalLoading.value = false;
        if (mounted) {
          setState(() => _isRefreshing = false);
        } else {
          _isRefreshing = false;
        }
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _handleNotification(notification);
        return false;
      },
      child: widget.child,
    );
  }
}

class SettingsPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String username;
  final http.Client? httpClient;
  final UserAppSettings initialSettings;
  final Future<void> Function(UserAppSettings updated) onSettingsUpdated;
  final VoidCallback onLogout;
  final AppThemePreset initialThemePreset;
  final Future<void> Function(AppThemePreset preset)? onThemePresetChanged;
  final Future<void> Function()? onNotificationPermissionGranted;

  const SettingsPage({
    super.key,
    required this.backendBaseUrl,
    required this.authToken,
    required this.username,
    this.httpClient,
    required this.initialSettings,
    required this.onSettingsUpdated,
    required this.onLogout,
    this.initialThemePreset = AppThemePreset.system,
    this.onThemePresetChanged,
    this.onNotificationPermissionGranted,
  });

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  late String _timezone;
  late String _language;
  late String _currency;
  late List<String>? _seasonalEventCountries;
  bool _isSavingSeasonalCountries = false;
  late bool _enableTodoList;
  late bool _enablePayroll;
  late bool _enableNotification;
  late bool _showBirthdayAge;
  bool _birthdayAgeExpanded = false;
  bool _birthdayPickerExpanded = false;
  late DateTime _birthdayDraft;
  late AppThemePreset _themePreset;
  AppIconStyle _appIconStyle = AppIconStyle.classic;
  late String _savedUsername;
  late String _savedEmail;
  DateTime? _birthday;

  static const _languageLabels = {'ja': '日本語 (Japanese)', 'en': '英語 (English)'};

  String _timezoneLabel(String timezone) =>
      formatTimezoneCityCountry(timezone, isJapanese: _isJa);

  AppThemePalette get _palette => AppThemePalette.of(context);
  Color get appleRed => _palette.accent;
  Color get appleGroupedBg => _palette.groupedBackground;
  Color get appleHairline => _palette.hairline;
  Color get appleSecondaryLabel => _palette.secondaryText;
  Color get appleSurface => _palette.surface;
  Color get appleText => _palette.text;

  bool get _isJa => _language == 'ja';
  List<String> get _displaySeasonalEventCountries =>
      _seasonalEventCountries ??
      UserAppSettings.defaultSeasonalEventCountries(_timezone, _language);

  @override
  void initState() {
    super.initState();
    _timezone = widget.initialSettings.timezone;
    _language = widget.initialSettings.language;
    _currency = widget.initialSettings.currency == 'JPY' ? 'JPY' : 'USD';
    _seasonalEventCountries = widget.initialSettings.seasonalEventCountries;
    _enableTodoList = widget.initialSettings.enableTodoList;
    _enablePayroll = widget.initialSettings.enablePayroll;
    _enableNotification = widget.initialSettings.enableNotifications;
    _showBirthdayAge = widget.initialSettings.showBirthdayAge;
    _themePreset = widget.initialThemePreset;
    _appIconStyle = AppIconService.parse(widget.initialSettings.appIconStyle);
    _savedUsername = widget.username;
    _savedEmail = widget.initialSettings.email;
    if (widget.initialSettings.birthday.isNotEmpty) {
      _birthday = DateTime.tryParse(widget.initialSettings.birthday);
    }
    _birthdayDraft = _birthday ?? DateTime.now();
    unawaited(_loadAppIconPreference());
  }

  Future<void> _selectTimezone(String timezone) async {
    if (timezone == _timezone) return;
    final previous = _timezone;
    setState(() => _timezone = timezone);
    final ok = await _autoSaveSettings(
      timezoneOverride: timezone,
      settingsEndpoint: '/api/user/settings',
    );
    if (!ok && mounted) setState(() => _timezone = previous);
  }

  String _formatBirthday(DateTime? dt) {
    if (dt == null) return _isJa ? '未設定' : 'Not set';
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  Future<void> _loadAppIconPreference() async {
    final preferences = await SharedPreferences.getInstance();
    final storedStyle = preferences.getString('app_icon_style');
    final style = AppIconService.parse(
      storedStyle ?? widget.initialSettings.appIconStyle,
    );
    if (mounted) setState(() => _appIconStyle = style);
  }

  Future<void> _refreshSettingsData() async {
    if (TrialModeService().isTrialMode) {
      await _loadAppIconPreference();
      return;
    }
    final uri = Uri.parse('${widget.backendBaseUrl}/api/auth/settings');
    final headers = <String, String>{
      'Authorization': 'Bearer ${widget.authToken}',
      'Accept-Language': _isJa ? 'ja' : 'en',
    };
    final response = widget.httpClient == null
        ? await BackendHttpClient.get(uri, headers: headers)
        : await widget.httpClient!.get(uri, headers: headers);
    if (response.statusCode == 200 && mounted) {
      final data = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>
          : <String, dynamic>{};
      final updated = UserAppSettings.fromJson(data);
      await updated.saveToCache();
      unawaited(
        syncPendingOnboardingSettings(
          backendBaseUrl: widget.backendBaseUrl,
          authToken: widget.authToken,
        ),
      );
      setState(() {
        _timezone = updated.timezone;
        _language = updated.language;
        _currency = updated.currency == 'JPY' ? 'JPY' : 'USD';
        _seasonalEventCountries = updated.seasonalEventCountries;
        _enableTodoList = updated.enableTodoList;
        _enablePayroll = updated.enablePayroll;
        _enableNotification = updated.enableNotifications;
        _showBirthdayAge = updated.showBirthdayAge;
        _appIconStyle = AppIconService.parse(updated.appIconStyle);
        _savedEmail = updated.email;
        _birthday = updated.birthday.isEmpty
            ? null
            : DateTime.tryParse(updated.birthday);
        _birthdayDraft = _birthday ?? DateTime.now();
      });
      await widget.onSettingsUpdated(updated);
    }
    await _loadAppIconPreference();
  }

  Future<void> _selectThemePreset() async {
    final selected = await showCupertinoModalPopup<AppThemePreset>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(_isJa ? 'アプリテーマ' : 'App Theme'),
        actions: [
          for (final preset in AppThemePreset.values)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext, preset),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(preset.label(_isJa)),
                  if (preset == _themePreset) ...[
                    const SizedBox(width: 8),
                    Icon(CupertinoIcons.checkmark, size: 17, color: appleRed),
                  ],
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(_isJa ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
    if (selected == null || selected == _themePreset) return;

    final previous = _themePreset;
    setState(() => _themePreset = selected);
    try {
      await widget.onThemePresetChanged?.call(selected);
    } catch (error) {
      if (!mounted) return;
      setState(() => _themePreset = previous);
      _showSnack(
        _isJa ? 'テーマを保存できませんでした: $error' : 'Could not save theme: $error',
        isError: true,
      );
    }
  }

  Future<void> _selectAppIcon() async {
    final selected = await Navigator.of(context).push<AppIconStyle>(
      MaterialPageRoute(
        builder: (_) =>
            AppIconPickerPage(selectedStyle: _appIconStyle, isJapanese: _isJa),
      ),
    );
    if (selected == null || selected == _appIconStyle) return;

    final saved = await _autoSaveSettings(
      appIconStyleOverride: selected,
      showSuccessToast: false,
    );
    if (!saved || !mounted) return;

    final preferences = await SharedPreferences.getInstance();
    await preferences.setString('app_icon_style', selected.name);
    final isSupported = await AppIconService.apply(selected);
    if (!mounted) return;
    setState(() => _appIconStyle = selected);
    _showSnack(
      isSupported
          ? (_isJa ? 'アプリアイコンを変更しました。' : 'App icon updated.')
          : (_isJa
                ? '保存しました。Web/PWAではホーム画面のアイコンを削除し、ブラウザから「ホーム画面に追加」をもう一度行ってください。'
                : 'Saved. For web/PWA, remove the current home screen icon and use "Add to Home Screen" in your browser again.'),
    );
  }

  @override
  void didUpdateWidget(covariant SettingsPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.initialThemePreset != widget.initialThemePreset) {
      _themePreset = widget.initialThemePreset;
    }
    if (oldWidget.initialSettings != widget.initialSettings) {
      _timezone = widget.initialSettings.timezone;
      _language = widget.initialSettings.language;
      _currency = widget.initialSettings.currency == 'JPY' ? 'JPY' : 'USD';
      _enableTodoList = widget.initialSettings.enableTodoList;
      _enablePayroll = widget.initialSettings.enablePayroll;
      _enableNotification = widget.initialSettings.enableNotifications;
      _showBirthdayAge = widget.initialSettings.showBirthdayAge;
      _appIconStyle = AppIconService.parse(widget.initialSettings.appIconStyle);
      _savedEmail = widget.initialSettings.email;
      _birthday = widget.initialSettings.birthday.isNotEmpty
          ? DateTime.tryParse(widget.initialSettings.birthday)
          : null;
    }
  }

  String _extractFriendlyError(http.Response response, String fallback) {
    if (response.statusCode == 404) {
      return _isJa
          ? 'APIが見つかりません (404)。ローカルでテストする場合は --dart-define=BACKEND_BASE_URL=http://localhost:8080 を指定するか、mainへマージしてRenderにデプロイしてください。'
          : 'API endpoint not found (404). Run Flutter with --dart-define=BACKEND_BASE_URL=http://localhost:8080 for local testing, or deploy the updated backend.';
    }
    if (response.statusCode == 401) {
      return _isJa
          ? '認証の有効期限が切れました (401)。一度ログアウトして再ログインしてください。'
          : 'Session expired (401). Please log out and log in again.';
    }
    try {
      if (response.body.isNotEmpty) {
        final decoded = jsonDecode(response.body);
        if (decoded is Map<String, dynamic>) {
          final msg = decoded['message']?.toString();
          if (msg != null &&
              msg.isNotEmpty &&
              msg != 'Not Found' &&
              msg != 'No message available') {
            return msg;
          }
          final err = decoded['error']?.toString();
          if (err != null && err.isNotEmpty && err != 'Not Found') {
            return err;
          }
        }
      }
    } catch (_) {}
    return '$fallback (HTTP ${response.statusCode})';
  }

  Future<bool> _autoSaveSettings({
    String? usernameOverride,
    String? emailOverride,
    DateTime? birthdayOverride,
    bool clearBirthday = false,
    String? currencyOverride,
    String? languageOverride,
    bool? enableTodoListOverride,
    bool? enablePayrollOverride,
    bool? enableNotificationsOverride,
    bool? showBirthdayAgeOverride,
    List<String>? seasonalEventCountriesOverride,
    String? timezoneOverride,
    AppIconStyle? appIconStyleOverride,
    String settingsEndpoint = '/api/auth/settings',
    bool showSuccessToast = false,
  }) async {
    final nextUsername = (usernameOverride ?? _savedUsername).trim();
    final nextEmail = (emailOverride ?? _savedEmail).trim();

    if (nextUsername.length < 3) {
      _showSnack(
        _isJa
            ? 'ユーザー名は3文字以上で入力してください。'
            : 'Username must be at least 3 characters.',
        isError: true,
      );
      return false;
    }

    if (nextEmail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(nextEmail)) {
      _showSnack(
        _isJa ? '有効なメールアドレスを入力してください。' : 'Please enter a valid email address.',
        isError: true,
      );
      return false;
    }

    final effectiveBday = clearBirthday
        ? null
        : (birthdayOverride ?? _birthday);
    final bdayStr = effectiveBday == null ? '' : _formatBirthday(effectiveBday);
    final nextCurrency = currencyOverride ?? _currency;
    final nextLanguage = languageOverride ?? _language;
    final nextTodo = enableTodoListOverride ?? _enableTodoList;
    final nextPayroll = enablePayrollOverride ?? _enablePayroll;
    final nextNotification = enableNotificationsOverride ?? _enableNotification;
    final nextShowBirthdayAge = showBirthdayAgeOverride ?? _showBirthdayAge;
    final nextSeasonalCountries =
        seasonalEventCountriesOverride ?? _seasonalEventCountries;
    final nextTimezone = timezoneOverride ?? _timezone;
    final nextAppIconStyle = appIconStyleOverride ?? _appIconStyle;
    final isFeatureToggle =
        enableTodoListOverride != null || enablePayrollOverride != null;
    final prevTodo = _enableTodoList;
    final prevPayroll = _enablePayroll;
    final previousSettings = UserAppSettings(
      timezone: _timezone,
      language: _language,
      email: _savedEmail,
      birthday: _birthday == null ? '' : _formatBirthday(_birthday),
      currency: _currency,
      enableTodoList: prevTodo,
      enablePayroll: prevPayroll,
      enableNotifications: _enableNotification,
      showBirthdayAge: _showBirthdayAge,
      seasonalEventCountries: _seasonalEventCountries,
      appIconStyle: _appIconStyle.name,
      setupComplete: true,
    );

    if (isFeatureToggle) {
      setState(() {
        _enableTodoList = nextTodo;
        _enablePayroll = nextPayroll;
      });
      await widget.onSettingsUpdated(
        UserAppSettings(
          timezone: nextTimezone,
          language: nextLanguage,
          email: _savedEmail,
          birthday: bdayStr,
          currency: nextCurrency,
          enableTodoList: nextTodo,
          enablePayroll: nextPayroll,
          enableNotifications: nextNotification,
          showBirthdayAge: nextShowBirthdayAge,
          seasonalEventCountries: nextSeasonalCountries,
          appIconStyle: nextAppIconStyle.name,
          setupComplete: true,
        ),
      );
    }
    if (TrialModeService().isTrialMode) {
      final current = TrialModeService().appSettings;
      final updated = UserAppSettings(
        timezone: nextTimezone,
        language: nextLanguage,
        email: nextEmail,
        birthday: bdayStr,
        currency: nextCurrency,
        enableTodoList: nextTodo,
        enablePayroll: nextPayroll,
        enableNotifications: nextNotification,
        showBirthdayAge: nextShowBirthdayAge,
        seasonalEventCountries: nextSeasonalCountries,
        appIconStyle: nextAppIconStyle.name,
        taxEnabled: current.taxEnabled,
        taxRatePercent: current.taxRatePercent,
        fixedMonthlyDeduction: current.fixedMonthlyDeduction,
        monthlyPayrollTarget: current.monthlyPayrollTarget,
        yearlyPayrollTarget: current.yearlyPayrollTarget,
        payrollTargetPeriod: current.payrollTargetPeriod,
        setupComplete: true,
      );
      TrialModeService().updateSettings(updated);
      if (mounted) {
        setState(() {
          _savedUsername = nextUsername;
          _savedEmail = nextEmail;
          _timezone = nextTimezone;
          _language = nextLanguage;
          _currency = nextCurrency;
          _enableTodoList = nextTodo;
          _enablePayroll = nextPayroll;
          _enableNotification = nextNotification;
          _showBirthdayAge = nextShowBirthdayAge;
          _seasonalEventCountries = nextSeasonalCountries;
          _birthday = effectiveBday;
        });
      }
      await widget.onSettingsUpdated(updated);
      if (showSuccessToast && mounted) {
        _showSnack(_isJa ? 'アカウント情報を更新しました。' : 'Account info updated.');
      }
      return true;
    }
    try {
      final uri = Uri.parse('${widget.backendBaseUrl}$settingsEndpoint');
      final headers = {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer ${widget.authToken}',
        'Accept-Language': nextLanguage,
      };
      final body = jsonEncode({
        'username': nextUsername,
        'email': nextEmail,
        'birthday': bdayStr,
        'currency': nextCurrency,
        'timezone': nextTimezone,
        'language': nextLanguage,
        'enableTodoList': nextTodo,
        'enablePayroll': nextPayroll,
        'enableNotifications': nextNotification,
        'showBirthdayAge': nextShowBirthdayAge,
        'seasonalEventCountries': nextSeasonalCountries,
        'appIconStyle': nextAppIconStyle.name,
        'setupComplete': true,
      });
      final response = widget.httpClient == null
          ? await BackendHttpClient.put(uri, headers: headers, body: body)
          : await widget.httpClient!.put(uri, headers: headers, body: body);

      if (response.statusCode == 200) {
        final Map<String, dynamic> data = response.body.isNotEmpty
            ? jsonDecode(response.body) as Map<String, dynamic>
            : <String, dynamic>{};
        final updated = UserAppSettings.fromJson(data);
        await updated.saveToCache();
        final prefs = await SharedPreferences.getInstance();
        final updatedUser = data['username']?.toString() ?? nextUsername;
        await prefs.setString('auth_username', updatedUser);
        if (mounted) {
          setState(() {
            _savedUsername = updatedUser;
            _timezone = updated.timezone;
            _savedEmail = updated.email;
            _language = updated.language;
            _currency = updated.currency;
            _enableTodoList = updated.enableTodoList;
            _enablePayroll = updated.enablePayroll;
            _enableNotification = updated.enableNotifications;
            _showBirthdayAge = updated.showBirthdayAge;
            _seasonalEventCountries = updated.seasonalEventCountries;
            _appIconStyle = AppIconService.parse(updated.appIconStyle);
            _birthday = updated.birthday.isNotEmpty
                ? DateTime.tryParse(updated.birthday)
                : null;
          });
        }
        await widget.onSettingsUpdated(updated);
        if (showSuccessToast && mounted) {
          _showSnack(_isJa ? 'アカウント情報を更新しました。' : 'Account info updated.');
        }
        return true;
      } else {
        if (isFeatureToggle && mounted) {
          setState(() {
            _enableTodoList = prevTodo;
            _enablePayroll = prevPayroll;
          });
          await widget.onSettingsUpdated(previousSettings);
        }
        if (seasonalEventCountriesOverride != null) {
          await previousSettings.saveToCache();
          if (mounted) await widget.onSettingsUpdated(previousSettings);
        }
        _showSnack(
          _extractFriendlyError(
            response,
            _isJa ? '設定の更新に失敗しました' : 'Failed to update settings',
          ),
          isError: true,
        );
        return false;
      }
    } catch (e) {
      if (isFeatureToggle && mounted) {
        setState(() {
          _enableTodoList = prevTodo;
          _enablePayroll = prevPayroll;
        });
        await widget.onSettingsUpdated(previousSettings);
      }
      if (seasonalEventCountriesOverride != null) {
        await previousSettings.saveToCache();
        if (mounted) await widget.onSettingsUpdated(previousSettings);
      }
      _showSnack(
        _isJa ? 'サーバーに接続できませんでした: $e' : 'Could not reach server: $e',
        isError: true,
      );
      return false;
    }
  }

  Future<void> _showEditAccountDialog() async {
    final result = await showDialog(
      context: context,
      builder: (_) => _EditAccountDialog(
        backendBaseUrl: widget.backendBaseUrl,
        authToken: widget.authToken,
        initialUsername: _savedUsername,
        initialEmail: _savedEmail,
        currentSettings: UserAppSettings(
          timezone: _timezone,
          language: _language,
          email: _savedEmail,
          birthday: _birthday == null ? '' : _formatBirthday(_birthday),
          currency: _currency,
          enableTodoList: _enableTodoList,
          enablePayroll: _enablePayroll,
          enableNotifications: _enableNotification,
          showBirthdayAge: _showBirthdayAge,
          seasonalEventCountries: _seasonalEventCountries,
          setupComplete: true,
        ),
        isJa: _isJa,
      ),
    );
    if (result != null && mounted) {
      final updated = result['settings'] as UserAppSettings;
      final updatedUsername = result['username'] as String;
      setState(() {
        _savedUsername = updatedUsername;
        _savedEmail = updated.email;
        _showBirthdayAge = updated.showBirthdayAge;
      });
      await widget.onSettingsUpdated(updated);
      _showSnack(_isJa ? 'アカウント情報を更新しました。' : 'Account info updated.');
    }
  }

  void _pickBirthday() {
    if (_birthday != null) return;
    setState(() {
      _birthdayPickerExpanded = !_birthdayPickerExpanded;
    });
  }

  Future<void> _selectBirthdayAgeDisplay() async {
    final selected = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(_isJa ? '誕生日イベントの年齢表示' : 'Birthday Age Display'),
        actions: [
          for (final enabled in [true, false])
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext, enabled),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(enabled ? 'ON' : 'OFF'),
                  if (enabled == _showBirthdayAge) ...[
                    const SizedBox(width: 8),
                    Icon(CupertinoIcons.checkmark, size: 17, color: appleRed),
                  ],
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(_isJa ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
    if (selected == null || selected == _showBirthdayAge || !mounted) return;

    final previous = _showBirthdayAge;
    setState(() => _showBirthdayAge = selected);
    final ok = await _autoSaveSettings(showBirthdayAgeOverride: selected);
    if (!ok && mounted) {
      setState(() => _showBirthdayAge = previous);
    }
  }

  Widget _selectorValue(String value) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isNarrow = screenWidth <= 430;
    return ConstrainedBox(
      constraints: BoxConstraints(maxWidth: isNarrow ? screenWidth * 0.5 : 220),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: appleSecondaryLabel,
                fontSize: isNarrow ? 14 : 15,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Icon(
            CupertinoIcons.chevron_up_chevron_down,
            size: 16,
            color: appleSecondaryLabel,
          ),
        ],
      ),
    );
  }

  Widget _singleLineText(String text) => Text(
    text,
    maxLines: 1,
    softWrap: false,
    overflow: TextOverflow.ellipsis,
    style: TextStyle(
      fontSize: MediaQuery.of(context).size.width <= 430 ? 15 : null,
    ),
  );

  Future<String?> _selectString(
    String title,
    List<String> values,
    String current, [
    Map<String, String>? labels,
  ]) {
    return showCupertinoModalPopup<String>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(title),
        actions: [
          for (final value in values)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext, value),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      labels?[value] ?? value,
                      textAlign: TextAlign.center,
                    ),
                  ),
                  if (value == current) ...[
                    const SizedBox(width: 8),
                    Icon(CupertinoIcons.checkmark, size: 17, color: appleRed),
                  ],
                ],
              ),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(_isJa ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
  }

  Future<void> _selectSeasonalEventCountries() async {
    if (_isSavingSeasonalCountries) return;
    var selected = List<String>.from(_displaySeasonalEventCountries);
    final result = await showCupertinoModalPopup<List<String>>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => CupertinoActionSheet(
          title: Text(_isJa ? '行事・祝日' : 'Holidays & Events'),
          actions: [
            for (final country in SeasonalEventsService.countries)
              CupertinoActionSheetAction(
                onPressed: () {
                  setSheetState(() {
                    selected.contains(country)
                        ? selected.remove(country)
                        : selected.add(country);
                  });
                },
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      SeasonalEventsService.countryLabel(country, _language),
                    ),
                    if (selected.contains(country)) ...[
                      const SizedBox(width: 8),
                      Icon(CupertinoIcons.checkmark, size: 17, color: appleRed),
                    ],
                  ],
                ),
              ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () =>
                Navigator.pop(sheetContext, List<String>.from(selected)),
            child: Text(_isJa ? '完了' : 'Done'),
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final previous = _seasonalEventCountries == null
        ? null
        : List<String>.from(_seasonalEventCountries!);
    setState(() {
      _isSavingSeasonalCountries = true;
    });
    try {
      if (!await _autoSaveSettings(seasonalEventCountriesOverride: result) &&
          mounted) {
        setState(() => _seasonalEventCountries = previous);
      }
    } finally {
      if (mounted) setState(() => _isSavingSeasonalCountries = false);
    }
  }

  Future<void> _confirmBirthday() async {
    if (_birthday != null) return;
    final picked = _birthdayDraft;
    final prev = _birthday;
    final formatted = _formatBirthday(picked);
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_isJa ? '誕生日の確認' : 'Confirm Birthday'),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _isJa
                ? '誕生日を $formatted に設定しますか？\n一度設定すると後から変更できません。'
                : 'Set your birthday to $formatted?\nOnce saved, your birthday cannot be changed.',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_isJa ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_isJa ? '確定' : 'Confirm'),
          ),
        ],
      ),
    );

    if (confirmed == true && mounted) {
      setState(() => _birthday = picked);
      final ok = await _autoSaveSettings(birthdayOverride: picked);
      if (!ok && mounted) {
        setState(() => _birthday = prev);
      } else if (mounted) {
        setState(() => _birthdayPickerExpanded = false);
      }
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final currentCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    bool obscure1 = true;
    bool obscure2 = true;
    bool obscure3 = true;
    bool submitting = false;
    String? errText;

    final changed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => CupertinoAlertDialog(
          title: Text(_isJa ? 'パスワードを変更' : 'Change Password'),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Column(
              children: [
                CupertinoTextField(
                  controller: currentCtrl,
                  obscureText: obscure1,
                  placeholder: _isJa ? '現在のパスワード' : 'Current Password',
                  style: TextStyle(color: _palette.text, fontSize: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  suffix: GestureDetector(
                    onTap: () => setDialogState(() => obscure1 = !obscure1),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        obscure1
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye,
                        size: 18,
                        color: appleSecondaryLabel,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: newCtrl,
                  obscureText: obscure2,
                  placeholder: _isJa ? '新しいパスワード' : 'New Password',
                  onChanged: (_) => setDialogState(() {}),
                  style: TextStyle(color: _palette.text, fontSize: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  suffix: GestureDetector(
                    onTap: () => setDialogState(() => obscure2 = !obscure2),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        obscure2
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye,
                        size: 18,
                        color: appleSecondaryLabel,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      newCtrl.text.length >= 6
                          ? Icons.check_circle_outline
                          : Icons.close,
                      size: 17,
                      color: newCtrl.text.length >= 6
                          ? CupertinoColors.systemGreen
                          : CupertinoColors.systemRed,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _isJa ? '6文字以上' : 'At least 6 characters',
                        style: TextStyle(
                          color: appleSecondaryLabel,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                CupertinoTextField(
                  controller: confirmCtrl,
                  obscureText: obscure3,
                  placeholder: _isJa ? '新しいパスワード（確認）' : 'Confirm New Password',
                  onChanged: (_) => setDialogState(() {}),
                  style: TextStyle(color: _palette.text, fontSize: 16),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 8,
                  ),
                  suffix: GestureDetector(
                    onTap: () => setDialogState(() => obscure3 = !obscure3),
                    child: Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: Icon(
                        obscure3
                            ? CupertinoIcons.eye_slash
                            : CupertinoIcons.eye,
                        size: 18,
                        color: appleSecondaryLabel,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      newCtrl.text.isNotEmpty &&
                              newCtrl.text == confirmCtrl.text
                          ? Icons.check_circle_outline
                          : Icons.close,
                      size: 17,
                      color:
                          newCtrl.text.isNotEmpty &&
                              newCtrl.text == confirmCtrl.text
                          ? CupertinoColors.systemGreen
                          : CupertinoColors.systemRed,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        _isJa ? '新しいパスワード一致' : 'New passwords match',
                        style: TextStyle(
                          color: appleSecondaryLabel,
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                if (errText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errText!,
                    style: TextStyle(color: appleRed, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(false),
              child: Text(_isJa ? 'キャンセル' : 'Cancel'),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: submitting
                  ? null
                  : () async {
                      if (newCtrl.text.length < 6) {
                        setDialogState(
                          () => errText = _isJa
                              ? '6文字以上で入力してください。'
                              : 'Minimum 6 characters required.',
                        );
                        return;
                      }
                      if (newCtrl.text != confirmCtrl.text) {
                        setDialogState(
                          () => errText = _isJa
                              ? '新しいパスワードが一致しません。'
                              : 'New passwords do not match.',
                        );
                        return;
                      }
                      setDialogState(() {
                        submitting = true;
                        errText = null;
                      });
                      try {
                        final res = await BackendHttpClient.post(
                          Uri.parse(
                            '${widget.backendBaseUrl}/api/auth/change-password',
                          ),
                          headers: {
                            'Content-Type': 'application/json',
                            'Authorization': 'Bearer ${widget.authToken}',
                            'Accept-Language': _isJa ? 'ja' : 'en',
                          },
                          body: jsonEncode({
                            'currentPassword': currentCtrl.text,
                            'newPassword': newCtrl.text,
                          }),
                        );
                        if (!ctx.mounted) return;
                        if (res.statusCode == 200) {
                          Navigator.of(ctx).pop(true);
                          return;
                        }
                        setDialogState(() {
                          errText = _extractFriendlyError(
                            res,
                            _isJa
                                ? 'パスワードの変更に失敗しました。'
                                : 'Failed to change password.',
                          );
                          submitting = false;
                        });
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            errText = _isJa
                                ? 'サーバーに接続できませんでした: $e'
                                : 'Network error: $e';
                            submitting = false;
                          });
                        }
                      }
                    },
              child: Text(_isJa ? '変更する' : 'Update'),
            ),
          ],
        ),
      ),
    );

    currentCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();

    if (changed == true && mounted) {
      _showSnack(_isJa ? 'パスワードを変更しました。' : 'Password changed successfully.');
    }
  }

  Future<void> _showLogoutConfirmDialog() async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_isJa ? 'ログアウト' : 'Log Out'),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _isJa ? '本当にログアウトしますか？' : 'Are you sure you want to log out?',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_isJa ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_isJa ? 'ログアウト' : 'Log Out'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      widget.onLogout();
    }
  }

  Future<void> _showDeleteAccountDialog() async {
    // Step 1: Apple UI Password Confirmation
    final enteredPassword = await showCupertinoDialog<String>(
      context: context,
      builder: (ctx) => SettingsDeleteAccountPasswordDialog(
        isJapanese: _isJa,
        textColor: appleText,
        secondaryLabelColor: appleSecondaryLabel,
        accentColor: appleRed,
      ),
    );

    if (enteredPassword == null || enteredPassword.isEmpty || !mounted) return;

    // Step 2: Apple UI Permanent Deletion ("Never Recover") Confirmation
    final confirmedForever = await showCupertinoDialog<bool>(
      context: context,
      builder: (ctx) => CupertinoAlertDialog(
        title: Text(_isJa ? '完全に削除しますか？' : 'Permanently Delete Account?'),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(
            _isJa
                ? 'この操作は取り消せません。アカウントとすべての予定・To-Doデータは完全に削除され、二度と復元できません。'
                : 'This action cannot be undone. Your account and all data will be permanently deleted and can never be recovered.',
          ),
        ),
        actions: [
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(_isJa ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(_isJa ? '永久に削除' : 'Delete Forever'),
          ),
        ],
      ),
    );

    if (confirmedForever != true || !mounted) return;

    try {
      final res = await BackendHttpClient.delete(
        Uri.parse('${widget.backendBaseUrl}/api/auth/account'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.authToken}',
          'Accept-Language': _isJa ? 'ja' : 'en',
        },
        body: jsonEncode({'password': enteredPassword}),
      );

      if (!mounted) return;
      if (res.statusCode == 200) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.clear();
        if (mounted) widget.onLogout();
        return;
      }

      _showSnack(
        _extractFriendlyError(
          res,
          _isJa ? 'アカウントの削除に失敗しました。' : 'Failed to delete account.',
        ),
        isError: true,
      );
    } catch (e) {
      if (mounted) {
        _showSnack(
          _isJa ? 'サーバーに接続できませんでした: $e' : 'Network error: $e',
          isError: true,
        );
      }
    }
  }

  void _showSnack(String msg, {bool isError = false, bool floating = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.clearSnackBars();
    messenger?.showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? appleRed : const Color(0xFF34C759),
        behavior: floating ? SnackBarBehavior.floating : null,
      ),
    );
  }

  String _inquiryCategoryLabel(String category) {
    if (_isJa) {
      return switch (category) {
        'UI' => 'UI・デザイン改善',
        'BUG' => '不具合報告',
        'FEATURE' => '機能リクエスト',
        _ => 'その他のお問い合わせ',
      };
    }
    return switch (category) {
      'UI' => 'UI / Design Improvement',
      'BUG' => 'Bug Report',
      'FEATURE' => 'Feature Request',
      _ => 'General Inquiry',
    };
  }

  Future<void> _showInquiryForm() async {
    final subjectController = TextEditingController();
    final detailsController = TextEditingController();
    var category = 'GENERAL';
    var submitting = false;
    String? errorText;

    try {
      await showCupertinoModalPopup<void>(
        context: context,
        builder: (sheetContext) => StatefulBuilder(
          builder: (sheetContext, setSheetState) {
            final maxHeight = MediaQuery.of(sheetContext).size.height * 0.92;

            Future<void> chooseCategory() async {
              final selected = await showCupertinoModalPopup<String>(
                context: sheetContext,
                builder: (actionContext) => CupertinoActionSheet(
                  title: Text(_isJa ? 'お問い合わせの種類' : 'Inquiry Category'),
                  actions: [
                    for (final option in ['UI', 'BUG', 'FEATURE', 'GENERAL'])
                      CupertinoActionSheetAction(
                        onPressed: () =>
                            Navigator.of(actionContext).pop(option),
                        child: Text(_inquiryCategoryLabel(option)),
                      ),
                  ],
                  cancelButton: CupertinoActionSheetAction(
                    onPressed: () => Navigator.of(actionContext).pop(),
                    child: Text(_isJa ? 'キャンセル' : 'Cancel'),
                  ),
                ),
              );
              if (selected != null && sheetContext.mounted) {
                setSheetState(() {
                  category = selected;
                  errorText = null;
                });
              }
            }

            Future<void> submitInquiry() async {
              final title = sanitizeInputText(subjectController.text);
              final description = sanitizeInputText(detailsController.text);
              if (title.isEmpty ||
                  description.isEmpty ||
                  !isWithinInputLimit(title, inquiryTitleMaxLength) ||
                  !isWithinInputLimit(description, inquiryDetailsMaxLength)) {
                setSheetState(() {
                  errorText = _isJa
                      ? '件名と内容を入力してください（件名200文字、内容10000文字以内）。'
                      : 'Enter a subject (up to 200 characters) and details (up to 10000 characters).';
                });
                return;
              }

              setSheetState(() {
                submitting = true;
                errorText = null;
              });
              try {
                final response = await BackendHttpClient.post(
                  Uri.parse('${widget.backendBaseUrl}/api/inquiries'),
                  headers: {
                    'Content-Type': 'application/json',
                    'Authorization': 'Bearer ${widget.authToken}',
                    'Accept-Language': _isJa ? 'ja' : 'en',
                  },
                  body: jsonEncode({
                    'category': category,
                    'title': title,
                    'description': description,
                  }),
                );
                if (response.statusCode != 201) {
                  throw Exception(
                    _extractFriendlyError(
                      response,
                      _isJa
                          ? 'お問い合わせを送信できませんでした。'
                          : 'Could not submit the inquiry.',
                    ),
                  );
                }
                final decoded = jsonDecode(response.body);
                if (decoded is! Map<String, dynamic> ||
                    decoded['status'] != 'submitted') {
                  throw const FormatException('Invalid inquiry response');
                }
                if (!sheetContext.mounted) return;
                Navigator.of(sheetContext).pop();
                _showSnack(
                  _isJa
                      ? 'お問い合わせを受け付けました。ご協力ありがとうございます。'
                      : 'Thank you! Your inquiry has been received.',
                  floating: true,
                );
              } catch (e) {
                if (sheetContext.mounted) {
                  setSheetState(() {
                    errorText = e.toString().replaceFirst('Exception: ', '');
                  });
                }
              } finally {
                if (sheetContext.mounted) {
                  setSheetState(() => submitting = false);
                }
              }
            }

            return SafeArea(
              top: false,
              child: Material(
                color: appleGroupedBg,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxHeight),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                _isJa ? 'お問い合わせ・ご要望' : 'Contact & Feedback',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: submitting
                                  ? null
                                  : () => Navigator.of(sheetContext).pop(),
                              child: Text(_isJa ? '閉じる' : 'Close'),
                            ),
                          ],
                        ),
                      ),
                      Flexible(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          children: [
                            Text(
                              _isJa ? '種類' : 'Category',
                              style: TextStyle(
                                fontWeight: FontWeight.w600,
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(height: 6),
                            CupertinoButton(
                              color: appleSurface,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              onPressed: chooseCategory,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _inquiryCategoryLabel(category),
                                      style: TextStyle(color: appleText),
                                    ),
                                  ),
                                  Icon(
                                    CupertinoIcons.chevron_up_chevron_down,
                                    size: 16,
                                    color: appleSecondaryLabel,
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            CupertinoTextField(
                              controller: subjectController,
                              placeholder: _isJa ? '件名' : 'Subject',
                              maxLines: 1,
                              maxLength: inquiryTitleMaxLength,
                              maxLengthEnforcement:
                                  MaxLengthEnforcement.enforced,
                              inputFormatters: const [
                                SafeTextInputFormatter(),
                                CodePointLengthFormatter(inquiryTitleMaxLength),
                              ],
                              padding: const EdgeInsets.all(14),
                              style: TextStyle(
                                color: _palette.text,
                                fontSize: 16,
                              ),
                              decoration: BoxDecoration(
                                color: appleSurface,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            const SizedBox(height: 12),
                            CupertinoTextField(
                              controller: detailsController,
                              placeholder: _isJa ? 'お問い合わせ内容' : 'Details',
                              maxLines: 5,
                              minLines: 4,
                              maxLength: inquiryDetailsMaxLength,
                              maxLengthEnforcement:
                                  MaxLengthEnforcement.enforced,
                              inputFormatters: const [
                                SafeTextInputFormatter(),
                                CodePointLengthFormatter(
                                  inquiryDetailsMaxLength,
                                ),
                              ],
                              padding: const EdgeInsets.all(14),
                              style: TextStyle(
                                color: _palette.text,
                                fontSize: 16,
                              ),
                              decoration: BoxDecoration(
                                color: appleSurface,
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            if (errorText != null) ...[
                              const SizedBox(height: 8),
                              Text(
                                errorText!,
                                style: TextStyle(color: appleRed, fontSize: 13),
                              ),
                            ],
                            const SizedBox(height: 8),
                            CupertinoButton.filled(
                              onPressed: submitting ? null : submitInquiry,
                              child: submitting
                                  ? CupertinoActivityIndicator(
                                      color: _palette.onAccent,
                                    )
                                  : Text(_isJa ? '送信する' : 'Submit'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      );
    } finally {
      subjectController.dispose();
      detailsController.dispose();
    }
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 6),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: appleSecondaryLabel,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: appleGroupedBg,
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: _PullDownRefresh(
            onRefresh: _refreshSettingsData,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(
                parent: BouncingScrollPhysics(),
              ),
              padding: const EdgeInsets.only(bottom: 40),
              children: [
                // ACCOUNT & PROFILE (Single shared Edit button for Username & Email)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        (_isJa ? 'アカウント' : 'Account').toUpperCase(),
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: appleSecondaryLabel,
                          letterSpacing: 0.4,
                        ),
                      ),
                      TextButton.icon(
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: _showEditAccountDialog,
                        icon: Icon(
                          CupertinoIcons.pencil,
                          size: 14,
                          color: appleRed,
                        ),
                        label: Text(
                          _isJa ? '編集' : 'Edit',
                          style: TextStyle(color: appleRed, fontSize: 13),
                        ),
                      ),
                    ],
                  ),
                ),
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  elevation: 0,
                  color: appleSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          CupertinoIcons.person_fill,
                          color: appleRed,
                        ),
                        title: Row(
                          children: [
                            Text(_isJa ? 'ユーザー名' : 'Username'),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                _savedUsername,
                                textAlign: TextAlign.end,
                                maxLines: 1,
                                style: TextStyle(
                                  fontSize: 24,
                                  color: appleText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(CupertinoIcons.mail, color: appleRed),
                        title: Row(
                          children: [
                            Text(_isJa ? 'メールアドレス' : 'Email Address'),
                            const SizedBox(width: 16),
                            Expanded(
                              child: Text(
                                _savedEmail.isEmpty
                                    ? (_isJa ? '未設定' : 'Not set')
                                    : _savedEmail,
                                textAlign: TextAlign.end,
                                maxLines: 1,
                                style: TextStyle(color: appleSecondaryLabel),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),
                      Column(
                        children: [
                          ListTile(
                            leading: Icon(CupertinoIcons.gift, color: appleRed),
                            title: Text(_isJa ? '誕生日' : 'Birthday'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  _formatBirthday(_birthday),
                                  style: TextStyle(
                                    color: appleSecondaryLabel,
                                    fontSize: 14,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Icon(
                                  _birthdayAgeExpanded
                                      ? CupertinoIcons.chevron_down
                                      : CupertinoIcons.chevron_forward,
                                  size: 16,
                                  color: appleSecondaryLabel,
                                ),
                              ],
                            ),
                            onTap: () => setState(
                              () =>
                                  _birthdayAgeExpanded = !_birthdayAgeExpanded,
                            ),
                          ),
                          if (_birthdayAgeExpanded)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(54, 0, 16, 12),
                              child: Column(
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(
                                          _isJa
                                              ? '誕生日イベントの年齢表示'
                                              : 'Show Age on Birthday Events',
                                        ),
                                      ),
                                      CupertinoButton(
                                        padding: EdgeInsets.zero,
                                        minimumSize: const Size(44, 32),
                                        onPressed: _selectBirthdayAgeDisplay,
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _showBirthdayAge ? 'ON' : 'OFF',
                                              style: TextStyle(
                                                color: appleSecondaryLabel,
                                                fontSize: 14,
                                              ),
                                            ),
                                            const SizedBox(width: 4),
                                            Icon(
                                              CupertinoIcons.chevron_down,
                                              size: 14,
                                              color: appleSecondaryLabel,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                  if (_birthday == null)
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Align(
                                          alignment: Alignment.centerLeft,
                                          child: CupertinoButton(
                                            padding: EdgeInsets.zero,
                                            onPressed: _pickBirthday,
                                            child: Text(
                                              _birthdayPickerExpanded
                                                  ? (_isJa
                                                        ? 'カレンダーを閉じる'
                                                        : 'Close Calendar')
                                                  : (_isJa
                                                        ? '誕生日を設定'
                                                        : 'Set Birthday'),
                                            ),
                                          ),
                                        ),
                                        if (_birthdayPickerExpanded)
                                          Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 2,
                                            ),
                                            child: Row(
                                              children: [
                                                Text(
                                                  _isJa ? '年' : 'Year',
                                                  style: TextStyle(
                                                    color: appleSecondaryLabel,
                                                    fontSize: 14,
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                CupertinoButton(
                                                  padding: EdgeInsets.zero,
                                                  minimumSize: Size.zero,
                                                  onPressed: () {
                                                    final currentYear =
                                                        DateTime.now().year;
                                                    final years = List.generate(
                                                      currentYear - 1920 + 1,
                                                      (index) =>
                                                          currentYear - index,
                                                    );
                                                    showCupertinoModalPopup<
                                                      void
                                                    >(
                                                      context: context,
                                                      builder: (popupContext) {
                                                        var initialIndex = years
                                                            .indexOf(
                                                              _birthdayDraft
                                                                  .year,
                                                            );
                                                        if (initialIndex < 0) {
                                                          initialIndex = 0;
                                                        }
                                                        return Container(
                                                          height: 250,
                                                          color: CupertinoColors
                                                              .systemBackground,
                                                          child: CupertinoPicker(
                                                            scrollController:
                                                                FixedExtentScrollController(
                                                                  initialItem:
                                                                      initialIndex,
                                                                ),
                                                            itemExtent: 32,
                                                            onSelectedItemChanged: (index) {
                                                              final year =
                                                                  years[index];
                                                              setState(() {
                                                                final maxDay = DateTime(
                                                                  year,
                                                                  _birthdayDraft
                                                                          .month +
                                                                      1,
                                                                  0,
                                                                ).day;
                                                                _birthdayDraft = DateTime(
                                                                  year,
                                                                  _birthdayDraft
                                                                      .month,
                                                                  _birthdayDraft
                                                                              .day >
                                                                          maxDay
                                                                      ? maxDay
                                                                      : _birthdayDraft
                                                                            .day,
                                                                );
                                                              });
                                                            },
                                                            children: years
                                                                .map(
                                                                  (
                                                                    year,
                                                                  ) => Center(
                                                                    child: Text(
                                                                      '$year',
                                                                    ),
                                                                  ),
                                                                )
                                                                .toList(),
                                                          ),
                                                        );
                                                      },
                                                    );
                                                  },
                                                  child: Text(
                                                    '${_birthdayDraft.year}',
                                                    style: const TextStyle(
                                                      fontSize: 14,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        InlineCalendarDatePicker(
                                          selectedDate: _birthdayDraft,
                                          isJapanese: _isJa,
                                          expanded: _birthdayPickerExpanded,
                                          minimumDate: DateTime(1920, 1, 1),
                                          maximumDate: DateTime.now(),
                                          onDateChanged: (date) => setState(
                                            () => _birthdayDraft = date,
                                          ),
                                        ),
                                        if (_birthdayPickerExpanded)
                                          Align(
                                            alignment: Alignment.centerRight,
                                            child: CupertinoButton(
                                              padding: EdgeInsets.zero,
                                              onPressed: _confirmBirthday,
                                              child: Text(
                                                _isJa
                                                    ? '誕生日を確定'
                                                    : 'Confirm Birthday',
                                                style: TextStyle(
                                                  color: appleRed,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),

                // PREFERENCES
                _sectionHeader(_isJa ? '一般' : 'General'),
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  elevation: 0,
                  color: appleSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(CupertinoIcons.sun_max, color: appleRed),
                        title: Text(_isJa ? 'テーマ設定' : 'Theme'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _themePreset.label(_isJa),
                              style: TextStyle(
                                color: appleSecondaryLabel,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              CupertinoIcons.chevron_up_chevron_down,
                              size: 16,
                              color: appleSecondaryLabel,
                            ),
                          ],
                        ),
                        onTap: _selectThemePreset,
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(
                          CupertinoIcons.app_badge,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? 'アプリアイコン' : 'App Icon'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _appIconStyle.label(_isJa),
                              style: TextStyle(
                                color: appleSecondaryLabel,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Icon(
                              CupertinoIcons.chevron_up_chevron_down,
                              size: 16,
                              color: appleSecondaryLabel,
                            ),
                          ],
                        ),
                        onTap: _selectAppIcon,
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),

                      ListTile(
                        leading: Icon(
                          CupertinoIcons.calendar,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? 'カレンダー' : 'Calendar'),
                        subtitle: Text(
                          _isJa
                              ? 'イベントタイプの追加・色や名称を変更します'
                              : 'Add event types and customize their colors and names',
                          style: TextStyle(
                            fontSize: 12,
                            color: appleSecondaryLabel,
                          ),
                        ),
                        trailing: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 16,
                          color: appleSecondaryLabel,
                        ),
                        onTap: () {
                          Navigator.of(context).push(
                            CupertinoPageRoute(
                              builder: (_) => CalendarSettingsPage(
                                backendBaseUrl: app.kBackendBaseUrl,
                                authToken: widget.authToken,
                                username: widget.username,
                                isJapanese: _isJa,
                              ),
                            ),
                          );
                        },
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),

                      ListTile(
                        leading: Icon(
                          CupertinoIcons.checkmark_circle,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? 'Todoリスト' : 'Todo List'),
                        subtitle: Text(
                          _isJa
                              ? 'タスクや締切を管理し、カレンダーと連携します'
                              : 'Manage tasks and deadlines synced with your calendar',
                          style: TextStyle(
                            fontSize: 12,
                            color: appleSecondaryLabel,
                          ),
                        ),
                        trailing: CupertinoSwitch(
                          activeTrackColor: appleRed,
                          value: _enableTodoList,
                          onChanged: (v) async {
                            final prev = _enableTodoList;
                            setState(() => _enableTodoList = v);
                            final ok = await _autoSaveSettings(
                              enableTodoListOverride: v,
                            );
                            if (!ok && mounted) {
                              setState(() => _enableTodoList = prev);
                            }
                          },
                        ),
                      ),

                      // 3. Payroll Page Setting
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(
                          CupertinoIcons.money_dollar_circle,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? '給与計算' : 'Payroll'),
                        subtitle: Text(
                          _isJa
                              ? '勤務予定から見込み給与を計算します'
                              : 'Estimate earnings from scheduled Job shifts',
                          style: TextStyle(
                            fontSize: 12,
                            color: appleSecondaryLabel,
                          ),
                        ),
                        trailing: CupertinoSwitch(
                          activeTrackColor: appleRed,
                          value: _enablePayroll,
                          onChanged: (v) async {
                            final prev = _enablePayroll;
                            setState(() => _enablePayroll = v);
                            final ok = await _autoSaveSettings(
                              enablePayrollOverride: v,
                            );
                            if (!ok && mounted) {
                              setState(() => _enablePayroll = prev);
                            }
                          },
                        ),
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),
                      // Notification Setting
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(
                          CupertinoIcons.bell_fill,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? '通知' : 'Notifications'),
                        subtitle: Text(
                          _isJa
                              ? '通知が有効な予定を事前にお知らせします'
                              : 'Receive reminders for events with alerts enabled',
                          style: TextStyle(
                            fontSize: 12,
                            color: appleSecondaryLabel,
                          ),
                        ),
                        trailing: CupertinoSwitch(
                          activeTrackColor: appleRed,
                          value: _enableNotification,
                          onChanged: (v) async {
                            final prev = _enableNotification;
                            setState(() => _enableNotification = v);
                            if (v) {
                              final granted =
                                  await requestBrowserNotificationPermission();
                              if (granted) {
                                try {
                                  await widget.onNotificationPermissionGranted
                                      ?.call();
                                } catch (_) {}
                              }
                            }
                            final ok = await _autoSaveSettings(
                              enableNotificationsOverride: v,
                            );
                            if (!ok && mounted) {
                              setState(() => _enableNotification = prev);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                ),

                _sectionHeader(_isJa ? '国' : 'Country & Region'),
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  elevation: 0,
                  color: appleSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(CupertinoIcons.globe, color: appleRed),
                        title: _singleLineText(_isJa ? '言語' : 'Language'),
                        trailing: _selectorValue(
                          _languageLabels[_language] ?? _language,
                        ),
                        onTap: () async {
                          final selected = await _selectString(
                            _isJa ? '言語' : 'Language',
                            const ['ja', 'en'],
                            _language,
                            _languageLabels,
                          );
                          if (selected == null || selected == _language) return;
                          final previous = _language;
                          setState(() => _language = selected);
                          if (!await _autoSaveSettings(
                                languageOverride: selected,
                              ) &&
                              mounted) {
                            setState(() => _language = previous);
                          }
                        },
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(CupertinoIcons.time, color: appleRed),
                        title: _singleLineText(_isJa ? 'タイムゾーン' : 'Timezone'),
                        trailing: _selectorValue(_timezoneLabel(_timezone)),
                        onTap: () async {
                          final selected = await showAppleTimezonePicker(
                            context,
                            currentTimezone: _timezone,
                            isJapanese: _isJa,
                          );
                          if (selected != null)
                            unawaited(_selectTimezone(selected));
                        },
                      ),
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(CupertinoIcons.sparkles, color: appleRed),
                        title: _singleLineText(
                          _isJa ? '行事・祝日' : 'Holidays & Events',
                        ),
                        subtitle: _singleLineText(
                          _isJa ? '表示する国を選択' : 'Choose countries to display',
                        ),
                        trailing: _isSavingSeasonalCountries
                            ? const SizedBox(
                                key: ValueKey('seasonal-countries-loading'),
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : _selectorValue(
                                _displaySeasonalEventCountries.isEmpty
                                    ? (_isJa ? '未選択' : 'None')
                                    : _displaySeasonalEventCountries
                                          .map(
                                            (country) =>
                                                SeasonalEventsService.countryLabel(
                                                  country,
                                                  _language,
                                                ),
                                          )
                                          .join(', '),
                              ),
                        onTap: _isSavingSeasonalCountries
                            ? null
                            : _selectSeasonalEventCountries,
                      ),
                      if (_enablePayroll) ...[
                        Divider(height: 1, indent: 54, color: appleHairline),
                        ListTile(
                          leading: Icon(
                            CupertinoIcons.money_dollar_circle,
                            color: appleRed,
                          ),
                          title: _singleLineText(_isJa ? '通貨' : 'Currency'),
                          trailing: _selectorValue(
                            _currency == 'JPY'
                                ? (_isJa ? '¥ (円)' : '¥ (JPY)')
                                : (_isJa ? r'$ (ドル)' : r'$ (USD)'),
                          ),
                          onTap: () async {
                            final selected = await _selectString(
                              _isJa ? '通貨' : 'Currency',
                              const ['USD', 'JPY'],
                              _currency,
                              {
                                'USD': _isJa ? r'$ (ドル)' : r'$ (USD)',
                                'JPY': _isJa ? '¥ (円)' : '¥ (JPY)',
                              },
                            );
                            if (selected == null || selected == _currency)
                              return;
                            final previous = _currency;
                            setState(() => _currency = selected);
                            if (!await _autoSaveSettings(
                                  currencyOverride: selected,
                                ) &&
                                mounted) {
                              setState(() => _currency = previous);
                            }
                          },
                        ),
                      ],
                    ],
                  ),
                ),

                _sectionHeader(_isJa ? 'お問い合わせ' : 'Contact & Feedback'),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Material(
                    color: appleSurface,
                    borderRadius: BorderRadius.circular(12),
                    child: ListTile(
                      leading: Icon(
                        CupertinoIcons.chat_bubble_2_fill,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? 'お問い合わせ・ご要望' : 'Contact & Feedback'),
                      subtitle: Text(
                        _isJa
                            ? 'ご質問や改善のご提案をお送りください'
                            : 'Send a question, bug report, or feature request',
                        style: TextStyle(
                          fontSize: 12,
                          color: appleSecondaryLabel,
                        ),
                      ),
                      trailing: Icon(
                        CupertinoIcons.chevron_forward,
                        size: 16,
                        color: appleSecondaryLabel,
                      ),
                      onTap: _showInquiryForm,
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(left: 16, right: 16, top: 8),
                  child: Material(
                    color: appleSurface,
                    borderRadius: BorderRadius.circular(12),
                    child: ListTile(
                      leading: Icon(
                        CupertinoIcons.book_fill,
                        color: appleRed,
                      ),
                      title: Text(_isJa ? 'ガイド' : 'Guide'),
                      trailing: Icon(
                        CupertinoIcons.chevron_forward,
                        size: 16,
                        color: appleSecondaryLabel,
                      ),
                      onTap: () {
                        Navigator.of(context).push(
                          CupertinoPageRoute<void>(
                            builder: (_) => GuidePage(
                              isJapanese: _isJa,
                              backendBaseUrl: widget.backendBaseUrl,
                              authToken: widget.authToken,
                              currency: _currency,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),

                // SECURITY & ACCOUNT MANAGEMENT
                _sectionHeader(
                  _isJa ? 'セキュリティ・アカウント管理' : 'Security & Account Management',
                ),
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  elevation: 0,
                  color: appleSurface,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Column(
                    children: [
                      // Change Password
                      ListTile(
                        leading: Icon(
                          CupertinoIcons.lock_rotation,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? 'パスワードを変更' : 'Change Password'),
                        trailing: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 16,
                          color: appleSecondaryLabel,
                        ),
                        onTap: _showChangePasswordDialog,
                      ),

                      //Log Out
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(
                          CupertinoIcons.square_arrow_right,
                          color: appleRed,
                        ),
                        title: Text(_isJa ? 'ログアウト' : 'Log Out'),
                        trailing: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 16,
                          color: appleSecondaryLabel,
                        ),
                        onTap: _showLogoutConfirmDialog,
                      ),

                      //Delete Account
                      Divider(height: 1, indent: 54, color: appleHairline),
                      ListTile(
                        leading: Icon(CupertinoIcons.trash, color: appleRed),
                        title: Text(
                          _isJa ? 'アカウントを削除' : 'Delete Account',
                          style: TextStyle(
                            color: appleRed,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        trailing: Icon(
                          CupertinoIcons.chevron_forward,
                          size: 16,
                          color: appleRed,
                        ),
                        onTap: _showDeleteAccountDialog,
                      ),
                    ],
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

class SettingsDeleteAccountPasswordDialog extends StatefulWidget {
  final bool isJapanese;
  final Color textColor;
  final Color secondaryLabelColor;
  final Color accentColor;

  const SettingsDeleteAccountPasswordDialog({
    super.key,
    required this.isJapanese,
    required this.textColor,
    required this.secondaryLabelColor,
    required this.accentColor,
  });

  @override
  State<SettingsDeleteAccountPasswordDialog> createState() =>
      _SettingsDeleteAccountPasswordDialogState();
}

class _SettingsDeleteAccountPasswordDialogState
    extends State<SettingsDeleteAccountPasswordDialog> {
  final _passwordController = TextEditingController();
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isJapanese = widget.isJapanese;
    return AnimatedPadding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            child: CupertinoAlertDialog(
              title: Text(isJapanese ? 'アカウント削除の確認' : 'Delete Account'),
              content: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Column(
                  children: [
                    Text(
                      isJapanese
                          ? '本人確認のためパスワードを入力してください。'
                          : 'Enter your password to verify your identity.',
                    ),
                    const SizedBox(height: 12),
                    CupertinoTextField(
                      key: const ValueKey('delete-account-password-input'),
                      controller: _passwordController,
                      obscureText: _obscure,
                      autofocus: true,
                      placeholder: isJapanese ? 'パスワード' : 'Password',
                      style: TextStyle(color: widget.textColor, fontSize: 16),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      suffix: GestureDetector(
                        onTap: () => setState(() => _obscure = !_obscure),
                        child: Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: Icon(
                            _obscure
                                ? CupertinoIcons.eye_slash
                                : CupertinoIcons.eye,
                            size: 18,
                            color: widget.secondaryLabelColor,
                          ),
                        ),
                      ),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: widget.accentColor,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              actions: [
                CupertinoDialogAction(
                  onPressed: () => Navigator.of(context).pop(null),
                  child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                ),
                CupertinoDialogAction(
                  isDestructiveAction: true,
                  onPressed: () {
                    if (_passwordController.text.isEmpty) {
                      setState(() {
                        _error = isJapanese
                            ? 'パスワードを入力してください。'
                            : 'Please enter your password.';
                      });
                      return;
                    }
                    Navigator.of(context).pop(_passwordController.text);
                  },
                  child: Text(isJapanese ? '次へ' : 'Continue'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditAccountDialog extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String initialUsername;
  final String initialEmail;
  final UserAppSettings currentSettings;
  final bool isJa;

  const _EditAccountDialog({
    required this.backendBaseUrl,
    required this.authToken,
    required this.initialUsername,
    required this.initialEmail,
    required this.currentSettings,
    required this.isJa,
  });

  @override
  State<_EditAccountDialog> createState() => _EditAccountDialogState();
}

class _EditAccountDialogState extends State<_EditAccountDialog> {
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _emailCtrl;
  bool _submitting = false;
  String? _errText;

  @override
  void initState() {
    super.initState();
    _usernameCtrl = TextEditingController(text: widget.initialUsername);
    _emailCtrl = TextEditingController(text: widget.initialEmail);
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final nextUsername = _usernameCtrl.text.trim();
    final nextEmail = _emailCtrl.text.trim();

    if (nextUsername.length < 3) {
      setState(
        () => _errText = widget.isJa
            ? 'ユーザー名は3文字以上で入力してください。'
            : 'Username must be at least 3 characters.',
      );
      return;
    }
    if (nextEmail.isNotEmpty &&
        !RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(nextEmail)) {
      setState(
        () => _errText = widget.isJa
            ? '有効なメールアドレスを入力してください。'
            : 'Please enter a valid email address.',
      );
      return;
    }

    setState(() {
      _submitting = true;
      _errText = null;
    });
    if (TrialModeService().isTrialMode) {
      final current = TrialModeService().appSettings;
      final updated = UserAppSettings(
        timezone: widget.currentSettings.timezone,
        language: widget.currentSettings.language,
        email: nextEmail,
        birthday: widget.currentSettings.birthday,
        currency: widget.currentSettings.currency,
        enableTodoList: widget.currentSettings.enableTodoList,
        enablePayroll: widget.currentSettings.enablePayroll,
        enableNotifications: widget.currentSettings.enableNotifications,
        showBirthdayAge: widget.currentSettings.showBirthdayAge,
        seasonalEventCountries: widget.currentSettings.seasonalEventCountries,
        taxEnabled: current.taxEnabled,
        taxRatePercent: current.taxRatePercent,
        fixedMonthlyDeduction: current.fixedMonthlyDeduction,
        monthlyPayrollTarget: current.monthlyPayrollTarget,
        yearlyPayrollTarget: current.yearlyPayrollTarget,
        payrollTargetPeriod: current.payrollTargetPeriod,
        setupComplete: true,
      );
      TrialModeService().updateSettings(updated);
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop({'settings': updated, 'username': nextUsername});
      return;
    }

    try {
      final res = await BackendHttpClient.put(
        Uri.parse('${widget.backendBaseUrl}/api/auth/settings'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.authToken}',
          'Accept-Language': widget.isJa ? '日本語(JA)' : '英語(EN)',
        },
        body: jsonEncode({
          'username': nextUsername,
          'email': nextEmail,
          'birthday': widget.currentSettings.birthday,
          'currency': widget.currentSettings.currency,
          'timezone': widget.currentSettings.timezone,
          'language': widget.currentSettings.language,
          'enableTodoList': widget.currentSettings.enableTodoList,
          'enablePayroll': widget.currentSettings.enablePayroll,
          'enableNotifications': widget.currentSettings.enableNotifications,
          'showBirthdayAge': widget.currentSettings.showBirthdayAge,
          'seasonalEventCountries':
              widget.currentSettings.seasonalEventCountries,
          'setupComplete': true,
        }),
      );

      if (!mounted) return;
      if (res.statusCode == 200) {
        final Map<String, dynamic> data = res.body.isNotEmpty
            ? jsonDecode(res.body) as Map<String, dynamic>
            : <String, dynamic>{};
        final updated = UserAppSettings.fromJson(data);
        await updated.saveToCache();
        final prefs = await SharedPreferences.getInstance();
        final updatedUser = data['username']?.toString() ?? nextUsername;
        await prefs.setString('auth_username', updatedUser);
        if (!mounted) return;
        Navigator.of(
          context,
        ).pop({'settings': updated, 'username': updatedUser});
        return;
      }

      String message = widget.isJa
          ? 'アカウント情報の更新に失敗しました。'
          : 'Failed to update account info.';
      if (res.body.isNotEmpty) {
        final body = jsonDecode(res.body);
        if (body is Map<String, dynamic>) {
          final err = body['error']?.toString();
          if (err != null && err.isNotEmpty && err != 'Not Found') {
            message = err;
          }
        }
      }
      setState(() {
        _errText = message;
        _submitting = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _errText = widget.isJa ? 'サーバーに接続できませんでした: $e' : 'Network error: $e';
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    return AlertDialog(
      title: Text(widget.isJa ? 'アカウント情報を編集' : 'Edit Account'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _usernameCtrl,
            autofocus: true,
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              labelText: widget.isJa ? 'ユーザー名' : 'Username',
            ),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: _emailCtrl,
            keyboardType: TextInputType.emailAddress,
            style: const TextStyle(fontSize: 16),
            decoration: InputDecoration(
              labelText: widget.isJa ? 'メールアドレス' : 'Email Address',
              hintText: 'name@example.com',
            ),
          ),
          if (_errText != null) ...[
            const SizedBox(height: 10),
            Text(
              _errText!,
              style: TextStyle(color: palette.accent, fontSize: 13),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(null),
          child: Text(widget.isJa ? 'キャンセル' : 'Cancel'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: palette.accent),
          onPressed: _submitting ? null : _submit,
          child: Text(widget.isJa ? '保存' : 'Save'),
        ),
      ],
    );
  }
}
