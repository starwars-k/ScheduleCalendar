import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'event_model.dart';

class SeasonalEventsService {
  static const countries = ['JP', 'US', 'GB', 'KR', 'AU'];
  static const assetPath = 'assets/data/seasonal_events.json';

  static List<Map<String, dynamic>>? _definitions;
  static Future<void>? _loadFuture;
  static bool get isLoaded => _definitions != null;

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

  static const eventType = 'Seasonal';

  static String scopeMemo(String scope, String language) {
    final isJapanese = language == 'ja';
    return switch (scope) {
      'JP' => isJapanese ? '日本の行事' : 'Japan Cultural Event',
      'US' => isJapanese ? 'アメリカの行事' : 'US Cultural Event',
      'GB' => isJapanese ? 'イギリスの行事' : 'UK Cultural Event',
      'KR' => isJapanese ? '韓国の行事' : 'Korea Cultural Event',
      'AU' => isJapanese ? 'オーストラリアの行事' : 'Australia Cultural Event',
      _ => isJapanese ? '共通の行事' : 'Common Seasonal Event',
    };
  }

  static Future<void> load() async {
    if (_definitions != null) return;
    await (_loadFuture ??= _loadAsset());
  }

  // Never throws; generate() falls back to built-in rules if the asset fails.
  static Future<void> ensureLoaded() async {
    try {
      await load();
    } catch (_) {}
  }

  static Future<void> _loadAsset() async {
    final decoded = jsonDecode(await rootBundle.loadString(assetPath));
    if (decoded is! Map<String, dynamic> || decoded['events'] is! List) {
      throw const FormatException('Invalid seasonal events asset format.');
    }
    _definitions = (decoded['events'] as List)
        .map((event) => Map<String, dynamic>.from(event as Map))
        .toList(growable: false);
  }

  static String holidayCacheKey({
    required String userId,
    required int year,
    required List<String> countries,
    required String language,
    required String timezone,
  }) {
    final sortedCountries = [...countries]..sort();
    return 'holidays_v1:$userId:$year:${sortedCountries.join(',')}:$language:$timezone';
  }

  static Future<List<Map<String, dynamic>>> fetchHolidays({
    required String backendBaseUrl,
    required String authToken,
    required String userId,
    required int year,
    required List<String> countries,
    required String language,
    required String timezone,
  }) async {
    final normalizedCountries =
        countries.map((value) => value.trim().toUpperCase()).where((value) => value.isNotEmpty).toSet().toList()
          ..sort();
    final key = holidayCacheKey(
      userId: userId,
      year: year,
      countries: normalizedCountries,
      language: language,
      timezone: timezone,
    );
    final prefs = await SharedPreferences.getInstance();
    final cached = prefs.getString(key);
    if (cached != null) {
      try {
        final decoded = jsonDecode(cached);
        if (decoded is Map && decoded['timestamp'] is int) {
          final timestamp = DateTime.fromMillisecondsSinceEpoch(decoded['timestamp'] as int);
          if (DateTime.now().difference(timestamp) <= const Duration(days: 30)) {
            final rows = decoded['holidays'];
            if (rows is List) {
              return rows
                  .whereType<Map>()
                  .map((row) => Map<String, dynamic>.from(row))
                  .toList();
            }
          }
        }
      } catch (_) {}
    }

    final baseUrl =
        backendBaseUrl.endsWith('/') ? backendBaseUrl.substring(0, backendBaseUrl.length - 1) : backendBaseUrl;
    final uri = Uri.parse('$baseUrl/api/holidays').replace(
      queryParameters: {
        'year': year.toString(),
        'countries': normalizedCountries.join(','),
      },
    );
    final response = await http.get(
      uri,
      headers: authToken.isEmpty ? null : {'Authorization': 'Bearer $authToken'},
    );
    if (response.statusCode != 200) return [];
    final decoded = jsonDecode(response.body);
    if (decoded is! List) return [];
    final holidays = decoded
        .whereType<Map>()
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    await prefs.setString(
      key,
      jsonEncode({
        'timestamp': DateTime.now().millisecondsSinceEpoch,
        'holidays': holidays,
      }),
    );
    return holidays;
  }

  static Future<void> invalidateHolidayCache({int? year}) async {
    final prefs = await SharedPreferences.getInstance();
    final keys = prefs
        .getKeys()
        .where((key) =>
            key.startsWith('holidays_v1:') &&
            (year == null || key.contains(':$year:')))
        .toList();
    for (final key in keys) {
      await prefs.remove(key);
    }
  }

  static String _memoFor(
    Map<String, dynamic> definition,
    String scope,
    String language,
  ) {
    final memo = definition['memo'];
    if (memo is Map && memo[language == 'ja' ? 'ja' : 'en'] is String) {
      return memo[language == 'ja' ? 'ja' : 'en'] as String;
    }
    return scopeMemo(scope, language);
  }

  static List<DailyEvent> generate({
    required int year,
    required String language,
    required String timezone,
    required List<String> selectedCountries,
    List<DailyEvent> existing = const [],
  }) {
    final isJapanese = language == 'ja';
    final definitions = _definitions ?? _fallbackDefinitions;
    final result = <DailyEvent>[];

    for (final definition in definitions) {
      final scope = definition['scope'] as String;
      final applicableCountries =
          (definition['countries'] as List?)?.cast<String>() ?? const [];
      if (scope != 'common' &&
          !applicableCountries.any(selectedCountries.contains)) {
        continue;
      }

      final rule = Map<String, dynamic>.from(definition['rule'] as Map);
      final date = _dateForRule(year, rule);
      final titles = Map<String, dynamic>.from(definition['title'] as Map);
      final englishTitle = titles['en'] as String;
      final japaneseTitle = titles['ja'] as String;
      final title = isJapanese ? japaneseTitle : englishTitle;
      String normalizeTitle(String value) {
        var normalized = value
            .toLowerCase()
            .replaceAll('’', "'")
            .replaceAll(RegExp(r'[\s\-]+'), ' ')
            .trim();
        normalized = normalized.replaceAll(RegExp(r'[.!]$'), '').trim();
        if (normalized == 'christmas day') return 'christmas';
        if (normalized == 'thanksgiving day') return 'thanksgiving';
        if (normalized == 'new years eve' || normalized == "new year's eve") {
          return 'new years eve';
        }
        return normalized;
      }
      final duplicate = [...existing, ...result].any((event) {
        final eventDate = event.displayEffectiveTime;
        return eventDate.year == date.year &&
            eventDate.month == date.month &&
            eventDate.day == date.day &&
            (event.eventType == 'Holiday' || event.eventType == 'Seasonal') &&
            (normalizeTitle(event.title) == normalizeTitle(englishTitle) ||
                normalizeTitle(event.title) == normalizeTitle(japaneseTitle));
      });
      if (duplicate) continue;

      final start = DateTime.utc(date.year, date.month, date.day);
      result.add(
        DailyEvent.fromJson({
          'title': title,
          'description': _memoFor(definition, scope, language),
          'eventType': eventType,
          'startTime':
              '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}T00:00:00',
          'endTime':
              '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}T23:59:59',
          'timezone': timezone,
          'isAllDay': true,
          'isTodo': false,
          'isRepeating': false,
        }),
      );
    }
    return result;
  }

  static String localizedTitle(DailyEvent event, {required bool isJapanese}) {
    if (event.eventType != 'Holiday' && event.eventType != 'Seasonal') {
      return event.title;
    }
    String normalize(String value) =>
        value.trim().toLowerCase().replaceAll('’', "'");
    final source = normalize(event.title);

    for (final definition in _definitions ?? _fallbackDefinitions) {
      final titles = Map<String, dynamic>.from(definition['title'] as Map);
      final en = titles['en']?.toString() ?? '';
      final ja = titles['ja']?.toString() ?? '';
      if (source == normalize(en) || source == normalize(ja)) {
        return isJapanese ? ja : en;
      }
    }

    const pairs = <String, String>{
      "new year's day": '元日',
      'coming of age day': '成人の日',
      'national foundation day': '建国記念の日',
      "the emperor's birthday": '天皇誕生日',
      'vernal equinox day': '春分の日',
      'showa day': '昭和の日',
      'constitution memorial day': '憲法記念日',
      'greenery day': 'みどりの日',
      "children's day": 'こどもの日',
      'marine day': '海の日',
      'mountain day': '山の日',
      'respect for the aged day': '敬老の日',
      'autumnal equinox day': '秋分の日',
      'sports day': 'スポーツの日',
      'culture day': '文化の日',
      'labour thanksgiving day': '勤労感謝の日',
      'martin luther king jr. day': 'キング牧師記念日',
      "presidents' day": 'プレジデンツデー',
      'memorial day': '戦没将兵追悼記念日',
      'juneteenth': 'ジューンティーンス',
      'juneteenth national independence day': 'ジューンティーンス',
      'independence day': '独立記念日',
      'labor day': 'レイバーデー',
      'columbus day': 'コロンブスデー',
      'veterans day': '復員軍人の日',
      'thanksgiving day': '感謝祭',
      'christmas day': 'クリスマス',
      "new year's eve": '大晦日',
      "washington's birthday": 'プレジデンツデー',
      'presidents day': 'プレジデンツデー',
      'good friday': '聖金曜日',
      'easter monday': 'イースターマンデー',
      'early may bank holiday': 'アーリーメイ・バンクホリデー',
      'spring bank holiday': 'スプリング・バンクホリデー',
      'summer bank holiday': 'サマー・バンクホリデー',
      'boxing day': 'ボクシング・デー',
      "saint patrick's day": 'セントパトリックスデー',
      'st patrick’s day': 'セントパトリックスデー',
      'st. patrick’s day': 'セントパトリックスデー',
      'king’s birthday': '国王誕生日',
      "king's birthday": '国王誕生日',
      'queen’s birthday': '女王誕生日',
      "queen's birthday": '女王誕生日',
      'australia day': 'オーストラリアの日',
      'anzac day': 'アンザック・デー',
      'canberra day': 'キャンベラ・デー',
      'easter sunday': 'イースター',
      'western australia day': '西オーストラリアの日',
      'reconciliation day': '和解の日',
      'picnic day': 'ピクニック・デー',
      'labour day': '労働の日',
      'chuseok': '秋夕',
      'seollal': '旧正月',
      'buddha’s birthday': '仏誕節',
      "buddha's birthday": '仏誕節',
    };
    for (final entry in pairs.entries) {
      if (source == normalize(entry.key) ||
          source == normalize(entry.value)) {
        return isJapanese ? entry.value : entry.key;
      }
    }
    return event.title;
  }

  static DateTime _dateForRule(int year, Map<String, dynamic> rule) {
    switch (rule['type']) {
      case 'fixed':
        final overrides = rule['yearOverrides'];
        if (overrides is Map &&
            overrides[year.toString()] is List &&
            (overrides[year.toString()] as List).length == 2) {
          final parts = overrides[year.toString()] as List;
          return DateTime(year, parts[0] as int, parts[1] as int);
        }
        return DateTime(year, rule['month'] as int, rule['day'] as int);
      case 'nthWeekday':
        final month = rule['month'] as int;
        final weekday = rule['weekday'] as int;
        final occurrence = rule['occurrence'] as int;
        final firstDay = DateTime(year, month, 1);
        final offset = (weekday - firstDay.weekday + 7) % 7;
        return firstDay.add(Duration(days: offset + (occurrence - 1) * 7));
      case 'nthWeekdayOffset':
        final anchor = _dateForRule(year, {...rule, 'type': 'nthWeekday'});
        return anchor.add(Duration(days: rule['offsetDays'] as int));
      case 'easterOffset':
        return _easterSunday(
          year,
        ).add(Duration(days: rule['offsetDays'] as int));
      default:
        throw FormatException(
          'Unsupported seasonal event rule: ${rule['type']}',
        );
    }
  }

  static DateTime _easterSunday(int year) {
    final a = year % 19;
    final b = year ~/ 100;
    final c = year % 100;
    final d = b ~/ 4;
    final e = b % 4;
    final f = (b + 8) ~/ 25;
    final g = (b - f + 1) ~/ 3;
    final h = (19 * a + b - d - g + 15) % 30;
    final i = c ~/ 4;
    final k = c % 4;
    final l = (32 + 2 * e + 2 * i - h - k) % 7;
    final m = (a + 11 * h + 22 * l) ~/ 451;
    final month = (h + l - 7 * m + 114) ~/ 31;
    final day = ((h + l - 7 * m + 114) % 31) + 1;
    return DateTime(year, month, day);
  }

  static const List<Map<String, dynamic>> _fallbackDefinitions = [
    {
      'scope': 'common',
      'rule': {'type': 'fixed', 'month': 4, 'day': 1},
      'title': {'en': "April Fools' Day", 'ja': 'エイプリルフール'},
    },
    {
      'scope': 'common',
      'rule': {'type': 'fixed', 'month': 4, 'day': 22},
      'title': {'en': 'Earth Day', 'ja': 'アースデイ'},
    },
    {
      'scope': 'common',
      'rule': {'type': 'fixed', 'month': 2, 'day': 14},
      'title': {'en': 'Valentine’s Day', 'ja': 'バレンタインデー'},
    },
    {
      'scope': 'common',
      'rule': {'type': 'fixed', 'month': 10, 'day': 31},
      'title': {'en': 'Halloween', 'ja': 'ハロウィン'},
    },
    {
      'scope': 'common',
      'rule': {'type': 'fixed', 'month': 12, 'day': 24},
      'title': {'en': 'Christmas Eve', 'ja': 'クリスマスイブ'},
    },
    {
      'scope': 'common',
      'rule': {'type': 'fixed', 'month': 12, 'day': 25},
      'title': {'en': 'Christmas', 'ja': 'クリスマス'},
    },
    {
      'scope': 'common',
      'rule': {'type': 'fixed', 'month': 12, 'day': 31},
      'title': {'en': 'New Year’s Eve', 'ja': '大晦日'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {
        'type': 'fixed',
        'month': 2,
        'day': 3,
        'yearOverrides': {'2021': [2, 2], '2025': [2, 2], '2029': [2, 2]},
      },
      'title': {'en': 'Setsubun', 'ja': '節分'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'fixed', 'month': 1, 'day': 7},
      'title': {'en': 'Jinjitsu (Seven Herbs Day)', 'ja': '七草の節句'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'fixed', 'month': 3, 'day': 3},
      'title': {'en': 'Hinamatsuri', 'ja': 'ひな祭り'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'fixed', 'month': 3, 'day': 14},
      'title': {'en': 'White Day', 'ja': 'ホワイトデー'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'nthWeekday', 'month': 5, 'weekday': 7, 'occurrence': 2},
      'title': {'en': 'Mother’s Day', 'ja': '母の日'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'nthWeekday', 'month': 6, 'weekday': 7, 'occurrence': 3},
      'title': {'en': 'Father’s Day', 'ja': '父の日'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'fixed', 'month': 7, 'day': 7},
      'title': {'en': 'Tanabata', 'ja': '七夕'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'fixed', 'month': 8, 'day': 15},
      'title': {'en': 'Obon', 'ja': 'お盆'},
    },
    {
      'scope': 'JP',
      'countries': ['JP'],
      'rule': {'type': 'fixed', 'month': 11, 'day': 15},
      'title': {'en': 'Shichi-Go-San', 'ja': '七五三'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {'type': 'fixed', 'month': 3, 'day': 17},
      'title': {'en': 'St. Patrick’s Day', 'ja': 'セントパトリックスデー'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {'type': 'fixed', 'month': 2, 'day': 2},
      'title': {'en': 'Groundhog Day', 'ja': 'グラウンドホッグデー'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {'type': 'fixed', 'month': 5, 'day': 5},
      'title': {'en': 'Cinco de Mayo', 'ja': 'シンコ・デ・マヨ'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {'type': 'fixed', 'month': 6, 'day': 14},
      'title': {'en': 'Flag Day', 'ja': '国旗の日'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {'type': 'easterOffset', 'offsetDays': 0},
      'title': {'en': 'Easter Sunday', 'ja': 'イースター'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {'type': 'nthWeekday', 'month': 5, 'weekday': 7, 'occurrence': 2},
      'title': {'en': 'Mother’s Day', 'ja': '母の日'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {'type': 'nthWeekday', 'month': 6, 'weekday': 7, 'occurrence': 3},
      'title': {'en': 'Father’s Day', 'ja': '父の日'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {
        'type': 'nthWeekday',
        'month': 11,
        'weekday': 4,
        'occurrence': 4,
      },
      'title': {'en': 'Thanksgiving', 'ja': '感謝祭'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {
        'type': 'nthWeekdayOffset',
        'month': 11,
        'weekday': 4,
        'occurrence': 4,
        'offsetDays': 1,
      },
      'title': {'en': 'Black Friday', 'ja': 'ブラックフライデー'},
    },
    {
      'scope': 'US',
      'countries': ['US'],
      'rule': {
        'type': 'nthWeekdayOffset',
        'month': 11,
        'weekday': 4,
        'occurrence': 4,
        'offsetDays': 4,
      },
      'title': {'en': 'Cyber Monday', 'ja': 'サイバーマンデー'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'easterOffset', 'offsetDays': -21},
      'title': {'en': 'Mothering Sunday', 'ja': 'マザリングサンデー'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'fixed', 'month': 1, 'day': 25},
      'title': {'en': 'Burns Night', 'ja': 'バーンズ・ナイト'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'easterOffset', 'offsetDays': -47},
      'title': {'en': 'Pancake Day', 'ja': 'パンケーキ・デー'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'fixed', 'month': 3, 'day': 1},
      'title': {'en': "St. David's Day", 'ja': '聖デイビッドの日'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'fixed', 'month': 4, 'day': 23},
      'title': {'en': "St. George's Day", 'ja': '聖ジョージの日'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'nthWeekday', 'month': 11, 'weekday': 7, 'occurrence': 2},
      'title': {'en': 'Remembrance Sunday', 'ja': 'リメンブランス・サンデー'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'fixed', 'month': 11, 'day': 30},
      'title': {'en': "St. Andrew's Day", 'ja': '聖アンドリューの日'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'fixed', 'month': 12, 'day': 26},
      'title': {'en': 'Boxing Day', 'ja': 'ボクシング・デー'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'easterOffset', 'offsetDays': 0},
      'title': {'en': 'Easter Sunday', 'ja': 'イースター'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'nthWeekday', 'month': 6, 'weekday': 7, 'occurrence': 3},
      'title': {'en': 'Father’s Day', 'ja': '父の日'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {'type': 'fixed', 'month': 11, 'day': 5},
      'title': {'en': 'Guy Fawkes Night', 'ja': 'ガイ・フォークス・ナイト'},
    },
    {
      'scope': 'GB',
      'countries': ['GB'],
      'rule': {
        'type': 'nthWeekdayOffset',
        'month': 11,
        'weekday': 4,
        'occurrence': 4,
        'offsetDays': 1,
      },
      'title': {'en': 'Black Friday', 'ja': 'ブラックフライデー'},
    },
    {
      'scope': 'KR',
      'countries': ['KR'],
      'rule': {'type': 'fixed', 'month': 3, 'day': 14},
      'title': {'en': 'White Day', 'ja': 'ホワイトデー'},
    },
    {
      'scope': 'KR',
      'countries': ['KR'],
      'rule': {'type': 'fixed', 'month': 4, 'day': 14},
      'title': {'en': 'Black Day', 'ja': 'ブラックデー'},
    },
    {
      'scope': 'KR',
      'countries': ['KR'],
      'rule': {'type': 'fixed', 'month': 5, 'day': 15},
      'title': {'en': "Teachers' Day", 'ja': '先生の日'},
    },
    {
      'scope': 'KR',
      'countries': ['KR'],
      'rule': {'type': 'fixed', 'month': 5, 'day': 8},
      'title': {'en': 'Parents’ Day', 'ja': '両親の日'},
    },
    {
      'scope': 'KR',
      'countries': ['KR'],
      'rule': {'type': 'fixed', 'month': 11, 'day': 11},
      'title': {'en': 'Pepero Day', 'ja': 'ペペロデー'},
    },
    {
      'scope': 'AU',
      'countries': ['AU'],
      'rule': {'type': 'easterOffset', 'offsetDays': 0},
      'title': {'en': 'Easter Sunday', 'ja': 'イースター'},
    },
    {
      'scope': 'AU',
      'countries': ['AU'],
      'rule': {'type': 'nthWeekday', 'month': 5, 'weekday': 7, 'occurrence': 2},
      'title': {'en': 'Mother’s Day', 'ja': '母の日'},
    },
    {
      'scope': 'AU',
      'countries': ['AU'],
      'rule': {'type': 'nthWeekday', 'month': 9, 'weekday': 7, 'occurrence': 1},
      'title': {'en': 'Father’s Day', 'ja': '父の日'},
    },
    {
      'scope': 'AU',
      'countries': ['AU'],
      'rule': {
        'type': 'nthWeekdayOffset',
        'month': 11,
        'weekday': 4,
        'occurrence': 4,
        'offsetDays': 1,
      },
      'title': {'en': 'Black Friday', 'ja': 'ブラックフライデー'},
    },
    {
      'scope': 'AU',
      'countries': ['AU'],
      'rule': {'type': 'fixed', 'month': 3, 'day': 21},
      'title': {'en': 'Harmony Day', 'ja': 'ハーモニー・デー'},
    },
    {
      'scope': 'AU',
      'countries': ['AU'],
      'rule': {'type': 'nthWeekday', 'month': 11, 'weekday': 2, 'occurrence': 1},
      'title': {'en': 'Melbourne Cup Day', 'ja': 'メルボルンカップ'},
    },
    {
      'scope': 'AU',
      'countries': ['AU'],
      'rule': {'type': 'fixed', 'month': 12, 'day': 26},
      'title': {'en': 'Boxing Day', 'ja': 'ボクシング・デー'},
    },
  ];
}
