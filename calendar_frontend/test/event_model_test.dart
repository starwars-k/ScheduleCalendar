import 'package:calendar_frontend/event_model.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
