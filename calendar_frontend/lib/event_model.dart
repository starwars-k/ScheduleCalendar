class ShiftAllowanceEntry {
  final String name;
  final double amount;

  const ShiftAllowanceEntry({required this.name, required this.amount});

  factory ShiftAllowanceEntry.fromJson(Map<String, dynamic> json) =>
      ShiftAllowanceEntry(
        name: json['name']?.toString() ?? '',
        amount: json['amount'] is num
            ? (json['amount'] as num).toDouble()
            : double.tryParse(json['amount']?.toString() ?? '') ?? 0,
      );

  Map<String, dynamic> toJson() => {'name': name, 'amount': amount};
}

class DailyEvent {
  final int? id;
  final String title;
  final String description;
  final DateTime? startTime;
  final DateTime endTime;
  final String eventType;
  final String timezone;
  final String startTimezone;
  final String endTimezone;
  final bool isAllDay;
  final bool isRepeating;
  final String? repeatType;
  final String? repeatDays;
  final String? customRepeatFrequency;
  final int? customRepeatInterval;
  final String? customRepeatMonths;
  final String? customRepeatMonthDays;
  final int? customRepeatWeekOfMonth;
  final String? customRepeatWeekday;
  final bool? endOn;
  final DateTime? repeatEndOn;
  final String? seriesId;
  final bool isPaidJob;
  final int? jobId;
  final int breakMinutes;
  final double deductionAmount;
  final String allowanceType;
  final double allowanceAmount;
  final List<ShiftAllowanceEntry> allowanceEntries;
  final double? shiftSalary;
  final bool isTodo;
  final bool setDue;
  final int? linkedTodoId;
  final bool isComplete;
  final bool isNotificationEnabled;
  final int notificationMinutesBefore;
  final List<int> notificationTimes;

  DailyEvent({
    this.id,
    required this.title,
    required this.description,
    this.startTime,
    required this.endTime,
    required this.eventType,
    this.timezone = 'UTC',
    this.startTimezone = 'UTC',
    this.endTimezone = 'UTC',
    required this.repeatType,
    this.repeatDays,
    this.customRepeatFrequency,
    this.customRepeatInterval,
    this.customRepeatMonths,
    this.customRepeatMonthDays,
    this.customRepeatWeekOfMonth,
    this.customRepeatWeekday,
    required this.isAllDay,
    required this.isRepeating,
    this.repeatEndOn,
    this.endOn,
    this.seriesId,
    this.isPaidJob = true,
    this.jobId,
    this.breakMinutes = 0,
    this.deductionAmount = 0,
    this.allowanceType = 'NONE',
    this.allowanceAmount = 0,
    List<ShiftAllowanceEntry> allowanceEntries = const [],
    this.shiftSalary,
    this.isTodo = false,
    bool? setDue,
    this.linkedTodoId,
    this.isComplete = false,
    this.isNotificationEnabled = false,
    this.notificationMinutesBefore = 15,
    List<int>? notificationTimes,
  }) : notificationTimes = List.unmodifiable(
         notificationTimes == null || notificationTimes.isEmpty
             ? [notificationMinutesBefore]
             : notificationTimes,
       ),
       allowanceEntries = List.unmodifiable(allowanceEntries),
       setDue = setDue ?? true;

  static List<int> _parseNotificationTimes(dynamic value, dynamic legacyValue) {
    final legacyMinutes = legacyValue is num
        ? legacyValue.toInt()
        : int.tryParse(legacyValue?.toString() ?? '') ?? 15;
    final parsed = value is List
        ? value
              .whereType<num>()
              .map((minutes) => minutes.toInt())
              .where((minutes) => minutes >= 0)
              .toList()
        : <int>[];
    return parsed.isEmpty ? [legacyMinutes] : parsed;
  }

  static DateTime? _parseEventDateTime(
    dynamic value, {
    required bool preserveCalendarDate,
    required String timezone,
    required bool isStoredUtc,
  }) {
    if (value == null) return null;
    final raw = value.toString();
    if (preserveCalendarDate) {
      if (isStoredUtc && raw.length > 10) {
        final storedTime = DateTime.parse(raw);
        final configuredTime = convertUtcToTimezone(storedTime, timezone);
        return DateTime(
          configuredTime.year,
          configuredTime.month,
          configuredTime.day,
        );
      }
      final match = RegExp(r'^(\d{4})-(\d{2})-(\d{2})').firstMatch(raw);
      if (match != null) {
        final year = int.parse(match.group(1)!);
        final month = int.parse(match.group(2)!);
        final day = int.parse(match.group(3)!);
        final date = DateTime(year, month, day);
        if (date.year == year && date.month == month && date.day == day) {
          return date;
        }
      }
    }
    return DateTime.parse(raw);
  }

  factory DailyEvent.fromJson(Map<String, dynamic> json) {
    final parsedId = json['id'] is int
        ? json['id'] as int
        : int.tryParse(json['id']?.toString() ?? '');
    final storedEventTimezone = json['eventTimezone']?.toString();
    final fallbackTz =
        storedEventTimezone ?? json['timezone']?.toString() ?? 'UTC';
    final startTz = json['startTimezone']?.toString() ?? fallbackTz;
    final endTz = json['endTimezone']?.toString() ?? startTz;
    final eventType = json['eventType']?.toString() ?? 'Unknown';
    final bool isSyntheticSeasonal =
        eventType == 'Seasonal' && (parsedId == null || parsedId == 0);
    final bool isStoredUtc = isSyntheticSeasonal
        ? false
        : (storedEventTimezone != null ||
              (parsedId != null &&
                  parsedId > 0 &&
                  json['timezone'] != null));
    final bool isTodoFlag = json['isTodo'] == true;
    final bool isAllDayFlag = json['isAllDay'] == true;
    final parsedStart = _parseEventDateTime(
      json['startTime'],
      preserveCalendarDate: isAllDayFlag,
      timezone: startTz,
      isStoredUtc: isStoredUtc,
    );
    var parsedEnd = _parseEventDateTime(
      json['endTime'],
      preserveCalendarDate: isAllDayFlag,
      timezone: endTz,
      isStoredUtc: isStoredUtc,
    );
    if (isAllDayFlag &&
        isStoredUtc &&
        parsedStart != null &&
        parsedEnd != null &&
        parsedEnd.isAfter(parsedStart)) {
      final isMidnightBoundary =
          parsedEnd.hour == 0 &&
          parsedEnd.minute == 0 &&
          parsedEnd.second == 0 &&
          (parsedEnd.year != parsedStart.year ||
              parsedEnd.month != parsedStart.month ||
              parsedEnd.day != parsedStart.day);
      if (isMidnightBoundary &&
          (parsedEnd.year != parsedStart.year ||
              parsedEnd.month != parsedStart.month ||
              parsedEnd.day != parsedStart.day)) {
        parsedEnd = parsedEnd.subtract(const Duration(days: 1));
      }
    }

    return DailyEvent(
      id: parsedId,
      title: json['title'] ?? 'No Title',
      description: json['description']?.toString() ?? '',
      startTime: parsedStart ?? (isTodoFlag ? null : DateTime.now()),
      endTime: parsedEnd ?? DateTime.now(),
      eventType: json['eventType']?.toString() ?? 'Unknown',
      timezone: fallbackTz,
      startTimezone: startTz,
      endTimezone: endTz,
      isAllDay: isAllDayFlag,
      isRepeating: json['isRepeating'] ?? false,
      repeatType: json['repeatType']?.toString(),
      repeatDays: json['repeatDays']?.toString(),
      customRepeatFrequency: json['customRepeatFrequency']?.toString(),
      customRepeatInterval: json['customRepeatInterval'] is num
          ? (json['customRepeatInterval'] as num).toInt()
          : int.tryParse(json['customRepeatInterval']?.toString() ?? ''),
      customRepeatMonths: json['customRepeatMonths']?.toString(),
      customRepeatMonthDays: json['customRepeatMonthDays']?.toString(),
      customRepeatWeekOfMonth: json['customRepeatWeekOfMonth'] is num
          ? (json['customRepeatWeekOfMonth'] as num).toInt()
          : int.tryParse(json['customRepeatWeekOfMonth']?.toString() ?? ''),
      customRepeatWeekday: json['customRepeatWeekday']?.toString(),
      repeatEndOn: json['repeatEndOn'] != null
          ? DateTime.parse(json['repeatEndOn'].toString())
          : null,
      endOn: json['endOn'] ?? false,
      seriesId: json['seriesId']?.toString(),
      isPaidJob: json['isPaidJob'] is bool ? json['isPaidJob'] as bool : true,
      jobId: json['jobId'] is int
          ? json['jobId'] as int
          : int.tryParse(json['jobId']?.toString() ?? ''),
      breakMinutes: json['breakMinutes'] is num
          ? (json['breakMinutes'] as num).toInt()
          : (int.tryParse(json['breakMinutes']?.toString() ?? '') ?? 0),
      deductionAmount: json['deductionAmount'] is num
          ? (json['deductionAmount'] as num).toDouble()
          : (double.tryParse(json['deductionAmount']?.toString() ?? '') ?? 0),
      allowanceType: json['allowanceType']?.toString() ?? 'NONE',
      allowanceAmount: json['allowanceAmount'] is num
          ? (json['allowanceAmount'] as num).toDouble()
          : (double.tryParse(json['allowanceAmount']?.toString() ?? '') ?? 0),
      allowanceEntries: json['allowanceEntries'] is List
          ? (json['allowanceEntries'] as List)
                .whereType<Map>()
                .map(
                  (entry) => ShiftAllowanceEntry.fromJson(
                    Map<String, dynamic>.from(entry),
                  ),
                )
                .toList()
          : const [],
      shiftSalary: json['shiftSalary'] is num
          ? (json['shiftSalary'] as num).toDouble()
          : double.tryParse(json['shiftSalary']?.toString() ?? ''),
      isTodo: isTodoFlag,
      setDue: json['setDue'] is bool
          ? json['setDue'] as bool
          : (!isTodoFlag || json['endTime'] != null),
      linkedTodoId: json['linkedTodoId'] is int
          ? json['linkedTodoId']
          : int.tryParse(json['linkedTodoId']?.toString() ?? ''),
      isComplete: json['isComplete'] == true,
      isNotificationEnabled: json['isNotificationEnabled'] == true,
      notificationMinutesBefore: json['notificationMinutesBefore'] is int
          ? json['notificationMinutesBefore'] as int
          : (int.tryParse(
                  json['notificationMinutesBefore']?.toString() ?? '',
                ) ??
                15),
      notificationTimes: _parseNotificationTimes(
        json['notificationTimes'],
        json['notificationMinutesBefore'],
      ),
    );
  }

  static DateTime _nthWeekdayOfMonth(int year, int month, int weekday, int n) {
    final first = DateTime.utc(year, month, 1);
    final offset = (weekday - first.weekday + 7) % 7;
    return DateTime.utc(year, month, 1 + offset + (n - 1) * 7);
  }

  static DateTime _lastSundayOfMonth(int year, int month) {
    final lastDay = DateTime.utc(year, month + 1, 0);
    final offset = lastDay.weekday % 7;
    return DateTime.utc(year, month, lastDay.day - offset);
  }

  static bool _isUsDst(DateTime utc, int standardOffsetHours) {
    final dstStartLocal = _nthWeekdayOfMonth(utc.year, 3, DateTime.sunday, 2);
    final dstStartUtc = DateTime.utc(
      utc.year,
      3,
      dstStartLocal.day,
      2 - standardOffsetHours,
    );
    final dstEndLocal = _nthWeekdayOfMonth(utc.year, 11, DateTime.sunday, 1);
    final dstEndUtc = DateTime.utc(
      utc.year,
      11,
      dstEndLocal.day,
      2 - (standardOffsetHours + 1),
    );
    return !utc.isBefore(dstStartUtc) && utc.isBefore(dstEndUtc);
  }

  static bool _isEuropeDst(DateTime utc) {
    final startSun = _lastSundayOfMonth(utc.year, 3);
    final dstStartUtc = DateTime.utc(utc.year, 3, startSun.day, 1);
    final endSun = _lastSundayOfMonth(utc.year, 10);
    final dstEndUtc = DateTime.utc(utc.year, 10, endSun.day, 1);
    return !utc.isBefore(dstStartUtc) && utc.isBefore(dstEndUtc);
  }

  static DateTime _lastWeekdayOfMonth(int year, int month, int weekday) {
    final lastDay = DateTime.utc(year, month + 1, 0);
    final offset = (lastDay.weekday - weekday + 7) % 7;
    return DateTime.utc(year, month, lastDay.day - offset);
  }

  static bool _isAustraliaDst(DateTime utc, int standardOffsetMinutes) {
    final startSun = _nthWeekdayOfMonth(utc.year, 10, DateTime.sunday, 1);
    final dstStartUtc = DateTime.utc(utc.year, 10, startSun.day, 2)
        .subtract(Duration(minutes: standardOffsetMinutes));
    final endSun = _nthWeekdayOfMonth(utc.year, 4, DateTime.sunday, 1);
    final dstEndUtc = DateTime.utc(utc.year, 4, endSun.day, 2)
        .subtract(Duration(minutes: standardOffsetMinutes));
    return !utc.isBefore(dstStartUtc) || utc.isBefore(dstEndUtc);
  }

  static bool _isNewZealandDst(DateTime utc) {
    final startSun = _lastSundayOfMonth(utc.year, 9);
    final dstStartUtc = DateTime.utc(utc.year, 9, startSun.day, 2)
        .subtract(const Duration(hours: 12));
    final endSun = _nthWeekdayOfMonth(utc.year, 4, DateTime.sunday, 1);
    final dstEndUtc = DateTime.utc(utc.year, 4, endSun.day, 3)
        .subtract(const Duration(hours: 13));
    return !utc.isBefore(dstStartUtc) || utc.isBefore(dstEndUtc);
  }

  static bool _isChileDst(DateTime utc) {
    final startSat = _nthWeekdayOfMonth(utc.year, 9, DateTime.saturday, 1);
    final dstStartUtc = DateTime.utc(utc.year, 9, startSat.day, 24)
        .add(const Duration(hours: 4));
    final endSat = _nthWeekdayOfMonth(utc.year, 4, DateTime.saturday, 1);
    final dstEndUtc = DateTime.utc(utc.year, 4, endSat.day, 24)
        .add(const Duration(hours: 3));
    return !utc.isBefore(dstStartUtc) || utc.isBefore(dstEndUtc);
  }

  static bool _isEgyptDst(DateTime utc) {
    final startFri = _lastWeekdayOfMonth(utc.year, 4, DateTime.friday);
    final dstStartUtc = DateTime.utc(utc.year, 4, startFri.day, 0)
        .subtract(const Duration(hours: 2));
    final endThu = _lastWeekdayOfMonth(utc.year, 10, DateTime.thursday);
    final dstEndUtc = DateTime.utc(utc.year, 10, endThu.day, 24)
        .subtract(const Duration(hours: 3));
    return !utc.isBefore(dstStartUtc) && utc.isBefore(dstEndUtc);
  }

  static int offsetMinutesForUtc(DateTime utc, String tzName) {
    switch (tzName) {
      case 'America/New_York':
      case 'America/Toronto': return (_isUsDst(utc, -5) ? -4 : -5) * 60;
      case 'America/Chicago': return (_isUsDst(utc, -6) ? -5 : -6) * 60;
      case 'America/Denver': return (_isUsDst(utc, -7) ? -6 : -7) * 60;
      case 'America/Los_Angeles':
      case 'America/Vancouver': return (_isUsDst(utc, -8) ? -7 : -8) * 60;
      case 'America/Phoenix': return -7 * 60;
      case 'America/Anchorage': return (_isUsDst(utc, -9) ? -8 : -9) * 60;
      case 'Pacific/Honolulu': return -10 * 60;
      case 'America/Mexico_City': return (_isUsDst(utc, -6) ? -5 : -6) * 60;
      case 'America/Bogota':
      case 'America/Lima': return -5 * 60;
      case 'America/Argentina/Buenos_Aires': return -3 * 60;
      case 'America/Sao_Paulo': return -3 * 60;
      case 'America/Santiago': return (_isChileDst(utc) ? -3 : -4) * 60;
      case 'Europe/London':
      case 'Europe/Dublin': return (_isEuropeDst(utc) ? 1 : 0) * 60;
      case 'Europe/Lisbon': return (_isEuropeDst(utc) ? 1 : 0) * 60;
      case 'Europe/Paris':
      case 'Europe/Berlin':
      case 'Europe/Amsterdam':
      case 'Europe/Brussels':
      case 'Europe/Zurich':
      case 'Europe/Madrid':
      case 'Europe/Rome':
      case 'Europe/Vienna':
      case 'Europe/Stockholm':
      case 'Europe/Warsaw': return (_isEuropeDst(utc) ? 2 : 1) * 60;
      case 'Europe/Athens':
      case 'Europe/Helsinki': return (_isEuropeDst(utc) ? 3 : 2) * 60;
      case 'Europe/Istanbul': return 3 * 60;
      case 'Europe/Moscow': return 3 * 60;
      case 'Africa/Casablanca': return 1 * 60;
      case 'Africa/Cairo': return (_isEgyptDst(utc) ? 3 : 2) * 60;
      case 'Africa/Lagos': return 1 * 60;
      case 'Africa/Johannesburg':
      case 'Africa/Nairobi': return 2 * 60;
      case 'Asia/Dubai': return 4 * 60;
      case 'Asia/Riyadh': return 3 * 60;
      case 'Asia/Tehran': return 210;
      case 'Asia/Karachi': return 5 * 60;
      case 'Asia/Kolkata': return 330;
      case 'Asia/Dhaka': return 6 * 60;
      case 'Asia/Bangkok':
      case 'Asia/Jakarta': return 7 * 60;
      case 'Asia/Singapore':
      case 'Asia/Kuala_Lumpur':
      case 'Asia/Manila':
      case 'Asia/Hong_Kong':
      case 'Asia/Taipei':
      case 'Asia/Shanghai': return 8 * 60;
      case 'Asia/Seoul':
      case 'Asia/Tokyo': return 9 * 60;
      case 'Australia/Perth': return 8 * 60;
      case 'Australia/Adelaide': return _isAustraliaDst(utc, 570) ? 630 : 570;
      case 'Australia/Brisbane': return 10 * 60;
      case 'Australia/Sydney':
      case 'Australia/Melbourne': return _isAustraliaDst(utc, 600) ? 660 : 600;
      case 'Pacific/Auckland': return _isNewZealandDst(utc) ? 780 : 720;
      case 'Pacific/Fiji': return 720;
      case 'UTC':
      default: return 0;
    }
  }

  static DateTime convertUtcToTimezone(DateTime utcOrParsed, String tzName) {
    final utc = DateTime.utc(
      utcOrParsed.year,
      utcOrParsed.month,
      utcOrParsed.day,
      utcOrParsed.hour,
      utcOrParsed.minute,
      utcOrParsed.second,
      utcOrParsed.millisecond,
    );
    final shifted = utc.add(
      Duration(minutes: offsetMinutesForUtc(utc, tzName)),
    );
    return DateTime(
      shifted.year,
      shifted.month,
      shifted.day,
      shifted.hour,
      shifted.minute,
      shifted.second,
      shifted.millisecond,
    );
  }

  static DateTime convertTimezoneToUtc(DateTime localTime, String tzName) {
    final wallAsUtc = DateTime.utc(
      localTime.year,
      localTime.month,
      localTime.day,
      localTime.hour,
      localTime.minute,
      localTime.second,
      localTime.millisecond,
    );
    final firstGuess = wallAsUtc.subtract(
      Duration(minutes: offsetMinutesForUtc(wallAsUtc, tzName)),
    );
    return wallAsUtc.subtract(
      Duration(minutes: offsetMinutesForUtc(firstGuess, tzName)),
    );
  }

  DateTime startTimeInTimezone(String targetTimezone) {
    final raw = startTime;
    if (raw == null) return endTimeInTimezone(targetTimezone);
    if (isAllDay) return DateTime(raw.year, raw.month, raw.day);
    return convertUtcToTimezone(raw, targetTimezone);
  }

  DateTime endTimeInTimezone(String targetTimezone) {
    if (isAllDay) {
      final start = startTime;
      final effectiveEnd = start != null &&
              endTime.hour == 0 &&
              endTime.minute == 0 &&
              endTime.second == 0 &&
              endTime.isAfter(start) &&
              (endTime.year != start.year ||
                  endTime.month != start.month ||
                  endTime.day != start.day)
          ? endTime.subtract(const Duration(days: 1))
          : endTime;
      return DateTime(effectiveEnd.year, effectiveEnd.month, effectiveEnd.day);
    }
    return convertUtcToTimezone(endTime, targetTimezone);
  }

  DateTime effectiveTimeInTimezone(String targetTimezone) => isTodo
      ? endTimeInTimezone(targetTimezone)
      : (startTimeInTimezone(targetTimezone));

  DateTime? get displayStartTime => startTime == null
      ? null
      : isAllDay
      ? DateTime(startTime!.year, startTime!.month, startTime!.day)
      : convertUtcToTimezone(startTime!, startTimezone);
  DateTime get displayEndTime => isAllDay
      ? DateTime(
          (() {
            final start = startTime;
            if (start != null &&
                endTime.hour == 0 &&
                endTime.minute == 0 &&
                endTime.second == 0 &&
                endTime.isAfter(start) &&
                (endTime.year != start.year ||
                    endTime.month != start.month ||
                    endTime.day != start.day)) {
              final adjusted = endTime.subtract(const Duration(days: 1));
              return adjusted.year;
            }
            return endTime.year;
          })(),
          (() {
            final start = startTime;
            if (start != null &&
                endTime.hour == 0 &&
                endTime.minute == 0 &&
                endTime.second == 0 &&
                endTime.isAfter(start) &&
                (endTime.year != start.year ||
                    endTime.month != start.month ||
                    endTime.day != start.day)) {
              final adjusted = endTime.subtract(const Duration(days: 1));
              return adjusted.month;
            }
            return endTime.month;
          })(),
          (() {
            final start = startTime;
            if (start != null &&
                endTime.hour == 0 &&
                endTime.minute == 0 &&
                endTime.second == 0 &&
                endTime.isAfter(start) &&
                (endTime.year != start.year ||
                    endTime.month != start.month ||
                    endTime.day != start.day)) {
              final adjusted = endTime.subtract(const Duration(days: 1));
              return adjusted.day;
            }
            return endTime.day;
          })(),
        )
      : convertUtcToTimezone(endTime, endTimezone);
  DateTime get displayEffectiveTime =>
      isTodo ? displayEndTime : (displayStartTime ?? displayEndTime);

  bool matchesDeletedEvent(
    DailyEvent deletedEvent, {
    bool includeFuture = false,
  }) {
    if (deletedEvent.id != null && id != null && deletedEvent.id == id) {
      return true;
    }
    if (!includeFuture) return false;
    final deletedSeriesId = deletedEvent.seriesId;
    if (deletedSeriesId == null ||
        deletedSeriesId.isEmpty ||
        seriesId != deletedSeriesId) {
      return false;
    }
    return !displayEffectiveTime.isBefore(deletedEvent.displayEffectiveTime);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'startTime': startTime?.toIso8601String(),
    'endTime': endTime.toIso8601String(),
    'eventType': eventType,
    'timezone': timezone,
    'startTimezone': startTimezone,
    'endTimezone': endTimezone,
    'isAllDay': isAllDay,
    'isRepeating': isRepeating,
    'repeatType': repeatType,
    'repeatDays': repeatDays,
    'customRepeatFrequency': customRepeatFrequency,
    'customRepeatInterval': customRepeatInterval,
    'customRepeatMonths': customRepeatMonths,
    'customRepeatMonthDays': customRepeatMonthDays,
    'customRepeatWeekOfMonth': customRepeatWeekOfMonth,
    'customRepeatWeekday': customRepeatWeekday,
    'repeatEndOn': repeatEndOn?.toIso8601String(),
    'endOn': endOn,
    'seriesId': seriesId,
    'isPaidJob': isPaidJob,
    'jobId': jobId,
    'breakMinutes': breakMinutes,
    'deductionAmount': deductionAmount,
    'allowanceType': allowanceType,
    'allowanceAmount': allowanceAmount,
    'allowanceEntries': allowanceEntries
        .map((entry) => entry.toJson())
        .toList(),
    'shiftSalary': shiftSalary,
    'isTodo': isTodo,
    'setDue': setDue,
    'linkedTodoId': linkedTodoId,
    'isComplete': isComplete,
    'isNotificationEnabled': isNotificationEnabled,
    'notificationMinutesBefore': notificationMinutesBefore,
    'notificationTimes': notificationTimes,
  };
}
