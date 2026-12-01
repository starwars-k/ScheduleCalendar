import 'package:calendar_frontend/EventDetailPage.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _eventTypes = ['Task', 'Job', 'Class', 'Personal'];

Future<void> _openEventDetails(
  WidgetTester tester,
  DailyEvent event, {
  List<String> eventTypes = _eventTypes,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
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
                      onViewTimeline: () {},
                      allEventTypes: eventTypes,
                      onEventTypeChanged: (_) {},
                    ),
                  ),
                );
              },
              child: const Text('Open event details'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open event details'));
  await tester.pumpAndSettle();

  expect(tester.takeException(), isNull);
  expect(find.text('Event Details'), findsOneWidget);
  expect(find.text('Edit'), findsOneWidget);
  expect(find.text('Day/Time Log'), findsOneWidget);
  expect(
    find.byKey(const ValueKey('event-detail-view-timeline')),
    findsOneWidget,
  );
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

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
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
                        onViewTimeline: () => openedTimeline = true,
                        allEventTypes: const ['Personal'],
                        onEventTypeChanged: (_) {},
                      ),
                    ),
                  );
                },
                child: const Text('Open event details'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open event details'));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
    expect(
      find.text('Repeats Every 2 years on March, May, day 14'),
      findsOneWidget,
    );
    expect(find.text('Save Repeat Settings'), findsNothing);
    expect(find.text('Custom (Sun - Sat)'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('event-detail-view-timeline')));
    expect(openedTimeline, isTrue);
  });
}
