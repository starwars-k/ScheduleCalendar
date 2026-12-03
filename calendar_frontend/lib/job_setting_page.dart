import 'dart:convert';

import 'package:calendar_frontend/initialSetupPage.dart';
import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/input_limits.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

class JobSettingPage extends StatefulWidget {
  final String backendBaseUrl;
  final String authToken;
  final String currency;
  final bool isJapanese;

  const JobSettingPage({
    super.key,
    required this.backendBaseUrl,
    required this.authToken,
    required this.currency,
    required this.isJapanese,
  });

  @override
  State<JobSettingPage> createState() => _JobSettingPageState();
}

class _JobSettingPageState extends State<JobSettingPage> {
  AppThemePalette get _palette => AppThemePalette.of(context);
  Color get _red => _palette.accent;
  Color get _grouped => _palette.groupedBackground;
  Color get _secondary => _palette.secondaryText;

  final _taxRateController = TextEditingController();
  final _deductionController = TextEditingController();
  final _targetController = TextEditingController();
  List<PayrollJob> _jobs = [];
  List<PayrollBonus> _bonuses = [];
  bool _isLoading = true;
  bool _taxEnabled = true;
  bool _isSavingTax = false;
  String _targetPeriod = 'MONTHLY';
  String? _loadError;

  bool get _ja => widget.isJapanese;
  bool get _yen => widget.currency == 'JPY';
  String get _symbol => _yen ? '¥' : '\$';
  Map<String, String> get _headers => {
    'Authorization': 'Bearer ${widget.authToken}',
    'Content-Type': 'application/json',
    'Accept-Language': _ja ? 'ja' : 'en',
  };

  @override
  void initState() {
    super.initState();
    _loadAll();
  }

  @override
  void dispose() {
    _taxRateController.dispose();
    _deductionController.dispose();
    _targetController.dispose();
    super.dispose();
  }

  Future<void> _loadAll() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final responses = await Future.wait([
        getPayrollResourceWithRetry(
          Uri.parse('${widget.backendBaseUrl}/api/jobs'),
          headers: _headers,
        ),
        getPayrollResourceWithRetry(
          Uri.parse('${widget.backendBaseUrl}/api/bonuses'),
          headers: _headers,
        ),
        getPayrollResourceWithRetry(
          Uri.parse('${widget.backendBaseUrl}/api/user/settings'),
          headers: {
            'Authorization': 'Bearer ${widget.authToken}',
            'Accept-Language': _ja ? 'ja' : 'en',
          },
        ),
      ]);
      for (final response in responses) {
        if (response.statusCode != 200) {
          throw Exception('HTTP ${response.statusCode}: ${response.body}');
        }
      }
      final jobs = (jsonDecode(responses[0].body) as List<dynamic>)
          .map((item) => PayrollJob.fromJson(item as Map<String, dynamic>))
          .toList();
      final bonuses = (jsonDecode(responses[1].body) as List<dynamic>)
          .map((item) => PayrollBonus.fromJson(item as Map<String, dynamic>))
          .toList();
      final settings = UserAppSettings.fromJson(
        jsonDecode(responses[2].body) as Map<String, dynamic>,
      );
      await settings.saveToCache();
      if (!mounted) return;
      setState(() {
        _jobs = jobs;
        _bonuses = bonuses;
        _taxEnabled = settings.taxEnabled;
        _targetPeriod = settings.payrollTargetPeriod;
        _taxRateController.text = settings.taxRatePercent.toStringAsFixed(2);
        _deductionController.text = settings.fixedMonthlyDeduction
            .toStringAsFixed(_yen ? 0 : 2);
        _targetController.text = (settings.payrollTargetPeriod == 'YEARLY'
                ? settings.payrollTargetAmount * 12
                : settings.payrollTargetAmount)
            .toStringAsFixed(_yen ? 0 : 2);
        _isLoading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error.toString();
        _isLoading = false;
      });
    }
  }

  String _money(double amount) => NumberFormat.currency(
    locale: _ja ? 'ja_JP' : 'en_US',
    name: widget.currency,
    symbol: _symbol,
    decimalDigits: _yen ? 0 : 2,
  ).format(amount);

  String _salaryLabel(String type) => _ja
      ? switch (type) {
          'YEARLY' => '年俸',
          'MONTHLY' => '月給',
          'DAILY' => '日給',
          _ => '時給',
        }
      : switch (type) {
          'YEARLY' => 'Yearly',
          'MONTHLY' => 'Monthly',
          'DAILY' => 'Daily',
          _ => 'Hourly',
        };

  String _transportLabel(String type) => _ja
      ? switch (type) {
          'PER_SHIFT' => '1回あたり',
          'MONTHLY' => '月額',
          _ => 'なし',
        }
      : switch (type) {
          'PER_SHIFT' => 'Per Shift',
          'MONTHLY' => 'Monthly',
          _ => 'None',
        };

  Future<String?> _pickOption(String title, List<(String, String)> options) {
    return showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        title: Text(title),
        actions: [
          for (final option in options)
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(context, option.$1),
              child: Text(option.$2),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: Text(_ja ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
  }

  Future<void> _showJobForm({PayrollJob? job}) async {
    final title = TextEditingController(text: job?.title ?? '');
    final place = TextEditingController(text: job?.place ?? '');
    final salary = TextEditingController(
      text: job?.salaryAmount.toStringAsFixed(_yen ? 0 : 2) ?? '',
    );
    final transport = TextEditingController(
      text: job?.transportAmount.toStringAsFixed(_yen ? 0 : 2) ?? '0',
    );
    final taxRate = TextEditingController(
      text: job?.taxRatePercent?.toStringAsFixed(2) ??
          _taxRateController.text,
    );
    var salaryType = job?.salaryType ?? 'HOURLY';
    var transportType = job?.transportType ?? 'NONE';
    var saving = false;
    String? error;

    final saved = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => _formSheet(
          context,
          title: job == null
              ? (_ja ? '新規勤務先を追加' : 'Add New Job')
              : (_ja ? '勤務先を編集' : 'Edit Job'),
          saving: saving,
          error: error,
          onCancel: () => Navigator.pop(sheetContext, false),
          onSave: () async {
            final amount = double.tryParse(salary.text.trim());
            final transportAmount = double.tryParse(transport.text.trim());
            final parsedTaxRate = double.tryParse(taxRate.text.trim());
            if (title.text.trim().isEmpty ||
                !isWithinInputLimit(title.text, jobTitleMaxLength) ||
                !isWithinInputLimit(place.text, jobPlaceMaxLength) ||
                amount == null ||
                !amount.isFinite ||
                amount < 0 ||
                transportAmount == null ||
                !transportAmount.isFinite ||
                transportAmount < 0 ||
                parsedTaxRate == null ||
                !parsedTaxRate.isFinite ||
                parsedTaxRate < 0 ||
                parsedTaxRate > 100) {
              setSheetState(() {
                error = _ja
                    ? 'タイトルと有効な金額、0〜100%の税率を入力してください'
                    : 'Enter a title, valid amounts, and a tax rate from 0 to 100%';
              });
              return;
            }
            setSheetState(() {
              saving = true;
              error = null;
            });
            try {
              final response = job == null
                  ? await http.post(
                      Uri.parse('${widget.backendBaseUrl}/api/jobs'),
                      headers: _headers,
                      body: jsonEncode({
                        'title': sanitizeInputText(title.text),
                        'place': sanitizeInputText(place.text),
                        'salaryType': salaryType,
                        'salaryAmount': amount,
                        'transportType': transportType,
                        'transportAmount': transportAmount,
                        'taxRatePercent': parsedTaxRate,
                      }),
                    )
                  : await http.put(
                      Uri.parse('${widget.backendBaseUrl}/api/jobs/${job.id}'),
                      headers: _headers,
                      body: jsonEncode({
                        'title': sanitizeInputText(title.text),
                        'place': sanitizeInputText(place.text),
                        'salaryType': salaryType,
                        'salaryAmount': amount,
                        'transportType': transportType,
                        'transportAmount': transportAmount,
                        'taxRatePercent': parsedTaxRate,
                      }),
                    );
              if (response.statusCode != 200 && response.statusCode != 201) {
                throw Exception(
                  'HTTP ${response.statusCode}: ${response.body}',
                );
              }
              if (sheetContext.mounted) Navigator.pop(sheetContext, true);
            } catch (e) {
              setSheetState(() {
                saving = false;
                error = _ja ? '勤務先を保存できませんでした: $e' : 'Could not save job: $e';
              });
            }
          },
          children: [
            _input(
              title,
              _ja ? 'タイトル / 職種' : 'Title',
              textCapitalization: TextCapitalization.words,
              maxLength: jobTitleMaxLength,
            ),
            _input(
              place,
              _ja ? '勤務先 / 場所' : 'Place',
              textCapitalization: TextCapitalization.words,
              maxLength: jobPlaceMaxLength,
            ),
            _selector(
              _ja ? '給与形態' : 'Salary Type',
              _salaryLabel(salaryType),
              () async {
                final selected =
                    await _pickOption(_ja ? '給与形態' : 'Salary Type', [
                      ('YEARLY', _ja ? '年俸' : 'Yearly'),
                      ('MONTHLY', _ja ? '月給' : 'Monthly'),
                      ('DAILY', _ja ? '日給' : 'Daily'),
                      ('HOURLY', _ja ? '時給' : 'Hourly'),
                    ]);
                if (selected != null) {
                  setSheetState(() => salaryType = selected);
                }
              },
            ),
            _input(
              salary,
              _ja ? '給与額' : 'Salary Amount',
              prefix: _symbol,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            _selector(
              _ja ? '交通費設定' : 'Transportation Fee',
              _transportLabel(transportType),
              () async {
                final selected =
                    await _pickOption(_ja ? '交通費設定' : 'Transportation Fee', [
                      ('NONE', _ja ? 'なし' : 'None'),
                      ('PER_SHIFT', _ja ? '1回あたり' : 'Per Shift'),
                      ('MONTHLY', _ja ? '月額' : 'Monthly'),
                    ]);
                if (selected != null) {
                  setSheetState(() => transportType = selected);
                }
              },
            ),
            if (transportType != 'NONE')
              _input(
                transport,
                _ja ? '交通費' : 'Transportation Amount',
                prefix: _symbol,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
              ),
            _input(
              taxRate,
              _ja ? '所得税率（%）' : 'Income Tax (%)',
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
          ],
        ),
      ),
    );
    title.dispose();
    place.dispose();
    salary.dispose();
    transport.dispose();
    taxRate.dispose();
    if (saved == true) {
      try {
        await _loadJobsOnly();
      } catch (e) {
        _showMessage(
          _ja ? '勤務先を再読み込みできませんでした: $e' : 'Could not refresh jobs: $e',
        );
      }
    }
  }

  Future<void> _showBonusForm({PayrollBonus? bonus}) async {
    final title = TextEditingController(
      text: bonus?.title ?? (_ja ? 'ボーナス給与' : 'Bonus'),
    );
    final amount = TextEditingController(
      text: bonus?.amount.toStringAsFixed(_yen ? 0 : 2) ?? '',
    );
    final memo = TextEditingController(text: bonus?.memo ?? '');
    var date = bonus?.bonusDate ?? DateTime.now();
    int? jobId = bonus?.jobId;
    var saving = false;
    String? error;

    final saved = await showCupertinoModalPopup<bool>(
      context: context,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) => _formSheet(
          context,
          title: bonus == null
              ? (_ja ? 'ボーナス給与を追加' : 'Add Bonus Pay')
              : (_ja ? 'ボーナス給与を編集' : 'Edit Bonus Pay'),
          saving: saving,
          error: error,
          onCancel: () => Navigator.pop(sheetContext, false),
          onSave: () async {
            final parsedAmount = double.tryParse(amount.text.trim());
            if (parsedAmount == null ||
                !parsedAmount.isFinite ||
                parsedAmount < 0) {
              setSheetState(() {
                error = _ja ? '有効な支給額を入力してください' : 'Enter a valid amount';
              });
              return;
            }
            setSheetState(() {
              saving = true;
              error = null;
            });
            try {
              final response = bonus == null
                  ? await http.post(
                      Uri.parse('${widget.backendBaseUrl}/api/bonuses'),
                      headers: _headers,
                      body: jsonEncode({
                        'title': sanitizeInputText(title.text).isEmpty
                            ? (_ja ? 'ボーナス給与' : 'Bonus')
                            : sanitizeInputText(title.text),
                        'amount': parsedAmount,
                        'bonusDate': DateFormat('yyyy-MM-dd').format(date),
                        'jobId': jobId,
                        'memo': sanitizeInputText(memo.text),
                      }),
                    )
                  : await http.put(
                      Uri.parse(
                        '${widget.backendBaseUrl}/api/bonuses/${bonus.id}',
                      ),
                      headers: _headers,
                      body: jsonEncode({
                        'title': sanitizeInputText(title.text).isEmpty
                            ? (_ja ? 'ボーナス給与' : 'Bonus')
                            : sanitizeInputText(title.text),
                        'amount': parsedAmount,
                        'bonusDate': DateFormat('yyyy-MM-dd').format(date),
                        'jobId': jobId,
                        'memo': sanitizeInputText(memo.text),
                      }),
                    );
              if (response.statusCode != 200 && response.statusCode != 201) {
                throw Exception(
                  'HTTP ${response.statusCode}: ${response.body}',
                );
              }
              if (sheetContext.mounted) Navigator.pop(sheetContext, true);
            } catch (e) {
              setSheetState(() {
                saving = false;
                error = _ja
                    ? 'ボーナスを保存できませんでした: $e'
                    : 'Could not save bonus: $e';
              });
            }
          },
          children: [
            _input(
              title,
              _ja ? 'タイトル' : 'Title',
              maxLength: bonusTitleMaxLength,
            ),
            _input(
              amount,
              _ja ? '支給額' : 'Amount',
              prefix: _symbol,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
            ),
            _selector(
              _ja ? '支給日' : 'Date',
              _ja
                  ? DateFormat('yyyy年M月d日', 'ja').format(date)
                  : DateFormat('MMM d, yyyy').format(date),
              () async {
                final picked = await _pickDate(date);
                if (picked != null) setSheetState(() => date = picked);
              },
            ),
            _selector(
              _ja ? '勤務先（任意）' : 'Job (Optional)',
              _jobs
                      .where((job) => job.id == jobId)
                      .map((job) => job.title)
                      .firstOrNull ??
                  (_ja ? 'なし' : 'None'),
              () async {
                final options = <(String, String)>[
                  ('', _ja ? 'なし' : 'None'),
                  for (final job in _jobs) (job.id.toString(), job.title),
                ];
                final selected = await _pickOption(
                  _ja ? '勤務先' : 'Job',
                  options,
                );
                if (selected != null) {
                  setSheetState(
                    () => jobId = selected.isEmpty ? null : int.parse(selected),
                  );
                }
              },
            ),
            _input(
              memo,
              _ja ? 'メモ' : 'Notes',
              maxLines: 3,
              maxLength: bonusNotesMaxLength,
            ),
          ],
        ),
      ),
    );
    title.dispose();
    amount.dispose();
    memo.dispose();
    if (saved == true) {
      try {
        await _loadBonusesOnly();
      } catch (e) {
        _showMessage(
          _ja ? 'ボーナスを再読み込みできませんでした: $e' : 'Could not refresh bonuses: $e',
        );
      }
    }
  }

  Future<DateTime?> _pickDate(DateTime initial) {
    var selected = initial;
    return showCupertinoModalPopup<DateTime>(
      context: context,
      builder: (context) => SafeArea(
        top: false,
        child: Container(
          height: 280,
          color: _palette.surface,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(_ja ? 'キャンセル' : 'Cancel'),
                  ),
                  CupertinoButton(
                    onPressed: () => Navigator.pop(context, selected),
                    child: Text(_ja ? '完了' : 'Done'),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoDatePicker(
                  mode: CupertinoDatePickerMode.date,
                  initialDateTime: initial,
                  onDateTimeChanged: (value) => selected = value,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _loadJobsOnly() async {
    final response = await getPayrollResourceWithRetry(
      Uri.parse('${widget.backendBaseUrl}/api/jobs'),
      headers: _headers,
    );
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}: ${response.body}');
    }
    if (!mounted) return;
    setState(() {
      _jobs = (jsonDecode(response.body) as List<dynamic>)
          .map((item) => PayrollJob.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<void> _loadBonusesOnly() async {
    final response = await getPayrollResourceWithRetry(
      Uri.parse('${widget.backendBaseUrl}/api/bonuses'),
      headers: _headers,
    );
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}: ${response.body}');
    }
    if (!mounted) return;
    setState(() {
      _bonuses = (jsonDecode(response.body) as List<dynamic>)
          .map((item) => PayrollBonus.fromJson(item as Map<String, dynamic>))
          .toList();
    });
  }

  Future<void> _saveTaxSettings() async {
    final taxRate = double.tryParse(_taxRateController.text.trim());
    final deduction = double.tryParse(_deductionController.text.trim());
    final target = double.tryParse(_targetController.text.trim());
    if (taxRate == null ||
        !taxRate.isFinite ||
        taxRate < 0 ||
        taxRate > 100 ||
        deduction == null ||
        !deduction.isFinite ||
        deduction < 0 ||
        target == null ||
        !target.isFinite ||
        target < 0) {
      _showMessage(
        _ja
            ? '税率は0〜100%、控除額と目標額は0以上で入力してください。'
            : 'Enter a tax rate from 0–100% and non-negative deduction and target amounts.',
      );
      return;
    }
    setState(() => _isSavingTax = true);
    try {
      final response = await http.put(
        Uri.parse('${widget.backendBaseUrl}/api/user/settings'),
        headers: _headers,
        body: jsonEncode({
          'taxEnabled': _taxEnabled,
          'taxRatePercent': taxRate,
          'fixedMonthlyDeduction': deduction,
          'payrollTargetAmount': _targetPeriod == 'YEARLY' ? target / 12 : target,
          'payrollTargetPeriod': _targetPeriod,
        }),
      );
      if (response.statusCode != 200) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      await UserAppSettings.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      ).saveToCache();
      if (mounted) {
        setState(() {
          _targetController.text = target.toStringAsFixed(_yen ? 0 : 2);
        });
      }
      _showMessage(_ja ? '税金・給与設定を保存しました。' : 'Payroll settings saved.');
    } catch (e) {
      _showMessage(_ja ? '設定を保存できませんでした: $e' : 'Could not save settings: $e');
    } finally {
      if (mounted) setState(() => _isSavingTax = false);
    }
  }

  Future<void> _deleteJob(PayrollJob job) async {
    final confirmed = await _confirmDelete(
      _ja ? '勤務先を削除しますか？' : 'Delete this job?',
      _ja
          ? '関連するシフトとボーナスの勤務先リンクも解除されます。'
          : 'Linked shifts and bonuses will be unlinked.',
    );
    if (confirmed != true) return;
    try {
      final response = await http.delete(
        Uri.parse('${widget.backendBaseUrl}/api/jobs/${job.id}'),
        headers: _headers,
      );
      if (response.statusCode != 204) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      await _loadJobsOnly();
      await _loadBonusesOnly();
    } catch (e) {
      _showMessage(_ja ? '勤務先を削除できませんでした: $e' : 'Could not delete job: $e');
    }
  }

  Future<void> _deleteBonus(PayrollBonus bonus) async {
    final confirmed = await _confirmDelete(
      _ja ? 'ボーナス給与を削除しますか？' : 'Delete this bonus pay?',
      bonus.title,
    );
    if (confirmed != true) return;
    try {
      final response = await http.delete(
        Uri.parse('${widget.backendBaseUrl}/api/bonuses/${bonus.id}'),
        headers: _headers,
      );
      if (response.statusCode != 204) {
        throw Exception('HTTP ${response.statusCode}: ${response.body}');
      }
      await _loadBonusesOnly();
    } catch (e) {
      _showMessage(_ja ? 'ボーナスを削除できませんでした: $e' : 'Could not delete bonus: $e');
    }
  }

  Future<bool?> _confirmDelete(String title, String message) {
    return showCupertinoDialog<bool>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(title),
        content: Padding(
          padding: const EdgeInsets.only(top: 8),
          child: Text(message),
        ),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context, false),
            child: Text(_ja ? 'キャンセル' : 'Cancel'),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () => Navigator.pop(context, true),
            child: Text(_ja ? '削除' : 'Delete'),
          ),
        ],
      ),
    );
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Widget _formSheet(
    BuildContext context, {
    required String title,
    required bool saving,
    required String? error,
    required VoidCallback onCancel,
    required VoidCallback onSave,
    required List<Widget> children,
  }) {
    return AnimatedPadding(
      duration: const Duration(milliseconds: 180),
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SafeArea(
        top: false,
        child: Material(
          color: _palette.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .9,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      width: 36,
                      height: 5,
                      decoration: BoxDecoration(
                        color: _palette.hairline,
                        borderRadius: BorderRadius.circular(3),
                      ),
                    ),
                  ),
                  Row(
                    children: [
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: saving ? null : onCancel,
                        child: Text(_ja ? 'キャンセル' : 'Cancel'),
                      ),
                      Expanded(
                        child: Text(
                          title,
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: saving ? null : onSave,
                        child: saving
                            ? const CupertinoActivityIndicator()
                            : Text(
                                _ja ? '保存' : 'Save',
                                style: TextStyle(color: _red),
                              ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...[
                    for (var index = 0; index < children.length; index++) ...[
                      if (index > 0) const SizedBox(height: 10),
                      children[index],
                    ],
                  ],
                  if (error != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      error,
                      style: TextStyle(color: _red, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _input(
    TextEditingController controller,
    String placeholder, {
    String? prefix,
    TextInputType? keyboardType,
    TextCapitalization textCapitalization = TextCapitalization.none,
    int maxLines = 1,
    int? maxLength,
  }) {
    return CupertinoTextField(
      controller: controller,
      placeholder: placeholder,
      prefix: prefix == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(prefix, style: TextStyle(color: _secondary)),
            ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      maxLines: maxLines,
      maxLength: maxLength,
      maxLengthEnforcement: maxLength == null
          ? null
          : MaxLengthEnforcement.enforced,
      inputFormatters: [
        const SafeTextInputFormatter(),
        if (maxLength != null) CodePointLengthFormatter(maxLength),
        if (keyboardType != null)
          FilteringTextInputFormatter.allow(RegExp(r'^\d*\.?\d{0,2}')),
      ],
      decoration: BoxDecoration(
        color: _grouped,
        borderRadius: BorderRadius.circular(10),
      ),
    );
  }

  Widget _selector(String label, String value, VoidCallback onTap) {
    return CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
      color: _grouped,
      borderRadius: BorderRadius.circular(10),
      onPressed: onTap,
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: _palette.text, fontSize: 14),
            ),
          ),
          Text(value, style: TextStyle(color: _secondary, fontSize: 14)),
          const SizedBox(width: 6),
          Icon(
            CupertinoIcons.chevron_up_chevron_down,
            size: 14,
            color: _secondary,
          ),
        ],
      ),
    );
  }

  Widget _sectionTitle(String title, String? action, VoidCallback onAction) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 2, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title.toUpperCase(),
              style: TextStyle(
                color: _secondary,
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: .5,
              ),
            ),
          ),
          if (action != null)
            CupertinoButton(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              minimumSize: const Size(44, 44),
              onPressed: onAction,
              child: Text(
                action,
                style: TextStyle(color: _red, fontSize: 14),
              ),
            ),
        ],
      ),
    );
  }

  Widget _card(Widget child) => Container(
    decoration: BoxDecoration(
      color: _palette.surface,
      borderRadius: BorderRadius.circular(14),
    ),
    child: child,
  );

  Widget _jobTile(PayrollJob job) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Row(
      children: [
        Icon(CupertinoIcons.briefcase_fill, color: _red, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                job.title,
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              if (job.place.isNotEmpty)
                Text(
                  job.place,
                  style: TextStyle(color: _secondary, fontSize: 12),
                ),
              const SizedBox(height: 3),
              Text(
                '${_salaryLabel(job.salaryType)} • ${_money(job.salaryAmount)}'
                ' • ${_transportLabel(job.transportType)}'
                '${job.transportType == 'NONE' ? '' : ' ${_money(job.transportAmount)}'}'
                ' • ${_ja ? '税率' : 'Tax'} '
                '${(job.taxRatePercent ?? (double.tryParse(_taxRateController.text) ?? 0)).toStringAsFixed(2)}%',
                style: TextStyle(color: _secondary, fontSize: 12),
              ),
            ],
          ),
        ),
        CupertinoButton(
          padding: const EdgeInsets.all(6),
          onPressed: () => _showJobForm(job: job),
          child: Icon(CupertinoIcons.pencil, size: 18, color: _secondary),
        ),
        CupertinoButton(
          padding: const EdgeInsets.all(6),
          onPressed: () => _deleteJob(job),
          child: Icon(CupertinoIcons.trash, size: 18, color: _red),
        ),
      ],
    ),
  );

  Widget _bonusTile(PayrollBonus bonus) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    child: Row(
      children: [
        Icon(CupertinoIcons.gift_fill, color: _red, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                bonus.title,
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              Text(
                '${_ja ? DateFormat('yyyy年M月d日', 'ja').format(bonus.bonusDate) : DateFormat('MMM d, yyyy').format(bonus.bonusDate)}'
                '${bonus.jobId == null ? '' : ' • ${_jobs.where((job) => job.id == bonus.jobId).map((job) => job.title).firstOrNull ?? ''}'}',
                style: TextStyle(color: _secondary, fontSize: 12),
              ),
              if (bonus.memo.isNotEmpty)
                Text(
                  bonus.memo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: _secondary, fontSize: 12),
                ),
            ],
          ),
        ),
        Text(
          _money(bonus.amount),
          style: TextStyle(fontWeight: FontWeight.w600),
        ),
        CupertinoButton(
          padding: const EdgeInsets.all(6),
          onPressed: () => _showBonusForm(bonus: bonus),
          child: Icon(CupertinoIcons.pencil, size: 18, color: _secondary),
        ),
        CupertinoButton(
          padding: const EdgeInsets.all(6),
          onPressed: () => _deleteBonus(bonus),
          child: Icon(CupertinoIcons.trash, size: 18, color: _red),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _grouped,
      appBar: AppBar(
        title: Text(_ja ? '勤務先設定' : 'Job Settings'),
        backgroundColor: _palette.surface,
        foregroundColor: _palette.text,
        elevation: 0,
        scrolledUnderElevation: 0,
        surfaceTintColor: Colors.transparent,
        centerTitle: true,
      ),
      bottomNavigationBar: _isLoading || _loadError != null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: CupertinoButton.filled(
                  onPressed: () => _showJobForm(),
                  child: Text(
                    _ja ? '+ 新規勤務先を追加' : '+ Add New Job',
                  ),
                ),
              ),
            ),
      body: _isLoading
          ? const Center(child: CupertinoActivityIndicator())
          : _loadError != null
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _ja
                          ? '設定を読み込めませんでした: $_loadError'
                          : 'Could not load settings: $_loadError',
                    ),
                    CupertinoButton(
                      onPressed: _loadAll,
                      child: Text(_ja ? '再試行' : 'Retry'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                _sectionTitle(
                  _ja ? '勤務先設定' : 'Jobs',
                  null,
                  () {},
                ),
                _card(
                  _jobs.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _ja ? '勤務先がありません。' : 'No saved jobs.',
                            style: TextStyle(color: _secondary),
                          ),
                        )
                      : Column(
                          children: [
                            for (var i = 0; i < _jobs.length; i++) ...[
                              _jobTile(_jobs[i]),
                              if (i < _jobs.length - 1)
                                Divider(height: 1, indent: 44),
                            ],
                          ],
                        ),
                ),
                _sectionTitle(
                  _ja ? 'ボーナス給与' : 'Bonus Pay',
                  _ja ? '+ 追加' : '+ Add',
                  () => _showBonusForm(),
                ),
                _card(
                  _bonuses.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(16),
                          child: Text(
                            _ja ? 'ボーナス給与がありません。' : 'No bonus pay records.',
                            style: TextStyle(color: _secondary),
                          ),
                        )
                      : Column(
                          children: [
                            for (var i = 0; i < _bonuses.length; i++) ...[
                              _bonusTile(_bonuses[i]),
                              if (i < _bonuses.length - 1)
                                Divider(height: 1, indent: 44),
                            ],
                          ],
                        ),
                ),
                _sectionTitle(_ja ? '税金・源泉徴収設定' : 'Tax Settings', '', () {}),
                _card(
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _ja ? '税金計算を有効にする' : 'Enable tax calculation',
                              ),
                            ),
                            CupertinoSwitch(
                              value: _taxEnabled,
                              activeTrackColor: _red,
                              onChanged: (value) =>
                                  setState(() => _taxEnabled = value),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        _input(
                          _taxRateController,
                          _ja ? '税率（%）' : 'Tax Rate (%)',
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _input(
                          _deductionController,
                          _ja ? '固定月額控除' : 'Fixed Monthly Deduction',
                          prefix: _symbol,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _input(
                          _targetController,
                          _targetPeriod == 'YEARLY'
                              ? (_ja ? '年間給与目標額' : 'Yearly Payroll Target')
                              : (_ja ? '月間給与目標額' : 'Monthly Payroll Target'),
                          prefix: _symbol,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                        ),
                        const SizedBox(height: 10),
                        _selector(
                          _ja ? '目標期間' : 'Target Period',
                          _targetPeriod == 'YEARLY'
                              ? (_ja ? '年次' : 'Yearly')
                              : (_ja ? '月次' : 'Monthly'),
                          () async {
                            final selected = await _pickOption(
                              _ja ? '目標期間' : 'Target Period',
                              [
                                ('MONTHLY', _ja ? '月次' : 'Monthly'),
                                ('YEARLY', _ja ? '年次' : 'Yearly'),
                              ],
                            );
                            if (selected == null || selected == _targetPeriod) {
                              return;
                            }
                            final currentAmount =
                                double.tryParse(_targetController.text.trim()) ??
                                0;
                            setState(() {
                              _targetPeriod = selected;
                              _targetController.text =
                                  (selected == 'YEARLY'
                                          ? currentAmount * 12
                                          : currentAmount / 12)
                                      .toStringAsFixed(_yen ? 0 : 2);
                            });
                          },
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerRight,
                          child: CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            onPressed: _isSavingTax ? null : _saveTaxSettings,
                            child: _isSavingTax
                                ? const CupertinoActivityIndicator()
                                : Text(
                                    _ja ? '保存' : 'Save',
                                    style: TextStyle(color: _red),
                                  ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
