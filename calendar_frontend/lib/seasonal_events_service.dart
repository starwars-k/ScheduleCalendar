import 'event_model.dart';

class SeasonalEventsService {
  static const countries = ['JP', 'US', 'GB', 'KR', 'AU'];

  static String countryLabel(String country, String language) {
    final isJapanese = language == 'ja';
    return switch (country) {
      'JP' => isJapanese ? '日本' : 'Japan',
      'US' => isJapanese ? 'アメリカ' : 'United States',
      'GB' => isJapanese ? 'イギリス' : 'United Kingdom',
      'KR' => isJapanese ? '韓国' : 'South Korea',
      'AU' => isJapanese ? 'オーストラリア' : 'Australia',
      _ => country,
    };
  }

  static List<DailyEvent> generate({
    required int year,
    required String language,
    required String timezone,
    required List<String> selectedCountries,
    List<DailyEvent> existing = const [],
  }) {
    final ja = language == 'ja';
    final result = <DailyEvent>[];
    void add(DateTime date, String en, String jp) {
      if (existing.any((event) =>
          event.displayEffectiveTime.year == date.year &&
          event.displayEffectiveTime.month == date.month &&
          event.displayEffectiveTime.day == date.day &&
          event.title.toLowerCase() == en.toLowerCase())) return;
      result.add(DailyEvent.fromJson({
        'title': ja ? jp : en,
        'description': ja ? jp : en,
        'eventType': 'Seasonal',
        'startTime': '${date.toIso8601String()}Z',
        'endTime': '${date.add(const Duration(days: 1)).toIso8601String()}Z',
        'timezone': timezone,
        'isAllDay': true,
        'isTodo': false,
        'isRepeating': false,
      }));
    }
    final common = <String, String>{
      '02-14': 'Valentine’s Day|バレンタインデー',
      '10-31': 'Halloween|ハロウィン',
      '12-24': 'Christmas Eve|クリスマスイブ',
      '12-25': 'Christmas|クリスマス',
      '12-31': 'New Year’s Eve|大晦日',
    };
    for (final entry in common.entries) {
      final parts = entry.key.split('-');
      final names = entry.value.split('|');
      add(DateTime(year, int.parse(parts[0]), int.parse(parts[1])), names[0], names[1]);
    }
    DateTime nthSunday(int month, int n) {
      final first = DateTime(year, month, 1);
      return first.add(Duration(days: ((7 - first.weekday) % 7) + (n - 1) * 7));
    }
    DateTime easter() {
      final a = year % 19, b = year ~/ 100, c = year % 100;
      final d = b ~/ 4, e = b % 4, f = (b + 8) ~/ 25, g = (b - f + 1) ~/ 3;
      final h = (19 * a + b - d - g + 15) % 30, i = c ~/ 4, k = c % 4;
      final l = (32 + 2 * e + 2 * i - h - k) % 7, m = (a + 11 * h + 22 * l) ~/ 451;
      final month = (h + l - 7 * m + 114) ~/ 31;
      final day = ((h + l - 7 * m + 114) % 31) + 1;
      return DateTime(year, month, day);
    }
    final easterDay = easter();
    if (selectedCountries.contains('JP')) {
      add(DateTime(year, 2, 3), 'Setsubun', '節分');
      add(DateTime(year, 3, 3), 'Hinamatsuri', 'ひな祭り');
      add(DateTime(year, 3, 14), 'White Day', 'ホワイトデー');
      add(nthSunday(5, 2), 'Mother’s Day', '母の日');
      add(nthSunday(6, 3), 'Father’s Day', '父の日');
      add(DateTime(year, 7, 7), 'Tanabata', '七夕');
      add(DateTime(year, 8, 15), 'Obon', 'お盆');
      add(DateTime(year, 11, 15), 'Shichi-Go-San', '七五三');
    }
    if (selectedCountries.contains('US')) {
      add(DateTime(year, 3, 17), 'St. Patrick’s Day', 'セントパトリックスデー');
      add(easterDay, 'Easter Sunday', 'イースター');
      add(nthSunday(5, 2), 'Mother’s Day', '母の日');
      add(nthSunday(6, 3), 'Father’s Day', '父の日');
      final thanksgiving = DateTime(year, 11, 1).add(Duration(days: (4 - DateTime(year, 11, 1).weekday + 7) % 7 + 21));
      add(thanksgiving.add(const Duration(days: 1)), 'Black Friday', 'ブラックフライデー');
      add(thanksgiving.add(const Duration(days: 4)), 'Cyber Monday', 'サイバーマンデー');
    }
    if (selectedCountries.contains('GB')) {
      add(easterDay.subtract(const Duration(days: 21)), 'Mothering Sunday', 'マザリングサンデー');
      add(easterDay, 'Easter Sunday', 'イースター');
      add(nthSunday(6, 3), 'Father’s Day', '父の日');
      add(DateTime(year, 11, 5), 'Guy Fawkes Night', 'ガイ・フォークス・ナイト');
      final thanksgiving = DateTime(year, 11, 1).add(Duration(days: (4 - DateTime(year, 11, 1).weekday + 7) % 7 + 21));
      add(thanksgiving.add(const Duration(days: 1)), 'Black Friday', 'ブラックフライデー');
    }
    if (selectedCountries.contains('KR')) {
      add(DateTime(year, 3, 14), 'White Day', '화이트데이');
      add(DateTime(year, 5, 8), 'Parents’ Day', '両親の日');
      add(DateTime(year, 11, 11), 'Pepero Day', 'ペペロデー');
    }
    if (selectedCountries.contains('AU')) {
      add(easterDay, 'Easter Sunday', 'イースター');
      add(nthSunday(5, 2), 'Mother’s Day', '母の日');
      add(nthSunday(9, 1), 'Father’s Day', '父の日');
      final thanksgiving = DateTime(year, 11, 1).add(Duration(days: (4 - DateTime(year, 11, 1).weekday + 7) % 7 + 21));
      add(thanksgiving.add(const Duration(days: 1)), 'Black Friday', 'ブラックフライデー');
    }
    return result;
  }
}
