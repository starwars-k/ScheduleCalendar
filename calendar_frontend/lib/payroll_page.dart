import 'dart:convert';

import 'package:calendar_frontend/event_model.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  return duration.isNegative || duration == Duration.zero
      ? 0
      : duration.inMinutes / 60;
}

class PayrollJob {
  final int id;
  final String title;
  final String place;
  final String salaryType;
  final double salaryAmount;

  const PayrollJob({
    required this.id,
    required this.title,
    required this.place,
    required this.salaryType,
    required this.salaryAmount,
  });

  factory PayrollJob.fromJson(Map<String, dynamic> json) => PayrollJob(
    id: (json['id'] as num).toInt(),
    title: json['title']?.toString() ?? '',
    place: json['place']?.toString() ?? '',
    salaryType: json['salaryType']?.toString() ?? 'HOURLY',
    salaryAmount: (json['salaryAmount'] as num?)?.toDouble() ?? 0,
  );
}

class PayrollBonus {
  final int id;
  final int? jobId;
  final String title;
  final double amount;
  final DateTime bonusDate;
  final String memo;

  const PayrollBonus({
    required this.id,
    required this.jobId,
    required this.title,
    required this.amount,
    required this.bonusDate,
    required this.memo,
  });

  factory PayrollBonus.fromJson(Map<String, dynamic> json) => PayrollBonus(
    id: (json['id'] as num).toInt(),
    jobId: (json['jobId'] as num?)?.toInt(),
    title: json['title']?.toString() ?? '',
    amount: (json['amount'] as num?)?.toDouble() ?? 0,
    bonusDate: DateTime.parse(json['bonusDate'].toString()),
    memo: json['memo']?.toString() ?? '',
  );
}

class PayrollPage extends StatefulWidget {
  final List<DailyEvent> events;
  final String currency;
  final bool isJapanese;
  final String username;
  final String backendBaseUrl;
  final String authToken;
  final Future<void> Function(int year) onYearChanged;

  const PayrollPage({
    super.key,
    required this.events,
    required this.currency,
    required this.isJapanese,
    required this.username,
    required this.backendBaseUrl,
    required this.authToken,
    required this.onYearChanged,
  });

  @override
  State<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends State<PayrollPage> {
  static const Color _appleRed = Color(0xFFFF3B30);
  static const Color _appleGroupedBg = Color(0xFFF2F2F7);
  static const Color _appleHairline = Color(0xFFE5E5EA);
  static const Color _appleSecondaryLabel = Color(0xFF8E8E93);

  final TextEditingController _rateController = TextEditingController();
  DateTime _month = DateTime(DateTime.now().year, DateTime.now().month);
  double _hourlyRate = 0;
  bool _isRateLoaded = false;
  String? _rateKey;
  String? _rateError;
  List<PayrollJob> _jobs = [];
  bool _isLoadingJobs = true;
  String? _jobsError;
  List<PayrollBonus> _bonuses = [];
  bool _isLoadingBonuses = true;
  String? _bonusesError;

  bool get _isJapanese => widget.isJapanese;
  bool get _isYen => widget.currency == 'JPY';
  String get _currencySymbol => _isYen ? '¥' : '\$';

  @override
  void initState() {
    super.initState();
    _loadHourlyRate();
    _loadJobs();
    _loadBonuses();
  }

  @override
  void dispose() {
    _rateController.dispose();
    super.dispose();
  }

  Map<String, String> get _authHeaders => {
    'Authorization': 'Bearer ${widget.authToken}',
    'Content-Type': 'application/json',
  };

  Future<void> _loadHourlyRate() async {
    final prefs = await SharedPreferences.getInstance();
    final userId = prefs.getString('auth_userId');
    final userKey = (userId == null || userId.isEmpty)
        ? widget.username.trim().toLowerCase()
        : userId;
    final key = 'payroll_hourly_rate_$userKey';
    final savedRate = prefs.getDouble(key) ?? 0;
    if (!mounted) return;
    setState(() {
      _rateKey = key;
      _hourlyRate = savedRate;
      _rateController.text = savedRate == 0 ? '' : _formatRateInput(savedRate);
      _isRateLoaded = true;
    });
  }

  String _formatRateInput(double rate) => rate.toStringAsFixed(_isYen ? 0 : 2);

  Future<void> _loadJobs() async {
    if (mounted) {
      setState(() {
        _isLoadingJobs = true;
        _jobsError = null;
      });
    }
    try {
      final response = await http.get(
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
    try {
      final response = await http.get(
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

  Future<void> _saveHourlyRate() async {
    final parsed = double.tryParse(_rateController.text.trim());
    if (parsed == null || !parsed.isFinite || parsed < 0) {
      setState(() {
        _rateError = _isJapanese
            ? '有効な時給を入力してください'
            : 'Enter a valid hourly rate';
      });
      return;
    }

    final key = _rateKey;
    if (key == null) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(key, parsed);
    if (!mounted) return;
    setState(() {
      _hourlyRate = parsed;
      _rateError = null;
      _rateController.text = _formatRateInput(parsed);
    });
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

  String _salaryTypeLabel(String salaryType) {
    if (_isJapanese) {
      return switch (salaryType) {
        'YEARLY' => '年俸',
        'MONTHLY' => '月給',
        'DAILY' => '日給',
        _ => '時給',
      };
    }
    return switch (salaryType) {
      'YEARLY' => 'Yearly',
      'MONTHLY' => 'Monthly',
      'DAILY' => 'Daily',
      _ => 'Hourly',
    };
  }

  Future<void> _changeMonth(int offset) async {
    final nextMonth = DateTime(_month.year, _month.month + offset);
    final yearChanged = nextMonth.year != _month.year;
    setState(() => _month = nextMonth);
    if (yearChanged) await widget.onYearChanged(nextMonth.year);
  }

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

  int _workedDays(List<DailyEvent> shifts) => shifts
      .map((event) {
        final date = event.displayStartTime!;
        return '${date.year}-${date.month}-${date.day}';
      })
      .toSet()
      .length;

  double _hours(List<DailyEvent> shifts) => shifts.fold(
    0.0,
    (total, event) => total + calculateWorkShiftHours(event),
  );

  double _jobMonthlyPay(PayrollJob job) {
    final shifts = _shiftsForMonth(jobId: job.id);
    return switch (job.salaryType) {
      'YEARLY' => job.salaryAmount / 12,
      'MONTHLY' => job.salaryAmount,
      'DAILY' => job.salaryAmount * _workedDays(shifts),
      _ => job.salaryAmount * _hours(shifts),
    };
  }

  double _jobAnnualPay(PayrollJob job) {
    final shifts = _shiftsForYear(jobId: job.id);
    return switch (job.salaryType) {
      'YEARLY' => job.salaryAmount,
      'MONTHLY' => job.salaryAmount * 12,
      'DAILY' => job.salaryAmount * _workedDays(shifts),
      _ => job.salaryAmount * _hours(shifts),
    };
  }

  double get _unlinkedMonthlyPay => _hours(_shiftsForMonth()) * _hourlyRate;

  double get _unlinkedAnnualPay => _hours(_shiftsForYear()) * _hourlyRate;

  List<PayrollBonus> get _monthlyBonuses => _bonuses
      .where(
        (bonus) =>
            bonus.bonusDate.year == _month.year &&
            bonus.bonusDate.month == _month.month,
      )
      .toList();

  List<PayrollBonus> get _annualBonuses =>
      _bonuses.where((bonus) => bonus.bonusDate.year == _month.year).toList();

  double get _monthlyBonusTotal =>
      _monthlyBonuses.fold(0.0, (total, bonus) => total + bonus.amount);

  double get _annualBonusTotal =>
      _annualBonuses.fold(0.0, (total, bonus) => total + bonus.amount);

  double get _baseMonthlyTotal =>
      _jobs.fold(0.0, (total, job) => total + _jobMonthlyPay(job)) +
      _unlinkedMonthlyPay;

  double get _baseAnnualTotal =>
      _jobs.fold(0.0, (total, job) => total + _jobAnnualPay(job)) +
      _unlinkedAnnualPay;

  double get _monthlyTotal => _baseMonthlyTotal + _monthlyBonusTotal;

  double get _annualTotal => _baseAnnualTotal + _annualBonusTotal;

  PayrollJob? _findJob(int? id) {
    if (id == null) return null;
    for (final job in _jobs) {
      if (job.id == id) return job;
    }
    return null;
  }

  Future<void> _showJobForm({PayrollJob? job}) async {
    final titleController = TextEditingController(text: job?.title ?? '');
    final placeController = TextEditingController(text: job?.place ?? '');
    final amountController = TextEditingController(
      text: job == null ? '' : job.salaryAmount.toStringAsFixed(_isYen ? 0 : 2),
    );
    var salaryType = job?.salaryType ?? 'HOURLY';
    var isSaving = false;
    String? errorText;

    final didSave = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final viewInsets = MediaQuery.viewInsetsOf(context);
          return AnimatedPadding(
            duration: const Duration(milliseconds: 180),
            padding: EdgeInsets.only(bottom: viewInsets.bottom),
            child: SafeArea(
              top: false,
              child: Material(
                color: Colors.white,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(18),
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(
                    maxHeight: MediaQuery.sizeOf(context).height * 0.88,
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
                                job == null
                                    ? (_isJapanese ? '新規勤務先を追加' : 'Add New Job')
                                    : (_isJapanese ? '勤務先を編集' : 'Edit Job'),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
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
                                      final title = titleController.text.trim();
                                      final amount = double.tryParse(
                                        amountController.text.trim(),
                                      );
                                      if (title.isEmpty ||
                                          amount == null ||
                                          !amount.isFinite ||
                                          amount < 0) {
                                        setSheetState(() {
                                          errorText = _isJapanese
                                              ? 'タイトルと有効な給与額を入力してください'
                                              : 'Enter a title and valid salary amount';
                                        });
                                        return;
                                      }
                                      setSheetState(() {
                                        isSaving = true;
                                        errorText = null;
                                      });
                                      try {
                                        final payload = jsonEncode({
                                          'title': title,
                                          'place': placeController.text.trim(),
                                          'salaryType': salaryType,
                                          'salaryAmount': amount,
                                        });
                                        final response = job == null
                                            ? await http.post(
                                                Uri.parse(
                                                  '${widget.backendBaseUrl}/api/jobs',
                                                ),
                                                headers: _authHeaders,
                                                body: payload,
                                              )
                                            : await http.put(
                                                Uri.parse(
                                                  '${widget.backendBaseUrl}/api/jobs/${job.id}',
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
                                              ? '勤務先を保存できませんでした: $error'
                                              : 'Could not save job: $error';
                                        });
                                      }
                                    },
                              child: isSaving
                                  ? const CupertinoActivityIndicator()
                                  : Text(
                                      _isJapanese ? '保存' : 'Save',
                                      style: const TextStyle(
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
                          label: _isJapanese ? 'タイトル / 職種' : 'Title',
                          placeholder: _isJapanese ? '職種' : 'Job title',
                        ),
                        const SizedBox(height: 12),
                        _buildFormField(
                          controller: placeController,
                          label: _isJapanese ? '勤務先 / 場所' : 'Place',
                          placeholder: _isJapanese
                              ? '勤務先または場所'
                              : 'Workplace or location',
                        ),
                        const SizedBox(height: 12),
                        _buildSelectorRow(
                          label: _isJapanese ? '給与形態' : 'Salary Type',
                          value: _salaryTypeLabel(salaryType),
                          onTap: () async {
                            final selected =
                                await showCupertinoModalPopup<String>(
                                  context: context,
                                  builder: (context) => CupertinoActionSheet(
                                    title: Text(
                                      _isJapanese ? '給与形態' : 'Salary Type',
                                    ),
                                    actions: [
                                      for (final type in [
                                        'YEARLY',
                                        'MONTHLY',
                                        'DAILY',
                                        'HOURLY',
                                      ])
                                        CupertinoActionSheetAction(
                                          onPressed: () =>
                                              Navigator.pop(context, type),
                                          child: Text(_salaryTypeLabel(type)),
                                        ),
                                    ],
                                    cancelButton: CupertinoActionSheetAction(
                                      onPressed: () => Navigator.pop(context),
                                      child: Text(
                                        _isJapanese ? 'キャンセル' : 'Cancel',
                                      ),
                                    ),
                                  ),
                                );
                            if (selected != null) {
                              setSheetState(() => salaryType = selected);
                            }
                          },
                        ),
                        const SizedBox(height: 12),
                        _buildFormField(
                          controller: amountController,
                          label: _isJapanese ? '給与額' : 'Salary Amount',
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
                        if (errorText != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            errorText!,
                            style: const TextStyle(
                              color: _appleRed,
                              fontSize: 13,
                            ),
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
    placeController.dispose();
    amountController.dispose();
    if (didSave == true) await _loadJobs();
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
                color: Colors.white,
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
                                style: const TextStyle(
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
                                          amount < 0) {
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
                                      try {
                                        final payload = jsonEncode({
                                          'title':
                                              titleController.text
                                                  .trim()
                                                  .isEmpty
                                              ? (_isJapanese
                                                    ? 'ボーナス給与'
                                                    : 'Bonus')
                                              : titleController.text.trim(),
                                          'jobId': selectedJobId,
                                          'amount': amount,
                                          'bonusDate': bonusDate
                                              .toIso8601String()
                                              .split('T')
                                              .first,
                                          'memo': memoController.text.trim(),
                                        });
                                        final response = bonus == null
                                            ? await http.post(
                                                Uri.parse(
                                                  '${widget.backendBaseUrl}/api/bonuses',
                                                ),
                                                headers: _authHeaders,
                                                body: payload,
                                              )
                                            : await http.put(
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
                                      style: const TextStyle(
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
                          onTap: () async {
                            final selected = await _showBonusDatePicker(
                              bonusDate,
                            );
                            if (selected != null) {
                              setSheetState(() => bonusDate = selected);
                            }
                          },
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
                        ),
                        if (errorText != null) ...[
                          const SizedBox(height: 10),
                          Text(
                            errorText!,
                            style: const TextStyle(
                              color: _appleRed,
                              fontSize: 13,
                            ),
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

  Future<DateTime?> _showBonusDatePicker(DateTime initialDate) {
    var selectedDate = initialDate;
    return showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (context) => Container(
        height: 320,
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(_isJapanese ? 'キャンセル' : 'Cancel'),
                  ),
                  CupertinoButton(
                    onPressed: () => Navigator.pop(context, selectedDate),
                    child: Text(
                      _isJapanese ? '完了' : 'Done',
                      style: const TextStyle(color: _appleRed),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: initialDate,
                  onDateTimeChanged: (value) => selectedDate = value,
                ),
              ),
            ],
          ),
        ),
      ),
    );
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
    try {
      final response = await http.delete(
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
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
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
                Text(prefix, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: CupertinoTextField(
                  controller: controller,
                  placeholder: placeholder,
                  keyboardType: keyboardType,
                  inputFormatters: inputFormatters,
                  maxLines: maxLines,
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  decoration: const BoxDecoration(),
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
          style: const TextStyle(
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
                  style: const TextStyle(color: Colors.black, fontSize: 16),
                ),
              ),
              const Icon(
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

  Future<void> _deleteJob(PayrollJob job) async {
    final confirmed = await showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(_isJapanese ? '勤務先を削除' : 'Delete Job'),
        content: Text(
          _isJapanese
              ? '「${job.title}」を削除しますか？関連する予定の勤務先リンクも解除されます。'
              : 'Delete “${job.title}”? Calendar events linked to this job will be unlinked.',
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
    try {
      final response = await http.delete(
        Uri.parse('${widget.backendBaseUrl}/api/jobs/${job.id}'),
        headers: _authHeaders,
      );
      if (response.statusCode != 204) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      await _loadJobs();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isJapanese ? '勤務先を削除しました' : 'Job deleted'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isJapanese ? '削除できませんでした: $error' : 'Could not delete job: $error',
          ),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final monthTitle = _isJapanese
        ? DateFormat('yyyy年M月', 'ja').format(_month)
        : DateFormat('MMMM yyyy').format(_month);
    final unlinkedShifts = _shiftsForMonth();

    return Container(
      color: _appleGroupedBg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Row(
            children: [
              CupertinoButton(
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(36, 36),
                onPressed: () => _changeMonth(-1),
                child: const Icon(
                  CupertinoIcons.chevron_left,
                  color: _appleRed,
                ),
              ),
              Expanded(
                child: Text(
                  monthTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.all(8),
                minimumSize: const Size(36, 36),
                onPressed: () => _changeMonth(1),
                child: const Icon(
                  CupertinoIcons.chevron_right,
                  color: _appleRed,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isJapanese ? '合計収入の見込み' : 'TOTAL INCOME ESTIMATE',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _formatMoney(_monthlyTotal),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  _isJapanese
                      ? '月間: 基本・シフト ${_formatMoney(_baseMonthlyTotal)} + ボーナス ${_formatMoney(_monthlyBonusTotal)} = 合計 ${_formatMoney(_monthlyTotal)}'
                      : 'Monthly: Base/Shift ${_formatMoney(_baseMonthlyTotal)} + Bonus ${_formatMoney(_monthlyBonusTotal)} = Total ${_formatMoney(_monthlyTotal)}',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isJapanese
                      ? '年間: 基本・シフト ${_formatMoney(_baseAnnualTotal)} + ボーナス ${_formatMoney(_annualBonusTotal)} = 合計 ${_formatMoney(_annualTotal)}'
                      : 'Annual: Base/Shift ${_formatMoney(_baseAnnualTotal)} + Bonus ${_formatMoney(_annualBonusTotal)} = Total ${_formatMoney(_annualTotal)}',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  _isJapanese ? '勤務先' : 'JOBS',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () => _showJobForm(),
                child: Text(
                  _isJapanese ? '+ 新規勤務先を追加' : '+ Add New Job',
                  style: const TextStyle(
                    color: _appleRed,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _jobsError!,
                    style: const TextStyle(color: _appleRed, height: 1.4),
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _isJapanese
                    ? '勤務先を追加すると、勤務予定に基づいて給与を計算できます。'
                    : 'Add a job profile to calculate income from linked calendar shifts.',
                style: const TextStyle(
                  color: _appleSecondaryLabel,
                  height: 1.4,
                ),
              ),
            )
          else
            for (var index = 0; index < _jobs.length; index++) ...[
              _buildJobCard(_jobs[index]),
              if (index < _jobs.length - 1) const SizedBox(height: 8),
            ],
          const SizedBox(height: 20),
          Row(
            children: [
              Expanded(
                child: Text(
                  _isJapanese ? 'ボーナス給与' : 'BONUS PAY',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                onPressed: () => _showBonusForm(),
                child: Text(
                  _isJapanese ? '+ ボーナス給与を追加' : '+ Add Bonus Pay',
                  style: const TextStyle(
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _bonusesError!,
                    style: const TextStyle(color: _appleRed, height: 1.4),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: _loadBonuses,
                    child: Text(_isJapanese ? '再試行' : 'Retry'),
                  ),
                ],
              ),
            )
          else if (_monthlyBonuses.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _isJapanese
                    ? 'この月のボーナス給与はありません。'
                    : 'No bonus pay for this month.',
                style: const TextStyle(color: _appleSecondaryLabel),
              ),
            )
          else
            for (var index = 0; index < _monthlyBonuses.length; index++) ...[
              _buildBonusCard(_monthlyBonuses[index]),
              if (index < _monthlyBonuses.length - 1) const SizedBox(height: 8),
            ],
          const SizedBox(height: 18),
          Container(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _isJapanese
                      ? '未連携シフトの標準時給'
                      : 'DEFAULT RATE FOR UNLINKED SHIFTS',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                Row(
                  children: [
                    Text(_currencySymbol, style: const TextStyle(fontSize: 20)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _rateController,
                        enabled: _isRateLoaded,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textInputAction: TextInputAction.done,
                        decoration: InputDecoration(
                          hintText: _isYen ? '0' : '0.00',
                          border: InputBorder.none,
                          errorText: _rateError,
                        ),
                        onChanged: (_) {
                          if (_rateError != null) {
                            setState(() => _rateError = null);
                          }
                        },
                        onSubmitted: (_) => _saveHourlyRate(),
                      ),
                    ),
                    CupertinoButton(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      onPressed: _isRateLoaded ? _saveHourlyRate : null,
                      child: Text(
                        _isJapanese ? '保存' : 'Save',
                        style: const TextStyle(
                          color: _appleRed,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            _isJapanese ? '未連携の勤務シフト' : 'UNLINKED WORK SHIFTS',
            style: const TextStyle(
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
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _isJapanese
                    ? '勤務先に未連携のシフトはありません。'
                    : 'No unlinked Job shifts this month.',
                style: const TextStyle(color: _appleSecondaryLabel),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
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
                      const Divider(
                        height: 1,
                        indent: 16,
                        color: _appleHairline,
                      ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 12),
          Text(
            _isJapanese
                ? '勤務先に連携された予定は給与形態に応じて計算されます。税金や控除は含まれません。'
                : 'Linked shifts use each job’s salary type. Estimates exclude taxes and deductions.',
            style: const TextStyle(
              color: _appleSecondaryLabel,
              fontSize: 12,
              height: 1.4,
            ),
          ),
        ],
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
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          const Icon(CupertinoIcons.gift_fill, color: _appleRed, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  bonus.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  details,
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                  ),
                ),
                if (bonus.memo.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    bonus.memo,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: _appleSecondaryLabel,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 6),
          Text(
            _formatMoney(bonus.amount),
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            onPressed: () => _showBonusForm(bonus: bonus),
            child: const Icon(
              CupertinoIcons.pencil,
              size: 18,
              color: _appleSecondaryLabel,
            ),
          ),
          CupertinoButton(
            padding: const EdgeInsets.all(6),
            onPressed: () => _deleteBonus(bonus),
            child: const Icon(CupertinoIcons.trash, size: 18, color: _appleRed),
          ),
        ],
      ),
    );
  }

  Widget _buildJobCard(PayrollJob job) {
    final monthShifts = _shiftsForMonth(jobId: job.id);
    final hours = _hours(monthShifts);
    final days = _workedDays(monthShifts);
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(CupertinoIcons.briefcase_fill, color: _appleRed),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      job.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (job.place.isNotEmpty)
                      Text(
                        job.place,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: _appleSecondaryLabel,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.all(6),
                onPressed: () => _showJobForm(job: job),
                child: const Icon(
                  CupertinoIcons.pencil,
                  size: 19,
                  color: _appleSecondaryLabel,
                ),
              ),
              CupertinoButton(
                padding: const EdgeInsets.all(6),
                onPressed: () => _deleteJob(job),
                child: const Icon(
                  CupertinoIcons.trash,
                  size: 19,
                  color: _appleRed,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${_salaryTypeLabel(job.salaryType)} • ${_formatMoney(job.salaryAmount)}'
            '${job.salaryType == 'HOURLY'
                ? (_isJapanese ? ' / 時間' : ' / hr')
                : job.salaryType == 'DAILY'
                ? (_isJapanese ? ' / 日' : ' / day')
                : job.salaryType == 'MONTHLY'
                ? (_isJapanese ? ' / 月' : ' / mo')
                : (_isJapanese ? ' / 年' : ' / yr')}',
            style: const TextStyle(color: _appleSecondaryLabel, fontSize: 13),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  _isJapanese
                      ? '今月: ${_formatMoney(_jobMonthlyPay(job))} ($days日・${hours.toStringAsFixed(1)}時間)'
                      : 'Month: ${_formatMoney(_jobMonthlyPay(job))} ($days days • ${hours.toStringAsFixed(1)} hr)',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Text(
                _isJapanese
                    ? '年: ${_formatMoney(_jobAnnualPay(job))}'
                    : 'Year: ${_formatMoney(_jobAnnualPay(job))}',
                style: const TextStyle(
                  color: _appleSecondaryLabel,
                  fontSize: 12,
                ),
              ),
            ],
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
          const Icon(CupertinoIcons.briefcase_fill, color: _appleRed, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  event.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${_formatDate(start)} • ${_formatTime(start)}–${_formatTime(end)}',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                _formatMoney(hours * _hourlyRate),
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                '${hours.toStringAsFixed(2)} ${_isJapanese ? '時間' : 'hr'}',
                style: const TextStyle(
                  color: _appleSecondaryLabel,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
