import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calendar_frontend/timezone_picker.dart';

final List<String> kSupportedTimezones = kAllWorldTimezones
    .map((option) => option.ianaId)
    .toList();

class UserAppSettings {
  final String timezone;
  final String language; // 'en' or 'ja'
  final List<String>? seasonalEventCountries;
  final String email;
  final String birthday;
  final String currency;
  final String appIconStyle;
  final bool enableTodoList;
  final bool enablePayroll;
  final bool enableNotifications;
  final bool showBirthdayAge;
  final bool taxEnabled;
  final double taxRatePercent;
  final double fixedMonthlyDeduction;
  final double payrollTargetAmount;
  final double monthlyPayrollTarget;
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
    this.appIconStyle = 'classic',
    this.enableTodoList = true,
    this.enablePayroll = true,
    this.enableNotifications = true,
    this.showBirthdayAge = true,
    this.taxEnabled = true,
    this.taxRatePercent = 0,
    this.fixedMonthlyDeduction = 0,
    this.payrollTargetAmount = 1000,
    this.monthlyPayrollTarget = 1000,
    this.yearlyPayrollTarget = 12000,
    this.payrollTargetPeriod = 'MONTHLY',
    this.setupComplete = false,
  });

  factory UserAppSettings.fromJson(Map<String, dynamic> json) {
    final timezone = json['timezone']?.toString() ?? 'America/Chicago';
    final language = json['language']?.toString() ?? 'en';
    final rawCountries = json['seasonalEventCountries'];
    final List<String>? countries = switch (rawCountries) {
      List values =>
        values
            .map((value) => value.toString().trim().toUpperCase())
            .where(_validSeasonalCountry)
            .toSet()
            .toList(),
      String value =>
        value.isEmpty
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
    final appIconStyle = _normalizeAppIconStyle(json['appIconStyle']);
    return UserAppSettings(
      timezone: timezone,
      language: language,
      seasonalEventCountries: countries,
      email: (json['email'] as String?) ?? '',
      birthday: (json['birthday'] as String?) ?? '',
      currency: currency,
      appIconStyle: appIconStyle,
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

  static String _normalizeAppIconStyle(dynamic value) {
    final style = value?.toString();
    return const {
          'classic',
          'white',
          'black',
          'slate',
          'sand',
          'green',
        }.contains(style)
        ? style!
        : 'classic';
  }

  static List<String> defaultSeasonalEventCountries(
    String timezone,
    String language,
  ) {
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
    'appIconStyle': appIconStyle,
    'enableTodoList': enableTodoList,
    'enablePayroll': enablePayroll,
    'enableNotifications': enableNotifications,
    'showBirthdayAge': showBirthdayAge,
    'taxEnabled': taxEnabled,
    'taxRatePercent': taxRatePercent,
    'fixedMonthlyDeduction': fixedMonthlyDeduction,
    'payrollTargetAmount': payrollTargetAmount,
    'monthlyPayrollTarget': monthlyPayrollTarget,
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
    String? appIconStyle,
    bool? enableTodoList,
    bool? enablePayroll,
    bool? enableNotifications,
    bool? showBirthdayAge,
    bool? taxEnabled,
    double? taxRatePercent,
    double? fixedMonthlyDeduction,
    double? payrollTargetAmount,
    double? monthlyPayrollTarget,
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
      appIconStyle: appIconStyle ?? this.appIconStyle,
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
      yearlyPayrollTarget: nextYearlyTarget,
      payrollTargetPeriod: payrollTargetPeriod ?? this.payrollTargetPeriod,
      setupComplete: setupComplete ?? this.setupComplete,
    );
  }

  Future<void> saveToCache() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('auth_user_settings', jsonEncode(toJson()));
    await prefs.setString('app_icon_style', appIconStyle);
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
