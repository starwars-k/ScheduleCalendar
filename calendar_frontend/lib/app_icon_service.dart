import 'package:flutter/services.dart';

enum AppIconStyle {
  classic,
  white,
  black,
  slate,
  sand,
  green,
  red,
  pink,
  yellow,
  purple,
}

extension AppIconStyleSettings on AppIconStyle {
  String get previewAsset => switch (this) {
    AppIconStyle.classic => 'assets/icons/app_icon_classic.png',
    AppIconStyle.white => 'assets/icons/app_icon_white.png',
    AppIconStyle.black => 'assets/icons/app_icon_black.png',
    AppIconStyle.slate => 'assets/icons/app_icon_slate.png',
    AppIconStyle.sand => 'assets/icons/app_icon_sand.png',
    AppIconStyle.green => 'assets/icons/app_icon_green.png',
    AppIconStyle.red => 'assets/icons/app_icon_red.png',
    AppIconStyle.pink => 'assets/icons/app_icon_pink.png',
    AppIconStyle.yellow => 'assets/icons/app_icon_yellow.png',
    AppIconStyle.purple => 'assets/icons/app_icon_purple.png',
  };

  String label(bool isJapanese) => switch (this) {
    AppIconStyle.classic => isJapanese ? '標準' : 'Classic',
    AppIconStyle.white => isJapanese ? 'ホワイト' : 'White',
    AppIconStyle.black => isJapanese ? 'ブラック' : 'Black',
    AppIconStyle.slate => isJapanese ? 'スレート' : 'Slate',
    AppIconStyle.sand => isJapanese ? 'サンド' : 'Sand',
    AppIconStyle.green => isJapanese ? 'グリーン' : 'Green',
    AppIconStyle.red => isJapanese ? 'レッド' : 'Red',
    AppIconStyle.pink => isJapanese ? 'ピンク' : 'Pink',
    AppIconStyle.yellow => isJapanese ? 'イエロー' : 'Yellow',
    AppIconStyle.purple => isJapanese ? 'パープル' : 'Purple',
  };
}

class AppIconService {
  static const MethodChannel _channel = MethodChannel(
    'schedule_calendar/app_icon',
  );

  static Future<bool> apply(AppIconStyle style) async {
    try {
      return await _channel.invokeMethod<bool>('setAppIcon', {
            'icon': style.name,
          }) ??
          false;
    } on PlatformException {
      return false;
    }
  }

  static AppIconStyle parse(String? value) => AppIconStyle.values.firstWhere(
    (candidate) => candidate.name == value,
    orElse: () => AppIconStyle.classic,
  );
}
