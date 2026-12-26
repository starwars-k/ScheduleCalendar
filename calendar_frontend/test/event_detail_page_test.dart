import 'dart:convert';

import 'package:calendar_frontend/EventDetailPage.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/main.dart';
import 'package:calendar_frontend/seasonal_events_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _eventTypes = ['Task', 'Job', 'Class', 'Personal'];

Future<void> _openEventDetails(
  WidgetTester tester,
  DailyEvent event, {
  List<String> eventTypes = _eventTypes,
  bool isJapanese = false,
  AppThemePreset themePreset = AppThemePreset.white,
  VoidCallback? onViewTimeline,
  http.Client? httpClient,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildAppThemeData(themePreset),
      builder: (context, child) {
        final mediaQuery = MediaQuery.of(context);
        const safeInsets = EdgeInsets.only(top: 44, bottom: 34);
        return MediaQuery(
          data: mediaQuery.copyWith(
            padding: safeInsets,
            viewPadding: safeInsets,
          ),
          child: child!,
        );
      },
      home: Builder(
        builder: (context) {
          return Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () {
                  Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => EventDetailPage(
                        event: event,
                        authToken: 'token',
                        onUpdate: ([_]) {},
                        onDelete: (_) {},
                        onEdit: (_) async => false,
                        onViewTimeline: onViewTimeline ?? () {},
                        allEventTypes: eventTypes,
                        onEventTypeChanged: (_) {},
                        isJapanese: isJapanese,
                        httpClient: httpClient,
                      ),
                    ),
                  );
                },
                child: const Text('Open event details'),
              ),
            ),
          );
        },
      ),
    ),
  );
  await tester.tap(find.text('Open event details'));
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull);
  expect(find.byKey(const ValueKey('event-detail-sheet')), findsNothing);
  expect(
    find.text(
      event.eventType == 'Holiday' || event.eventType == 'Seasonal'
          ? '${isJapanese ? '祝日・行事' : 'Holidays & Seasonal'} ⭐'
          : (isJapanese ? '予定の詳細' : 'Event Details'),
    ),
    findsOneWidget,
  );
  expect(find.text(isJapanese ? '編集' : 'Edit'), findsOneWidget);
  expect(find.text('Day/Time Log'), findsNothing);
  expect(find.text('日時ログ'), findsNothing);
  expect(
    find.byKey(const ValueKey('event-detail-view-timeline')),
    event.isAllDay ? findsNothing : findsOneWidget,
  );
  expect(
    find.text(isJapanese ? 'タイムラインプレビュー' : 'Timeline Preview'),
    findsNothing,
  );
  expect(find.text('(±1h window)'), findsNothing);
  expect(find.text('(±1時間枠)'), findsNothing);
}

Future<void> _closeEventDetails(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(EventDetailPage))).pop();
  await tester.pumpAndSettle();
}

/// Builds a timed event on the given local date/time pair. Both start
/// and end timezones default to UTC so the display time stays identical
/// to the literal wall-clock time in the fixture.
DailyEvent _timedEvent({
  required DateTime start,
  required DateTime end,
  String title = 'Timeline test event',
}) {
  return DailyEvent(
    title: title,
    description: '',
    startTime: start,
    endTime: end,
    eventType: 'Personal',
    startTimezone: 'UTC',
    endTimezone: 'UTC',
    repeatType: 'None',
    isAllDay: false,
    isRepeating: false,
  );
}

void main() {
  testWidgets('8:30–9:30 timeline block aligns to exact hour midpoints', (
    tester,
  ) async {
    final event = _timedEvent(
      start: DateTime(2026, 6, 15, 8, 30),
      end: DateTime(2026, 6, 15, 9, 30),
    );

    await _openEventDetails(tester, event);

    final blockRect = tester.getRect(
      find
          .ancestor(
            of: find.text('08:30 – 09:30'),
            matching: find.byType(Container),
          )
          .first,
    );
    final timelineRect = tester.getRect(
      find.byKey(const ValueKey('event-detail-view-timeline')),
    );
    final line8Rect = tester.getRect(find.text('08:00'));
    final line9Rect = tester.getRect(find.text('09:00'));

    expect(timelineRect.width, greaterThan(0));
    expect(blockRect.top, greaterThan(line8Rect.top));
    expect(blockRect.top, lessThan(line9Rect.top));
    expect(blockRect.bottom, greaterThan(line9Rect.top));
  });
  testWidgets(
    'renders regular, Birthday, Holiday, Job, custom, and legacy events through Navigator',
    (tester) async {
      final events = <(DailyEvent, List<String>)>[
        (
          DailyEvent(
            title: 'Regular event',
            description: '',
            startTime: DateTime.utc(2026, 3, 14, 9),
            endTime: DateTime.utc(2026, 3, 14, 10),
            eventType: 'Personal',
            startTimezone: 'Asia/Tokyo',
            endTimezone: 'Asia/Tokyo',
            repeatType: 'None',
            isAllDay: false,
            isRepeating: false,
          ),
          _eventTypes,
        ),
        (
          DailyEvent(
            title: 'Birthday',
            description: '',
            startTime: DateTime.utc(2026, 3, 14),
            endTime: DateTime.utc(2026, 3, 14),
            eventType: 'Birthday',
            repeatType: 'Yearly',
            isAllDay: true,
            isRepeating: true,
          ),
          _eventTypes,
        ),
        (
          DailyEvent(
            title: 'Holiday',
            description: '',
            startTime: DateTime.utc(2026, 3, 14),
            endTime: DateTime.utc(2026, 3, 14),
            eventType: 'Holiday',
            repeatType: 'None',
            isAllDay: true,
            isRepeating: false,
          ),
          _eventTypes,
        ),
        (
          DailyEvent(
            title: 'Job shift',
            description: 'Cafe',
            startTime: DateTime.utc(2026, 3, 14, 9),
            endTime: DateTime.utc(2026, 3, 14, 17),
            eventType: 'Job',
            repeatType: 'None',
            isAllDay: false,
            isRepeating: false,
            breakMinutes: 30,
            deductionAmount: 12.5,
            allowanceType: 'MEAL',
            allowanceAmount: 8,
            shiftSalary: 420.5,
          ),
          _eventTypes,
        ),
        (
          DailyEvent(
            title: 'Custom repeat',
            description: '',
            startTime: DateTime.utc(2026, 3, 14, 9),
            endTime: DateTime.utc(2026, 3, 14, 10),
            eventType: 'Personal',
            repeatType: 'CUSTOM',
            repeatDays: 'SUN,MON,WED',
            customRepeatFrequency: 'WEEKLY',
            customRepeatInterval: 2,
            isAllDay: false,
            isRepeating: true,
          ),
          _eventTypes,
        ),
        (
          DailyEvent.fromJson({
            'title': 'Legacy event',
            'startTime': '2026-03-14T09:00:00Z',
            'endTime': '2026-03-14T10:00:00Z',
            'eventType': '',
            'timezone': null,
            'startTimezone': null,
            'endTimezone': 'Unknown/Timezone',
            'repeatType': 'LegacyRepeat',
            'repeatDays': 'SUN,invalid',
            'isRepeating': true,
          }),
          const [],
        ),
      ];

      for (final (event, eventTypes) in events) {
        await _openEventDetails(tester, event, eventTypes: eventTypes);
        await _closeEventDetails(tester);
      }
    },
  );

  testWidgets(
    'centers the localized header within safe area without Day/Time Log label',
    (tester) async {
      final event = DailyEvent(
        title: 'Header layout',
        description: '',
        startTime: DateTime.utc(2026, 3, 14, 9),
        endTime: DateTime.utc(2026, 3, 14, 10),
        eventType: 'Personal',
        repeatType: 'None',
        isAllDay: false,
        isRepeating: false,
      );
      final variants = [
        (false, AppThemePreset.white),
        (false, AppThemePreset.black),
        (true, AppThemePreset.white),
        (true, AppThemePreset.black),
      ];

      for (final (isJapanese, themePreset) in variants) {
        await _openEventDetails(
          tester,
          event,
          isJapanese: isJapanese,
          themePreset: themePreset,
        );
        final appRect = tester.getRect(find.byType(MaterialApp));
        final pageRect = tester.getRect(find.byType(EventDetailPage));
        final headerRect = tester.getRect(
          find.byKey(const ValueKey('event-detail-header')),
        );
        final titleFinder = find.byKey(
          const ValueKey('event-detail-header-title'),
        );
        final titleRect = tester.getRect(titleFinder);
        final title = tester.widget<Text>(titleFinder);

        expect(pageRect, appRect);
        expect(headerRect.top, 0);
        expect(titleRect.top, greaterThanOrEqualTo(44));
        expect(
          (titleRect.center.dx - headerRect.center.dx).abs(),
          lessThanOrEqualTo(0.5),
        );
        expect(titleRect.bottom, lessThan(headerRect.bottom));
        expect(title.maxLines, 1);
        expect(title.overflow, TextOverflow.ellipsis);
        expect(tester.takeException(), isNull);

        await tester.tap(find.byIcon(CupertinoIcons.chevron_left));
        await tester.pumpAndSettle();
        expect(find.byType(EventDetailPage), findsNothing);
        expect(find.text('Open event details'), findsOneWidget);
      }
    },
  );

  testWidgets('shows custom repeat details without repeat editing controls', (
    tester,
  ) async {
    var openedTimeline = false;
    final event = DailyEvent(
      title: 'Custom event',
      description: '',
      startTime: DateTime.utc(2026, 3, 14, 9),
      endTime: DateTime.utc(2026, 3, 14, 10),
      eventType: 'Personal',
      repeatType: 'CUSTOM',
      customRepeatFrequency: 'YEARLY',
      customRepeatInterval: 2,
      customRepeatMonths: '3,5',
      isAllDay: false,
      isRepeating: true,
    );

    await _openEventDetails(
      tester,
      event,
      eventTypes: const ['Personal'],
      onViewTimeline: () => openedTimeline = true,
    );

    expect(tester.takeException(), isNull);
    expect(
      find.text('Repeats Every 2 years on March, May, day 14'),
      findsOneWidget,
    );
    expect(find.text('Save Repeat Settings'), findsNothing);
    expect(find.text('Custom (Sun - Sat)'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('event-detail-view-timeline')));
    expect(openedTimeline, isTrue);
    await _closeEventDetails(tester);
  });

  testWidgets('timeline preview renders the event window expanded by ±1 hour', (
    tester,
  ) async {
    // 09:30 → 12:15 on a fixed past date (never "now", so no red line).
    final event = _timedEvent(
      start: DateTime(2026, 6, 15, 9, 30),
      end: DateTime(2026, 6, 15, 12, 15),
    );

    await _openEventDetails(tester, event);

    expect(tester.takeException(), isNull);
    // Window is 08:00–13:00; grid lines exist for interior hours only.
    expect(find.text('09:00'), findsOneWidget);
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('11:00'), findsOneWidget);
    expect(find.text('12:00'), findsOneWidget);
    // Boundary hours are not drawn (first slot's label is the window top).
    expect(find.text('08:00'), findsNothing);
    expect(find.text('13:00'), findsNothing);
    // No labels outside the window.
    expect(find.text('07:00'), findsNothing);
    expect(find.text('14:00'), findsNothing);
    expect(find.text('Timeline test event'), findsOneWidget);
    expect(find.text('09:30 – 12:15'), findsOneWidget);
    expect(find.text('(±1h window)'), findsNothing);
    await _closeEventDetails(tester);
  });

  testWidgets(
    'timeline preview clamps the midnight-crossing window to the start day',
    (tester) async {
      // 23:30 → 01:00 next day: window 22:30–02:00 clamps to 23:00–02:00.
      final event = _timedEvent(
        start: DateTime(2026, 6, 15, 23, 30),
        end: DateTime(2026, 6, 16, 1, 0),
      );

      await _openEventDetails(tester, event);

      expect(tester.takeException(), isNull);
      // Window clamps to 22:00–24:00, so the single interior grid line is
      // 23:00 and nothing past midnight exists.
      expect(find.text('01:00'), findsNothing);
      expect(find.text('02:00'), findsNothing);
      expect(find.text('23:00'), findsOneWidget);
      expect(find.text('22:00'), findsNothing);
      // The clamped event block still shows the full start→end range.
      expect(find.text('23:30 – 01:00'), findsOneWidget);
      await _closeEventDetails(tester);
    },
  );

  testWidgets('timeline preview clamps an early-morning window to 00:00 and '
      'single-hours zero-duration events', (tester) async {
    // 00:45 → 02:10: window −0:55–03:10 clamps to 00:00–03:00.
    final early = _timedEvent(
      start: DateTime(2026, 6, 15, 0, 45),
      end: DateTime(2026, 6, 15, 2, 10),
    );

    await _openEventDetails(tester, early);
    expect(tester.takeException(), isNull);
    expect(find.text('01:00'), findsOneWidget);
    expect(find.text('02:00'), findsOneWidget);
    // 00:00 is the window top: its grid line is intentionally omitted.
    expect(find.text('00:00'), findsNothing);
    expect(find.text('03:00'), findsNothing);
    await _closeEventDetails(tester);

    // Zero-duration timed event (start == end) renders the start hour.
    final instant = _timedEvent(
      start: DateTime(2026, 6, 15, 15),
      end: DateTime(2026, 6, 15, 15),
    );
    await _openEventDetails(tester, instant);
    expect(tester.takeException(), isNull);
    // A 1-hour window has no interior grid lines, so no hour labels and
    // the (zero-length) event block still present.
    expect(find.text('15:00'), findsNothing);
    expect(find.text('14:00'), findsNothing);
    expect(find.text('16:00'), findsNothing);
    expect(find.text('15:00 – 15:00'), findsOneWidget);
    await _closeEventDetails(tester);
  });

  testWidgets('timeline preview is hidden for all-day events', (tester) async {
    final event = DailyEvent(
      title: 'Anniversary',
      description: '',
      startTime: DateTime.utc(2026, 6, 15),
      endTime: DateTime.utc(2026, 6, 15),
      eventType: 'Personal',
      repeatType: 'Yearly',
      isAllDay: true,
      isRepeating: true,
    );

    await _openEventDetails(tester, event);

    expect(tester.takeException(), isNull);
    expect(
      find.byKey(const ValueKey('event-detail-view-timeline')),
      findsNothing,
    );
    expect(find.text('All-day event'), findsNothing);
    expect(find.text('09:00 – 17:00'), findsNothing);
    await _closeEventDetails(tester);
  });

  testWidgets('tapping the timeline preview card invokes onViewTimeline', (
    tester,
  ) async {
    var calls = 0;
    final event = _timedEvent(
      start: DateTime(2026, 6, 15, 14),
      end: DateTime(2026, 6, 15, 15, 30),
    );

    await _openEventDetails(tester, event, onViewTimeline: () => calls++);

    // Any point of the card (e.g. the preview title) opens the timeline.
    await tester.tap(find.byKey(const ValueKey('event-detail-view-timeline')));
    await tester.pumpAndSettle();
    expect(calls, 1);
    expect(tester.takeException(), isNull);
    await _closeEventDetails(tester);
  });

  testWidgets('timeline preview renders without overflow across all themes and '
      'localizations', (tester) async {
    final event = _timedEvent(
      start: DateTime(2026, 6, 15, 9, 30),
      end: DateTime(2026, 6, 15, 12, 15),
    );
    for (final preset in AppThemePreset.values) {
      for (final isJa in const [false, true]) {
        await _openEventDetails(
          tester,
          event,
          themePreset: preset,
          isJapanese: isJa,
        );
        expect(tester.takeException(), isNull);
        expect(
          find.text(isJa ? 'タイムラインプレビュー' : 'Timeline Preview'),
          findsNothing,
        );
        expect(find.text('09:30 – 12:15'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('event-detail-view-timeline')),
          findsOneWidget,
        );
        await _closeEventDetails(tester);
      }
    }
  });

  testWidgets('Unlinked paid Job details are read-only without salary input', (tester) async {
    final event = DailyEvent(
      title: 'Job shift',
      description: 'Cafe',
      startTime: DateTime.utc(2026, 3, 14, 9),
      endTime: DateTime.utc(2026, 3, 14, 17),
      eventType: 'Job',
      repeatType: 'None',
      isAllDay: false,
      isRepeating: false,
      breakMinutes: 30,
      allowanceType: 'MEAL',
      allowanceAmount: 8,
      shiftSalary: 420.5,
    );

    await _openEventDetails(tester, event);
    await tester.scrollUntilVisible(find.text('Job Summary'), 300);

    expect(find.text('Job Summary'), findsOneWidget);
    expect(find.text('Workplace'), findsOneWidget);
    expect(find.text('Salary'), findsNothing);
    expect(find.text('Break Time'), findsOneWidget);
    expect(find.text('Transportation & Allowances'), findsOneWidget);
    expect(find.text('Estimated Earnings for the Day'), findsOneWidget);
    expect(find.text('Shift Payroll'), findsNothing);
    expect(find.text('Save Shift Payroll'), findsNothing);
    expect(
      find.byKey(const ValueKey('event-detail-shift-salary')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('event-detail-paid-job-switch')),
      findsNothing,
    );
    expect(find.text('Paid Job'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await _closeEventDetails(tester);
  });

  testWidgets('Japanese Holiday and Seasonal event types are locked', (
    tester,
  ) async {
    for (final (eventType, label) in [('Holiday', '祝日'), ('Seasonal', '行事')]) {
      final event = DailyEvent(
        title: '$eventType event',
        description: '',
        startTime: DateTime.utc(2026, 3, 14),
        endTime: DateTime.utc(2026, 3, 14),
        eventType: eventType,
        repeatType: 'None',
        isAllDay: true,
        isRepeating: false,
      );
      await _openEventDetails(
        tester,
        event,
        isJapanese: true,
        eventTypes: const ['Task', 'Holiday', 'Seasonal'],
      );
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('event-detail-event-type')),
        300,
      );

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('event-detail-event-type')),
          matching: find.textContaining(label),
        ),
        findsOneWidget,
      );
      final typeSelector = tester.widget<InkWell>(
        find.byKey(const ValueKey('event-detail-event-type')),
      );
      expect(typeSelector.onTap, isNull);
      await _closeEventDetails(tester);
    }
  });

  testWidgets('Seasonal event memo states its country scope', (tester) async {
    await tester.runAsync(() => SeasonalEventsService.load());
    final events = SeasonalEventsService.generate(
      year: 2026,
      language: 'ja',
      timezone: 'Asia/Tokyo',
      selectedCountries: const ['JP'],
    );
    final halloween = events.singleWhere((event) => event.title == 'ハロウィン');
    final setsubun = events.singleWhere((event) => event.title == '節分');
    expect(halloween.description, '共通の行事');
    expect(setsubun.description, '日本の行事');

    await _openEventDetails(tester, setsubun, isJapanese: true);
    expect(find.text('日本の行事'), findsWidgets);
    expect(
      find.byKey(const ValueKey('event-detail-view-timeline')),
      findsNothing,
    );
    await _closeEventDetails(tester);
  });

  testWidgets('paid job is read-only on the detail page and uses calendar color', (
    tester,
  ) async {
    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response('', 200);
    });
    final event = DailyEvent(
      id: 27,
      title: 'Unpaid shift',
      description: 'Cafe',
      startTime: DateTime.utc(2026, 3, 14, 9),
      endTime: DateTime.utc(2026, 3, 14, 17),
      eventType: 'Job',
      repeatType: 'None',
      isAllDay: false,
      isRepeating: false,
      isPaidJob: false,
      shiftSalary: 420.5,
    );

    await _openEventDetails(tester, event, httpClient: client);
    await tester.scrollUntilVisible(find.text('Job Summary'), 300);

    expect(
      find.byKey(const ValueKey('event-detail-paid-job-switch')),
      findsNothing,
    );
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('event-detail-paid-job-status')),
        matching: find.text('Unpaid Job'),
      ),
      findsOneWidget,
    );
    final badge = tester.widget<Container>(
      find.byKey(const ValueKey('event-detail-paid-job-status')),
    );
    expect(
      (badge.decoration as BoxDecoration).color,
      resolveEventTypeColor('Job', Colors.black).withValues(alpha: 0.2),
    );

    expect(find.byKey(const ValueKey('event-detail-shift-salary')), findsNothing);
    expect(find.text('Workplace'), findsNothing);
    expect(find.text('Break Time'), findsNothing);
    expect(find.text('Salary'), findsNothing);
    expect(find.text('Estimated Earnings for the Day'), findsNothing);
    expect(find.text('Transportation & Allowances'), findsNothing);
    expect(requests, isEmpty);
    expect(tester.takeException(), isNull);

    await _closeEventDetails(tester);
    client.close();
  });


  test(
    'loads and generates localized definitions from the seasonal asset',
    () async {
      await SeasonalEventsService.load();

      expect(SeasonalEventsService.isLoaded, isTrue);
      final events = SeasonalEventsService.generate(
        year: 2026,
        language: 'ja',
        timezone: 'Asia/Tokyo',
        selectedCountries: const ['JP'],
      );
      expect(events.map((event) => event.title), contains('ハロウィン'));
      expect(events.map((event) => event.title), contains('七夕'));
      expect(events.every((event) => event.eventType == 'Seasonal'), isTrue);
      final mothersDay = events
          .singleWhere((event) => event.title == '母の日')
          .displayEffectiveTime;
      expect(mothersDay.year, 2026);
      expect(mothersDay.month, 5);
      expect(mothersDay.day, 10);
    },
  );

  testWidgets('linked Job summary includes workplace and estimated pay', (
    tester,
  ) async {
    final client = MockClient((request) async {
      expect(request.url.path, '/api/jobs');
      return http.Response(
        jsonEncode([
          {
            'id': 42,
            'title': 'Cafe',
            'place': 'Uptown',
            'salaryType': 'HOURLY',
            'salaryAmount': 20,
            'transportType': 'PER_SHIFT',
            'transportAmount': 5,
          },
        ]),
        200,
      );
    });
    final event = DailyEvent(
      title: 'Cafe shift',
      description: 'Uptown',
      startTime: DateTime.utc(2026, 3, 14, 9),
      endTime: DateTime.utc(2026, 3, 14, 17),
      eventType: 'Job',
      repeatType: 'None',
      isAllDay: false,
      isRepeating: false,
      jobId: 42,
      breakMinutes: 30,
      allowanceType: 'MEAL',
      allowanceAmount: 8,
    );

    await _openEventDetails(tester, event, httpClient: client);
    await tester.scrollUntilVisible(find.text('Job Summary'), 300);

    expect(find.text('Cafe • Uptown'), findsOneWidget);
    expect(find.text('Hourly • \$20.00 / hr'), findsOneWidget);
    expect(find.text('Transport \$5.00 • Allowance \$8.00'), findsOneWidget);
    expect(find.text('\$163.00'), findsOneWidget);
    expect(find.byType(CupertinoTextField), findsNothing);
    expect(tester.takeException(), isNull);

    await _closeEventDetails(tester);
    client.close();
  });

  testWidgets('linked Job summary uses the custom total pay override', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      ShiftPayOverrideStore.prefsKey: jsonEncode({'7': 250.0}),
    });
    final client = MockClient((request) async {
      return http.Response(
        jsonEncode([
          {
            'id': 42,
            'title': 'Cafe',
            'place': 'Uptown',
            'salaryType': 'HOURLY',
            'salaryAmount': 20,
          },
        ]),
        200,
      );
    });
    final event = DailyEvent(
      id: 7,
      title: 'Cafe shift',
      description: 'Uptown',
      startTime: DateTime.utc(2026, 3, 14, 9),
      endTime: DateTime.utc(2026, 3, 14, 17),
      eventType: 'Job',
      repeatType: 'None',
      isAllDay: false,
      isRepeating: false,
      jobId: 42,
    );

    await _openEventDetails(tester, event, httpClient: client);
    await tester.scrollUntilVisible(find.text('Job Summary'), 300);

    expect(find.text('\$250.00'), findsOneWidget);
    expect(find.text('\$160.00'), findsNothing);

    await _closeEventDetails(tester);
    client.close();
  });

  testWidgets('selecting a notification appends and sorts another slot', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final requests = <http.Request>[];
    final client = MockClient((request) async {
      requests.add(request);
      return http.Response('', 200);
    });
    final event = DailyEvent(
      id: 17,
      title: 'Reminders',
      description: '',
      startTime: DateTime.utc(2026, 6, 15, 14),
      endTime: DateTime.utc(2026, 6, 15, 15),
      eventType: 'Personal',
      repeatType: 'None',
      isAllDay: false,
      isRepeating: false,
      isNotificationEnabled: true,
      notificationTimes: [15],
    );

    await _openEventDetails(tester, event, httpClient: client);
    await tester.drag(find.byType(ListView).first, const Offset(0, -400));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add Notification'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('5 min before'));
    await tester.pumpAndSettle();

    expect(requests, hasLength(1));
    final firstPayload =
        jsonDecode(requests.single.body) as Map<String, dynamic>;
    expect(firstPayload['notificationTimes'], [5, 15]);
    expect(firstPayload['notificationMinutesBefore'], 5);
    expect(
      tester.getRect(find.text('5 min before')).top,
      lessThan(tester.getRect(find.text('15 min before')).top),
    );
    expect(find.text('Add Notification'), findsOneWidget);

    await tester.tap(find.text('Add Notification'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Custom...'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(CupertinoTextField), '42');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();

    expect(requests, hasLength(2));
    final secondPayload =
        jsonDecode(requests.last.body) as Map<String, dynamic>;
    expect(secondPayload['notificationTimes'], [5, 15, 42]);
    expect(
      tester.getRect(find.text('15 min before')).top,
      lessThan(tester.getRect(find.text('42 min before')).top),
    );
    expect(find.text('Add Notification'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await _closeEventDetails(tester);
    client.close();
  });
}
