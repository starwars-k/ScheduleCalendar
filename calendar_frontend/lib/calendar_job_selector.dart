import 'dart:convert';

import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/input_limits.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';

String _salaryLabel(String salaryType, bool isJapanese) {
  if (isJapanese) {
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

String _salarySummary(PayrollJob job, String currency, bool isJapanese) {
  final isYen = currency == 'JPY';
  final amount = NumberFormat.currency(
    locale: isJapanese ? 'ja_JP' : 'en_US',
    name: currency,
    symbol: isYen ? '¥' : '\$',
    decimalDigits: isYen ? 0 : 2,
  ).format(job.salaryAmount);
  final unit = switch (job.salaryType) {
    'YEARLY' => isJapanese ? '/年' : '/ yr',
    'MONTHLY' => isJapanese ? '/月' : '/ mo',
    'DAILY' => isJapanese ? '/日' : '/ day',
    _ => isJapanese ? '/時間' : '/ hr',
  };
  return '${_salaryLabel(job.salaryType, isJapanese)} • $amount $unit';
}

Future<PayrollJob?> showCalendarJobSelector({
  required BuildContext context,
  required String backendBaseUrl,
  required String authToken,
  required String currency,
  required bool isJapanese,
}) async {
  final response = await http.get(
    Uri.parse('$backendBaseUrl/api/jobs'),
    headers: {
      'Authorization': 'Bearer $authToken',
      'Accept-Language': isJapanese ? 'ja' : 'en',
    },
  );
  if (response.statusCode != 200) {
    throw Exception('HTTP ${response.statusCode}: ${response.body}');
  }
  if (!context.mounted) return null;
  final jobs = (jsonDecode(response.body) as List<dynamic>)
      .map((item) => PayrollJob.fromJson(item as Map<String, dynamic>))
      .toList();
  final selected = await showCupertinoModalPopup<String>(
    context: context,
    builder: (context) => CupertinoActionSheet(
      title: Text(isJapanese ? '勤務先を選択' : 'Select Job'),
      message: jobs.isEmpty
          ? Text(
              isJapanese
                  ? '勤務先がありません。新しい勤務先を作成してください。'
                  : 'No saved jobs. Create one to add a linked shift.',
            )
          : null,
      actions: [
        for (final job in jobs)
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context, job.id.toString()),
            child: Column(
              children: [
                Text(
                  '${job.title}${job.place.isEmpty ? '' : ' • ${job.place}'}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 3),
                Text(
                  _salarySummary(job, currency, isJapanese),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: CupertinoColors.secondaryLabel,
                    fontSize: 13,
                  ),
                ),
              ],
            ),
          ),
        CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context, 'create'),
          child: Text(
            isJapanese ? '+ 新規勤務先を作成' : '+ New Job',
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      ],
      cancelButton: CupertinoActionSheetAction(
        onPressed: () => Navigator.pop(context),
        child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
      ),
    ),
  );
  if (selected == null || !context.mounted) return null;
  if (selected == 'create') {
    return showCreateCalendarJobSheet(
      context: context,
      backendBaseUrl: backendBaseUrl,
      authToken: authToken,
      currency: currency,
      isJapanese: isJapanese,
    );
  }
  final selectedId = int.tryParse(selected);
  for (final job in jobs) {
    if (job.id == selectedId) return job;
  }
  throw StateError('Selected job was not present in the loaded job list');
}

Future<PayrollJob?> showCreateCalendarJobSheet({
  required BuildContext context,
  required String backendBaseUrl,
  required String authToken,
  required String currency,
  required bool isJapanese,
}) async {
  final palette = AppThemePalette.of(context);
  final titleController = TextEditingController();
  final placeController = TextEditingController();
  final amountController = TextEditingController();
  var salaryType = 'HOURLY';
  var isSaving = false;
  String? errorText;
  final isYen = currency == 'JPY';

  final job = await showCupertinoModalPopup<PayrollJob>(
    context: context,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) => AnimatedPadding(
        duration: const Duration(milliseconds: 180),
        padding: EdgeInsets.only(
          bottom: MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: SafeArea(
          top: false,
          child: Material(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(18)),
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
                          color: palette.hairline,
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
                              : () => Navigator.pop(sheetContext),
                          child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                        ),
                        Expanded(
                          child: Text(
                            isJapanese ? '新規勤務先を追加' : 'Add New Job',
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
                                  final title = sanitizeInputText(
                                    titleController.text,
                                  );
                                  final amount = double.tryParse(
                                    amountController.text.trim(),
                                  );
                                  if (title.isEmpty ||
                                      !isWithinInputLimit(
                                        title,
                                        jobTitleMaxLength,
                                      ) ||
                                      !isWithinInputLimit(
                                        placeController.text,
                                        jobPlaceMaxLength,
                                      ) ||
                                      amount == null ||
                                      !amount.isFinite ||
                                      amount < 0) {
                                    setSheetState(() {
                                      errorText = isJapanese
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
                                    final response = await http.post(
                                      Uri.parse('$backendBaseUrl/api/jobs'),
                                      headers: {
                                        'Authorization': 'Bearer $authToken',
                                        'Content-Type': 'application/json',
                                        'Accept-Language': isJapanese
                                            ? 'ja'
                                            : 'en',
                                      },
                                      body: jsonEncode({
                                        'title': title,
                                        'place': sanitizeInputText(
                                          placeController.text,
                                        ),
                                        'salaryType': salaryType,
                                        'salaryAmount': amount,
                                      }),
                                    );
                                    if (response.statusCode != 201) {
                                      throw Exception(
                                        'HTTP ${response.statusCode}: ${response.body}',
                                      );
                                    }
                                    final created = PayrollJob.fromJson(
                                      jsonDecode(response.body)
                                          as Map<String, dynamic>,
                                    );
                                    if (sheetContext.mounted) {
                                      Navigator.pop(sheetContext, created);
                                    }
                                  } catch (error) {
                                    setSheetState(() {
                                      isSaving = false;
                                      errorText = isJapanese
                                          ? '勤務先を保存できませんでした: $error'
                                          : 'Could not save job: $error';
                                    });
                                  }
                                },
                          child: isSaving
                              ? const CupertinoActivityIndicator()
                              : Text(
                                  isJapanese ? '保存' : 'Save',
                                  style: TextStyle(
                                    color: palette.accent,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _CalendarJobTextField(
                      controller: titleController,
                      label: isJapanese ? 'タイトル / 職種' : 'Title',
                      placeholder: isJapanese ? '職種' : 'Job title',
                      maxLength: jobTitleMaxLength,
                    ),
                    const SizedBox(height: 12),
                    _CalendarJobTextField(
                      controller: placeController,
                      label: isJapanese ? '勤務先 / 場所' : 'Place',
                      placeholder: isJapanese
                          ? '勤務先または場所'
                          : 'Workplace or location',
                      maxLength: jobPlaceMaxLength,
                    ),
                    const SizedBox(height: 12),
                    _CalendarJobSelectorField(
                      label: isJapanese ? '給与形態' : 'Salary Type',
                      value: _salaryLabel(salaryType, isJapanese),
                      onTap: () async {
                        final selected = await showCupertinoModalPopup<String>(
                          context: context,
                          builder: (context) => CupertinoActionSheet(
                            title: Text(isJapanese ? '給与形態' : 'Salary Type'),
                            actions: [
                              for (final type in [
                                'YEARLY',
                                'MONTHLY',
                                'DAILY',
                                'HOURLY',
                              ])
                                CupertinoActionSheetAction(
                                  onPressed: () => Navigator.pop(context, type),
                                  child: Text(_salaryLabel(type, isJapanese)),
                                ),
                            ],
                            cancelButton: CupertinoActionSheetAction(
                              onPressed: () => Navigator.pop(context),
                              child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                            ),
                          ),
                        );
                        if (selected != null) {
                          setSheetState(() => salaryType = selected);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    _CalendarJobTextField(
                      controller: amountController,
                      label: isJapanese ? '給与額' : 'Salary Amount',
                      placeholder: isYen ? '0' : '0.00',
                      prefix: isYen ? '¥' : '\$',
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      inputFormatters: [
                        FilteringTextInputFormatter.allow(
                          isYen ? RegExp(r'^\d*') : RegExp(r'^\d*\.?\d{0,2}'),
                        ),
                      ],
                    ),
                    if (errorText != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        errorText!,
                        style: TextStyle(color: palette.accent, fontSize: 13),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  titleController.dispose();
  placeController.dispose();
  amountController.dispose();
  return job;
}

class _CalendarJobTextField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String placeholder;
  final String? prefix;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final int? maxLength;

  const _CalendarJobTextField({
    required this.controller,
    required this.label,
    required this.placeholder,
    this.prefix,
    this.keyboardType,
    this.inputFormatters,
    this.maxLength,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: palette.secondaryText,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
          decoration: BoxDecoration(
            color: palette.groupedBackground,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              if (prefix != null) ...[
                Text(prefix!, style: const TextStyle(fontSize: 16)),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: CupertinoTextField(
                  controller: controller,
                  placeholder: placeholder,
                  keyboardType: keyboardType,
                  maxLength: maxLength,
                  maxLengthEnforcement: maxLength == null
                      ? null
                      : MaxLengthEnforcement.enforced,
                  inputFormatters: [
                    const SafeTextInputFormatter(),
                    if (maxLength != null) CodePointLengthFormatter(maxLength!),
                    ...?inputFormatters,
                  ],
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
}

class _CalendarJobSelectorField extends StatelessWidget {
  final String label;
  final String value;
  final VoidCallback onTap;

  const _CalendarJobSelectorField({
    required this.label,
    required this.value,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: palette.secondaryText,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        CupertinoButton(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          color: palette.groupedBackground,
          borderRadius: BorderRadius.circular(10),
          onPressed: onTap,
          child: Row(
            children: [
              Expanded(
                child: Text(
                  value,
                  style: TextStyle(color: palette.text, fontSize: 16),
                ),
              ),
              Icon(
                CupertinoIcons.chevron_up_chevron_down,
                color: palette.secondaryText,
                size: 16,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
