import 'package:flutter/services.dart';

enum AppIconStyle { classic, white, black, slate, sand, green }

extension AppIconStyleSettings on AppIconStyle {
  String get previewAsset => 'assets/icons/mymanager_icon.png';

  String label(bool isJapanese) => switch (this) {
    AppIconStyle.classic => isJapanese ? '標準' : 'Classic',
    AppIconStyle.white => isJapanese ? 'ホワイト' : 'White',
    AppIconStyle.black => isJapanese ? 'ブラック' : 'Black',
    AppIconStyle.slate => isJapanese ? 'スレート' : 'Slate',
    AppIconStyle.sand => isJapanese ? 'サンド' : 'Sand',
    AppIconStyle.green => isJapanese ? 'グリーン' : 'Green',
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
    } on MissingPluginException {
      return false;
    }
  }
}
