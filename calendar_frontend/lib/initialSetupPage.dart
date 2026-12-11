import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calendar_frontend/app_theme.dart';

const List<String> kSupportedTimezones = [
  'America/Chicago',
  'America/New_York',
  'America/Los_Angeles',
  'America/Denver',
  'Asia/Tokyo',
  'Europe/London',
  'Europe/Paris',
  'UTC',
];

class UserAppSettings {
  final String timezone;
  final String language; // 'en' or 'ja'
  final List<String>? seasonalEventCountries;
  final String email;
  final String birthday;
  final String currency;
  final bool enableTodoList;
  final bool enablePayroll;
  final bool enableNotifications;
  final bool showBirthdayAge;
  final bool taxEnabled;
  final double taxRatePercent;
  final double fixedMonthlyDeduction;
  final double payrollTargetAmount;
  final double monthlyPayrollTarget;
  final double dailyPayrollTarget;
  final double yearlyPayrollTarget;
  final String payrollTargetPeriod;
  final bool setupComplete;

  const UserAppSettings({
    this.timezone = 'America/Chicago',
    this.language = 'en',
    this.seasonalEventCountries,
    this.email = '',
    this.birthday = '',
    this.currency = 'USD',
    this.enableTodoList = true,
    this.enablePayroll = true,
    this.enableNotifications = true,
    this.showBirthdayAge = true,
    this.taxEnabled = true,
    this.taxRatePercent = 0,
    this.fixedMonthlyDeduction = 0,
    this.payrollTargetAmount = 1000,
    this.monthlyPayrollTarget = 1000,
    this.dailyPayrollTarget = 34,
    this.yearlyPayrollTarget = 12000,
    this.payrollTargetPeriod = 'MONTHLY',
    this.setupComplete = false,
  });

  factory UserAppSettings.fromJson(Map<String, dynamic> json) {
    final timezone = json['timezone']?.toString() ?? 'America/Chicago';
    final language = json['language']?.toString() ?? 'en';
    final rawCountries = json['seasonalEventCountries'];
    final List<String>? countries = switch (rawCountries) {
      List values => values
          .map((value) => value.toString().trim().toUpperCase())
          .where(_validSeasonalCountry)
          .toSet()
          .toList(),
      String value => value.isEmpty
          ? <String>[]
          : value
              .split(',')
              .map((country) => country.trim().toUpperCase())
              .where(_validSeasonalCountry)
              .toSet()
              .toList(),
      _ => null,
    };
    final currency = (json['currency'] as String?)?.isNotEmpty == true
        ? json['currency'] as String
        : 'USD';
    final legacyTarget =
        (json['payrollTargetAmount'] as num?)?.toDouble() ??
        (currency == 'JPY' ? 50000 : 1000);
    final monthlyTarget =
        (json['monthlyPayrollTarget'] as num?)?.toDouble() ?? legacyTarget;
    final yearlyTarget =
        (json['yearlyPayrollTarget'] as num?)?.toDouble() ??
        (monthlyTarget * 12);
    final dailyTarget =
        (json['dailyPayrollTarget'] as num?)?.toDouble() ??
        (monthlyTarget / 30);
    return UserAppSettings(
      timezone: timezone,
      language: language,
      seasonalEventCountries: countries,
      email: (json['email'] as String?) ?? '',
      birthday: (json['birthday'] as String?) ?? '',
      currency: currency,
      enableTodoList: json['enableTodoList'] is bool
          ? json['enableTodoList'] as bool
          : true,
      enablePayroll: json['enablePayroll'] is bool
          ? json['enablePayroll'] as bool
          : true,
      enableNotifications: json['enableNotifications'] as bool? ?? true,
      showBirthdayAge: json['showBirthdayAge'] as bool? ?? true,
      taxEnabled: json['taxEnabled'] as bool? ?? true,
      taxRatePercent:
          (json['taxRatePercent'] as num?)?.toDouble() ??
          (currency == 'JPY' ? 10.21 : 0),
      fixedMonthlyDeduction:
          (json['fixedMonthlyDeduction'] as num?)?.toDouble() ?? 0,
      payrollTargetAmount: legacyTarget,
      monthlyPayrollTarget: monthlyTarget,
      dailyPayrollTarget: dailyTarget,
      yearlyPayrollTarget: yearlyTarget,
      payrollTargetPeriod: json['payrollTargetPeriod']?.toString() == 'YEARLY'
          ? 'YEARLY'
          : 'MONTHLY',
      setupComplete: json['setupComplete'] is bool
          ? json['setupComplete'] as bool
          : false,
    );
  }

  static bool _validSeasonalCountry(String value) =>
      const {'JP', 'US', 'GB', 'KR', 'AU'}.contains(value);

  static List<String> defaultSeasonalEventCountries(String timezone, String language) {
    if (timezone == 'Asia/Tokyo' || language == 'ja') return ['JP'];
    if (timezone.startsWith('America/')) return ['US'];
    if (timezone == 'Europe/London') return ['GB'];
    return ['US'];
  }

  Map<String, dynamic> toJson() => {
    'timezone': timezone,
    'language': language,
    'seasonalEventCountries': seasonalEventCountries,
    'email': email,
    'birthday': birthday,
    'currency': currency,
    'enableTodoList': enableTodoList,
    'enablePayroll': enablePayroll,
    'enableNotifications': enableNotifications,
    'showBirthdayAge': showBirthdayAge,
    'taxEnabled': taxEnabled,
    'taxRatePercent': taxRatePercent,
    'fixedMonthlyDeduction': fixedMonthlyDeduction,
    'payrollTargetAmount': payrollTargetAmount,
    'monthlyPayrollTarget': monthlyPayrollTarget,
    'dailyPayrollTarget': dailyPayrollTarget,
    'yearlyPayrollTarget': yearlyPayrollTarget,
    'payrollTargetPeriod': payrollTargetPeriod,
    'setupComplete': setupComplete,
  };

  UserAppSettings copyWith({
    String? timezone,
    String? language,
    List<String>? seasonalEventCountries,
    bool clearSeasonalEventCountries = false,
    String? email,
    String? birthday,
    String? currency,
    bool? enableTodoList,
    bool? enablePayroll,
    bool? enableNotifications,
    bool? showBirthdayAge,
    bool? taxEnabled,
    double? taxRatePercent,
    double? fixedMonthlyDeduction,
    double? payrollTargetAmount,
    double? monthlyPayrollTarget,
    double? dailyPayrollTarget,
    double? yearlyPayrollTarget,
    String? payrollTargetPeriod,
    bool? setupComplete,
  }) {
    final nextCurrency = currency ?? this.currency;
    final currencyChanged = nextCurrency != this.currency;
    final nextTaxRate =
        taxRatePercent ??
        (currencyChanged &&
                this.taxRatePercent == (this.currency == 'JPY' ? 10.21 : 0)
            ? (nextCurrency == 'JPY' ? 10.21 : 0)
            : this.taxRatePercent);
    final nextTarget =
        payrollTargetAmount ??
        (currencyChanged &&
                this.payrollTargetAmount ==
                    (this.currency == 'JPY' ? 50000 : 1000)
            ? (nextCurrency == 'JPY' ? 50000 : 1000)
            : this.payrollTargetAmount);
    final nextMonthlyTarget =
        monthlyPayrollTarget ??
        (currencyChanged &&
                this.monthlyPayrollTarget ==
                    (this.currency == 'JPY' ? 50000 : 1000)
            ? (nextCurrency == 'JPY' ? 50000 : 1000)
            : this.monthlyPayrollTarget);
    final nextYearlyTarget =
        yearlyPayrollTarget ??
        (currencyChanged &&
                this.yearlyPayrollTarget ==
                    (this.currency == 'JPY' ? 600000 : 12000)
            ? (nextCurrency == 'JPY' ? 600000 : 12000)
            : this.yearlyPayrollTarget);
    return UserAppSettings(
      timezone: timezone ?? this.timezone,
      language: language ?? this.language,
      seasonalEventCountries: clearSeasonalEventCountries
          ? null
          : seasonalEventCountries ?? this.seasonalEventCountries,
      email: email ?? this.email,
      birthday: birthday ?? this.birthday,
      currency: nextCurrency,
      enableTodoList: enableTodoList ?? this.enableTodoList,
      enablePayroll: enablePayroll ?? this.enablePayroll,
      enableNotifications: enableNotifications ?? this.enableNotifications,
      showBirthdayAge: showBirthdayAge ?? this.showBirthdayAge,
      taxEnabled: taxEnabled ?? this.taxEnabled,
      taxRatePercent: nextTaxRate,
      fixedMonthlyDeduction:
          fixedMonthlyDeduction ?? this.fixedMonthlyDeduction,
      payrollTargetAmount: nextTarget,
      monthlyPayrollTarget: nextMonthlyTarget,
      dailyPayrollTarget: dailyPayrollTarget ??
          (currencyChanged ? nextMonthlyTarget / 30 : this.dailyPayrollTarget),
      yearlyPayrollTarget: nextYearlyTarget,
      payrollTargetPeriod: payrollTargetPeriod ?? this.payrollTargetPeriod,
      setupComplete: setupComplete ?? this.setupComplete,
    );
  }

  Future<void> saveToCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_user_settings', jsonEncode(toJson()));
  }

  static Future<UserAppSettings> loadFromCache() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('auth_user_settings');
    if (raw == null || raw.isEmpty) {
      return const UserAppSettings();
    }
    try {
      return UserAppSettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return const UserAppSettings();
    }
  }
}

class InitialSetupPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String username;
  final UserAppSettings initialSettings;
  final void Function(UserAppSettings updatedSettings) onSetupComplete;
  final AppThemePreset themePreset;
  final Future<void> Function(AppThemePreset preset)? onThemePresetChanged;

  const InitialSetupPage({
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
  State<InitialSetupPage> createState() => _InitialSetupPageState();
}

class _InitialSetupPageState extends State<InitialSetupPage> {
  static const Map<String, String> _languageOptions = {
    'en': 'English',
    'ja': '日本語 (Japanese)',
  };

  late String _selectedTimezone;
  late String _selectedLanguage;
  late AppThemePreset _selectedTheme;
  late bool _enableTodoList;
  late bool _enablePayroll;
  late bool _enableNotifications;
  late bool _showBirthdayAge;
  bool _isSaving = false;
  String? _errorMessage;

  bool get _isJapanese => _selectedLanguage == 'ja';

  Future<void> _pickTimezone() async {
    var selectedIndex = kSupportedTimezones.indexOf(_selectedTimezone);
    if (selectedIndex < 0) selectedIndex = 0;
    final picked = await showCupertinoModalPopup<String>(
      context: context,
      builder: (ctx) => SafeArea(
        top: false,
        child: Container(
          height: 280,
          color: CupertinoColors.systemBackground.resolveFrom(ctx),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: Text(_isJapanese ? 'キャンセル' : 'Cancel'),
                  ),
                  CupertinoButton(
                    onPressed: () => Navigator.of(
                      ctx,
                    ).pop(kSupportedTimezones[selectedIndex]),
                    child: Text(_isJapanese ? '完了' : 'Done'),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoPicker(
                  scrollController: FixedExtentScrollController(
                    initialItem: selectedIndex,
                  ),
                  itemExtent: 38,
                  onSelectedItemChanged: (index) => selectedIndex = index,
                  children: [
                    for (final timezone in kSupportedTimezones)
                      Center(child: Text(timezone)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _selectedTimezone = picked);
    }
  }

  @override
  void initState() {
    super.initState();
    _selectedTimezone =
        kSupportedTimezones.contains(widget.initialSettings.timezone)
        ? widget.initialSettings.timezone
        : 'America/Chicago';
    _selectedLanguage =
        _languageOptions.containsKey(widget.initialSettings.language)
        ? widget.initialSettings.language
        : 'en';
    _selectedTheme = widget.themePreset;
    final isFirstSetup = !widget.initialSettings.setupComplete;
    _enableTodoList = isFirstSetup
        ? true
        : widget.initialSettings.enableTodoList;
    _enablePayroll = isFirstSetup ? true : widget.initialSettings.enablePayroll;
    _enableNotifications = isFirstSetup
        ? true
        : widget.initialSettings.enableNotifications;
    _showBirthdayAge = isFirstSetup
        ? true
        : widget.initialSettings.showBirthdayAge;
  }

  Future<void> _saveAndContinue() async {
    if (_isSaving) return;
    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final response = await http.put(
        Uri.parse('${widget.backendBaseUrl}/api/user/settings'),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${widget.authToken}',
          'Accept-Language': _selectedLanguage,
        },
        body: jsonEncode({
          'timezone': _selectedTimezone,
          'language': _selectedLanguage,
          'seasonalEventCountries':
              widget.initialSettings.seasonalEventCountries,
          'enableTodoList': _enableTodoList,
          'enablePayroll': _enablePayroll,
          'enableNotifications': _enableNotifications,
          'showBirthdayAge': _showBirthdayAge,
          'convertExistingEvents': true,
        }),
      );

      final Map<String, dynamic> data = response.body.isNotEmpty
          ? jsonDecode(response.body) as Map<String, dynamic>
          : <String, dynamic>{};

      if (response.statusCode == 200) {
        final updatedSettings = UserAppSettings.fromJson(data);
        await updatedSettings.saveToCache();

        if (!mounted) return;
        widget.onSetupComplete(updatedSettings);
      } else {
        setState(() {
          _errorMessage =
              data['error']?.toString() ??
              'Failed to save settings (${response.statusCode})';
        });
      }
    } catch (e) {
      setState(() {
        _errorMessage = 'Network error: $e';
      });
    } finally {
      if (mounted) {
        setState(() {
          _isSaving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final appleRed = palette.accent;
    final appleGroupedBg = palette.groupedBackground;
    final appleHairline = palette.hairline;
    final appleSecondaryLabel = palette.secondaryText;

    Widget buildSectionHeader(String title) {
      return Padding(
        padding: const EdgeInsets.only(left: 16, bottom: 6),
        child: Text(
          title,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
            color: appleSecondaryLabel,
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: appleGroupedBg,
      body: AbsorbPointer(
        absorbing: _isSaving,
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 24, 16, 36),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      _isJapanese
                          ? 'ようこそ、${widget.username} さん'
                          : 'Welcome, ${widget.username}',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.5,
                        color: palette.text,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _isJapanese
                          ? 'カレンダーを始める前に基本設定を行ってください'
                          : 'Configure your preferences before opening your calendar',
                      style: TextStyle(
                        fontSize: 14,
                        color: appleSecondaryLabel,
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 26),

                    buildSectionHeader(_isJapanese ? '一般設定' : 'PREFERENCES'),
                    Container(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          // Display Language Picker
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: () async {
                              final selected =
                                  await showCupertinoModalPopup<String>(
                                    context: context,
                                    builder: (ctx) => CupertinoActionSheet(
                                      title: Text(
                                        _isJapanese
                                            ? '表示言語を選択'
                                            : 'Select Language',
                                      ),
                                      actions: _languageOptions.entries.map((
                                        entry,
                                      ) {
                                        return CupertinoActionSheetAction(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(entry.key),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(entry.value),
                                              if (_selectedLanguage ==
                                                  entry.key) ...[
                                                const SizedBox(width: 8),
                                                Icon(
                                                  CupertinoIcons.checkmark,
                                                  size: 17,
                                                  color: appleRed,
                                                ),
                                              ],
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                      cancelButton: CupertinoActionSheetAction(
                                        isDefaultAction: true,
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(null),
                                        child: Text(
                                          _isJapanese ? 'キャンセル' : 'Cancel',
                                        ),
                                      ),
                                    ),
                                  );
                              if (selected != null) {
                                setState(() => _selectedLanguage = selected);
                              }
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.globe,
                                    color: appleRed,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _isJapanese ? '表示言語' : 'Language',
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: palette.text,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _languageOptions[_selectedLanguage] ??
                                        'English',
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: appleSecondaryLabel,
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
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 0.5,
                            indent: 50,
                            color: appleHairline,
                          ),
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: widget.onThemePresetChanged == null
                                ? null
                                : () async {
                                    final selected =
                                        await showCupertinoModalPopup<
                                          AppThemePreset
                                        >(
                                          context: context,
                                          builder: (ctx) => CupertinoActionSheet(
                                            title: Text(
                                              _isJapanese
                                                  ? 'テーマを選択'
                                                  : 'Select Theme',
                                            ),
                                            actions: [
                                              for (final preset
                                                  in AppThemePreset.values)
                                                CupertinoActionSheetAction(
                                                  onPressed: () =>
                                                      Navigator.of(ctx).pop(
                                                        preset,
                                                      ),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .center,
                                                    children: [
                                                      Text(
                                                        preset.label(
                                                          _isJapanese,
                                                        ),
                                                      ),
                                                      if (_selectedTheme ==
                                                          preset) ...[
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Icon(
                                                          CupertinoIcons
                                                              .checkmark,
                                                          size: 17,
                                                          color: appleRed,
                                                        ),
                                                      ],
                                                    ],
                                                  ),
                                                ),
                                            ],
                                            cancelButton:
                                                CupertinoActionSheetAction(
                                                  isDefaultAction: true,
                                                  onPressed: () =>
                                                      Navigator.of(ctx).pop(),
                                                  child: Text(
                                                    _isJapanese
                                                        ? 'キャンセル'
                                                        : 'Cancel',
                                                  ),
                                                ),
                                          ),
                                        );
                                    if (selected != null && mounted) {
                                      await widget.onThemePresetChanged!(
                                        selected,
                                      );
                                      if (mounted) {
                                        setState(() => _selectedTheme = selected);
                                      }
                                    }
                                  },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.paintbrush,
                                    color: appleRed,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _isJapanese ? 'テーマ' : 'Theme',
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: palette.text,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _selectedTheme.label(_isJapanese),
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: appleSecondaryLabel,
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
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 0.5,
                            indent: 50,
                            color: appleHairline,
                          ),
                          // Default Timezone Picker
                          GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onTap: _pickTimezone,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.clock,
                                    color: appleRed,
                                    size: 22,
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(
                                      _isJapanese ? 'タイムゾーン' : 'Timezone',
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: palette.text,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    _selectedTimezone,
                                    style: TextStyle(
                                      fontSize: 14,
                                      color: appleSecondaryLabel,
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
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 22),

                    buildSectionHeader(
                      _isJapanese ? 'モジュール' : 'OPTIONAL MODULES',
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Column(
                        children: [
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.checkmark_circle,
                                  color: appleRed,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _isJapanese
                                            ? 'To-Do リスト'
                                            : 'To-Do List',
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: palette.text,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _isJapanese
                                            ? 'タスクやチェックリストの管理機能'
                                            : 'Manage daily tasks and checklists',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: appleSecondaryLabel,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                CupertinoSwitch(
                                  value: _enableTodoList,
                                  activeTrackColor: appleRed,
                                  onChanged: (val) =>
                                      setState(() => _enableTodoList = val),
                                ),
                              ],
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 0.5,
                            indent: 50,
                            color: appleHairline,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.bell,
                                  color: appleSecondaryLabel,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _isJapanese ? '通知' : 'Notifications',
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: palette.text,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _isJapanese
                                            ? '予定のリマインダーを受け取る'
                                            : 'Receive event reminders',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: appleSecondaryLabel,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                CupertinoSwitch(
                                  value: _enableNotifications,
                                  activeTrackColor: appleRed,
                                  onChanged: (val) => setState(
                                    () => _enableNotifications = val,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 0.5,
                            indent: 50,
                            color: appleHairline,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.money_dollar_circle,
                                  color: appleSecondaryLabel,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Wrap(
                                        spacing: 8,
                                        crossAxisAlignment:
                                            WrapCrossAlignment.center,
                                        children: [
                                          Text(
                                            _isJapanese ? '給与計算' : 'Payroll',
                                            style: TextStyle(
                                              fontSize: 15,
                                              color: palette.text,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _isJapanese
                                            ? 'シフトや勤務時間からの給料自動計算'
                                            : 'Calculate earnings from work shifts and hours',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: appleSecondaryLabel,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                CupertinoSwitch(
                                  value: _enablePayroll,
                                  activeTrackColor: appleRed,
                                  onChanged: (val) =>
                                      setState(() => _enablePayroll = val),
                                ),
                              ],
                            ),
                          ),
                          Divider(
                            height: 1,
                            thickness: 0.5,
                            indent: 50,
                            color: appleHairline,
                          ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  CupertinoIcons.gift,
                                  color: appleSecondaryLabel,
                                  size: 22,
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        _isJapanese
                                            ? '誕生日イベントで年齢を表示'
                                            : 'Show Age on Birthday Events',
                                        style: TextStyle(
                                          fontSize: 15,
                                          color: palette.text,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _isJapanese
                                            ? '誕生日イベントのタイトルに年齢を表示します'
                                            : 'Include your age in birthday event titles',
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: appleSecondaryLabel,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                CupertinoSwitch(
                                  value: _showBirthdayAge,
                                  activeTrackColor: appleRed,
                                  onChanged: (value) =>
                                      setState(() => _showBirthdayAge = value),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_errorMessage != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _errorMessage!,
                        style: TextStyle(color: appleRed, fontSize: 13),
                        textAlign: TextAlign.center,
                      ),
                    ],
                    const SizedBox(height: 26),
                    CupertinoButton(
                      color: appleRed,
                      borderRadius: BorderRadius.circular(12),
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      onPressed: _isSaving ? null : _saveAndContinue,
                      child: _isSaving
                          ? CupertinoActivityIndicator(color: palette.onAccent)
                          : Text(
                              _isJapanese ? '保存してカレンダーへ進む' : 'Save & Continue',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: palette.onAccent,
                              ),
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
