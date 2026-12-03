import 'package:calendar_frontend/event_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('round-trips custom weekly repeat weekdays', () {
    final event = DailyEvent.fromJson({
      'title': 'Recurring event',
      'startTime': '2026-03-02T09:00:00Z',
      'endTime': '2026-03-02T10:00:00Z',
      'eventType': 'Personal',
      'isRepeating': true,
      'repeatType': 'CUSTOM',
      'repeatDays': 'SUN,MON,WED',
    });

    expect(event.repeatType, 'CUSTOM');
    expect(event.repeatDays, 'SUN,MON,WED');
    expect(event.toJson(), containsPair('repeatDays', 'SUN,MON,WED'));
  });

  test('round-trips structured custom repeat settings', () {
    final event = DailyEvent.fromJson({
      'title': 'Custom monthly event',
      'startTime': '2026-03-02T09:00:00Z',
      'endTime': '2026-03-02T10:00:00Z',
      'eventType': 'Personal',
      'isRepeating': true,
      'repeatType': 'CUSTOM',
      'customRepeatFrequency': 'MONTHLY',
      'customRepeatInterval': 3,
      'customRepeatMonthDays': '14,23',
    });

    expect(event.customRepeatFrequency, 'MONTHLY');
    expect(event.customRepeatInterval, 3);
    expect(event.customRepeatMonthDays, '14,23');
    expect(event.toJson(), containsPair('customRepeatFrequency', 'MONTHLY'));
    expect(event.toJson(), containsPair('customRepeatInterval', 3));
    expect(event.toJson(), containsPair('customRepeatMonthDays', '14,23'));
  });

  test('round-trips job shift payroll fields with safe defaults', () {
    final event = DailyEvent.fromJson({
      'title': 'Shift',
      'description': 'Cafe',
      'startTime': '2026-10-29T09:00:00Z',
      'endTime': '2026-10-29T17:00:00Z',
      'eventType': 'Job',
      'breakMinutes': 30,
      'deductionAmount': 12.5,
      'allowanceType': 'MEAL',
      'allowanceAmount': 8.0,
      'shiftSalary': 420.5,
    });

    test('round-trips named shift allowance entries', () {
      final event = DailyEvent.fromJson({
        'title': 'Shift',
        'endTime': '2026-10-29T17:00:00Z',
        'eventType': 'Job',
        'allowanceType': 'OTHER',
        'allowanceAmount': 23.5,
        'allowanceEntries': [
          {'name': 'Meal', 'amount': 8.5},
          {'name': 'Travel', 'amount': 15},
        ],
      });

      expect(
        event.allowanceEntries.map((entry) => entry.toJson()).toList(),
        [
          {'name': 'Meal', 'amount': 8.5},
          {'name': 'Travel', 'amount': 15.0},
        ],
      );
      expect(
        event.toJson(),
        containsPair('allowanceEntries', [
          {'name': 'Meal', 'amount': 8.5},
          {'name': 'Travel', 'amount': 15.0},
        ]),
      );
    });

    expect(event.breakMinutes, 30);
    expect(event.deductionAmount, 12.5);
    expect(event.allowanceType, 'MEAL');
    expect(event.allowanceAmount, 8.0);
    expect(event.shiftSalary, 420.5);
    expect(event.toJson(), containsPair('breakMinutes', 30));
    expect(event.toJson(), containsPair('deductionAmount', 12.5));
    expect(event.toJson(), containsPair('allowanceType', 'MEAL'));
    expect(event.toJson(), containsPair('allowanceAmount', 8.0));
    expect(event.toJson(), containsPair('shiftSalary', 420.5));

    final legacyEvent = DailyEvent.fromJson({
      'title': 'Legacy shift',
      'endTime': '2026-10-29T17:00:00Z',
      'eventType': 'Job',
    });
    expect(legacyEvent.breakMinutes, 0);
    expect(legacyEvent.deductionAmount, 0);
    expect(legacyEvent.allowanceType, 'NONE');
    expect(legacyEvent.allowanceAmount, 0);
    expect(legacyEvent.shiftSalary, isNull);
  });

  test(
    'round-trips multiple notification offsets and supports legacy data',
    () {
      final event = DailyEvent.fromJson({
        'title': 'Reminders',
        'endTime': '2026-10-29T17:00:00Z',
        'eventType': 'Personal',
        'notificationMinutesBefore': 30,
        'notificationTimes': [0, 5, 30],
      });

      expect(event.notificationTimes, [0, 5, 30]);
      expect(event.toJson(), containsPair('notificationTimes', [0, 5, 30]));

      final legacyEvent = DailyEvent.fromJson({
        'title': 'Legacy reminder',
        'endTime': '2026-10-29T17:00:00Z',
        'eventType': 'Personal',
        'notificationMinutesBefore': 45,
      });
      expect(legacyEvent.notificationTimes, [45]);
    },
  );

  group('DailyEvent.convertUtcToTimezone daylight saving transitions', () {
    test('applies US spring-forward and fall-back transitions', () {
      final beforeSpringForward = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 3, 10, 6, 59),
        'America/New_York',
      );
      final afterSpringForward = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 3, 10, 7),
        'America/New_York',
      );
      final beforeFallBack = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 11, 3, 5, 59),
        'America/New_York',
      );
      final afterFallBack = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 11, 3, 6),
        'America/New_York',
      );

      expect([beforeSpringForward.hour, beforeSpringForward.minute], [1, 59]);
      expect([afterSpringForward.hour, afterSpringForward.minute], [3, 0]);
      expect([beforeFallBack.hour, beforeFallBack.minute], [1, 59]);
      expect([afterFallBack.hour, afterFallBack.minute], [1, 0]);
    });

    test('applies European spring-forward and fall-back transitions', () {
      final beforeSpringForward = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 3, 31, 0, 59),
        'Europe/London',
      );
      final afterSpringForward = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 3, 31, 1),
        'Europe/London',
      );
      final beforeFallBack = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 10, 27, 0, 59),
        'Europe/Paris',
      );
      final afterFallBack = DailyEvent.convertUtcToTimezone(
        DateTime.utc(2024, 10, 27, 1),
        'Europe/Paris',
      );

      expect([beforeSpringForward.hour, beforeSpringForward.minute], [0, 59]);
      expect([afterSpringForward.hour, afterSpringForward.minute], [2, 0]);
      expect([beforeFallBack.hour, beforeFallBack.minute], [2, 59]);
      expect([afterFallBack.hour, afterFallBack.minute], [2, 0]);
    });
  });
}
