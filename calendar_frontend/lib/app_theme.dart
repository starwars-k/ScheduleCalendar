import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

enum AppThemePreset { system, white, black, slate, sand, green }

extension AppThemePresetSettings on AppThemePreset {
  ThemeMode get themeMode => switch (this) {
    AppThemePreset.system => ThemeMode.system,
    AppThemePreset.black || AppThemePreset.slate => ThemeMode.dark,
    _ => ThemeMode.light,
  };

  String label(bool isJapanese) => switch (this) {
    AppThemePreset.system => isJapanese ? 'システム' : 'System',
    AppThemePreset.white => isJapanese ? 'ホワイト' : 'White',
    AppThemePreset.black => isJapanese ? 'ブラック' : 'Black',
    AppThemePreset.slate => isJapanese ? 'スレート' : 'Slate',
    AppThemePreset.sand => isJapanese ? 'サンド' : 'Sand',
    AppThemePreset.green => isJapanese ? 'グリーン' : 'Green',
  };

  static AppThemePreset fromPreference(String? value) => switch (value) {
    'white' || 'light' => AppThemePreset.white,
    'black' || 'dark' => AppThemePreset.black,
    'slate' => AppThemePreset.slate,
    'sand' => AppThemePreset.sand,
    'green' => AppThemePreset.green,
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
      text: Color(0xFF203329),
      secondaryText: Color(0xFF627469),
      hairline: Color(0xFFD4E1D6),
      accent: Color(0xFF337A4D),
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
        primary: palette.accent,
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
