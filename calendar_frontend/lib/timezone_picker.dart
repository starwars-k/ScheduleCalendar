import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/event_model.dart';

class WorldTimezoneOption {
  final String ianaId;
  final String cityCountryJa;
  final String cityCountryEn;

  const WorldTimezoneOption({
    required this.ianaId,
    required this.cityCountryJa,
    required this.cityCountryEn,
  });
}

const kAllWorldTimezones = <WorldTimezoneOption>[
  WorldTimezoneOption(ianaId: 'America/Chicago', cityCountryJa: 'シカゴ、アメリカ', cityCountryEn: 'Chicago, USA'),
  WorldTimezoneOption(ianaId: 'America/New_York', cityCountryJa: 'ニューヨーク、アメリカ', cityCountryEn: 'New York, USA'),
  WorldTimezoneOption(ianaId: 'America/Los_Angeles', cityCountryJa: 'ロサンゼルス、アメリカ', cityCountryEn: 'Los Angeles, USA'),
  WorldTimezoneOption(ianaId: 'America/Denver', cityCountryJa: 'デンバー、アメリカ', cityCountryEn: 'Denver, USA'),
  WorldTimezoneOption(ianaId: 'America/Phoenix', cityCountryJa: 'フェニックス、アメリカ', cityCountryEn: 'Phoenix, USA'),
  WorldTimezoneOption(ianaId: 'America/Anchorage', cityCountryJa: 'アンカレッジ、アメリカ', cityCountryEn: 'Anchorage, USA'),
  WorldTimezoneOption(ianaId: 'Pacific/Honolulu', cityCountryJa: 'ホノルル、アメリカ', cityCountryEn: 'Honolulu, USA'),
  WorldTimezoneOption(ianaId: 'America/Toronto', cityCountryJa: 'トロント、カナダ', cityCountryEn: 'Toronto, Canada'),
  WorldTimezoneOption(ianaId: 'America/Vancouver', cityCountryJa: 'バンクーバー、カナダ', cityCountryEn: 'Vancouver, Canada'),
  WorldTimezoneOption(ianaId: 'America/Mexico_City', cityCountryJa: 'メキシコシティ、メキシコ', cityCountryEn: 'Mexico City, Mexico'),
  WorldTimezoneOption(ianaId: 'America/Bogota', cityCountryJa: 'ボゴタ、コロンビア', cityCountryEn: 'Bogota, Colombia'),
  WorldTimezoneOption(ianaId: 'America/Lima', cityCountryJa: 'リマ、ペルー', cityCountryEn: 'Lima, Peru'),
  WorldTimezoneOption(ianaId: 'America/Santiago', cityCountryJa: 'サンティアゴ、チリ', cityCountryEn: 'Santiago, Chile'),
  WorldTimezoneOption(ianaId: 'America/Sao_Paulo', cityCountryJa: 'サンパウロ、ブラジル', cityCountryEn: 'São Paulo, Brazil'),
  WorldTimezoneOption(ianaId: 'America/Argentina/Buenos_Aires', cityCountryJa: 'ブエノスアイレス、アルゼンチン', cityCountryEn: 'Buenos Aires, Argentina'),
  WorldTimezoneOption(ianaId: 'Europe/London', cityCountryJa: 'ロンドン、イギリス', cityCountryEn: 'London, UK'),
  WorldTimezoneOption(ianaId: 'Europe/Dublin', cityCountryJa: 'ダブリン、アイルランド', cityCountryEn: 'Dublin, Ireland'),
  WorldTimezoneOption(ianaId: 'Europe/Lisbon', cityCountryJa: 'リスボン、ポルトガル', cityCountryEn: 'Lisbon, Portugal'),
  WorldTimezoneOption(ianaId: 'Europe/Paris', cityCountryJa: 'パリ、フランス', cityCountryEn: 'Paris, France'),
  WorldTimezoneOption(ianaId: 'Europe/Berlin', cityCountryJa: 'ベルリン、ドイツ', cityCountryEn: 'Berlin, Germany'),
  WorldTimezoneOption(ianaId: 'Europe/Amsterdam', cityCountryJa: 'アムステルダム、オランダ', cityCountryEn: 'Amsterdam, Netherlands'),
  WorldTimezoneOption(ianaId: 'Europe/Brussels', cityCountryJa: 'ブリュッセル、ベルギー', cityCountryEn: 'Brussels, Belgium'),
  WorldTimezoneOption(ianaId: 'Europe/Zurich', cityCountryJa: 'チューリッヒ、スイス', cityCountryEn: 'Zurich, Switzerland'),
  WorldTimezoneOption(ianaId: 'Europe/Madrid', cityCountryJa: 'マドリード、スペイン', cityCountryEn: 'Madrid, Spain'),
  WorldTimezoneOption(ianaId: 'Europe/Rome', cityCountryJa: 'ローマ、イタリア', cityCountryEn: 'Rome, Italy'),
  WorldTimezoneOption(ianaId: 'Europe/Vienna', cityCountryJa: 'ウィーン、オーストリア', cityCountryEn: 'Vienna, Austria'),
  WorldTimezoneOption(ianaId: 'Europe/Stockholm', cityCountryJa: 'ストックホルム、スウェーデン', cityCountryEn: 'Stockholm, Sweden'),
  WorldTimezoneOption(ianaId: 'Europe/Warsaw', cityCountryJa: 'ワルシャワ、ポーランド', cityCountryEn: 'Warsaw, Poland'),
  WorldTimezoneOption(ianaId: 'Europe/Athens', cityCountryJa: 'アテネ、ギリシャ', cityCountryEn: 'Athens, Greece'),
  WorldTimezoneOption(ianaId: 'Europe/Helsinki', cityCountryJa: 'ヘルシンキ、フィンランド', cityCountryEn: 'Helsinki, Finland'),
  WorldTimezoneOption(ianaId: 'Europe/Istanbul', cityCountryJa: 'イスタンブール、トルコ', cityCountryEn: 'Istanbul, Turkey'),
  WorldTimezoneOption(ianaId: 'Europe/Moscow', cityCountryJa: 'モスクワ、ロシア', cityCountryEn: 'Moscow, Russia'),
  WorldTimezoneOption(ianaId: 'Africa/Casablanca', cityCountryJa: 'カサブランカ、モロッコ', cityCountryEn: 'Casablanca, Morocco'),
  WorldTimezoneOption(ianaId: 'Africa/Cairo', cityCountryJa: 'カイロ、エジプト', cityCountryEn: 'Cairo, Egypt'),
  WorldTimezoneOption(ianaId: 'Africa/Lagos', cityCountryJa: 'ラゴス、ナイジェリア', cityCountryEn: 'Lagos, Nigeria'),
  WorldTimezoneOption(ianaId: 'Africa/Johannesburg', cityCountryJa: 'ヨハネスブルグ、南アフリカ', cityCountryEn: 'Johannesburg, South Africa'),
  WorldTimezoneOption(ianaId: 'Africa/Nairobi', cityCountryJa: 'ナイロビ、ケニア', cityCountryEn: 'Nairobi, Kenya'),
  WorldTimezoneOption(ianaId: 'Asia/Dubai', cityCountryJa: 'ドバイ、アラブ首長国連邦', cityCountryEn: 'Dubai, UAE'),
  WorldTimezoneOption(ianaId: 'Asia/Riyadh', cityCountryJa: 'リヤド、サウジアラビア', cityCountryEn: 'Riyadh, Saudi Arabia'),
  WorldTimezoneOption(ianaId: 'Asia/Tehran', cityCountryJa: 'テヘラン、イラン', cityCountryEn: 'Tehran, Iran'),
  WorldTimezoneOption(ianaId: 'Asia/Karachi', cityCountryJa: 'カラチ、パキスタン', cityCountryEn: 'Karachi, Pakistan'),
  WorldTimezoneOption(ianaId: 'Asia/Kolkata', cityCountryJa: 'コルカタ、インド', cityCountryEn: 'Kolkata, India'),
  WorldTimezoneOption(ianaId: 'Asia/Dhaka', cityCountryJa: 'ダッカ、バングラデシュ', cityCountryEn: 'Dhaka, Bangladesh'),
  WorldTimezoneOption(ianaId: 'Asia/Bangkok', cityCountryJa: 'バンコク、タイ', cityCountryEn: 'Bangkok, Thailand'),
  WorldTimezoneOption(ianaId: 'Asia/Jakarta', cityCountryJa: 'ジャカルタ、インドネシア', cityCountryEn: 'Jakarta, Indonesia'),
  WorldTimezoneOption(ianaId: 'Asia/Singapore', cityCountryJa: 'シンガポール', cityCountryEn: 'Singapore'),
  WorldTimezoneOption(ianaId: 'Asia/Kuala_Lumpur', cityCountryJa: 'クアラルンプール、マレーシア', cityCountryEn: 'Kuala Lumpur, Malaysia'),
  WorldTimezoneOption(ianaId: 'Asia/Manila', cityCountryJa: 'マニラ、フィリピン', cityCountryEn: 'Manila, Philippines'),
  WorldTimezoneOption(ianaId: 'Asia/Hong_Kong', cityCountryJa: '香港', cityCountryEn: 'Hong Kong'),
  WorldTimezoneOption(ianaId: 'Asia/Taipei', cityCountryJa: '台北、台湾', cityCountryEn: 'Taipei, Taiwan'),
  WorldTimezoneOption(ianaId: 'Asia/Shanghai', cityCountryJa: '上海、中国', cityCountryEn: 'Shanghai, China'),
  WorldTimezoneOption(ianaId: 'Asia/Seoul', cityCountryJa: 'ソウル、韓国', cityCountryEn: 'Seoul, South Korea'),
  WorldTimezoneOption(ianaId: 'Asia/Tokyo', cityCountryJa: '東京、日本', cityCountryEn: 'Tokyo, Japan'),
  WorldTimezoneOption(ianaId: 'Australia/Perth', cityCountryJa: 'パース、オーストラリア', cityCountryEn: 'Perth, Australia'),
  WorldTimezoneOption(ianaId: 'Australia/Adelaide', cityCountryJa: 'アデレード、オーストラリア', cityCountryEn: 'Adelaide, Australia'),
  WorldTimezoneOption(ianaId: 'Australia/Brisbane', cityCountryJa: 'ブリスベン、オーストラリア', cityCountryEn: 'Brisbane, Australia'),
  WorldTimezoneOption(ianaId: 'Australia/Sydney', cityCountryJa: 'シドニー、オーストラリア', cityCountryEn: 'Sydney, Australia'),
  WorldTimezoneOption(ianaId: 'Australia/Melbourne', cityCountryJa: 'メルボルン、オーストラリア', cityCountryEn: 'Melbourne, Australia'),
  WorldTimezoneOption(ianaId: 'Pacific/Auckland', cityCountryJa: 'オークランド、ニュージーランド', cityCountryEn: 'Auckland, New Zealand'),
  WorldTimezoneOption(ianaId: 'Pacific/Fiji', cityCountryJa: 'スバ、フィジー', cityCountryEn: 'Suva, Fiji'),
  WorldTimezoneOption(ianaId: 'UTC', cityCountryJa: '協定世界時 (UTC)', cityCountryEn: 'UTC'),
];

bool isKnownTimezone(String ianaId) =>
    kAllWorldTimezones.any((option) => option.ianaId == ianaId) ||
    ianaId == 'UTC';

String formatTimezoneCityCountry(String ianaId, {required bool isJapanese}) {
  for (final option in kAllWorldTimezones) {
    if (option.ianaId == ianaId) {
      return isJapanese ? option.cityCountryJa : option.cityCountryEn;
    }
  }
  final city = ianaId.split('/').last.replaceAll('_', ' ');
  return city.isEmpty ? ianaId : city;
}

String formatCurrentUtcOffset(String ianaId, [DateTime? atUtc]) {
  final offset = DailyEvent.offsetMinutesForUtc(atUtc ?? DateTime.now().toUtc(), ianaId);
  if (offset == 0) return 'UTC';
  final sign = offset >= 0 ? '+' : '-';
  final absolute = offset.abs();
  final hours = absolute ~/ 60;
  final minutes = absolute % 60;
  if (minutes == 0) return 'UTC$sign$hours';
  return 'UTC$sign$hours:${minutes.toString().padLeft(2, '0')}';
}

Future<String?> showAppleTimezonePicker(
  BuildContext context, {
  required String currentTimezone,
  bool isJapanese = false,
  String? language,
}) {
  final japanese = language == 'ja' || isJapanese;
  final controller = TextEditingController();
  final result = showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) {
      final palette = AppThemePalette.of(sheetContext);
      String query = '';
      return StatefulBuilder(
        builder: (context, setSheetState) {
          final matches = kAllWorldTimezones.where((option) {
            if (query.isEmpty) return true;
            final q = query.toLowerCase();
            final offset = formatCurrentUtcOffset(option.ianaId).toLowerCase();
            final compactOffset = offset.replaceAll('utc', '').replaceAll('+', '');
            return option.cityCountryJa.toLowerCase().contains(q) ||
                option.cityCountryEn.toLowerCase().contains(q) ||
                option.ianaId.toLowerCase().contains(q) ||
                offset.contains(q) ||
                compactOffset.contains(q) ||
                'gmt${offset.replaceAll('UTC', '')}'.toLowerCase().contains(q);
          }).toList();

          return FractionallySizedBox(
            heightFactor: 0.9,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              child: Scaffold(
                backgroundColor: palette.groupedBackground,
                body: Column(
                  children: [
                    Container(
                      height: 54,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      decoration: BoxDecoration(
                        color: palette.surface,
                        border: Border(bottom: BorderSide(color: palette.hairline)),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Align(
                            alignment: Alignment.centerLeft,
                            child: CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: () => Navigator.of(context).pop(),
                              child: Text(japanese ? '< 戻る' : '< Back'),
                            ),
                          ),
                          Text(
                            japanese ? 'タイムゾーン' : 'Time Zone',
                            style: TextStyle(
                              color: palette.text,
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                      child: CupertinoSearchTextField(
                        controller: controller,
                        placeholder: japanese ? 'タイムゾーンを検索' : 'Search',
                        style: TextStyle(fontSize: 16, color: palette.text),
                        onChanged: (value) => setSheetState(() => query = value),
                        onSuffixTap: () {
                          controller.clear();
                          setSheetState(() => query = '');
                        },
                      ),
                    ),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        children: [
                          if (matches.isEmpty)
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                japanese ? '該当するタイムゾーンがありません' : 'No time zones found',
                                style: TextStyle(color: palette.secondaryText),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          for (final option in matches)
                            Container(
                              decoration: BoxDecoration(
                                color: palette.surface,
                                border: Border(
                                  bottom: BorderSide(color: palette.hairline, width: 0.5),
                                ),
                              ),
                              child: ListTile(
                                title: Text(
                                      japanese ? option.cityCountryJa : option.cityCountryEn,
                                  style: TextStyle(color: palette.text),
                                ),
                                subtitle: Text(
                                      japanese
                                          ? '${option.ianaId} • 標準時 ${formatCurrentUtcOffset(option.ianaId)}'
                                          : '${option.ianaId} • ${formatCurrentUtcOffset(option.ianaId)}',
                                  style: TextStyle(color: palette.secondaryText, fontSize: 12),
                                ),
                                trailing: option.ianaId == currentTimezone
                                    ? Icon(Icons.check, color: CupertinoColors.activeBlue)
                                    : null,
                                onTap: () => Navigator.of(context).pop(option.ianaId),
                              ),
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
      );
    },
  );
  return result.whenComplete(controller.dispose);
}
