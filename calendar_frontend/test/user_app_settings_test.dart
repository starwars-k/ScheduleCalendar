import 'package:calendar_frontend/user_app_settings.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/main.dart';
import 'package:calendar_frontend/todo_model.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('new-user feature settings default to enabled', () {
    const settings = UserAppSettings();

    expect(settings.enableTodoList, isTrue);
    expect(settings.enablePayroll, isTrue);
    expect(settings.enableNotifications, isTrue);
    expect(settings.showBirthdayAge, isTrue);
  });

  test('missing feature flags in settings JSON default to enabled', () {
    final settings = UserAppSettings.fromJson(const {});

    expect(settings.enableTodoList, isTrue);
    expect(settings.enablePayroll, isTrue);
    expect(settings.enableNotifications, isTrue);
    expect(settings.showBirthdayAge, isTrue);
  });

  test('preserves explicit seasonal country selections', () {
    expect(
      UserAppSettings.fromJson({
        'seasonalEventCountries': ['JP', 'US'],
      }).seasonalEventCountries,
      ['JP', 'US'],
    );
    expect(
      UserAppSettings.fromJson({
        'seasonalEventCountries': [],
      }).seasonalEventCountries,
      isEmpty,
    );
    expect(
      UserAppSettings.fromJson(const {}).seasonalEventCountries,
      isNull,
    );
    expect(
      UserAppSettings.fromJson({
        'seasonalEventCountries': 'JP,US',
      }).seasonalEventCountries,
      ['JP', 'US'],
    );
  });

  test('round-trips multiple seasonal countries through JSON and cache', () async {
    SharedPreferences.setMockInitialValues({});
    final settings = UserAppSettings.fromJson({
      'seasonalEventCountries': ['JP', 'US'],
    });

    expect(settings.toJson()['seasonalEventCountries'], ['JP', 'US']);
    expect(settings.copyWith().seasonalEventCountries, ['JP', 'US']);
    expect(
      settings.copyWith(clearSeasonalEventCountries: true).seasonalEventCountries,
      isNull,
    );

    await settings.saveToCache();
    expect(
      (await UserAppSettings.loadFromCache()).seasonalEventCountries,
      ['JP', 'US'],
    );
  });

  test('resolveEffectivePayday rolls weekends back to Friday', () {
    expect(resolveEffectivePayday(2025, 12, 25), DateTime(2025, 12, 25));
    expect(resolveEffectivePayday(2025, 11, 15), DateTime(2025, 11, 14));
    expect(resolveEffectivePayday(2025, 11, 30), DateTime(2025, 11, 28));
    expect(resolveEffectivePayday(2026, 2, 31), DateTime(2026, 2, 27));
  });

  test('resolveEffectivePayday rolls back across month boundaries', () {
    expect(resolveEffectivePayday(2026, 2, 1), DateTime(2026, 1, 30));
    expect(resolveEffectivePayday(2022, 5, 1), DateTime(2022, 4, 29));
    expect(resolveEffectivePayday(2025, 3, 1), DateTime(2025, 2, 28));
  });

  test('resolvePayPeriodForPayday handles end-of-month cutoff', () {
    for (final cutoff in [null, 0]) {
      final period = resolvePayPeriodForPayday(
        payYear: 2026,
        payMonth: 1,
        paydayDay: 25,
        cutoffDay: cutoff,
      );
      expect(period.start, DateTime(2025, 12, 1));
      expect(period.end, DateTime(2025, 12, 31));
    }
  });

  test('resolvePayPeriodForPayday handles same-month payday', () {
    final period = resolvePayPeriodForPayday(
      payYear: 2025,
      payMonth: 12,
      paydayDay: 25,
      cutoffDay: 15,
    );
    expect(period.start, DateTime(2025, 11, 16));
    expect(period.end, DateTime(2025, 12, 15));
  });

  test('resolvePayPeriodForPayday handles next-month payday', () {
    final period = resolvePayPeriodForPayday(
      payYear: 2026,
      payMonth: 1,
      paydayDay: 5,
      cutoffDay: 20,
    );
    expect(period.start, DateTime(2025, 11, 21));
    expect(period.end, DateTime(2025, 12, 20));
  });

  test('no due date todo is identified and excluded by calendar helpers', () {
    final noDue = DailyEvent(
      title: 'Someday',
      description: '',
      startTime: null,
      endTime: DateTime(2026, 1, 1),
      eventType: 'Task',
      repeatType: 'None',
      isAllDay: true,
      isRepeating: false,
      isTodo: true,
    );

    expect(isNoDueDateTodoEvent(noDue), isTrue);
  });

  test('todo due-date section labels cover today, tomorrow, dates, and no due', () {
    final today = DateTime(2026, 12, 11);
    expect(
      todoDueDateSectionLabel(today, isJapanese: true, today: today),
      '今日が期限',
    );
    expect(
      todoDueDateSectionLabel(today, isJapanese: false, today: today),
      'Due Today',
    );
    expect(
      todoDueDateSectionLabel(today.add(const Duration(days: 1)),
          isJapanese: true, today: today),
      '明日が期限',
    );
    expect(
      todoDueDateSectionLabel(today.add(const Duration(days: 1)),
          isJapanese: false, today: today),
      'Due Tomorrow',
    );
    expect(
      todoDueDateSectionLabel(DateTime(2026, 12, 15),
          isJapanese: true, today: today),
      '12月15日期限',
    );
    expect(todoNoDueDateSectionLabel(isJapanese: true), '期限なし');
    expect(todoNoDueDateSectionLabel(isJapanese: false), 'No Due Date');
  });

  test('Todo setDue state reflects due-date presence', () {
    final withDue = TodoItem(
      title: 'Due',
      dueDate: DateTime(2026, 12, 15),
      setDue: true,
    );
    final withoutDue = TodoItem(
      title: 'No due',
      dueDate: DateTime(2026, 12, 15),
      setDue: false,
    );

    expect(withDue.setDue, isTrue);
    expect(withoutDue.setDue, isFalse);
    expect(withoutDue.toJson()['dueDate'], isNull);
    expect(
      TodoItem.fromJson({
        'title': 'Restored due',
        'dueDate': '2026-12-15',
        'setDue': true,
      }).setDue,
      isTrue,
    );
    expect(
      TodoItem.fromJson({
        'title': 'Restored without due',
        'dueDate': null,
        'setDue': false,
      }).setDue,
      isFalse,
    );
  });

  test('selected-day sorting puts all-day and todo events above timed events', () {
    final timed = DailyEvent(
      title: 'Timed',
      description: 'memo hidden',
      startTime: DateTime(2026, 1, 1, 8),
      endTime: DateTime(2026, 1, 1, 9),
      eventType: 'Task',
      repeatType: 'None',
      isAllDay: false,
      isRepeating: false,
      isTodo: false,
    );
    final todo = DailyEvent(
      title: 'Todo',
      description: 'todo memo',
      startTime: null,
      endTime: DateTime(2026, 1, 1, 12),
      eventType: 'Task',
      repeatType: 'None',
      isAllDay: true,
      isRepeating: false,
      isTodo: true,
    );
    final allDay = DailyEvent(
      title: 'All Day',
      description: 'all-day memo',
      startTime: DateTime(2026, 1, 1),
      endTime: DateTime(2026, 1, 2),
      eventType: 'Holiday',
      repeatType: 'None',
      isAllDay: true,
      isRepeating: false,
      isTodo: false,
    );

    final sorted = sortSelectedDayEvents([timed, todo, allDay]);

    expect(
      sorted.take(2).map((event) => event.title).toSet(),
      {'All Day', 'Todo'},
    );
    expect(sorted.last, same(timed));
  });

  test('event type visibility preferences persist per exact search type', () async {
    SharedPreferences.setMockInitialValues({
      calendarEventTypeVisibilityPreferenceKey('Holiday'): false,
      calendarEventTypeVisibilityPreferenceKey('Seasonal'): true,
    });
    final prefs = await SharedPreferences.getInstance();

    expect(
      prefs.getBool(calendarEventTypeVisibilityPreferenceKey('Holiday')),
      isFalse,
    );
    expect(
      prefs.getBool(calendarEventTypeVisibilityPreferenceKey('Seasonal')),
      isTrue,
    );
  });

  test('custom shift total pay overrides hourly rate times hours', () {
    expect(resolveShiftTotalPay(hourlyRate: 1200, durationHours: 5), 6000);
    expect(
      resolveShiftTotalPay(
        hourlyRate: 1200,
        durationHours: 5,
        customTotalPay: 7500,
      ),
      7500,
    );
    expect(
      resolveShiftTotalPay(
        hourlyRate: 1200,
        durationHours: 5,
        customTotalPay: -1,
      ),
      6000,
    );
  });
}
