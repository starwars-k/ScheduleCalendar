import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

enum AppThemePreset {
  system,
  white,
  black,
  slate,
  sand,
  green,
  blue,
  indigo,
  coral,
  lavender,
  amber,
}

extension AppThemePresetSettings on AppThemePreset {
  ThemeMode get themeMode => switch (this) {
    AppThemePreset.system => ThemeMode.system,
    AppThemePreset.black ||
    AppThemePreset.slate ||
    AppThemePreset.indigo => ThemeMode.dark,
    _ => ThemeMode.light,
  };

  String label(bool isJapanese) => switch (this) {
    AppThemePreset.system => isJapanese ? 'システム' : 'System',
    AppThemePreset.white => isJapanese ? 'ホワイト' : 'White',
    AppThemePreset.black => isJapanese ? 'ブラック' : 'Black',
    AppThemePreset.slate => isJapanese ? 'スレート' : 'Slate',
    AppThemePreset.sand => isJapanese ? 'サンド' : 'Sand',
    AppThemePreset.green => isJapanese ? 'グリーン' : 'Green',
    AppThemePreset.blue => isJapanese ? 'ブルー' : 'Blue',
    AppThemePreset.indigo => isJapanese ? 'インディゴ' : 'Indigo',
    AppThemePreset.coral => isJapanese ? 'コーラル' : 'Coral',
    AppThemePreset.lavender => isJapanese ? 'ラベンダー' : 'Lavender',
    AppThemePreset.amber => isJapanese ? 'アンバー' : 'Amber',
  };

  static AppThemePreset fromPreference(String? value) => switch (value) {
    'white' || 'light' => AppThemePreset.white,
    'black' || 'dark' => AppThemePreset.black,
    'slate' => AppThemePreset.slate,
    'sand' => AppThemePreset.sand,
    'green' => AppThemePreset.green,
    'blue' => AppThemePreset.blue,
    'indigo' => AppThemePreset.indigo,
    'coral' => AppThemePreset.coral,
    'lavender' => AppThemePreset.lavender,
    'amber' => AppThemePreset.amber,
    _ => AppThemePreset.system,
  };
}

@immutable
class AppThemePalette extends ThemeExtension<AppThemePalette> {
  final Brightness brightness;
  final Color pageBackground;
  final Color groupedBackground;
  final Color surface;
  final Color secondarySurface;
  final Color primary;
  final Color text;
  final Color secondaryText;
  final Color hairline;
  final Color accent;
  final Color onAccent;

  const AppThemePalette({
    required this.brightness,
    required this.pageBackground,
    required this.groupedBackground,
    required this.surface,
    required this.secondarySurface,
    required this.primary,
    required this.text,
    required this.secondaryText,
    required this.hairline,
    required this.accent,
    required this.onAccent,
  });

  static AppThemePalette of(BuildContext context) =>
      Theme.of(context).extension<AppThemePalette>() ??
      (Theme.of(context).brightness == Brightness.dark
          ? forPreset(AppThemePreset.black)
          : forPreset(AppThemePreset.white));

  static AppThemePalette forPreset(AppThemePreset preset) => switch (preset) {
    AppThemePreset.system || AppThemePreset.white => const AppThemePalette(
      brightness: Brightness.light,
      pageBackground: Color(0xFFFFFFFF),
      groupedBackground: Color(0xFFF2F2F7),
      surface: Color(0xFFFFFFFF),
      secondarySurface: Color(0xFFF8F8FA),
      primary: Color(0xFFFF3B30),
      text: Color(0xFF1C1C1E),
      secondaryText: Color(0xFF6D6D72),
      hairline: Color(0xFFE1E1E6),
      accent: Color(0xFFFF3B30),
      onAccent: Color(0xFF1C1C1E),
    ),
    AppThemePreset.black => const AppThemePalette(
      brightness: Brightness.dark,
      pageBackground: Color(0xFF000000),
      groupedBackground: Color(0xFF111114),
      surface: Color(0xFF1C1C1E),
      secondarySurface: Color(0xFF29292D),
      primary: Color(0xFFFF453A),
      text: Color(0xFFF5F5F7),
      secondaryText: Color(0xFFB0B0B7),
      hairline: Color(0xFF3A3A3E),
      accent: Color(0xFFFF453A),
      onAccent: Color(0xFF1C1C1E),
    ),
    AppThemePreset.slate => const AppThemePalette(
      brightness: Brightness.dark,
      pageBackground: Color(0xFF101722),
      groupedBackground: Color(0xFF172333),
      surface: Color(0xFF202F42),
      secondarySurface: Color(0xFF293A50),
      primary: Color(0xFF71B7F2),
      text: Color(0xFFEAF1F8),
      secondaryText: Color(0xFFB2C0D0),
      hairline: Color(0xFF3B4D63),
      accent: Color(0xFF71B7F2),
      onAccent: Color(0xFF102033),
    ),
    AppThemePreset.sand => const AppThemePalette(
      brightness: Brightness.light,
      pageBackground: Color(0xFFF7F2E9),
      groupedBackground: Color(0xFFEFE7DA),
      surface: Color(0xFFFFFCF6),
      secondarySurface: Color(0xFFF5EEDF),
      primary: Color(0xFFA85D3B),
      text: Color(0xFF342E27),
      secondaryText: Color(0xFF746A5E),
      hairline: Color(0xFFDED4C5),
      accent: Color(0xFFA85D3B),
      onAccent: Color(0xFFFFFFFF),
    ),
    AppThemePreset.green => const AppThemePalette(
      brightness: Brightness.light,
      pageBackground: Color(0xFFF1F7F2),
      groupedBackground: Color(0xFFE5EFE7),
      surface: Color(0xFFFCFFFC),
      secondarySurface: Color(0xFFECF4ED),
      primary: Color(0xFF337A4D),
      text: Color(0xFF203329),
      secondaryText: Color(0xFF627469),
      hairline: Color(0xFFD4E1D6),
      accent: Color(0xFF337A4D),
      onAccent: Color(0xFFFFFFFF),
    ),
    AppThemePreset.blue => const AppThemePalette(
      brightness: Brightness.light,
      pageBackground: Color(0xFFF8FAFC),
      groupedBackground: Color(0xFFEFF6FF),
      surface: Color(0xFFF8FAFC),
      secondarySurface: Color(0xFFEFF6FF),
      primary: Color(0xFF2563EB),
      text: Color(0xFF0F172A),
      secondaryText: Color(0xFF334155),
      hairline: Color(0xFFCBD5E1),
      accent: Color(0xFF1D4ED8),
      onAccent: Color(0xFFFFFFFF),
    ),
    AppThemePreset.indigo => const AppThemePalette(
      brightness: Brightness.dark,
      pageBackground: Color(0xFF0F172A),
      groupedBackground: Color(0xFF111827),
      surface: Color(0xFF0F172A),
      secondarySurface: Color(0xFF1E293B),
      primary: Color(0xFF6366F1),
      text: Color(0xFFF8FAFC),
      secondaryText: Color(0xFFCBD5E1),
      hairline: Color(0xFF334155),
      accent: Color(0xFF818CF8),
      onAccent: Color(0xFF0F172A),
    ),
    AppThemePreset.coral => const AppThemePalette(
      brightness: Brightness.light,
      pageBackground: Color(0xFFFFF7F5),
      groupedBackground: Color(0xFFFFEDEB),
      surface: Color(0xFFFFF7F5),
      secondarySurface: Color(0xFFFFEDEB),
      primary: Color(0xFFE11D48),
      text: Color(0xFF1F2937),
      secondaryText: Color(0xFF4B5563),
      hairline: Color(0xFFFECACA),
      accent: Color(0xFFEA580C),
      onAccent: Color(0xFFFFFFFF),
    ),
    AppThemePreset.lavender => const AppThemePalette(
      brightness: Brightness.light,
      pageBackground: Color(0xFFFAF5FF),
      groupedBackground: Color(0xFFF3E8FF),
      surface: Color(0xFFFAF5FF),
      secondarySurface: Color(0xFFF3E8FF),
      primary: Color(0xFF7C3AED),
      text: Color(0xFF1E1B4B),
      secondaryText: Color(0xFF4338CA),
      hairline: Color(0xFFE9D5FF),
      accent: Color(0xFF6D28D9),
      onAccent: Color(0xFFFFFFFF),
    ),
    AppThemePreset.amber => const AppThemePalette(
      brightness: Brightness.light,
      pageBackground: Color(0xFFFFFBEB),
      groupedBackground: Color(0xFFFEF3C7),
      surface: Color(0xFFFFFBEB),
      secondarySurface: Color(0xFFFEF3C7),
      primary: Color(0xFFD97706),
      text: Color(0xFF1C1917),
      secondaryText: Color(0xFF44403C),
      hairline: Color(0xFFFDE68A),
      accent: Color(0xFFB45309),
      onAccent: Color(0xFFFFFFFF),
    ),
  };

  @override
  AppThemePalette copyWith({
    Brightness? brightness,
    Color? pageBackground,
    Color? groupedBackground,
    Color? surface,
    Color? secondarySurface,
    Color? primary,
    Color? text,
    Color? secondaryText,
    Color? hairline,
    Color? accent,
    Color? onAccent,
  }) => AppThemePalette(
    brightness: brightness ?? this.brightness,
    pageBackground: pageBackground ?? this.pageBackground,
    groupedBackground: groupedBackground ?? this.groupedBackground,
    surface: surface ?? this.surface,
    secondarySurface: secondarySurface ?? this.secondarySurface,
    primary: primary ?? this.primary,
    text: text ?? this.text,
    secondaryText: secondaryText ?? this.secondaryText,
    hairline: hairline ?? this.hairline,
    accent: accent ?? this.accent,
    onAccent: onAccent ?? this.onAccent,
  );

  @override
  AppThemePalette lerp(
    covariant ThemeExtension<AppThemePalette>? other,
    double t,
  ) {
    if (other is! AppThemePalette) return this;
    return AppThemePalette(
      brightness: t < 0.5 ? brightness : other.brightness,
      pageBackground: Color.lerp(pageBackground, other.pageBackground, t)!,
      groupedBackground: Color.lerp(
        groupedBackground,
        other.groupedBackground,
        t,
      )!,
      surface: Color.lerp(surface, other.surface, t)!,
      secondarySurface: Color.lerp(
        secondarySurface,
        other.secondarySurface,
        t,
      )!,
      primary: Color.lerp(primary, other.primary, t)!,
      text: Color.lerp(text, other.text, t)!,
      secondaryText: Color.lerp(secondaryText, other.secondaryText, t)!,
      hairline: Color.lerp(hairline, other.hairline, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
    );
  }
}

ThemeData buildAppThemeData(AppThemePreset preset) {
  final palette = AppThemePalette.forPreset(preset);
  final colorScheme =
      ColorScheme.fromSeed(
        seedColor: palette.accent,
        brightness: palette.brightness,
      ).copyWith(
        primary: palette.primary,
        onPrimary: palette.onAccent,
        secondary: palette.accent,
        onSecondary: palette.onAccent,
        surface: palette.surface,
        onSurface: palette.text,
        outline: palette.hairline,
        outlineVariant: palette.hairline,
        onSurfaceVariant: palette.secondaryText,
      );

  return ThemeData(
    useMaterial3: true,
    brightness: palette.brightness,
    colorScheme: colorScheme,
    scaffoldBackgroundColor: palette.pageBackground,
    canvasColor: palette.surface,
    dividerColor: palette.hairline,
    inputDecorationTheme: InputDecorationTheme(
      hintStyle: TextStyle(color: palette.secondaryText),
      errorStyle: TextStyle(color: palette.accent),
      border: OutlineInputBorder(
        borderSide: BorderSide(color: palette.hairline),
      ),
      enabledBorder: OutlineInputBorder(
        borderSide: BorderSide(color: palette.hairline),
      ),
      focusedBorder: OutlineInputBorder(
        borderSide: BorderSide(color: palette.accent),
      ),
      filled: true,
      fillColor: palette.surface,
    ),
    appBarTheme: AppBarTheme(
      backgroundColor: palette.surface,
      foregroundColor: palette.text,
    ),
    cupertinoOverrideTheme: CupertinoThemeData(
      brightness: palette.brightness,
      primaryColor: palette.accent,
      scaffoldBackgroundColor: palette.pageBackground,
      barBackgroundColor: palette.surface,
      textTheme: CupertinoTextThemeData(
        textStyle: TextStyle(color: palette.text),
        navTitleTextStyle: TextStyle(
          color: palette.text,
          fontSize: 17,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    extensions: [palette],
  );
}
