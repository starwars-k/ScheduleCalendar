import 'package:calendar_frontend/user_app_settings.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('UserAppSettings payroll defaults', () {
    test(
      'uses currency-specific defaults when loading missing payroll fields',
      () {
        final yenSettings = UserAppSettings.fromJson({'currency': 'JPY'});
        final dollarSettings = UserAppSettings.fromJson({'currency': 'USD'});

        expect(yenSettings.taxEnabled, isTrue);
        expect(yenSettings.taxRatePercent, 10.21);
        expect(yenSettings.payrollTargetAmount, 50000);
        expect(dollarSettings.taxRatePercent, 0);
        expect(dollarSettings.payrollTargetAmount, 1000);
      },
    );

    test(
      'updates untouched defaults when currency changes, preserving custom values',
      () {
        final switched = const UserAppSettings().copyWith(currency: 'JPY');
        final customized = const UserAppSettings(
          taxRatePercent: 4.5,
          payrollTargetAmount: 1200,
        ).copyWith(currency: 'JPY');

        expect(switched.taxRatePercent, 10.21);
        expect(switched.payrollTargetAmount, 50000);
        expect(customized.taxRatePercent, 4.5);
        expect(customized.payrollTargetAmount, 1200);
      },
    );

    test('preserves the selected payroll target period', () {
      final yearly = UserAppSettings.fromJson({
        'payrollTargetAmount': 5000,
        'payrollTargetPeriod': 'YEARLY',
      });

      expect(yearly.payrollTargetPeriod, 'YEARLY');
      expect(yearly.toJson()['payrollTargetPeriod'], 'YEARLY');
      expect(
        yearly.copyWith(payrollTargetPeriod: 'MONTHLY').payrollTargetPeriod,
        'MONTHLY',
      );
    });
  });
}
