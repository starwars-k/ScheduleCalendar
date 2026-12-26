import 'dart:convert';
import 'dart:math' as math;

import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/user_app_settings.dart';
import 'package:calendar_frontend/job_setting_page.dart';
import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/input_limits.dart';
import 'package:calendar_frontend/inline_calendar_date_picker.dart';
import 'package:calendar_frontend/trial_mode_service.dart';
import 'package:calendar_frontend/backend_availability_service.dart';
import 'package:calendar_frontend/widgets/payroll_tutorial_overlay.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calendar_frontend/main.dart' as app;

class _PullDownRefresh extends StatefulWidget {
  final Widget child;
  final Future<void> Function() onRefresh;

  const _PullDownRefresh({required this.child, required this.onRefresh});

  @override
  State<_PullDownRefresh> createState() => _PullDownRefreshState();
}

class _PullDownRefreshState extends State<_PullDownRefresh> {
  bool _isRefreshing = false;

  void _handleNotification(ScrollNotification notification) {
    if (notification is! ScrollUpdateNotification ||
        notification.metrics.axis != Axis.vertical ||
        _isRefreshing ||
        notification.metrics.pixels > -56) {
      return;
    }
    _isRefreshing = true;
    app.globalLoading.value = true;
    () async {
      try {
        await widget.onRefresh();
      } finally {
        app.globalLoading.value = false;
        if (mounted) {
          setState(() => _isRefreshing = false);
        } else {
          _isRefreshing = false;
        }
      }
    }();
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (notification) {
        _handleNotification(notification);
        return false;
      },
      child: widget.child,
    );
  }
}

double calculateWorkShiftHours(DailyEvent event) {
  if (event.eventType != 'Job' ||
      event.isTodo ||
      event.isAllDay ||
      event.startTime == null) {
    return 0;
  }

  final start = event.startTime!;
  final end = event.endTime;
  final startUtc = DateTime.utc(
    start.year,
    start.month,
    start.day,
    start.hour,
    start.minute,
    start.second,
  );
  final endUtc = DateTime.utc(
    end.year,
    end.month,
    end.day,
    end.hour,
    end.minute,
    end.second,
  );
  final duration = endUtc.difference(startUtc);
  if (duration.isNegative || duration == Duration.zero) return 0;
  final breakMinutes = event.breakMinutes.clamp(0, duration.inMinutes);
  return (duration.inMinutes - breakMinutes) / 60;
}

double calculatePaidWorkShiftHours(
  DailyEvent event, {
  double? linkedJobSalaryAmount,
}) {
  if (!event.isPaidJob) return 0;
  final salaryAmount =
      event.shiftSalary ??
      (event.jobId == null ? 0 : linkedJobSalaryAmount ?? 0);
  if (!salaryAmount.isFinite || salaryAmount <= 0) return 0;
  return calculateWorkShiftHours(event);
}

double calculateShiftAllowance(DailyEvent event) =>
    event.allowanceType == 'NONE' ? 0 : event.allowanceAmount;

double calculateShiftDeduction(DailyEvent event) => event.deductionAmount;

double calculatePayrollTaxAmount({
  required double grossPay,
  required double deductions,
  required double taxRatePercent,
  required bool taxEnabled,
}) {
  if (!taxEnabled) return 0;
  return math.max(0, grossPay - deductions) * taxRatePercent / 100;
}

double calculatePayrollTakeHomePay({
  required double grossPay,
  required double deductions,
  required double taxRatePercent,
  required bool taxEnabled,
}) {
  final tax = calculatePayrollTaxAmount(
    grossPay: grossPay,
    deductions: deductions,
    taxRatePercent: taxRatePercent,
    taxEnabled: taxEnabled,
  );
  return math.max(0, grossPay - deductions - tax);
}

class PayrollPage extends StatefulWidget {
  final List<DailyEvent> events;
  final String currency;
  final bool isJapanese;
  final String backendBaseUrl;
  final String authToken;
  final Future<void> Function(int year) onYearChanged;

  const PayrollPage({
    super.key,
    required this.events,
    required this.currency,
    required this.isJapanese,
    required this.backendBaseUrl,
    required this.authToken,
    required this.onYearChanged,
  });

  @override
  State<PayrollPage> createState() => PayrollPageState();
}

class PayrollPageState extends State<PayrollPage> {
  final GlobalKey _gearKey = GlobalKey();
  final GlobalKey _summaryKey = GlobalKey();
  AppThemePalette get _palette => AppThemePalette.of(context);
  Color get _appleRed => _palette.accent;
  Color get _appleGroupedBg => _palette.groupedBackground;
  Color get _appleHairline => _palette.hairline;
  Color get _appleSecondaryLabel => _palette.secondaryText;

  Map<String, double> _manualEarnedOverrides = {};
  DateTime _month = DateTime.now();
  String _periodType = 'monthly';
  bool _withTax = false;
  bool _taxEnabled = true;
  double _taxRatePercent = 0;
  double _fixedMonthlyDeduction = 0;
  double _payrollTargetAmount = 1000;
  double _monthlyPayrollTarget = 1000;
  double _yearlyPayrollTarget = 12000;
  List<PayrollJob> _jobs = [];
  bool _isLoadingJobs = true;
  String? _jobsError;
  List<PayrollBonus> _bonuses = [];
  bool _isLoadingBonuses = true;
  String? _bonusesError;
  bool _isLoadingSettings = true;

  bool get _isInitialLoading =>
      _isLoadingJobs || _isLoadingBonuses || _isLoadingSettings;
  bool get _isJapanese => widget.isJapanese;
  bool get _isYen => widget.currency == 'JPY';
  String get _currencySymbol => _isYen ? '¥' : '\$';

  String _normalizePeriodType(String? raw) {
    final period = raw?.trim().toLowerCase();
    if (period == 'yearly') return 'yearly';
    return 'monthly';
  }

  Widget _buildHelpTooltip(String message) {
    return Tooltip(
      message: message,
      triggerMode: TooltipTriggerMode.tap,
      preferBelow: false,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Padding(
        padding: const EdgeInsets.only(left: 4),
        child: Icon(
          CupertinoIcons.question_circle,
          size: 15,
          color: _appleSecondaryLabel,
        ),
      ),
    );
  }

  Future<void> _openJobSettings() async {
    if (PayrollTutorialController.instance.isActive &&
        PayrollTutorialController.instance.step == 1) {
      PayrollTutorialController.instance.advance(2);
    }
    await Navigator.of(context).push(
      CupertinoPageRoute<void>(
        builder: (_) => JobSettingPage(
          backendBaseUrl: widget.backendBaseUrl,
          authToken: widget.authToken,
          currency: widget.currency,
          isJapanese: widget.isJapanese,
        ),
      ),
    );
    if (!mounted) return;
    await Future.wait([_loadJobs(), _loadBonuses(), _loadPayrollSettings()]);
    if (PayrollTutorialController.instance.isActive &&
        PayrollTutorialController.instance.step == 3) {
      PayrollTutorialController.instance.advance(4);
    }
  }

  Future<void> _loadPayrollSettings() async {
    if (mounted) {
      setState(() {
        _isLoadingSettings = true;
      });
    }
    if (TrialModeService().isTrialMode) {
      final settings = TrialModeService().appSettings;
      if (!mounted) return;
      setState(() {
        _taxEnabled = settings.taxEnabled;
        _taxRatePercent = settings.taxRatePercent;
        _fixedMonthlyDeduction = settings.fixedMonthlyDeduction;
        _monthlyPayrollTarget = settings.monthlyPayrollTarget;
        _yearlyPayrollTarget = settings.yearlyPayrollTarget;
        _payrollTargetAmount = settings.monthlyPayrollTarget;
        _periodType = _normalizePeriodType(settings.payrollTargetPeriod);
        _isLoadingSettings = false;
      });
      return;
    }
    try {
      final response = await getPayrollResourceWithRetry(
        Uri.parse('${widget.backendBaseUrl}/api/user/settings'),
        headers: {
          'Authorization': 'Bearer ${widget.authToken}',
          'Accept-Language': _isJapanese ? 'ja' : 'en',
        },
      );
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      final settings = UserAppSettings.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
      await settings.saveToCache();
      if (!mounted) return;
      setState(() {
        _taxEnabled = settings.taxEnabled;
        _taxRatePercent = settings.taxRatePercent;
        _fixedMonthlyDeduction = settings.fixedMonthlyDeduction;
        _monthlyPayrollTarget = settings.monthlyPayrollTarget;
        _yearlyPayrollTarget = settings.yearlyPayrollTarget;
        _payrollTargetAmount = settings.monthlyPayrollTarget;
        _periodType = _normalizePeriodType(settings.payrollTargetPeriod);
        _isLoadingSettings = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _isLoadingSettings = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isJapanese
                ? '給与設定を読み込めませんでした: $error'
                : 'Could not load payroll settings: $error',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    PayrollTutorialController.instance.addListener(_onTutorialChanged);
    _payrollTargetAmount = _isYen ? 50000 : 1000;
    _monthlyPayrollTarget = _payrollTargetAmount;
    _yearlyPayrollTarget = _payrollTargetAmount * 12;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _showPayrollTutorialIfNeeded();
    });
    _loadManualEarnedOverrides();
    _loadJobs();
    _loadBonuses();
    _loadPayrollSettings();
  }

  Future<void> _showPayrollTutorialIfNeeded() async {
    if (!mounted) return;
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || prefs.getBool('payroll_tutorial_completed') == true) return;
    if (TrialModeService().isTrialMode) return;
    PayrollTutorialController.instance.start(enteredFromGuide: false);
  }

  Future<void> _refreshPayrollData() async {
    await Future.wait([
      _loadPayrollSettings(),
      _loadJobs(),
      _loadBonuses(),
      _loadManualEarnedOverrides(),
    ]);
    if (mounted) await widget.onYearChanged(_month.year);
  }

  @override
  void didUpdateWidget(covariant PayrollPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.currency != widget.currency ||
        oldWidget.isJapanese != widget.isJapanese) {
      _loadJobs();
      _loadBonuses();
      _loadPayrollSettings();
    }
  }

  @override
  void dispose() {
    PayrollTutorialController.instance.removeListener(_onTutorialChanged);
    super.dispose();
  }

  void _onTutorialChanged() {
    if (mounted) setState(() {});
  }

  Map<String, String> get _authHeaders => {
    'Authorization': 'Bearer ${widget.authToken}',
    'Content-Type': 'application/json',
    'Accept-Language': _isJapanese ? 'ja' : 'en',
  };

  String _formatRateInput(double rate) => rate.toStringAsFixed(_isYen ? 0 : 2);

  Future<void> _loadJobs() async {
    if (mounted) {
      setState(() {
        _isLoadingJobs = true;
        _jobsError = null;
      });
    }
    if (TrialModeService().isTrialMode) {
      if (!mounted) return;
      setState(() {
        _jobs = List<PayrollJob>.from(TrialModeService().jobs);
        _isLoadingJobs = false;
      });
      return;
    }
    try {
      final response = await getPayrollResourceWithRetry(
        Uri.parse('${widget.backendBaseUrl}/api/jobs'),
        headers: _authHeaders,
      );
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      final payload = jsonDecode(response.body) as List<dynamic>;
      final jobs = payload
          .map((item) => PayrollJob.fromJson(item as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
        _isLoadingJobs = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingJobs = false;
        _jobsError = _isJapanese
            ? '勤務先を読み込めませんでした: $error'
            : 'Could not load jobs: $error';
      });
    }
  }

  Future<void> _loadBonuses() async {
    if (mounted) {
      setState(() {
        _isLoadingBonuses = true;
        _bonusesError = null;
      });
    }
    if (TrialModeService().isTrialMode) {
      if (!mounted) return;
      setState(() {
        _bonuses = List<PayrollBonus>.from(TrialModeService().bonuses);
        _isLoadingBonuses = false;
      });
      return;
    }
    try {
      final response = await getPayrollResourceWithRetry(
        Uri.parse('${widget.backendBaseUrl}/api/bonuses'),
        headers: _authHeaders,
      );
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      final payload = jsonDecode(response.body) as List<dynamic>;
      final bonuses = payload
          .map((item) => PayrollBonus.fromJson(item as Map<String, dynamic>))
          .toList();
      if (!mounted) return;
      setState(() {
        _bonuses = bonuses;
        _isLoadingBonuses = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoadingBonuses = false;
        _bonusesError = _isJapanese
            ? 'ボーナス給与を読み込めませんでした: $error'
            : 'Could not load bonus pay: $error';
      });
    }
  }

  String _formatMoney(double amount) {
    return NumberFormat.currency(
      locale: _isJapanese ? 'ja_JP' : 'en_US',
      name: widget.currency,
      symbol: _currencySymbol,
      decimalDigits: _isYen ? 0 : 2,
    ).format(amount);
  }

  String _formatDate(DateTime date) => _isJapanese
      ? DateFormat('M月d日 (E)', 'ja').format(date)
      : DateFormat('EEE, MMM d').format(date);

  String _formatTime(DateTime date) => DateFormat('HH:mm').format(date);

  Future<void> _changeMonth(int offset) async {
    final nextMonth = switch (_periodType) {
      'yearly' => _dateInMonth(_month.year + offset, _month.month, _month.day),
      _ => _dateInMonth(_month.year, _month.month + offset, _month.day),
    };
    final yearChanged = nextMonth.year != _month.year;
    setState(() => _month = nextMonth);
    if (yearChanged) await widget.onYearChanged(nextMonth.year);
  }

  DateTime _dateInMonth(int year, int month, int day) {
    final lastDay = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, math.min(day, lastDay));
  }

  Future<void> resetToToday() async {
    final today = DateTime.now();
    final yearChanged = today.year != _month.year;
    setState(() => _month = today);
    if (yearChanged) await widget.onYearChanged(today.year);
  }

  String get _periodTitle => switch (_periodType) {
    'yearly' => _isJapanese ? '${_month.year}年' : '${_month.year}',
    _ =>
      _isJapanese
          ? DateFormat('yyyy年M月', 'ja').format(_month)
          : DateFormat('MMM yyyy').format(_month),
  };

  List<DailyEvent> _shiftsForMonth({int? jobId}) {
    return widget.events.where((event) {
        if (calculateWorkShiftHours(event) <= 0) return false;
        final start = event.displayStartTime;
        return start != null &&
            start.year == _month.year &&
            start.month == _month.month &&
            event.jobId == jobId;
      }).toList()
      ..sort((a, b) => a.displayStartTime!.compareTo(b.displayStartTime!));
  }

  List<DailyEvent> _shiftsForYear({int? jobId}) {
    return widget.events.where((event) {
      if (calculateWorkShiftHours(event) <= 0) return false;
      final start = event.displayStartTime;
      return start != null && start.year == _month.year && event.jobId == jobId;
    }).toList();
  }

  List<DailyEvent> _shiftsForPeriod({int? jobId}) => switch (_periodType) {
    'yearly' => _shiftsForYear(jobId: jobId),
    _ => _shiftsForMonth(jobId: jobId),
  };

  List<DailyEvent> _allShiftsForPeriod() {
    final all = widget.events.where((event) {
      if (calculateWorkShiftHours(event) <= 0) return false;
      final start = event.displayStartTime;
      if (start == null) return false;
      return switch (_periodType) {
        'yearly' => start.year == _month.year,
        _ => start.year == _month.year && start.month == _month.month,
      };
    }).toList();
    all.sort((a, b) => a.displayStartTime!.compareTo(b.displayStartTime!));
    return all;
  }

  int _workedDays(List<DailyEvent> shifts) => shifts
      .map((event) {
        final date = event.displayStartTime!;
        return '${date.year}-${date.month}-${date.day}';
      })
      .toSet()
      .length;

  double? _linkedJobSalaryAmount(int? jobId) {
    if (jobId == null) return null;
    for (final job in _jobs) {
      if (job.id == jobId) return job.salaryAmount;
    }
    return null;
  }

  double _hours(List<DailyEvent> shifts) => shifts.fold(
    0.0,
    (total, event) =>
        total +
        calculatePaidWorkShiftHours(
          event,
          linkedJobSalaryAmount: _linkedJobSalaryAmount(event.jobId),
        ),
  );

  List<DailyEvent> _rateBasedShifts(Iterable<DailyEvent> shifts) => shifts
      .where((event) => event.shiftSalary == null)
      .toList();

  double _shiftSalaryOverrides(Iterable<DailyEvent> shifts) => shifts.fold(
    0.0,
    (total, event) =>
        total + (event.isPaidJob ? (event.shiftSalary ?? 0) : 0),
  );

  double _jobMonthlyPay(PayrollJob job) {
    final shifts = _shiftsForMonth(jobId: job.id);
    final rateBasedShifts = _rateBasedShifts(shifts);
    final rateBasedPay = switch (job.salaryType) {
      'YEARLY' => job.salaryAmount / 12,
      'MONTHLY' => job.salaryAmount,
      'DAILY' => job.salaryAmount * _workedDays(rateBasedShifts),
      _ => job.salaryAmount * _hours(rateBasedShifts),
    };
    return rateBasedPay + _shiftSalaryOverrides(shifts);
  }

  double _jobPayForPeriod(PayrollJob job) {
    final shifts = _shiftsForPeriod(jobId: job.id);
    final rateBasedShifts = _rateBasedShifts(shifts);
    final rateBasedPay = switch (_periodType) {
      'yearly' => switch (job.salaryType) {
        'YEARLY' => job.salaryAmount,
        'MONTHLY' => job.salaryAmount * 12,
        'DAILY' => job.salaryAmount * _workedDays(rateBasedShifts),
        _ => job.salaryAmount * _hours(rateBasedShifts),
      },
      _ => _jobMonthlyPay(job) - _shiftSalaryOverrides(shifts),
    };
    return rateBasedPay + _shiftSalaryOverrides(shifts);
  }

  bool _isLeapYear(int year) =>
      year % 4 == 0 && (year % 100 != 0 || year % 400 == 0);

  double _jobTransportPay(PayrollJob job, List<DailyEvent> shifts) {
    return switch (job.transportType) {
      'PER_SHIFT' => job.transportAmount * shifts.length,
      'MONTHLY' => switch (_periodType) {
        'yearly' => job.transportAmount * 12,
        _ => job.transportAmount,
      },
      _ => 0,
    };
  }

  double get _unlinkedPayForPeriod => _shiftsForPeriod().fold(
    0.0,
    (total, event) => total + (event.isPaidJob ? (event.shiftSalary ?? 0) : 0),
  );

  double get _basePayForPeriod =>
      _jobs.fold(0.0, (total, job) => total + _jobPayForPeriod(job)) +
      _unlinkedPayForPeriod;

  double get _transportPayForPeriod => _jobs.fold(
    0.0,
    (total, job) =>
        total + _jobTransportPay(job, _shiftsForPeriod(jobId: job.id)),
  );

  double _allowancesForShifts(Iterable<DailyEvent> shifts) => shifts.fold(
    0.0,
    (total, event) => total + calculateShiftAllowance(event),
  );

  double _deductionsForShifts(Iterable<DailyEvent> shifts) => shifts.fold(
    0.0,
    (total, event) => total + calculateShiftDeduction(event),
  );

  double get _shiftAllowancesForPeriod =>
      _allowancesForShifts(_allShiftsForPeriod());

  double get _shiftDeductionsForPeriod =>
      _deductionsForShifts(_allShiftsForPeriod());

  List<PayrollBonus> get _bonusesForPeriod => _bonuses.where((bonus) {
    return switch (_periodType) {
      'yearly' => bonus.bonusDate.year == _month.year,
      _ =>
        bonus.bonusDate.year == _month.year &&
            bonus.bonusDate.month == _month.month,
    };
  }).toList();

  double get _bonusPayForPeriod =>
      _bonusesForPeriod.fold(0.0, (total, bonus) => total + bonus.amount);

  double _bonusPayForJob(PayrollJob job, {bool earned = false}) {
    final now = DateTime.now();
    return _bonusesForPeriod
        .where(
          (bonus) =>
              bonus.jobId == job.id &&
              (!earned ||
                  !DateTime(
                    bonus.bonusDate.year,
                    bonus.bonusDate.month,
                    bonus.bonusDate.day,
                  ).isAfter(now)),
        )
        .fold(0.0, (total, bonus) => total + bonus.amount);
  }

  double get _grossPayForPeriod =>
      _basePayForPeriod +
      _transportPayForPeriod +
      _shiftAllowancesForPeriod +
      _bonusPayForPeriod;

  double _jobGrossForPeriod(PayrollJob job) =>
      _jobPayForPeriod(job) +
      _jobTransportPay(job, _shiftsForPeriod(jobId: job.id)) +
      _allowancesForShifts(
        _allShiftsForPeriod().where((event) => event.jobId == job.id),
      ) +
      _bonusPayForJob(job);

  double get _fixedDeductionForPeriod => switch (_periodType) {
    'yearly' => _fixedMonthlyDeduction * 12,
    _ => _fixedMonthlyDeduction,
  };

  double get _deductionsForPeriod =>
      _fixedDeductionForPeriod + _shiftDeductionsForPeriod;

  double _taxByJob({
    required double gross,
    required double fixedDeduction,
    required Map<int, double> grossByJob,
    required Map<int, double> shiftDeductionsByJob,
    required double unlinkedShiftDeductions,
  }) {
    if (!_taxEnabled || gross <= 0) return 0;
    final totalLinkedGross = grossByJob.values.fold(0.0, (a, b) => a + b);
    final unlinkedGross = math.max(0, gross - totalLinkedGross).toDouble();
    var tax = 0.0;
    for (final job in _jobs) {
      final jobGross = grossByJob[job.id] ?? 0;
      if (jobGross <= 0) continue;
      final allocatedFixedDeduction = fixedDeduction * jobGross / gross;
      tax += calculatePayrollTaxAmount(
        grossPay: jobGross,
        deductions:
            (shiftDeductionsByJob[job.id] ?? 0) + allocatedFixedDeduction,
        taxRatePercent: job.taxRatePercent ?? _taxRatePercent,
        taxEnabled: true,
      );
    }
    if (unlinkedGross > 0) {
      tax += calculatePayrollTaxAmount(
        grossPay: unlinkedGross,
        deductions:
            unlinkedShiftDeductions + fixedDeduction * unlinkedGross / gross,
        taxRatePercent: _taxRatePercent,
        taxEnabled: true,
      );
    }
    return tax;
  }

  Map<int, double> _shiftDeductionsByJob(Iterable<DailyEvent> shifts) {
    final result = <int, double>{};
    for (final shift in shifts) {
      final jobId = shift.jobId;
      if (jobId != null && _findJob(jobId) != null) {
        result.update(
          jobId,
          (amount) => amount + calculateShiftDeduction(shift),
          ifAbsent: () => calculateShiftDeduction(shift),
        );
      }
    }
    return result;
  }

  double get _unlinkedShiftDeductions => _allShiftsForPeriod()
      .where((shift) => shift.jobId == null || _findJob(shift.jobId) == null)
      .fold(0.0, (total, shift) => total + calculateShiftDeduction(shift));

  double get _taxForPeriod => _taxByJob(
    gross: _grossPayForPeriod,
    fixedDeduction: _fixedDeductionForPeriod,
    grossByJob: {for (final job in _jobs) job.id: _jobGrossForPeriod(job)},
    shiftDeductionsByJob: _shiftDeductionsByJob(_allShiftsForPeriod()),
    unlinkedShiftDeductions: _unlinkedShiftDeductions,
  );

  double get _netPayForPeriod =>
      math.max(0, _grossPayForPeriod - _deductionsForPeriod).toDouble() -
      _taxForPeriod;

  double get _displayPayForPeriod =>
      _withTax ? _netPayForPeriod : _grossPayForPeriod;

  double get _targetForPeriod => switch (_periodType) {
    'yearly' => _yearlyPayrollTarget,
    _ => _monthlyPayrollTarget,
  };

  double get _earnedFractionForPeriod {
    final now = DateTime.now();
    if (_periodType == 'monthly') {
      if (_month.year < now.year ||
          (_month.year == now.year && _month.month < now.month)) {
        return 1;
      }
      if (_month.year > now.year ||
          (_month.year == now.year && _month.month > now.month)) {
        return 0;
      }
      return now.day / DateTime(_month.year, _month.month + 1, 0).day;
    }
    if (_month.year < now.year) return 1;
    if (_month.year > now.year) return 0;
    final dayOfYear = now.difference(DateTime(now.year)).inDays + 1;
    return dayOfYear / (_isLeapYear(now.year) ? 366 : 365);
  }

  List<DailyEvent> _pastShiftsForPeriod({int? jobId}) {
    final now = DateTime.now();
    return _shiftsForPeriod(
      jobId: jobId,
    ).where((event) => !event.displayStartTime!.isAfter(now)).toList();
  }

  List<DailyEvent> _pastAllShiftsForPeriod() {
    final now = DateTime.now();
    return _allShiftsForPeriod()
        .where((event) => !event.displayStartTime!.isAfter(now))
        .toList();
  }

  double _earnedJobPay(PayrollJob job) {
    if (job.salaryType == 'MONTHLY' || job.salaryType == 'YEARLY') {
      final shifts = _shiftsForPeriod(jobId: job.id);
      return (_jobPayForPeriod(job) - _shiftSalaryOverrides(shifts)) *
              _earnedFractionForPeriod +
          _shiftSalaryOverrides(_pastShiftsForPeriod(jobId: job.id));
    }
    final shifts = _pastShiftsForPeriod(jobId: job.id);
    final rateBasedShifts = _rateBasedShifts(shifts);
    final rateBasedPay = switch (job.salaryType) {
      'DAILY' => job.salaryAmount * _workedDays(rateBasedShifts),
      _ => job.salaryAmount * _hours(rateBasedShifts),
    };
    return rateBasedPay + _shiftSalaryOverrides(shifts);
  }

  double _earnedTransportPay(PayrollJob job) {
    final shifts = _pastShiftsForPeriod(jobId: job.id);
    if (job.transportType == 'MONTHLY') {
      return _jobTransportPay(job, _shiftsForPeriod(jobId: job.id)) *
          _earnedFractionForPeriod;
    }
    return _jobTransportPay(job, shifts);
  }

  double get _earnedToDateGross {
    final jobPay = _jobs.fold(
      0.0,
      (total, job) => total + _earnedJobPay(job) + _earnedTransportPay(job),
    );
    final unlinkedShifts = _pastShiftsForPeriod();
    final unlinkedPay = unlinkedShifts.fold(
      0.0,
      (total, event) =>
          total + (event.isPaidJob ? (event.shiftSalary ?? 0) : 0),
    );
    final earnedShifts = _pastAllShiftsForPeriod();
    final allowancePay = _allowancesForShifts(earnedShifts);
    final bonusPay = _bonuses
        .where((bonus) {
          final date = DateTime(
            bonus.bonusDate.year,
            bonus.bonusDate.month,
            bonus.bonusDate.day,
          );
          return !date.isAfter(DateTime.now()) &&
              switch (_periodType) {
                'yearly' => bonus.bonusDate.year == _month.year,
                _ =>
                  bonus.bonusDate.year == _month.year &&
                      bonus.bonusDate.month == _month.month,
              };
        })
        .fold(0.0, (total, bonus) => total + bonus.amount);
    return jobPay + unlinkedPay + allowancePay + bonusPay;
  }

  double get _earnedToDateDeduction =>
      _fixedDeductionForPeriod * _earnedFractionForPeriod +
      _deductionsForShifts(_pastAllShiftsForPeriod());

  double get _earnedToDatePay {
    if (!_withTax) return _earnedToDateGross;
    final shifts = _pastAllShiftsForPeriod();
    final grossByJob = {
      for (final job in _jobs)
        job.id:
            _earnedJobPay(job) +
            _earnedTransportPay(job) +
            _allowancesForShifts(
              shifts.where((shift) => shift.jobId == job.id),
            ) +
            _bonusPayForJob(job, earned: true),
    };
    final gross = _earnedToDateGross;
    final earnedFixedDeduction =
        _fixedDeductionForPeriod * _earnedFractionForPeriod;
    final tax = _taxByJob(
      gross: gross,
      fixedDeduction: earnedFixedDeduction,
      grossByJob: grossByJob,
      shiftDeductionsByJob: _shiftDeductionsByJob(shifts),
      unlinkedShiftDeductions: shifts
          .where(
            (shift) => shift.jobId == null || _findJob(shift.jobId) == null,
          )
          .fold(0.0, (total, shift) => total + calculateShiftDeduction(shift)),
    );
    return math.max(0, gross - _earnedToDateDeduction).toDouble() - tax;
  }

  String _earnedOverrideKey(int jobId) {
    final periodKey = _periodType == 'yearly'
        ? '${_month.year}'
        : '${_month.year}_${_month.month}';
    return 'payroll_earned_${_periodType}_${periodKey}_job_$jobId';
  }

  Future<void> _loadManualEarnedOverrides() async {
    final prefs = await SharedPreferences.getInstance();
    final loaded = <String, double>{};
    for (final key in prefs.getKeys()) {
      if (key.startsWith('payroll_earned_')) {
        final value = prefs.getDouble(key);
        if (value != null && value.isFinite) {
          loaded[key] = value;
        }
      }
    }
    if (!mounted) return;
    setState(() => _manualEarnedOverrides = loaded);
  }

  Future<void> _saveManualEarnedOverride(int jobId, double? amount) async {
    final prefs = await SharedPreferences.getInstance();
    final key = _earnedOverrideKey(jobId);
    if (amount == null) {
      await prefs.remove(key);
      if (!mounted) return;
      setState(() => _manualEarnedOverrides.remove(key));
    } else {
      await prefs.setDouble(key, amount);
      if (!mounted) return;
      setState(() => _manualEarnedOverrides[key] = amount);
    }
  }

  double _autoJobEarnedDisplayed(PayrollJob job) {
    return _tablePay(
      _earnedJobPay(job) +
          _earnedTransportPay(job) +
          _allowancesForShifts(_pastShiftsForPeriod(jobId: job.id)) -
          _deductionsForShifts(_pastShiftsForPeriod(jobId: job.id)) +
          _bonusPayForJob(job, earned: true),
      earned: true,
    );
  }

  double _displayedJobEarned(PayrollJob job) {
    return _manualEarnedOverrides[_earnedOverrideKey(job.id)] ??
        _autoJobEarnedDisplayed(job);
  }

  double get _totalDisplayedEarnedPay {
    if (_manualEarnedOverrides.isEmpty) return _earnedToDatePay;
    final autoJobsSum = _jobs.fold(
      0.0,
      (total, job) => total + _autoJobEarnedDisplayed(job),
    );
    final currentJobsSum = _jobs.fold(
      0.0,
      (total, job) => total + _displayedJobEarned(job),
    );
    return math.max(0.0, _earnedToDatePay - autoJobsSum + currentJobsSum);
  }

  PayrollJob? _findJob(int? id) {
    if (id == null) return null;
    for (final job in _jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  Future<void> _showBonusForm({PayrollBonus? bonus}) async {
    final titleController = TextEditingController(
      text: bonus?.title ?? (_isJapanese ? 'ボーナス給与' : 'Bonus'),
    );
    final amountController = TextEditingController(
      text: bonus == null ? '' : bonus.amount.toStringAsFixed(_isYen ? 0 : 2),
    );
    final memoController = TextEditingController(text: bonus?.memo ?? '');
    var bonusDate = bonus?.bonusDate ?? DateTime.now();
    var bonusDatePickerExpanded = false;
    int? selectedJobId = bonus?.jobId;
    var isSaving = false;
    String? errorText;

    final didSave = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final viewInsets = MediaQuery.viewInsetsOf(context);
          final linkedJob = _findJob(selectedJobId);
          final dateLabel = _isJapanese
              ? DateFormat('yyyy年M月d日', 'ja').format(bonusDate)
              : DateFormat('MMM d, yyyy').format(bonusDate);
          final jobLabel = linkedJob == null
              ? (_isJapanese ? 'なし' : 'None')
              : '${linkedJob.title}${linkedJob.place.isEmpty ? '' : ' • ${linkedJob.place}'}';
          return AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.only(bottom: viewInsets.bottom),
            child: SafeArea(
              top: false,
              child: Material(
                color: _palette.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.9,
                  ),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 36,
                            height: 5,
                            decoration: BoxDecoration(
                              color: _appleHairline,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: isSaving
                                  ? null
                                  : () => Navigator.pop(sheetContext, false),
                              child: Text(_isJapanese ? 'キャンセル' : 'Cancel'),
                            ),
                            Expanded(
                              child: Text(
                                bonus == null
                                    ? (_isJapanese
                                          ? 'ボーナス給与を追加'
                                          : 'Add Bonus Pay')
                                    : (_isJapanese
                                          ? 'ボーナス給与を編集'
                                          : 'Edit Bonus Pay'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            CupertinoButton(
                              padding: EdgeInsets.zero,
                              onPressed: isSaving
                                  ? null
                                  : () async {
                                      final amount = double.tryParse(
                                        amountController.text.trim(),
                                      );
                                      if (amount == null ||
                                          !amount.isFinite ||
                                          amount < 0 ||
                                          !isWithinInputLimit(
                                            titleController.text,
                                            bonusTitleMaxLength,
                                          ) ||
                                          !isWithinInputLimit(
                                            memoController.text,
                                            bonusNotesMaxLength,
                                          )) {
                                        setSheetState(() {
                                          errorText = _isJapanese
                                              ? '有効な支給額を入力してください'
                                              : 'Enter a valid bonus amount';
                                        });
                                        return;
                                      }
                                      setSheetState(() {
                                        isSaving = true;
                                        errorText = null;
                                      });
                                      if (TrialModeService().isTrialMode) {
                                        final resolvedTitle =
                                            sanitizeInputText(titleController.text).isEmpty
                                                ? (_isJapanese ? 'ボーナス給与' : 'Bonus')
                                                : sanitizeInputText(titleController.text);
                                        final trialBonus = PayrollBonus(
                                          id: bonus?.id ?? 0,
                                          title: resolvedTitle,
                                          jobId: selectedJobId,
                                          amount: amount,
                                          bonusDate: bonusDate,
                                          memo: sanitizeInputText(memoController.text),
                                        );
                                        if (bonus == null) {
                                          TrialModeService().addBonus(trialBonus);
                                        } else {
                                          TrialModeService().updateBonus(trialBonus);
                                        }
                                        if (sheetContext.mounted) {
                                          Navigator.pop(sheetContext, true);
                                        }
                                        return;
                                      }
                                      try {
                                        final payload = jsonEncode({
                                          'title':
                                              sanitizeInputText(
                                                titleController.text,
                                              ).isEmpty
                                              ? (_isJapanese
                                                    ? 'ボーナス給与'
                                                    : 'Bonus')
                                              : sanitizeInputText(
                                                  titleController.text,
                                                ),
                                          'jobId': selectedJobId,
                                          'amount': amount,
                                          'bonusDate': bonusDate
                                              .toIso8601String()
                                              .split('T')
                                              .first,
                                          'memo': sanitizeInputText(
                                            memoController.text,
                                          ),
                                        });
                                        final response = bonus == null
                                            ? await BackendHttpClient.post(
                                                Uri.parse(
                                                  '${widget.backendBaseUrl}/api/bonuses',
                                                ),
                                                headers: _authHeaders,
                                                body: payload,
                                              )
                                            : await BackendHttpClient.put(
                                                Uri.parse(
                                                  '${widget.backendBaseUrl}/api/bonuses/${bonus.id}',
                                                ),
                                                headers: _authHeaders,
                                                body: payload,
                                              );
                                        if (response.statusCode != 200 &&
                                            response.statusCode != 201) {
                                          throw Exception(
                                            'HTTP ${response.statusCode}: ${response.body}',
                                          );
                                        }
                                        if (sheetContext.mounted) {
                                          Navigator.pop(sheetContext, true);
                                        }
                                      } catch (error) {
                                        setSheetState(() {
                                          isSaving = false;
                                          errorText = _isJapanese
                                              ? 'ボーナス給与を保存できませんでした: $error'
                                              : 'Could not save bonus pay: $error';
                                        });
                                      }
                                    },
                              child: isSaving
                                  ? const CupertinoActivityIndicator()
                                  : Text(
                                      _isJapanese ? '保存' : 'Save',
                                      style: TextStyle(
                                        color: _appleRed,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildFormField(
                          controller: titleController,
                          label: _isJapanese ? 'タイトル' : 'Title',
                          placeholder: _isJapanese ? 'ボーナス給与' : 'Bonus',
                          maxLength: bonusTitleMaxLength,
                        ),
                        const SizedBox(height: 12),
                        _buildFormField(
                          controller: amountController,
                          label: _isJapanese ? '支給額' : 'Amount',
                          placeholder: _isYen ? '0' : '0.00',
                          prefix: _currencySymbol,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              _isYen
                                  ? RegExp(r'^\d*')
                                  : RegExp(r'^\d*\.?\d{0,2}'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        _buildSelectorRow(
                          label: _isJapanese ? '支給日' : 'Bonus Date',
                          value: dateLabel,
                          onTap: () => setSheetState(
                            () => bonusDatePickerExpanded =
                                !bonusDatePickerExpanded,
                          ),
                        ),
                        InlineCalendarDatePicker(
                          selectedDate: bonusDate,
                          isJapanese: _isJapanese,
                          expanded: bonusDatePickerExpanded,
                          onDateChanged: (date) =>
                              setSheetState(() => bonusDate = date),
                        ),
                        const SizedBox(height: 12),
                        _buildSelectorRow(
                          label: _isJapanese ? '勤務先 (任意)' : 'Job (Optional)',
                          value: jobLabel,
                          onTap: () async {
                            final selected = await showCupertinoModalPopup<String>(
                              context: context,
                              builder: (context) => CupertinoActionSheet(
                                title: Text(
                                  _isJapanese ? '勤務先を選択' : 'Select Job',
                                ),
                                actions: [
                                  CupertinoActionSheetAction(
                                    onPressed: () =>
                                        Navigator.pop(context, 'none'),
                                    child: Text(_isJapanese ? 'なし' : 'No Job'),
                                  ),
                                  for (final item in _jobs)
                                    CupertinoActionSheetAction(
                                      onPressed: () => Navigator.pop(
                                        context,
                                        item.id.toString(),
                                      ),
                                      child: Text(
                                        '${item.title}${item.place.isEmpty ? '' : ' • ${item.place}'}',
                                      ),
                                    ),
                                ],
                                cancelButton: CupertinoActionSheetAction(
                                  onPressed: () => Navigator.pop(context),
                                  child: Text(_isJapanese ? 'キャンセル' : 'Cancel'),
                                ),
                              ),
                            );
                            if (selected != null) {
                              setSheetState(() {
                                selectedJobId = selected == 'none'
                                    ? null
                                    : int.parse(selected);
                              });
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildFormField(
                          controller: memoController,
                          label: _isJapanese ? 'メモ' : 'Notes',
                          placeholder: _isJapanese ? 'メモを追加' : 'Add notes',
                          maxLines: 3,
                          maxLength: bonusNotesMaxLength,
                        ),
                        if (errorText != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            errorText!,
                            style: TextStyle(color: _appleRed, fontSize: 13),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
    titleController.dispose();
    amountController.dispose();
    memoController.dispose();
    if (didSave == true) await _loadBonuses();
  }

  Future<void> _deleteBonus(PayrollBonus bonus) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(_isJapanese ? 'ボーナス給与を削除' : 'Delete Bonus Pay'),
        content: Text(
          _isJapanese ? '「${bonus.title}」を削除しますか？' : 'Delete “${bonus.title}”?',
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_isJapanese ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(_isJapanese ? '削除' : 'Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (TrialModeService().isTrialMode) {
      TrialModeService().deleteBonus(bonus.id);
      await _loadBonuses();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isJapanese ? 'ボーナス給与を削除しました' : 'Bonus pay deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
      return;
    }
    try {
      final response = await BackendHttpClient.delete(
        Uri.parse('${widget.backendBaseUrl}/api/bonuses/${bonus.id}'),
        headers: _authHeaders,
      );
      if (response.statusCode != 204) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      await _loadBonuses();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isJapanese ? 'ボーナス給与を削除しました' : 'Bonus pay deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isJapanese
                ? '削除できませんでした: $error'
                : 'Could not delete bonus pay: $error',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Widget _buildFormField({
    required TextEditingController controller,
    required String label,
    required String placeholder,
    String? prefix,
    TextInputType? keyboardType,
    List<TextInputFormatter>? inputFormatters,
    int maxLines = 1,
    int? maxLength,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: _appleSecondaryLabel,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: _appleGroupedBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              if (prefix != null) ...[
                Text(prefix, style: TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: CupertinoTextField(
                  controller: controller,
                  placeholder: placeholder,
                  style: const TextStyle(fontSize: 16),
                  keyboardType: keyboardType,
                  inputFormatters: [
                    const SafeTextInputFormatter(),
                    if (maxLength != null) CodePointLengthFormatter(maxLength),
                    ...?inputFormatters,
                  ],
                  maxLines: maxLines,
                  maxLength: maxLength,
                  maxLengthEnforcement: maxLength == null
                      ? null
                      : MaxLengthEnforcement.enforced,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: BoxDecoration(),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSelectorRow({
    required String label,
    required String value,
    required VoidCallback onTap,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: _appleSecondaryLabel,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          color: _appleGroupedBg,
          borderRadius: BorderRadius.circular(10),
          onPressed: onTap,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(color: _palette.text, fontSize: 16),
                ),
              ),
              Icon(
                CupertinoIcons.chevron_up_chevron_down,
                color: _appleSecondaryLabel,
                size: 16,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _editJobEarned(PayrollJob job) async {
    final controller = TextEditingController(
      text: _formatRateInput(_displayedJobEarned(job)),
    );
    final hasOverride = _manualEarnedOverrides.containsKey(
      _earnedOverrideKey(job.id),
    );
    final action = await showCupertinoDialog<String>(
      context: context,
      builder: (dialogContext) => CupertinoAlertDialog(
        title: Text(
          _isJapanese ? '${job.title} の給料実績' : '${job.title} Earned Pay',
        ),
        content: Padding(
          padding: const EdgeInsets.only(top: 14),
          child: CupertinoTextField(
            controller: controller,
            autofocus: true,
            style: TextStyle(fontSize: 16, color: _palette.text),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            prefix: Padding(
              padding: const EdgeInsets.only(left: 10),
              child: Text(_currencySymbol),
            ),
          ),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(dialogContext, 'cancel'),
            child: Text(_isJapanese ? 'キャンセル' : 'Cancel'),
          ),
          if (hasOverride)
            CupertinoDialogAction(
              isDestructiveAction: true,
              onPressed: () => Navigator.pop(dialogContext, 'reset'),
              child: Text(_isJapanese ? '自動計算に戻す' : 'Reset'),
            ),
          CupertinoDialogAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(dialogContext, 'save'),
            child: Text(_isJapanese ? '保存' : 'Save'),
          ),
        ],
      ),
    );
    final rawText = controller.text.trim();
    controller.dispose();
    if (action == 'reset') {
      await _saveManualEarnedOverride(job.id, null);
      return;
    }
    if (action != 'save') return;
    final parsed = double.tryParse(rawText);
    if (parsed == null || !parsed.isFinite || parsed < 0) {
      _showPayrollMessage(
        _isJapanese
            ? '0以上の有効な金額を入力してください。'
            : 'Enter a valid non-negative amount.',
      );
      return;
    }
    await _saveManualEarnedOverride(job.id, parsed);
  }

  Future<void> _showPayrollBreakdown() async {
    final rows = <(String, double)>[
      (_isJapanese ? '基本給' : 'Base Pay', _basePayForPeriod),
      (_isJapanese ? '交通費' : 'Transportation', _transportPayForPeriod),
      (_isJapanese ? '手当' : 'Allowances', _shiftAllowancesForPeriod),
      (_isJapanese ? 'ボーナス' : 'Bonus Pay', _bonusPayForPeriod),
      (_isJapanese ? '控除' : 'Deductions', -_deductionsForPeriod),
      (_isJapanese ? '税金' : 'Tax', -_taxForPeriod),
    ];
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (context) => SafeArea(
        top: false,
        child: Material(
          color: _palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  _isJapanese ? '給与見込の内訳' : 'Payroll Breakdown',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                for (final (label, amount) in rows)
                  _buildBreakdownRow(label, amount),
                Divider(height: 20),
                _buildBreakdownRow(
                  _withTax
                      ? (_isJapanese ? '手取り' : 'Take-Home')
                      : (_isJapanese ? '総支給' : 'Gross Pay'),
                  _displayPayForPeriod,
                  isTotal: true,
                ),
                const SizedBox(height: 10),
                CupertinoButton(
                  onPressed: () => Navigator.pop(context),
                  child: Text(_isJapanese ? '閉じる' : 'Close'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildBreakdownRow(
    String label,
    double amount, {
    bool isTotal = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontWeight: isTotal ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ),
          Text(
            _formatMoney(amount),
            style: TextStyle(
              fontWeight: isTotal ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  void _showPayrollMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  double _tablePay(double grossAmount, {required bool earned}) {
    if (!_withTax) return grossAmount;
    final grossTotal = earned ? _earnedToDateGross : _grossPayForPeriod;
    final netTotal = earned ? _earnedToDatePay : _netPayForPeriod;
    return grossTotal <= 0 ? 0 : grossAmount * netTotal / grossTotal;
  }

  String _jobSalarySummary(PayrollJob job) {
    final suffix = _isJapanese
        ? switch (job.salaryType) {
            'YEARLY' => '/年',
            'MONTHLY' => '/月',
            'DAILY' => '/日',
            _ => '/時',
          }
        : switch (job.salaryType) {
            'YEARLY' => '/yr',
            'MONTHLY' => '/mo',
            'DAILY' => '/d',
            _ => '/h',
          };
    return '${_formatMoney(job.salaryAmount)}$suffix';
  }

  Widget _buildPayrollTable() {
    const jobWidth = 124.0;
    const salaryWidth = 96.0;
    const hoursWidth = 72.0;
    const amountWidth = 104.0;
    const earnedWidth = 114.0;
    Widget tableRow(
      String job,
      String salary,
      String hours,
      String estimated,
      String earned, {
      bool isHeader = false,
      bool isTotal = false,
      VoidCallback? onEditEarned,
    }) {
      final style = TextStyle(
        color: isHeader ? _appleSecondaryLabel : _palette.text,
        fontSize: isHeader ? 11 : 12,
        fontWeight: isHeader || isTotal ? FontWeight.w700 : FontWeight.w500,
      );
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        child: Row(
          children: [
            SizedBox(
              width: jobWidth,
              child: Text(
                job,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: style,
              ),
            ),
            SizedBox(
              width: salaryWidth,
              child: Text(salary, textAlign: TextAlign.right, style: style),
            ),
            SizedBox(
              width: hoursWidth,
              child: Text(hours, textAlign: TextAlign.right, style: style),
            ),
            SizedBox(
              width: amountWidth,
              child: Text(estimated, textAlign: TextAlign.right, style: style),
            ),
            SizedBox(
              width: earnedWidth,
              child: onEditEarned == null
                  ? Text(earned, textAlign: TextAlign.right, style: style)
                  : GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: onEditEarned,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Flexible(
                            child: Text(
                              earned,
                              textAlign: TextAlign.right,
                              overflow: TextOverflow.ellipsis,
                              style: style.copyWith(color: _appleRed),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(
                            CupertinoIcons.pencil,
                            size: 12,
                            color: _appleRed,
                          ),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      );
    }

    String hoursLabel(double hours) =>
        '${hours.toStringAsFixed(1)}${_isJapanese ? '時間' : 'h'}';

    final rows = <Widget>[
      tableRow(
        _isJapanese ? '勤務先' : 'Job',
        _isJapanese ? '給与' : 'Salary',
        _isJapanese ? '時間' : 'Hours',
        _isJapanese ? '給料見込' : 'Estimated',
        _isJapanese ? '給料実績' : 'Earned',
        isHeader: true,
      ),
      Divider(height: 1, color: _appleHairline),
      for (final job in _jobs) ...[
        tableRow(
          job.title,
          _jobSalarySummary(job),
          hoursLabel(_hours(_shiftsForPeriod(jobId: job.id))),
          _formatMoney(
            _tablePay(
              _jobPayForPeriod(job) +
                  _jobTransportPay(job, _shiftsForPeriod(jobId: job.id)) +
                  _allowancesForShifts(_shiftsForPeriod(jobId: job.id)) -
                  _deductionsForShifts(_shiftsForPeriod(jobId: job.id)) +
                  _bonusPayForJob(job),
              earned: false,
            ),
          ),
          _formatMoney(_displayedJobEarned(job)),
          onEditEarned: () => _editJobEarned(job),
        ),
        Divider(height: 1, color: _appleHairline),
      ],
      tableRow(
        _isJapanese ? '合計' : 'Total',
        '-',
        hoursLabel(_hours(_allShiftsForPeriod())),
        _formatMoney(_displayPayForPeriod),
        _formatMoney(_totalDisplayedEarnedPay),
        isTotal: true,
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isJapanese ? '勤務先別給与' : 'PAY BY JOB',
                style: TextStyle(
                  color: _appleSecondaryLabel,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: .5,
                ),
              ),
              _buildHelpTooltip(
                _isJapanese
                    ? '勤務先の追加・給与や税率の編集は「給与・仕事設定」画面から行えます。表の「給料実績」をタップすると実績金額を手動で編集できます。'
                    : 'Add or edit jobs, pay rates, and job tax rates in Job & Payroll Settings. Tap an Earned cell to manually edit actual pay.',
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(
            color: _palette.surface,
            borderRadius: BorderRadius.circular(14),
          ),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: rows,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildCircleSummary() {
    final target = _targetForPeriod;
    final progress = target <= 0
        ? 0.0
        : (_displayPayForPeriod / target).clamp(0.0, 1.0).toDouble();
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 14),
      decoration: BoxDecoration(
        color: _palette.surface,
        borderRadius: BorderRadius.circular(18),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _appleGroupedBg,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      '${_isJapanese ? '目標' : 'Target'} ${_formatMoney(target)}',
                      style: TextStyle(
                        color: _palette.text,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  _buildHelpTooltip(
                    _isJapanese
                        ? '目標金額（月給・年収）は「給与・仕事設定」画面（右上の歯車アイコン）から変更できます。'
                        : 'Edit monthly or yearly target amounts in Job & Payroll Settings (gear icon at top right).',
                  ),
                ],
              ),
              const Spacer(),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 7,
                ),
                color: _withTax ? _appleRed : _appleGroupedBg,
                borderRadius: BorderRadius.circular(17),
                onPressed: () => setState(() => _withTax = !_withTax),
                child: Text(
                  _withTax
                      ? (_isJapanese ? '手取り' : 'withTax')
                      : (_isJapanese ? '総支給' : 'Gross'),
                  style: TextStyle(
                    color: _withTax ? _palette.onAccent : _palette.text,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            width: 220,
            height: 220,
            child: Stack(
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 220,
                  height: 220,
                  child: CircularProgressIndicator(
                    value: progress,
                    strokeWidth: 13,
                    backgroundColor: _appleGroupedBg,
                    color: _appleRed,
                    strokeCap: StrokeCap.round,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(30),
                  child: _isInitialLoading
                      ? const CupertinoActivityIndicator()
                      : Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _isJapanese ? '今日までの給料' : 'Earned to Date',
                              style: TextStyle(
                                color: _appleSecondaryLabel,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                _formatMoney(_totalDisplayedEarnedPay),
                                style: TextStyle(
                                  fontSize: 27,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -.5,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _periodTitle,
                              style: TextStyle(
                                color: _appleSecondaryLabel,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _isJapanese ? '勤務時間' : 'Worked Hours',
                      style: TextStyle(
                        color: _appleSecondaryLabel,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_hours(_allShiftsForPeriod()).toStringAsFixed(1)}${_isJapanese ? '時間' : 'h'}',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              Container(width: 1, height: 34, color: _appleHairline),
              Expanded(
                child: Column(
                  children: [
                    Text(
                      _isJapanese ? '給料見込' : 'Estimated Pay',
                      style: TextStyle(
                        color: _appleSecondaryLabel,
                        fontSize: 12,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _formatMoney(_displayPayForPeriod),
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(vertical: 4),
            onPressed: _showPayrollBreakdown,
            child: Text(
              _isJapanese ? '給料見込の対象期間・内訳を確認する' : 'View Breakdown',
              style: TextStyle(color: _appleRed, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unlinkedShifts = _shiftsForPeriod()
        .where((event) => !event.isPaidJob)
        .toList();

    return Container(
      color: _appleGroupedBg,
      child: _PullDownRefresh(
        onRefresh: _refreshPayrollData,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
          if (PayrollTutorialController.instance.isActive)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Align(
                alignment: Alignment.topRight,
                child: ElevatedButton.icon(
                  onPressed: () => PayrollTutorialController.instance.skip(),
                  icon: const Icon(CupertinoIcons.xmark_circle),
                  label: Text(_isJapanese
                      ? 'スキップ（本アカウントへ戻る）'
                      : 'Skip (Return to Account)'),
                ),
              ),
            ),
          Row(
            children: [
              CupertinoButton(
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(36, 36),
                onPressed: () => _changeMonth(-1),
                child: Icon(CupertinoIcons.chevron_left, color: _appleRed),
              ),
              Expanded(
                child: Text(
                  _periodTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(36, 36),
                onPressed: () => _changeMonth(1),
                child: Icon(CupertinoIcons.chevron_right, color: _appleRed),
              ),
              CupertinoButton(
                key: _gearKey,
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(36, 36),
                onPressed: _openJobSettings,
                child: Container(
                  decoration: PayrollTutorialController.instance.isActive &&
                          PayrollTutorialController.instance.step == 1
                      ? BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: _appleRed, width: 3),
                        )
                      : null,
                  padding: const EdgeInsets.all(4),
                  child: Icon(CupertinoIcons.gear, color: _appleRed),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          CupertinoSlidingSegmentedControl<String>(
            groupValue: _normalizePeriodType(_periodType),
            backgroundColor: _palette.surface,
            thumbColor: _appleGroupedBg,
            children: {
              'yearly': Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(_isJapanese ? '年収' : 'Yearly'),
              ),
              'monthly': Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: Text(_isJapanese ? '月給' : 'Monthly'),
              ),
            },
            onValueChanged: (value) {
              if (value != null) setState(() => _periodType = value);
            },
          ),
          const SizedBox(height: 12),
          Container(
            key: _summaryKey,
            decoration: PayrollTutorialController.instance.isActive &&
                    PayrollTutorialController.instance.step == 4
                ? BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _appleRed, width: 3),
                  )
                : null,
            child: _buildCircleSummary(),
          ),
          if (PayrollTutorialController.instance.isActive &&
              PayrollTutorialController.instance.step == 4)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: CupertinoButton(
                color: _appleRed,
                onPressed: () =>
                    PayrollTutorialController.instance.finish(),
                child: Text(_isJapanese ? '完了' : 'Done'),
              ),
            ),
          _buildPayrollTable(),
          const SizedBox(height: 20),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isJapanese ? '勤務先' : 'JOBS',
                style: TextStyle(
                  color: _appleSecondaryLabel,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
              _buildHelpTooltip(
                _isJapanese
                    ? '勤務先の追加・編集・削除は「給与・仕事設定」画面（右上の歯車アイコン）から行えます。'
                    : 'Add, edit, or delete jobs in Job & Payroll Settings (gear icon at top right).',
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoadingJobs)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_jobsError != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _palette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _jobsError!,
                    style: TextStyle(color: _appleRed, height: 1.4),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: _loadJobs,
                    child: Text(_isJapanese ? '再試行' : 'Retry'),
                  ),
                ],
              ),
            )
          else if (_jobs.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _palette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _isJapanese
                    ? '右上の歯車アイコン（勤務先設定）から勤務先を追加できます。'
                    : 'Add jobs from Job Settings (gear icon above) to calculate income from shifts.',
                style: TextStyle(color: _appleSecondaryLabel, height: 1.4),
              ),
            )
          else
            for (var index = 0; index < _jobs.length; index++) ...[
              _buildJobCard(_jobs[index]),
              if (index < _jobs.length - 1) const SizedBox(height: 8),
            ],
          const SizedBox(height: 20),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                _isJapanese ? '税金設定' : 'Tax',
                style: TextStyle(
                  color: _appleSecondaryLabel,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.5,
                ),
              ),
              _buildHelpTooltip(
                _isJapanese
                    ? '税金計算の有効/無効・基本税率・固定月控除は「給与・仕事設定」画面の「税金・源泉徴収設定」から設定できます。勤務先ごとの税率は各勤務先の編集画面から設定できます。'
                    : 'Enable or disable tax calculation and set the default tax rate or fixed monthly deduction under Tax Settings in Job & Payroll Settings. Per-job tax rates can be edited per job there.',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: _palette.surface,
              borderRadius: BorderRadius.circular(12),
            ),
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isJapanese
                      ? '税金: ${_taxEnabled ? '有効' : '無効'}'
                      : 'Tax: ${_taxEnabled ? 'Enabled' : 'Disabled'}',
                ),
                const SizedBox(height: 4),
                Text(
                  _isJapanese
                      ? '税率: $_taxRatePercent%'
                      : 'Tax Rate: $_taxRatePercent%',
                ),
                const SizedBox(height: 4),
                Text(
                  _isJapanese
                      ? '固定月控除: $_fixedMonthlyDeduction'
                      : 'Fixed Monthly Deduction: $_fixedMonthlyDeduction',
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _isJapanese ? 'ボーナス給与' : 'BONUS PAY',
                      style: TextStyle(
                        color: _appleSecondaryLabel,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                    _buildHelpTooltip(
                      _isJapanese
                          ? '右上の「+ ボーナス給与を追加」または「給与・仕事設定」画面から新規追加でき、各カードの編集・削除アイコンから変更できます。'
                          : 'Tap "+ Add Bonus Pay" on the right (or in Job & Payroll Settings) to add a bonus, or use the edit and delete icons on each card.',
                    ),
                  ],
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () => _showBonusForm(),
                child: Text(
                  _isJapanese ? '+ ボーナス給与を追加' : '+ Add Bonus Pay',
                  style: TextStyle(
                    color: _appleRed,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (_isLoadingBonuses)
            const Padding(
              padding: EdgeInsets.all(20),
              child: Center(child: CupertinoActivityIndicator()),
            )
          else if (_bonusesError != null)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: _palette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _bonusesError!,
                    style: TextStyle(color: _appleRed, height: 1.4),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: _loadBonuses,
                    child: Text(_isJapanese ? '再試行' : 'Retry'),
                  ),
                ],
              ),
            )
          else if (_bonusesForPeriod.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _palette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _isJapanese
                    ? 'この期間のボーナス給与はありません。'
                    : 'No bonus pay for this period.',
                style: TextStyle(color: _appleSecondaryLabel),
              ),
            )
          else
            for (var index = 0; index < _bonusesForPeriod.length; index++) ...[
              _buildBonusCard(_bonusesForPeriod[index]),
              if (index < _bonusesForPeriod.length - 1)
                const SizedBox(height: 8),
            ],
          const SizedBox(height: 18),
          const SizedBox(height: 20),
          Text(
            _isJapanese ? '無給の予定' : 'UNPAID JOB',
            style: TextStyle(
              color: _appleSecondaryLabel,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          if (unlinkedShifts.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: _palette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _isJapanese
                    ? '無給の予定はありません。'
                    : 'No unpaid Job shifts in this period.',
                style: TextStyle(color: _appleSecondaryLabel),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: _palette.surface,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                children: [
                  for (
                    var index = 0;
                    index < unlinkedShifts.length;
                    index++
                  ) ...[
                    _buildUnlinkedShiftRow(unlinkedShifts[index]),
                    if (index < unlinkedShifts.length - 1)
                      Divider(height: 1, indent: 16, color: _appleHairline),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            _isJapanese
                ? 'シフトと勤務先の給与設定から見込額を計算します。'
                : 'Estimates use saved shifts, job rates, transportation, bonuses, and payroll settings.',
            style: TextStyle(
              color: _appleSecondaryLabel,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
      ),
      ),
    );
  }

  Widget _buildBonusCard(PayrollBonus bonus) {
    final job = _findJob(bonus.jobId);
    final details = <String>[
      _isJapanese
          ? DateFormat('M月d日', 'ja').format(bonus.bonusDate)
          : DateFormat('MMM d').format(bonus.bonusDate),
      if (job != null) job.title,
    ].join(' • ');
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      decoration: BoxDecoration(
        color: _palette.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(CupertinoIcons.gift_fill, color: _appleRed, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bonus.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  details,
                  style: TextStyle(color: _appleSecondaryLabel, fontSize: 12),
                ),
                if (bonus.memo.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    bonus.memo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(color: _appleSecondaryLabel, fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _formatMoney(_tablePay(bonus.amount, earned: false)),
            style: TextStyle(fontWeight: FontWeight.w600),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            onPressed: () => _showBonusForm(bonus: bonus),
            child: Icon(
              CupertinoIcons.pencil,
              size: 18,
              color: _appleSecondaryLabel,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            onPressed: () => _deleteBonus(bonus),
            child: Icon(CupertinoIcons.trash, size: 18, color: _appleRed),
          ),
        ],
      ),
    );
  }

  Widget _buildJobCard(PayrollJob job) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: _palette.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(CupertinoIcons.briefcase_fill, color: _appleRed, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              job.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnlinkedShiftRow(DailyEvent event) {
    final start = event.displayStartTime!;
    final end = event.displayEndTime;
    final hours = calculateWorkShiftHours(event);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: [
          Icon(CupertinoIcons.briefcase_fill, color: _appleRed, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_formatDate(start)} • ${_formatTime(start)}–${_formatTime(end)}',
                  style: TextStyle(color: _appleSecondaryLabel, fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _formatMoney(_tablePay(event.shiftSalary ?? 0, earned: false)),
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                '${hours.toStringAsFixed(2)} ${_isJapanese ? '時間' : 'hr'}',
                style: TextStyle(color: _appleSecondaryLabel, fontSize: 12),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
