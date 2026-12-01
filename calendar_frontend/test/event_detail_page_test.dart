import 'package:calendar_frontend/EventDetailPage.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/event_model.dart';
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
      home: Builder(
        builder: (context) {
          final mediaQuery = MediaQuery.of(context);
          const safeInsets = EdgeInsets.only(top: 44, bottom: 34);
          return MediaQuery(
            data: mediaQuery.copyWith(
              padding: safeInsets,
              viewPadding: safeInsets,
            ),
            child: Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () {
                    showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      useSafeArea: true,
                      backgroundColor: Colors.transparent,
                      constraints: const BoxConstraints(maxWidth: 640),
                      builder: (_) => FractionallySizedBox(
                        key: const ValueKey('event-detail-sheet'),
                        heightFactor: 0.9,
                        alignment: Alignment.bottomCenter,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 12),
                          child: ClipRRect(
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(16),
                            ),
                            child: EventDetailPage(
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
                        ),
                      ),
                    );
                  },
                  child: const Text('Open event details'),
                ),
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
  expect(find.text(isJapanese ? '予定の詳細' : 'Event Details'), findsOneWidget);
  expect(find.text(isJapanese ? '編集' : 'Edit'), findsOneWidget);
  expect(find.text(isJapanese ? '日時ログ' : 'Day/Time Log'), findsOneWidget);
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
    'centers the localized header below the safe area without overlapping content',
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
        final headerRect = tester.getRect(
          find.byKey(const ValueKey('event-detail-header')),
        );
        final sheetRect = tester.getRect(
          find.byKey(const ValueKey('event-detail-sheet')),
        );
        final titleFinder = find.byKey(
          const ValueKey('event-detail-header-title'),
        );
        final titleRect = tester.getRect(titleFinder);
        final contentRect = tester.getRect(
          find.text(isJapanese ? '日時ログ' : 'Day/Time Log'),
        );
        final title = tester.widget<Text>(titleFinder);

        expect(sheetRect.top, greaterThanOrEqualTo(44));
        expect(headerRect.top, greaterThanOrEqualTo(44));
        expect(
          (titleRect.center.dx - headerRect.center.dx).abs(),
          lessThanOrEqualTo(0.5),
        );
        expect(titleRect.bottom, lessThan(headerRect.bottom));
        expect(headerRect.bottom, lessThan(contentRect.top));
        expect(title.maxLines, 1);
        expect(title.overflow, TextOverflow.ellipsis);
        expect(tester.takeException(), isNull);

        await _closeEventDetails(tester);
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
