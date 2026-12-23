import 'dart:convert';

import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/trial_mode_service.dart';
import 'package:calendar_frontend/backend_availability_service.dart';
import 'package:flutter/cupertino.dart';
import 'package:intl/intl.dart';

class CalendarJobSelection {
  final PayrollJob? job;

  const CalendarJobSelection.singleShift() : job = null;
  const CalendarJobSelection.registered(PayrollJob job) : job = job;

  bool get isSingleShift => job == null;
}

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

Future<CalendarJobSelection?> showCalendarJobSelector({
  required BuildContext context,
  required String backendBaseUrl,
  required String authToken,
  required String currency,
  required bool isJapanese,
}) async {
  late final List<PayrollJob> jobs;
  if (TrialModeService().isTrialMode) {
    jobs = List<PayrollJob>.from(TrialModeService().jobs);
  } else {
    final response = await BackendHttpClient.get(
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
    jobs = (jsonDecode(response.body) as List<dynamic>)
        .map((item) => PayrollJob.fromJson(item as Map<String, dynamic>))
        .toList();
  }
  if (!context.mounted) return null;
  final selected = await showCupertinoModalPopup<String>(
    context: context,
    builder: (context) => CupertinoActionSheet(
      title: Text(isJapanese ? '勤務先を選択' : 'Select Job'),
      message: jobs.isEmpty
          ? Text(
              isJapanese
                  ? '登録済みの勤務先がありません。単発シフトを選択できます。'
                  : 'No registered workplaces. You can still add a single shift.',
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
          onPressed: () => Navigator.pop(context, 'single'),
          child: Text(
            isJapanese ? '単発（勤務先に紐付けない）' : 'Single / Unlinked Shift',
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
  if (selected == 'single') return const CalendarJobSelection.singleShift();
  final selectedId = int.tryParse(selected);
  for (final job in jobs) {
    if (job.id == selectedId) return CalendarJobSelection.registered(job);
  }
  throw StateError('Selected job was not present in the loaded job list');
}
