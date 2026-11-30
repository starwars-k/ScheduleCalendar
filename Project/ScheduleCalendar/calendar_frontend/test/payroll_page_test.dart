import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/payroll_page.dart';
import 'package:flutter_test/flutter_test.dart';

DailyEvent _event({
  String eventType = 'Job',
  bool isAllDay = false,
  bool isTodo = false,
  int breakMinutes = 0,
  double deductionAmount = 0,
  String allowanceType = 'NONE',
  double allowanceAmount = 0,
  int? jobId,
  double? shiftSalary,
  DateTime? startTime,
  DateTime? endTime,
}) {
  return DailyEvent(
    title: 'Shift',
    description: '',
    startTime: startTime ?? DateTime.utc(2026, 11, 29, 9),
    endTime: endTime ?? DateTime.utc(2026, 11, 29, 17, 30),
    eventType: eventType,
    repeatType: 'None',
    isAllDay: isAllDay,
    isRepeating: false,
    isTodo: isTodo,
    breakMinutes: breakMinutes,
    deductionAmount: deductionAmount,
    allowanceType: allowanceType,
    allowanceAmount: allowanceAmount,
    jobId: jobId,
    shiftSalary: shiftSalary,
  );
}

void main() {
  test('calculates elapsed hours for a timed Job shift', () {
    expect(calculateWorkShiftHours(_event()), 8.5);
    expect(calculateWorkShiftHours(_event(breakMinutes: 30)), 8);
    expect(calculateWorkShiftHours(_event(breakMinutes: 600)), 0);
  });

  test('ignores all-day, todo, non-Job, and reversed shifts', () {
    expect(calculateWorkShiftHours(_event(isAllDay: true)), 0);
    expect(calculateWorkShiftHours(_event(isTodo: true)), 0);
    expect(calculateWorkShiftHours(_event(eventType: 'Personal')), 0);
    expect(
      calculateWorkShiftHours(
        _event(
          startTime: DateTime.utc(2026, 11, 29, 18),
          endTime: DateTime.utc(2026, 11, 29, 9),
        ),
      ),
      0,
    );
  });

  test('counts worked hours only for shifts with positive calculated pay', () {
    expect(calculatePaidWorkShiftHours(_event()), 0);
    expect(calculatePaidWorkShiftHours(_event(shiftSalary: 0)), 0);
    expect(calculatePaidWorkShiftHours(_event(shiftSalary: 120)), 8.5);
    expect(
      calculatePaidWorkShiftHours(_event(jobId: 7), linkedJobSalaryAmount: 0),
      0,
    );
    expect(
      calculatePaidWorkShiftHours(_event(jobId: 7), linkedJobSalaryAmount: 20),
      8.5,
    );
  });

  test('calculates withholding tax and take-home after fixed deductions', () {
    expect(
      calculatePayrollTaxAmount(
        grossPay: 1000,
        deductions: 100,
        taxRatePercent: 10,
        taxEnabled: true,
      ),
      90,
    );
    expect(
      calculatePayrollTakeHomePay(
        grossPay: 1000,
        deductions: 100,
        taxRatePercent: 10,
        taxEnabled: true,
      ),
      810,
    );
    expect(
      calculatePayrollTakeHomePay(
        grossPay: 1000,
        deductions: 100,
        taxRatePercent: 10,
        taxEnabled: false,
      ),
      900,
    );
    expect(
      calculatePayrollTakeHomePay(
        grossPay: 50,
        deductions: 100,
        taxRatePercent: 10,
        taxEnabled: true,
      ),
      0,
    );
  });

  test('applies shift allowance types and deductions', () {
    final shift = _event(
      allowanceType: 'MEAL',
      allowanceAmount: 8,
      deductionAmount: 12.5,
    );
    expect(calculateShiftAllowance(shift), 8);
    expect(calculateShiftDeduction(shift), 12.5);
    expect(
      calculateShiftAllowance(
        _event(allowanceType: 'NONE', allowanceAmount: 20),
      ),
      0,
    );
  });
}
