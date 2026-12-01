import 'package:calendar_frontend/EventDetailPage.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
        home: EventDetailPage(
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
    await tester.pumpAndSettle();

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
