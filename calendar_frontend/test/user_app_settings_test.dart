import 'package:calendar_frontend/initialSetupPage.dart';
import 'package:flutter_test/flutter_test.dart';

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
  });
}
