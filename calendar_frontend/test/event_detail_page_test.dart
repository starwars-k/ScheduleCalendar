import 'package:calendar_frontend/EventDetailPage.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _eventTypes = ['Task', 'Job', 'Class', 'Personal'];

Future<void> _openEventDetails(
  WidgetTester tester,
  DailyEvent event, {
  List<String> eventTypes = _eventTypes,
  bool isJapanese = false,
  AppThemePreset themePreset = AppThemePreset.white,
  VoidCallback? onViewTimeline,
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
                        onUpdate: () {},
                        onDelete: (_) {},
                        onEdit: (_) {},
                        onViewTimeline: onViewTimeline ?? () {},
                        allEventTypes: eventTypes,
                        onEventTypeChanged: (_) {},
                        isJapanese: isJapanese,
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
  expect(find.text(isJapanese ? '予定の詳細' : 'Event Details'), findsOneWidget);
  expect(find.text(isJapanese ? '編集' : 'Edit'), findsOneWidget);
  expect(find.text('Day/Time Log'), findsNothing);
  expect(find.text('日時ログ'), findsNothing);
  expect(
    find.byKey(const ValueKey('event-detail-view-timeline')),
    findsOneWidget,
  );
}

Future<void> _closeEventDetails(WidgetTester tester) async {
  Navigator.of(tester.element(find.byType(EventDetailPage))).pop();
  await tester.pumpAndSettle();
}

void main() {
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
}
