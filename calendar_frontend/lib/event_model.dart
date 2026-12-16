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
       setDue = setDue ?? (!isTodo || endTime != null);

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
    final storedEventTimezone = json['eventTimezone']?.toString();
    final fallbackTz =
        storedEventTimezone ?? json['timezone']?.toString() ?? 'UTC';
    final startTz = json['startTimezone']?.toString() ?? fallbackTz;
    final endTz = json['endTimezone']?.toString() ?? startTz;
    final bool isStoredUtc =
        storedEventTimezone != null ||
        (json['id'] != null && json['timezone'] != null);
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
      id: json['id'] is int
          ? json['id']
          : (int.tryParse(json['id']?.toString() ?? '0') ?? 0),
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

  static bool _isAustraliaDst(DateTime utc) {
    final month = utc.month;
    if (month >= 10 || month <= 3) return true;
    return false;
  }

  static int _offsetMinutesForUtc(DateTime utc, String tzName) {
    switch (tzName) {
      case 'Asia/Tokyo':
        return 9 * 60;
      case 'Asia/Seoul':
        return 9 * 60;
      case 'Australia/Sydney':
        return (_isAustraliaDst(utc) ? 11 : 10) * 60;
      case 'Pacific/Honolulu':
        return -10 * 60;
      case 'Europe/London':
        return (_isEuropeDst(utc) ? 1 : 0) * 60;
      case 'Europe/Paris':
        return (_isEuropeDst(utc) ? 2 : 1) * 60;
      case 'America/New_York':
        return (_isUsDst(utc, -5) ? -4 : -5) * 60;
      case 'America/Chicago':
        return (_isUsDst(utc, -6) ? -5 : -6) * 60;
      case 'America/Denver':
        return (_isUsDst(utc, -7) ? -6 : -7) * 60;
      case 'America/Los_Angeles':
        return (_isUsDst(utc, -8) ? -7 : -8) * 60;
      case 'UTC':
      default:
        return 0;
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
      Duration(minutes: _offsetMinutesForUtc(utc, tzName)),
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

  static DateTime _wallTimeToUtc(DateTime wallTime, String tzName) {
    final utcWall = DateTime.utc(
      wallTime.year,
      wallTime.month,
      wallTime.day,
      wallTime.hour,
      wallTime.minute,
      wallTime.second,
      wallTime.millisecond,
    );
    return utcWall.subtract(
      Duration(minutes: _offsetMinutesForUtc(utcWall, tzName)),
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
