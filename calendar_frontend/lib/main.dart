import 'package:calendar_frontend/EventDetailPage.dart';
import 'package:calendar_frontend/login_page.dart';
import 'package:calendar_frontend/user_app_settings.dart';
import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/todo_list_page.dart';
import 'package:calendar_frontend/payroll_page.dart';
import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/calendar_job_selector.dart';
import 'package:calendar_frontend/settings_page.dart';
import 'package:calendar_frontend/notification_service.dart';
import 'package:calendar_frontend/custom_repeat_multi_select_sheet.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/app_icon_service.dart';
import 'package:calendar_frontend/input_limits.dart';
import 'package:calendar_frontend/inline_calendar_date_picker.dart';
import 'package:calendar_frontend/trial_mode_service.dart';
import 'package:calendar_frontend/seasonal_events_service.dart';
import 'package:calendar_frontend/birthday_celebration_dialog.dart';
import 'package:calendar_frontend/timezone_picker.dart';
import 'package:calendar_frontend/widgets/onboarding_setup_page.dart';
import 'package:calendar_frontend/backend_availability_service.dart';
import 'package:calendar_frontend/db_unavailable_page.dart';
import 'package:calendar_frontend/event_type_service.dart';

import 'package:table_calendar/table_calendar.dart';
import 'package:http/http.dart' as http;
import 'package:intl/intl.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'web_reload.dart';

import 'dart:convert';
import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

const String kBackendBaseUrl = String.fromEnvironment(
  'BACKEND_BASE_URL',
  defaultValue: 'https://calendar-backend-qhny.onrender.com',
);
final ValueNotifier<bool> globalLoading = ValueNotifier<bool>(false);

void applySavedAppIcon(UserAppSettings settings) {
  unawaited(AppIconService.apply(AppIconService.parse(settings.appIconStyle)));
}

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
    globalLoading.value = true;
    () async {
      try {
        await widget.onRefresh();
      } finally {
        globalLoading.value = false;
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

Color resolveEventTypeColor(String type, Color fallback) {
  return EventTypeService.instance.colorFor(type, fallback);
}

DateTime resolveEffectivePayday(int year, int month, int paydayDay) {
  final lastDay = DateTime(year, month + 1, 0).day;
  final day = paydayDay.clamp(1, lastDay).toInt();
  final scheduled = DateTime(year, month, day);
  return switch (scheduled.weekday) {
    DateTime.saturday => DateTime(year, month, day - 1),
    DateTime.sunday => DateTime(year, month, day - 2),
    _ => scheduled,
  };
}

DateTime _resolveCutoffDate(int year, int month, int cutoffDay) {
  final lastDay = DateTime(year, month + 1, 0).day;
  return DateTime(year, month, cutoffDay.clamp(1, lastDay).toInt());
}

DateTimeRange resolvePayPeriodForPayday({
  required int payYear,
  required int payMonth,
  required int paydayDay,
  int? cutoffDay,
}) {
  if (cutoffDay == null || cutoffDay == 0) {
    return DateTimeRange(
      start: DateTime(payYear, payMonth - 1, 1),
      end: DateTime(payYear, payMonth, 0),
    );
  }
  final cycleMonth = paydayDay > cutoffDay ? payMonth : payMonth - 1;
  final end = _resolveCutoffDate(payYear, cycleMonth, cutoffDay);
  final previousCutoff = _resolveCutoffDate(payYear, cycleMonth - 1, cutoffDay);
  return DateTimeRange(
    start: DateTime(
      previousCutoff.year,
      previousCutoff.month,
      previousCutoff.day + 1,
    ),
    end: end,
  );
}

double resolveShiftTotalPay({
  required double hourlyRate,
  required double durationHours,
  double? customTotalPay,
}) {
  if (customTotalPay != null &&
      customTotalPay.isFinite &&
      customTotalPay >= 0) {
    return customTotalPay;
  }
  return hourlyRate * durationHours;
}

bool isNoDueDateTodoEvent(DailyEvent event) =>
    event.isTodo && event.startTime == null && event.endTime == null;

String todoDueDateSectionLabel(
  DateTime date, {
  required bool isJapanese,
  DateTime? today,
}) {
  final now = DateUtils.dateOnly(today ?? DateTime.now());
  final dueDay = DateUtils.dateOnly(date);
  if (dueDay.isAtSameMomentAs(now)) {
    return isJapanese ? '今日が期限' : 'Due Today';
  }
  if (dueDay.isAtSameMomentAs(now.add(const Duration(days: 1)))) {
    return isJapanese ? '明日が期限' : 'Due Tomorrow';
  }
  return isJapanese
      ? '${dueDay.month}月${dueDay.day}日期限'
      : 'Due ${dueDay.month}/${dueDay.day}';
}

String todoNoDueDateSectionLabel({required bool isJapanese}) =>
    isJapanese ? '期限なし' : 'No Due Date';

List<DailyEvent> sortSelectedDayEvents(
  List<DailyEvent> events, {
  String timezone = 'UTC',
}) {
  final sorted = events.toList();
  sorted.sort((first, second) {
    final firstIsTop = first.isAllDay || first.isTodo;
    final secondIsTop = second.isAllDay || second.isTodo;
    if (firstIsTop != secondIsTop) {
      return firstIsTop ? -1 : 1;
    }
    return first
        .effectiveTimeInTimezone(timezone)
        .compareTo(second.effectiveTimeInTimezone(timezone));
  });
  return sorted;
}

String calendarEventTypeVisibilityPreferenceKey(String eventType) =>
    'calendar_event_type_visible_$eventType';

double estimateEventTotalPay(
  DailyEvent event,
  PayrollJob? job, {
  double? customTotalPay,
  String timezone = 'UTC',
}) {
  if (customTotalPay != null &&
      customTotalPay.isFinite &&
      customTotalPay >= 0) {
    return customTotalPay;
  }
  final start = event.startTimeInTimezone(timezone);
  final end = event.endTimeInTimezone(timezone);
  final shiftDurationMinutes =
      DateTime.utc(end.year, end.month, end.day, end.hour, end.minute)
          .difference(
            DateTime.utc(
              start.year,
              start.month,
              start.day,
              start.hour,
              start.minute,
            ),
          )
          .inMinutes;
  final durationMinutes = shiftDurationMinutes < 0 ? 0 : shiftDurationMinutes;
  final paidMinutes =
      durationMinutes - event.breakMinutes.clamp(0, durationMinutes);
  final daysInMonth = DateTime(start.year, start.month + 1, 0).day;
  final daysInYear = DateTime(
    start.year + 1,
    1,
    1,
  ).difference(DateTime(start.year, 1, 1)).inDays;
  final double salary;
  if (event.shiftSalary != null) {
    salary = event.shiftSalary!;
  } else if (job == null) {
    salary = 0;
  } else {
    salary = switch (job.salaryType) {
      'YEARLY' => job.salaryAmount / daysInYear,
      'MONTHLY' => job.salaryAmount / daysInMonth,
      'DAILY' => job.salaryAmount,
      _ => resolveShiftTotalPay(
        hourlyRate: job.salaryAmount,
        durationHours: paidMinutes / 60,
      ),
    };
  }
  final transport = job == null
      ? 0.0
      : switch (job.transportType) {
          'PER_SHIFT' => job.transportAmount,
          'MONTHLY' => job.transportAmount / daysInMonth,
          _ => 0.0,
        };
  final allowance = event.allowanceType == 'NONE' ? 0.0 : event.allowanceAmount;
  return salary + transport + allowance;
}

class WorkplacePaySettings {
  final int? cutoffDay;
  final int? paydayDay;

  const WorkplacePaySettings({this.cutoffDay, this.paydayDay});

  factory WorkplacePaySettings.fromJson(Map<String, dynamic> json) {
    int? readDay(dynamic value, int min) {
      final day = value is num ? value.toInt() : int.tryParse('$value');
      return day != null && day >= min && day <= 31 ? day : null;
    }

    final cutoff = readDay(json['cutoffDay'], 0);
    return WorkplacePaySettings(
      cutoffDay: cutoff == 0 ? null : cutoff,
      paydayDay: readDay(json['paydayDay'], 1),
    );
  }

  Map<String, dynamic> toJson() => {
    'cutoffDay': cutoffDay,
    'paydayDay': paydayDay,
  };
}

class WorkplacePayStore {
  static const prefsKey = 'workplace_pay_settings_v1';

  static Future<Map<int, WorkplacePaySettings>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      final result = <int, WorkplacePaySettings>{};
      for (final entry in decoded.entries) {
        final id = int.tryParse(entry.key);
        final value = entry.value;
        if (id != null && value is Map<String, dynamic>) {
          result[id] = WorkplacePaySettings.fromJson(value);
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  static Future<WorkplacePaySettings> load(int jobId) async =>
      (await loadAll())[jobId] ?? const WorkplacePaySettings();

  static Future<void> save(int jobId, WorkplacePaySettings settings) async {
    try {
      final all = await loadAll();
      all[jobId] = settings;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKey,
        jsonEncode({
          for (final entry in all.entries) '${entry.key}': entry.value.toJson(),
        }),
      );
    } catch (_) {}
  }
}

class ShiftPayOverrideStore {
  static const prefsKey = 'shift_total_pay_overrides_v1';

  static Future<Map<int, double>> loadAll() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == null || raw.isEmpty) return {};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      final result = <int, double>{};
      for (final entry in decoded.entries) {
        final id = int.tryParse(entry.key);
        final value = entry.value;
        if (id != null && value is num && value.isFinite && value >= 0) {
          result[id] = value.toDouble();
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  static Future<double?> get(int eventId) async => (await loadAll())[eventId];

  static Future<void> set(int eventId, double? totalPay) async {
    try {
      final all = await loadAll();
      if (totalPay == null) {
        all.remove(eventId);
      } else {
        all[eventId] = totalPay;
      }
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        prefsKey,
        jsonEncode({
          for (final entry in all.entries) '${entry.key}': entry.value,
        }),
      );
    } catch (_) {}
  }
}

String formatWorkplacePaySummary(
  WorkplacePaySettings settings, {
  required bool isJapanese,
  DateTime? now,
}) {
  final cutoff = settings.cutoffDay;
  final payday = settings.paydayDay;
  final cutoffLabel = isJapanese
      ? (cutoff == null || cutoff == 0 ? '月末締め' : '$cutoff日締め')
      : (cutoff == null || cutoff == 0
            ? 'Cutoff: end of month'
            : 'Cutoff: day $cutoff');
  if (payday == null) {
    return isJapanese
        ? '$cutoffLabel / 給料日 未設定'
        : '$cutoffLabel / Payday not set';
  }
  final today = now ?? DateTime.now();
  final effective = resolveEffectivePayday(today.year, today.month, payday);
  final lastDay = DateTime(today.year, today.month + 1, 0).day;
  final nominal = DateTime(
    today.year,
    today.month,
    payday.clamp(1, lastDay).toInt(),
  );
  var summary = isJapanese
      ? '$cutoffLabel / $payday日払い'
      : '$cutoffLabel / Payday: day $payday';
  if (effective != nominal) {
    const weekdaysJa = ['月', '火', '水', '木', '金', '土', '日'];
    const weekdaysEn = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final sameMonth = effective.month == today.month;
    summary += isJapanese
        ? ' (今月は${sameMonth ? '' : '${effective.month}月'}${effective.day}日(${weekdaysJa[effective.weekday - 1]})支給)'
        : ' (this month: ${weekdaysEn[effective.weekday - 1]} ${effective.month}/${effective.day})';
  }
  return summary;
}

Future<WorkplacePaySettings?> showWorkplacePaySettingsSheet(
  BuildContext context, {
  required WorkplacePaySettings initial,
  required bool isJapanese,
}) {
  final palette = AppThemePalette.of(context);
  var cutoff = initial.cutoffDay ?? 0;
  var payday = initial.paydayDay ?? 0;
  final cutoffController = FixedExtentScrollController(initialItem: cutoff);
  final paydayController = FixedExtentScrollController(initialItem: payday);

  Widget buildColumn(
    String label,
    FixedExtentScrollController controller,
    List<String> items,
    ValueChanged<int> onChanged,
  ) => Expanded(
    child: Column(
      children: [
        Text(
          label,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: palette.secondaryText,
          ),
        ),
        SizedBox(
          height: 180,
          child: CupertinoPicker(
            scrollController: controller,
            itemExtent: 36,
            onSelectedItemChanged: onChanged,
            children: [
              for (final item in items)
                Center(
                  child: Text(
                    item,
                    style: TextStyle(fontSize: 20, color: palette.text),
                  ),
                ),
            ],
          ),
        ),
      ],
    ),
  );

  return showCupertinoModalPopup<WorkplacePaySettings>(
    context: context,
    builder: (sheetContext) => Material(
      color: palette.groupedBackground,
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 310,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    CupertinoButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                    ),
                    Text(
                      isJapanese ? '締め日・給料日' : 'Cutoff & Payday',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: palette.text,
                      ),
                    ),
                    CupertinoButton(
                      onPressed: () => Navigator.pop(
                        sheetContext,
                        WorkplacePaySettings(
                          cutoffDay: cutoff == 0 ? null : cutoff,
                          paydayDay: payday == 0 ? null : payday,
                        ),
                      ),
                      child: Text(isJapanese ? '完了' : 'Done'),
                    ),
                  ],
                ),
              ),
              Row(
                children: [
                  buildColumn(
                    isJapanese ? '締め日' : 'Cutoff Day',
                    cutoffController,
                    [
                      isJapanese ? '月末' : 'End of month',
                      for (var day = 1; day <= 31; day++)
                        isJapanese ? '$day日' : '$day',
                    ],
                    (index) => cutoff = index,
                  ),
                  buildColumn(isJapanese ? '給料日' : 'Payday', paydayController, [
                    isJapanese ? '未設定' : 'Not set',
                    for (var day = 1; day <= 31; day++)
                      isJapanese ? '$day日' : '$day',
                  ], (index) => payday = index),
                ],
              ),
            ],
          ),
        ),
      ),
    ),
  ).whenComplete(() {
    cutoffController.dispose();
    paydayController.dispose();
  });
}

String _formatPayAmount(
  double amount, {
  required String currency,
  required bool isJapanese,
  bool signed = false,
}) {
  final formatted = NumberFormat.currency(
    locale: isJapanese ? 'ja_JP' : 'en_US',
    name: currency,
    symbol: currency == 'JPY' ? '¥' : '\$',
    decimalDigits: currency == 'JPY' ? 0 : 2,
  ).format(amount.abs());
  if (!signed) return amount < 0 ? '-$formatted' : formatted;
  return '${amount < 0 ? '-' : '+'}$formatted';
}

class _PaydayCelebrationDialog extends StatefulWidget {
  final String workplaceName;
  final DateTimeRange period;
  final double total;
  final double previousTotal;
  final String currency;
  final bool isJapanese;

  const _PaydayCelebrationDialog({
    required this.workplaceName,
    required this.period,
    required this.total,
    required this.previousTotal,
    required this.currency,
    required this.isJapanese,
  });

  @override
  State<_PaydayCelebrationDialog> createState() =>
      _PaydayCelebrationDialogState();
}

class _PaydayCelebrationDialogState extends State<_PaydayCelebrationDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ja = widget.isJapanese;
    final diff = widget.total - widget.previousTotal;
    final percent = widget.previousTotal > 0
        ? diff / widget.previousTotal * 100
        : null;
    final positive = diff >= 0;
    final period = widget.period;
    final periodLabel = ja
        ? '${period.start.month}/${period.start.day} 〜 ${period.end.month}/${period.end.day} 締め分'
        : 'Pay period ${period.start.month}/${period.start.day} – ${period.end.month}/${period.end.day}';
    final diffText =
        '${ja ? '先月比' : 'vs last period'} '
        '${_formatPayAmount(diff, currency: widget.currency, isJapanese: ja, signed: true)}'
        '${percent == null ? '' : ' (${percent >= 0 ? '+' : ''}${percent.toStringAsFixed(1)}%)'}'
        ' ${positive ? '↗' : '↘'}';
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(painter: _PaydayConfettiPainter(_controller)),
          ),
        ),
        Center(
          child: Material(
            color: Colors.transparent,
            child: Container(
              key: const ValueKey('payday-celebration-card'),
              constraints: const BoxConstraints(maxWidth: 360),
              margin: const EdgeInsets.all(24),
              padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFF7C948),
                    Color(0xFF1FB57F),
                    Color(0xFF0B7A55),
                  ],
                ),
                borderRadius: BorderRadius.circular(28),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x66000000),
                    blurRadius: 30,
                    offset: Offset(0, 12),
                  ),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('🎉 💰 🎉', style: TextStyle(fontSize: 38)),
                  const SizedBox(height: 8),
                  Text(
                    ja ? '給料日です！' : 'It\'s Payday!',
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    widget.workplaceName,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    periodLabel,
                    style: const TextStyle(fontSize: 13, color: Colors.white),
                  ),
                  const SizedBox(height: 16),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      _formatPayAmount(
                        widget.total,
                        currency: widget.currency,
                        isJapanese: ja,
                      ),
                      key: const ValueKey('payday-celebration-total'),
                      style: const TextStyle(
                        fontSize: 42,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    key: const ValueKey('payday-celebration-comparison'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.94),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      diffText,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: positive
                            ? const Color(0xFF047857)
                            : const Color(0xFFC62828),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    style: TextButton.styleFrom(foregroundColor: Colors.white),
                    child: Text(ja ? '閉じる' : 'Close'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _PaydayConfettiPainter extends CustomPainter {
  final Animation<double> animation;

  _PaydayConfettiPainter(this.animation) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    const colors = [
      Color(0xFFF7C948),
      Color(0xFF1FB57F),
      Color(0xFFFF6B6B),
      Color(0xFF4D96FF),
      Colors.white,
    ];
    final random = math.Random(11);
    for (var i = 0; i < 70; i++) {
      final speed = 0.5 + random.nextDouble();
      final progress = (animation.value * speed + random.nextDouble()) % 1;
      final x =
          size.width * random.nextDouble() +
          math.sin(progress * math.pi * 4 + i) * 14;
      final y = size.height * progress;
      canvas.save();
      canvas.translate(x, y);
      canvas.rotate(progress * math.pi * 6 + i);
      canvas.drawRect(
        const Rect.fromLTWH(-4, -2, 8, 4),
        Paint()..color = colors[i % colors.length],
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _PaydayConfettiPainter oldDelegate) => false;
}

void main() {
  WidgetsFlutterBinding.ensureInitialized();

  FlutterError.onError = (FlutterErrorDetails details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (Object error, StackTrace stack) {
    FlutterError.reportError(
      FlutterErrorDetails(exception: error, stack: stack),
    );
    return true;
  };
  ErrorWidget.builder = (FlutterErrorDetails details) =>
      const StartupErrorRecoveryScreen();

  runApp(const ScheduleCalendarApp());

  unawaited(initializeDateFormatting('ja'));
  unawaited(initializeDateFormatting('en'));
  unawaited(
    Future<void>.delayed(Duration.zero, () async {
      await SeasonalEventsService.ensureLoaded()
          .timeout(const Duration(seconds: 3))
          .catchError((_) {});
      BackendAvailabilityService.instance.backendBaseUrl = kBackendBaseUrl;
      await BackendAvailabilityService.instance
          .checkDbStatus(allowLockOnFailure: true);
    }),
  );
}

class StartupErrorRecoveryScreen extends StatelessWidget {
  const StartupErrorRecoveryScreen({super.key});

  void _reload() {
    if (kIsWeb) {
      reloadPage();
    } else {
      runApp(const ScheduleCalendarApp());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: const Color(0xFFF7F8FA),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.warning_amber_rounded,
                size: 56,
                color: Color(0xFFB45309),
              ),
              const SizedBox(height: 16),
              const Text(
                'アプリの読み込み中にエラーが発生しました',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1F2937),
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Something went wrong while loading',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, color: Color(0xFF4B5563)),
              ),
              const SizedBox(height: 24),
              ElevatedButton(
                onPressed: _reload,
                style: ElevatedButton.styleFrom(
                  minimumSize: const Size(220, 48),
                ),
                child: const Text('再読み込み / Reload'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ScheduleCalendarApp extends StatefulWidget {
  const ScheduleCalendarApp({super.key});

  @override
  State<ScheduleCalendarApp> createState() => _ScheduleCalendarAppState();
}

class _ScheduleCalendarAppState extends State<ScheduleCalendarApp> {
  static const _themePreferenceKey = 'app_theme_preset';
  static const _legacyThemePreferenceKey = 'app_theme_mode';

  AppThemePreset _themePreset = AppThemePreset.system;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadThemePreset();
    });
  }

  Future<void> _loadThemePreset() async {
    String? storedPreset;
    try {
      final preferences = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 3),
      );
      storedPreset =
          preferences.getString(_themePreferenceKey) ??
          preferences.getString(_legacyThemePreferenceKey);
    } catch (_) {}
    if (!mounted) return;
    setState(() {
      _themePreset = AppThemePresetSettings.fromPreference(storedPreset);
    });
  }

  Future<void> _saveThemePreset(AppThemePreset preset) async {
    final preferences = await SharedPreferences.getInstance();
    final saved = await preferences.setString(_themePreferenceKey, preset.name);
    if (!saved) {
      throw StateError('Could not persist the selected theme.');
    }
    if (!mounted) return;
    setState(() => _themePreset = preset);
  }

  @override
  Widget build(BuildContext context) {
    final isSystemTheme = _themePreset == AppThemePreset.system;
    return MaterialApp(
      title: 'MyManager',
      theme: buildAppThemeData(
        isSystemTheme ? AppThemePreset.white : _themePreset,
      ),
      darkTheme: buildAppThemeData(
        isSystemTheme ? AppThemePreset.black : _themePreset,
      ),
      themeMode: _themePreset.themeMode,
      onGenerateInitialRoutes: (initialRoute) => [
        MaterialPageRoute<void>(
          settings: RouteSettings(name: initialRoute),
          builder: (_) => AuthGatePage(
            themePreset: _themePreset,
            onThemePresetChanged: _saveThemePreset,
          ),
        ),
      ],
      onGenerateRoute: (settings) => MaterialPageRoute<void>(
        settings: settings,
        builder: (_) => AuthGatePage(
          themePreset: _themePreset,
          onThemePresetChanged: _saveThemePreset,
        ),
      ),
      builder: (context, child) => Stack(
        children: [
          child!,
          ValueListenableBuilder<bool>(
            valueListenable: globalLoading,
            builder: (context, isLoading, child) {
              if (!isLoading) return const SizedBox.shrink();
              return Container(
                color: Theme.of(context).colorScheme.onSurface.withOpacity(0.3),
                child: const Center(child: CircularProgressIndicator()),
              );
            },
          ),
          ValueListenableBuilder<BackendAvailabilityStatus>(
            valueListenable:
                BackendAvailabilityService.instance.status,
            builder: (context, availabilityStatus, _) =>
                ValueListenableBuilder<bool>(
              valueListenable:
                  BackendAvailabilityService.instance.isTrialModeActive,
              builder: (context, isTrialActive, _) {
                final isLocked = availabilityStatus ==
                        BackendAvailabilityStatus.offline ||
                    availabilityStatus ==
                        BackendAvailabilityStatus.coldStart ||
                    availabilityStatus ==
                        BackendAvailabilityStatus.limitReached ||
                    availabilityStatus ==
                        BackendAvailabilityStatus.unavailable;
                if (!isLocked || isTrialActive) {
                  return const SizedBox.shrink();
                }
                return const Positioned.fill(
                  child: DbUnavailablePage(),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class AuthGatePage extends StatefulWidget {
  final AppThemePreset themePreset;
  final Future<void> Function(AppThemePreset preset)? onThemePresetChanged;

  const AuthGatePage({
    super.key,
    this.themePreset = AppThemePreset.system,
    this.onThemePresetChanged,
  });

  @override
  State<AuthGatePage> createState() => _AuthGatePageState();
}

class _AuthGatePageState extends State<AuthGatePage> {
  String? _token;
  String? _username;
  UserAppSettings _appSettings = const UserAppSettings();
  bool _checkingAuth = true;
  bool _isNewRegistration = false;
  bool _isTrialActive = false;
  bool _onboardingComplete = false;
  int _recoveryRevision = 0;
  VoidCallback? _boundOnEnterTrial;
  Future<void> Function()? _boundOnRecovered;
  VoidCallback? _boundOnTransient;

  @override
  void initState() {
    super.initState();
    final availability = BackendAvailabilityService.instance;
    availability.backendBaseUrl = kBackendBaseUrl;
    _boundOnEnterTrial = _enterTrialFromUnavailableState;
    _boundOnRecovered = _reloadAfterDatabaseRecovery;
    _boundOnTransient = _showTransientConnectionMessage;
    availability.onEnterTrial = _boundOnEnterTrial;
    availability.onRecovered = _boundOnRecovered;
    availability.onTransient = _boundOnTransient;
    availability.isTrialModeActive.value = TrialModeService().isTrialMode;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadSavedAuth();
    });
  }

  @override
  void dispose() {
    final availability = BackendAvailabilityService.instance;
    if (identical(availability.onEnterTrial, _boundOnEnterTrial)) {
      availability.onEnterTrial = null;
    }
    if (identical(availability.onRecovered, _boundOnRecovered)) {
      availability.activeUserLanguage.value = null;
      availability.isTrialModeActive.value = false;
      availability.onRecovered = null;
    }
    if (identical(availability.onTransient, _boundOnTransient)) {
      availability.onTransient = null;
    }
    super.dispose();
  }

  void _showTransientConnectionMessage() {
    if (!mounted) return;
    final isJa = BackendAvailabilityService.instance.activeUserLanguage.value == 'ja';
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isJa
              ? '通信が一時的に不安定でした。もう一度お試しください。'
              : 'Temporary connection hiccup. Please try again.',
        ),
      ),
    );
  }

  void _enterTrialFromUnavailableState() {
    BackendAvailabilityService.instance.isTrialModeActive.value = true;
    _activateTrialMode();
  }

  Future<void> _reloadAfterDatabaseRecovery() async {
    if (!mounted) return;
    await _loadSavedAuth();
    if (!mounted) return;
    if (!_isTrialActive && _token != null && _token!.isNotEmpty) {
      setState(() {
        _recoveryRevision++;
      });
    }
  }

  bool _hasTrialEntryUrl() {
    final uri = Uri.base;
    final isTrialPath = uri.pathSegments.any(
      (segment) => segment.toLowerCase() == 'trial',
    );
    return isTrialPath ||
        uri.queryParameters['trial']?.toLowerCase() == 'true' ||
        uri.queryParameters['mode']?.toLowerCase() == 'trial';
  }

  void _activateTrialMode() {
    final trialService = TrialModeService();
    BackendAvailabilityService.instance.isTrialModeActive.value = true;
    BackendAvailabilityService.instance.activeUserLanguage.value =
        trialService.appSettings.language;
    trialService.startTrial(
      onExpiredCb: () {
        if (!mounted) return;
        BackendAvailabilityService.instance.isTrialModeActive.value = false;
        unawaited(
          BackendAvailabilityService.instance.checkDbStatus(
            allowLockOnFailure: true,
          ),
        );
        if (_token == null || _token!.isEmpty) {
          BackendAvailabilityService.instance.activeUserLanguage.value = null;
          setState(() {
            _isTrialActive = false;
            _appSettings = const UserAppSettings();
          });
        } else {
          setState(() {
            _isTrialActive = false;
          });
          unawaited(() async {
            try {
              final cachedSettings =
                  await UserAppSettings.loadFromCache().timeout(
                const Duration(seconds: 3),
              );
              applySavedAppIcon(cachedSettings);
              if (mounted && !_isTrialActive) {
                setState(() {
                  _appSettings = cachedSettings;
                });
                BackendAvailabilityService.instance.activeUserLanguage.value =
                    cachedSettings.language == 'ja' ? 'ja' : 'en';
              }
            } catch (_) {}
          }());
        }
      },
      onUpdateCb: () {
        if (!mounted) return;
        setState(() {});
      },
    );
    setState(() {
      _isTrialActive = true;
      _appSettings = trialService.appSettings;
      _checkingAuth = false;
    });
  }

  Future<void> _loadSavedAuth() async {
    if (_hasTrialEntryUrl()) {
      _activateTrialMode();
      return;
    }
    TrialModeService().exitTrial();
    BackendAvailabilityService.instance.isTrialModeActive.value = false;
    SharedPreferences? prefs;
    String? savedToken;
    String? savedUsername;
    UserAppSettings cachedSettings = const UserAppSettings();
    try {
      prefs = await SharedPreferences.getInstance().timeout(
        const Duration(seconds: 3),
      );
      savedToken = prefs.getString('auth_token');
      savedUsername = prefs.getString('auth_username');
      _onboardingComplete = prefs.getBool('onboarding_completed') ?? false;
    } catch (_) {}
    try {
      cachedSettings = await UserAppSettings.loadFromCache().timeout(
        const Duration(seconds: 3),
      );
      applySavedAppIcon(cachedSettings);
    } catch (_) {}

    if (!mounted) return;
    setState(() {
      _token = (savedToken != null && savedToken.isNotEmpty)
          ? savedToken
          : null;
      _username = savedUsername;
      _appSettings = cachedSettings;
      _checkingAuth = false;
    });
    if (savedToken != null && savedToken.isNotEmpty) {
      BackendAvailabilityService.instance.activeUserLanguage.value =
          cachedSettings.language == 'ja' ? 'ja' : 'en';
    } else {
      BackendAvailabilityService.instance.activeUserLanguage.value = null;
    }

    if (savedToken != null && savedToken.isNotEmpty) {
      try {
        final response = await BackendHttpClient.get(
          Uri.parse('$kBackendBaseUrl/api/user/settings'),
          headers: {'Authorization': 'Bearer $savedToken'},
          timeout: const Duration(seconds: 40),
        );
        if (response.statusCode == 200 && mounted) {
          final freshSettings = UserAppSettings.fromJson(
            jsonDecode(response.body) as Map<String, dynamic>,
          );
          await freshSettings.saveToCache();
          applySavedAppIcon(freshSettings);
          if (mounted) setState(() => _appSettings = freshSettings);
          if (mounted) {
            BackendAvailabilityService.instance.activeUserLanguage.value =
                freshSettings.language == 'ja' ? 'ja' : 'en';
          }
        } else if (response.statusCode == 401 && mounted) {
          await _logout();
        }
      } catch (_) {}
      unawaited(
        syncPendingOnboardingSettings(
          backendBaseUrl: kBackendBaseUrl,
          authToken: savedToken,
        ),
      );
    }
  }

  Future<void> _logout() async {
    EventTypeService.instance.clearForLogout();
    if (_isTrialActive) {
      TrialModeService().exitTrial();
      BackendAvailabilityService.instance.isTrialModeActive.value = false;
      unawaited(
        BackendAvailabilityService.instance.checkDbStatus(
          allowLockOnFailure: true,
        ),
      );
      BackendAvailabilityService.instance.activeUserLanguage.value = null;
      if (!mounted) return;
      setState(() {
        _isTrialActive = false;
        _token = null;
        _username = null;
        _appSettings = const UserAppSettings();
      });
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('auth_token');
    await prefs.remove('auth_username');
    await prefs.remove('auth_userId');
    await prefs.remove('auth_user_settings');
    for (final key
        in prefs
            .getKeys()
            .where((k) =>
                k.startsWith('cached_events_') ||
                k.startsWith('own_birthday_age_setting_') ||
                k.startsWith('own_birthday_payload_'))
            .toList()) {
      await prefs.remove(key);
    }
    if (!mounted) return;
    setState(() {
      _token = null;
      _username = null;
      _appSettings = const UserAppSettings();
      _isNewRegistration = false;
    });
    BackendAvailabilityService.instance.activeUserLanguage.value = null;
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingAuth) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_isTrialActive) {
      return CalendarPage(
        authToken: 'TRIAL_MODE',
        username: 'Guest (Trial)',
        appSettings: _appSettings,
        onLogout: _logout,
        themePreset: widget.themePreset,
        onThemePresetChanged: widget.onThemePresetChanged,
      );
    }
    if (_token == null) {
      return LoginPage(
        backendBaseUrl: kBackendBaseUrl,
        language: _appSettings.language,
        onLoginSuccess: (token, username, settings, isRegisterMode) {
          applySavedAppIcon(settings);
          BackendAvailabilityService.instance.activeUserLanguage.value =
              settings.language == 'ja' ? 'ja' : 'en';
          BackendAvailabilityService.instance.isTrialModeActive.value = false;
          setState(() {
            _token = token;
            _username = username;
            _appSettings = settings;
            _isNewRegistration = isRegisterMode;
          });
        },
      );
    }
    if (_isNewRegistration ||
        (!_onboardingComplete && !_appSettings.setupComplete)) {
      return OnboardingSetupPage(
        backendBaseUrl: kBackendBaseUrl,
        authToken: _token!,
        username: _username ?? '',
        language: _appSettings.language,
        initialSettings: _appSettings,
        themePreset: widget.themePreset,
        onThemePresetChanged: widget.onThemePresetChanged,
        onSetupComplete: (updatedSettings) {
          setState(() {
            _appSettings = updatedSettings;
            _isNewRegistration = false;
            _onboardingComplete = true;
          });
          BackendAvailabilityService.instance.activeUserLanguage.value =
              updatedSettings.language == 'ja' ? 'ja' : 'en';
        },
      );
    }
    return CalendarPage(
      key: ValueKey<int>(_recoveryRevision),
      authToken: _token!,
      username: _username ?? '',
      appSettings: _appSettings,
      onLogout: _logout,
      themePreset: widget.themePreset,
      onThemePresetChanged: widget.onThemePresetChanged,
    );
  }
}

class _CalendarTimelineBlock {
  final DailyEvent event;
  final int startMinute;
  final int endMinute;
  final int lane;

  const _CalendarTimelineBlock({
    required this.event,
    required this.startMinute,
    required this.endMinute,
    required this.lane,
  });
}

class _AllowanceDraft {
  final TextEditingController nameController;
  final TextEditingController amountController;

  _AllowanceDraft({String name = '', String amount = '0'})
    : nameController = TextEditingController(text: name),
      amountController = TextEditingController(text: amount);

  void dispose() {
    nameController.dispose();
    amountController.dispose();
  }
}

class CalendarPage extends StatefulWidget {
  final String authToken;
  final String username;
  final UserAppSettings appSettings;
  final Future<void> Function() onLogout;
  final AppThemePreset themePreset;
  final Future<void> Function(AppThemePreset preset)? onThemePresetChanged;

  const CalendarPage({
    super.key,
    required this.authToken,
    required this.username,
    required this.appSettings,
    required this.onLogout,
    this.themePreset = AppThemePreset.system,
    this.onThemePresetChanged,
  });

  @override
  State<CalendarPage> createState() => _CalendarPageState();
}

class _CalendarPageState extends State<CalendarPage>
    with WidgetsBindingObserver {
  static const int _kCalendarMinYear = 2000;
  static const int _kCalendarMaxYear = 2100;
  int _eventTypesRevision = 0;
  late final PageController _monthPageController;
  bool _isSyncingMonthPage = false;

  int _monthIndexFor(DateTime d) {
    final int index =
        (d.year - _kCalendarMinYear) * 12 + (d.month - 1);
    return index < 0 ? 0 : (index > 1211 ? 1211 : index);
  }

  DateTime _monthForIndex(int index) {
    final int safeIndex = index < 0 ? 0 : (index > 1211 ? 1211 : index);
    return DateTime(
      _kCalendarMinYear + (safeIndex ~/ 12),
      (safeIndex % 12) + 1,
      1,
    );
  }

  int _weeksInMonth(DateTime month) {
    final firstDay = DateTime(month.year, month.month, 1);
    final leading = firstDay.weekday % 7;
    final daysInMonth = DateTime(month.year, month.month + 1, 0).day;
    return ((leading + daysInMonth) / 7).ceil();
  }

  void _syncMonthPageController(DateTime day, {bool animate = true}) {
    if (!_monthPageController.hasClients) return;
    final int target = _monthIndexFor(day);
    if (_monthPageController.page?.round() == target) return;
    _isSyncingMonthPage = true;
    if (animate) {
      _monthPageController
          .animateToPage(
            target,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOutCubic,
          )
          .whenComplete(() {
            if (mounted) _isSyncingMonthPage = false;
          });
    } else {
      _monthPageController.jumpToPage(target);
      _isSyncingMonthPage = false;
    }
  }

  final TextEditingController _titleController = TextEditingController();
  final TextEditingController _memoController = TextEditingController();
  final TextEditingController _deductionController = TextEditingController();
  final TextEditingController _shiftSalaryController = TextEditingController();
  List<_AllowanceDraft> _allowanceDrafts = [];
  final GlobalKey<PayrollPageState> _payrollPageKey =
      GlobalKey<PayrollPageState>();
  String _eventType = 'Task';
  int? _jobId;
  bool _isPaidJob = true;
  PayrollJob? _selectedPayrollJob;
  String? _selectedJobSummary;
  WorkplacePaySettings _workplacePay = const WorkplacePaySettings();
  int? _workplacePayLoadedJobId;
  final TextEditingController _totalPayController = TextEditingController();
  int _breakMinutes = 0;
  late String _startTimezone;
  late String _endTimezone;
  String _repeatType = 'Daily';
  DateTime _selectedDay = DateTime.now();
  DateTime _focusedDay = DateTime.now();
  DateTime _startTime = DateTime.now();
  DateTime _endTime = DateTime.now().add(const Duration(hours: 1));
  bool _isAllDay = false;
  bool _isRepeating = false;
  Set<String> _repeatDays = {};
  String _customRepeatFrequency = 'WEEKLY';
  int _customRepeatInterval = 1;
  Set<int> _customRepeatMonths = {};
  Set<int> _customRepeatMonthDays = {};
  bool _customRepeatMonthlyUsesWeekday = false;
  int _customRepeatWeekOfMonth = 1;
  String _customRepeatWeekday = 'SUN';
  bool _endOn = false;
  bool _isTodo = false;
  bool _setDue = false;
  bool _setDueTime = false;
  bool _isComplete = false;
  bool _isNotificationEnabled = false;
  List<int> _notificationTimes = [15];
  Timer? _notificationTimer;
  final Set<String> _sentNotificationKeys = {};
  final Map<String, bool> _eventTypeVisibility = {};
  int _currentTabIndex = 0;
  late UserAppSettings _activeSettings;
  DateTime _repeatEndDate = DateTime.now().add(const Duration(days: 1));
  bool _isYearView = false;
  bool _isDayView = false;
  bool _timelineTodosExpanded = false;
  bool _timelineAllDayExpanded = false;
  DailyEvent? _timelineReturnEvent;
  ScrollController? _yearScrollController;
  Timer? _dayTimelineTimer;
  List<DailyEvent> _events = [];
  Set<int> _highPriorityTodoEventIds = {};
  DailyEvent? _lastDeletedTodoEvent;
  final Map<int, List<DailyEvent>> _yearlyEventsCache = {};

  Map<String, String> _authHeaders({bool json = false}) {
    final headers = <String, String>{
      'Authorization': 'Bearer ${widget.authToken}',
      'Accept-Language': _activeSettings.language,
    };
    if (json) {
      headers['Content-Type'] = 'application/json';
    }
    return headers;
  }

  Future<void> _registerWebPushSubscription() async {
    if (widget.authToken.isEmpty || widget.authToken == 'TRIAL_MODE') return;
    final headers = _authHeaders();
    final vapidResponse = await BackendHttpClient.get(
      Uri.parse('$kBackendBaseUrl/api/push/vapid-public-key'),
      headers: headers,
    );
    if (vapidResponse.statusCode != 200) {
      throw StateError(
        'Could not fetch the Web Push public key (${vapidResponse.statusCode}).',
      );
    }
    final publicKey =
        (jsonDecode(vapidResponse.body) as Map<String, dynamic>)['publicKey'];
    if (publicKey is! String || publicKey.isEmpty) {
      throw StateError('The Web Push public key was missing.');
    }
    final subscription = await subscribeToWebPush(publicKey);
    if (subscription == null) return;
    final response = await BackendHttpClient.post(
      Uri.parse('$kBackendBaseUrl/api/push/subscribe'),
      headers: _authHeaders(json: true),
      body: jsonEncode(subscription),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw StateError(
        'Could not register the Web Push subscription (${response.statusCode}).',
      );
    }
  }

  List<DailyEvent> get _selectedEvents {
    final list = _events.where((event) {
      if (_isNoDueDateTodo(event) || !_isEventTypeVisible(event)) {
        return false;
      }
      if (event.isTodo) {
        return isSameDay(
          event.endTimeInTimezone(_activeSettings.timezone),
          _selectedDay,
        );
      }
      if (event.isAllDay) {
        final selectedDate = DateTime(
          _selectedDay.year,
          _selectedDay.month,
          _selectedDay.day,
        );
        final startDate = event.displayStartTime ?? event.displayEndTime;
        final endDate = event.displayEndTime;
        return !selectedDate.isBefore(startDate) &&
            !selectedDate.isAfter(endDate);
      }
      final dayStart = DateTime(
        _selectedDay.year,
        _selectedDay.month,
        _selectedDay.day,
        0,
        0,
        0,
      );
      final nextDayStart = DateTime(
        _selectedDay.year,
        _selectedDay.month,
        _selectedDay.day + 1,
      );
      return event
              .effectiveTimeInTimezone(_activeSettings.timezone)
              .isBefore(nextDayStart) &&
          _effectiveEndTimeInTimezone(
            event,
            _activeSettings.timezone,
          ).isAfter(dayStart);
    }).toList();
    list.addAll(_crossYearSeasonalEventsForDay(_selectedDay));
    return sortSelectedDayEvents(
      _deduplicateEventsForDay(list),
      timezone: _activeSettings.timezone,
    );
  }

  DateTime _effectiveEndTimeInTimezone(DailyEvent event, String timezone) {
    final start = event.effectiveTimeInTimezone(timezone);
    final rawEnd = event.endTimeInTimezone(timezone);
    if (!event.isAllDay && !event.isTodo && !rawEnd.isAfter(start)) {
      return start.add(const Duration(hours: 1));
    }
    return rawEnd;
  }

  List<DailyEvent> _deduplicateEventsForDay(List<DailyEvent> list) {
    final seen = <String>{};
    return list.where((candidate) {
      final date = candidate.effectiveTimeInTimezone(
        _activeSettings.timezone,
      );
      final String key;
      if (candidate.eventType == 'Holiday' ||
          candidate.eventType == 'Seasonal') {
        key =
            '${candidate.eventType}|${candidate.title}|${date.year}-${date.month}-${date.day}';
      } else if (candidate.id != null) {
        key = 'id:${candidate.id}';
      } else {
        final startKey = candidate
            .effectiveTimeInTimezone(_activeSettings.timezone)
            .toUtc()
            .toIso8601String();
        final endKey = _effectiveEndTimeInTimezone(
          candidate,
          _activeSettings.timezone,
        ).toUtc().toIso8601String();
        key =
            'raw:${candidate.eventType}|${candidate.title}|$startKey|$endKey|${candidate.isAllDay}|${candidate.isTodo}';
      }
      if (seen.contains(key)) return false;
      seen.add(key);
      return true;
    }).toList();
  }

  final Map<String, List<DailyEvent>> _seasonalEventsByYearCache =
      <String, List<DailyEvent>>{};
  final Map<String, Future<void>> _seasonalEventsLoadFutures =
      <String, Future<void>>{};
  final Set<String> _seasonalHolidaysLoadedKeys = <String>{};
  final Map<String, DateTime> _seasonalLoadRetryAfter =
      <String, DateTime>{};

  List<DailyEvent> _crossYearSeasonalEventsForDay(DateTime day) {
    final countries = _activeSettings.seasonalEventCountries ??
        UserAppSettings.defaultSeasonalEventCountries(
          _activeSettings.timezone,
          _activeSettings.language,
        );
    final cacheKey =
        '${day.year}|${_activeSettings.language}|${_activeSettings.timezone}|${countries.join(",")}';
    var generated = _seasonalEventsByYearCache[cacheKey];
    if (generated == null) {
      generated = SeasonalEventsService.isLoaded
          ? SeasonalEventsService.generate(
              year: day.year,
              language: _activeSettings.language,
              timezone: _activeSettings.timezone,
              selectedCountries: countries,
              existing: const <DailyEvent>[],
            )
          : const <DailyEvent>[];
    }

    final retryAfter = _seasonalLoadRetryAfter[cacheKey];
    final canRetry = retryAfter == null ||
        !DateTime.now().isBefore(retryAfter);
    if (canRetry &&
        !_seasonalHolidaysLoadedKeys.contains(cacheKey) &&
        !_seasonalEventsLoadFutures.containsKey(cacheKey)) {
      final future = () async {
        try {
          await SeasonalEventsService.ensureLoaded();
          final holidayRows =
              await SeasonalEventsService.fetchHolidays(
            backendBaseUrl: kBackendBaseUrl,
            authToken: widget.authToken,
            userId: widget.username,
            year: day.year,
            countries: countries,
            language: _activeSettings.language,
          );
          final holidays = _mapHolidayRowsToEvents(holidayRows);
          if (!mounted) return;
          setState(() {
            final complete = SeasonalEventsService.generate(
              year: day.year,
              language: _activeSettings.language,
              timezone: _activeSettings.timezone,
              selectedCountries: countries,
              existing: holidays,
            );
            _seasonalEventsByYearCache[cacheKey] =
                <DailyEvent>[...holidays, ...complete];
            _seasonalHolidaysLoadedKeys.add(cacheKey);
            _seasonalLoadRetryAfter.remove(cacheKey);
          });
        } catch (_) {
          if (!mounted) return;
          setState(() {
            _seasonalLoadRetryAfter[cacheKey] =
                DateTime.now().add(const Duration(seconds: 30));
          });
        } finally {
          _seasonalEventsLoadFutures.remove(cacheKey);
        }
      }();
      _seasonalEventsLoadFutures[cacheKey] = future;
    }

    final dayEvents = generated.where((event) {
      if (!_isEventTypeVisible(event)) return false;
      if (event.isTodo) {
        return isSameDay(
          event.endTimeInTimezone(_activeSettings.timezone),
          day,
        );
      }
      if (event.isAllDay) {
        final selectedDate =
            DateTime(day.year, day.month, day.day);
        final startDate =
            event.displayStartTime ?? event.displayEndTime;
        final endDate = event.displayEndTime;
        return !selectedDate.isBefore(startDate) &&
            !selectedDate.isAfter(endDate);
      }
      final dayStart =
          DateTime(day.year, day.month, day.day, 0, 0, 0);
      final nextDayStart = DateTime(day.year, day.month, day.day + 1);
      return event
              .effectiveTimeInTimezone(_activeSettings.timezone)
              .isBefore(nextDayStart) &&
          _effectiveEndTimeInTimezone(
            event,
            _activeSettings.timezone,
          ).isAfter(dayStart);
    }).toList();

    return dayEvents.where((candidate) {
      return !_events.any((existing) {
        if (!_isEventTypeVisible(existing) ||
            existing.eventType != candidate.eventType ||
            existing.title != candidate.title) {
          return false;
        }
        return isSameDay(
          existing.displayStartTime ?? existing.displayEndTime,
          day,
        );
      });
    }).toList();
  }

  List<String> get _eventTypes =>
      EventTypeService.instance.eventTypeNames;
  List<String> get _searchEventTypes =>
      EventTypeService.instance.searchEventTypeNames;
  final List<String> _repeatOptions = [
    'Daily',
    'Weekly',
    'Biweekly',
    'Monthly',
    'Yearly',
    'CUSTOM',
  ];
  static const List<String> _repeatDayTokens = [
    'SUN',
    'MON',
    'TUE',
    'WED',
    'THU',
    'FRI',
    'SAT',
  ];
  static const List<String> _repeatDayLabelsEn = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];
  static const List<String> _repeatDayLabelsJa = [
    '日',
    '月',
    '火',
    '水',
    '木',
    '金',
    '土',
  ];
  static const List<String> _customRepeatFrequencies = [
    'YEARLY',
    'MONTHLY',
    'WEEKLY',
    'DAILY',
  ];
  static const List<String> _monthLabelsEn = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];
  static const List<String> _monthLabelsJa = [
    '1月',
    '2月',
    '3月',
    '4月',
    '5月',
    '6月',
    '7月',
    '8月',
    '9月',
    '10月',
    '11月',
    '12月',
  ];

  String _repeatDayToken(DateTime date) => _repeatDayTokens[date.weekday % 7];

  Future<int?> _chooseCustomRepeatInterval(
    BuildContext context,
    int interval,
    int maximum,
    bool isJapanese,
  ) {
    var selected = interval.clamp(1, maximum).toInt();
    return showCupertinoModalPopup<int>(
      context: context,
      builder: (context) => Container(
        height: 270,
        color: CupertinoColors.systemBackground.resolveFrom(context),
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  CupertinoButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                  ),
                  CupertinoButton(
                    onPressed: () => Navigator.pop(context, selected),
                    child: Text(isJapanese ? '完了' : 'Done'),
                  ),
                ],
              ),
              Expanded(
                child: CupertinoPicker(
                  scrollController: FixedExtentScrollController(
                    initialItem: selected - 1,
                  ),
                  itemExtent: 40,
                  onSelectedItemChanged: (index) => selected = index + 1,
                  children: List<Widget>.generate(
                    maximum,
                    (index) => Center(child: Text('${index + 1}')),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _customRepeatSelectionSummary(
    Set<int> selection,
    List<String> labels,
  ) {
    final sorted = selection.toList()..sort();
    return sorted.map((value) => labels[value - 1]).join(', ');
  }

  Set<int> _parseRepeatNumberSet(String? value, {required int maximum}) {
    if (value == null || value.trim().isEmpty) return {};
    return value
        .split(',')
        .map((token) => int.tryParse(token.trim()))
        .whereType<int>()
        .where((number) => number >= 1 && number <= maximum)
        .toSet();
  }

  Color _getEventColor(String type) =>
      resolveEventTypeColor(type, AppThemePalette.of(context).text);

  String _eventTypeLabel(String type, bool isJapanese) {
    return EventTypeService.instance.labelFor(type, isJapanese);
  }

  String _defaultUserTimezone() {
    return isKnownTimezone(widget.appSettings.timezone)
        ? widget.appSettings.timezone
        : 'America/Chicago';
  }

  @override
  void initState() {
    super.initState();
    _monthPageController =
        PageController(initialPage: _monthIndexFor(_focusedDay));
    EventTypeService.instance.addListener(_handleEventTypesChanged);
    _eventTypesRevision = EventTypeService.instance.eventsRevision;
    unawaited(EventTypeService.instance.loadFromCache(widget.username));
    unawaited(EventTypeService.instance.syncFromBackend(
      backendBaseUrl: kBackendBaseUrl,
      authToken: widget.authToken,
      username: widget.username,
    ));
    WidgetsBinding.instance.addObserver(this);
    _activeSettings = widget.appSettings;
    _startTimezone = _defaultUserTimezone();
    _endTimezone = _defaultUserTimezone();
    if (TrialModeService().isTrialMode) {
      _syncTrialEventsFromMemory();
    }
    unawaited(_loadEventTypeVisibility());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_showStartupDialogs());
    });
    _initLoadEvents();
    unawaited(_loadSeasonalEventAsset());
    _startNotificationChecker();
    if (_activeSettings.enableNotifications &&
        isBrowserNotificationPermissionGranted()) {
      unawaited(_registerWebPushSubscription().catchError((_) {}));
    }
    _dayTimelineTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted && _isDayView) setState(() {});
    });
  }

  void _handleEventTypesChanged() {
    if (!mounted) return;
    setState(() {});
    final revision = EventTypeService.instance.eventsRevision;
    if (revision == _eventTypesRevision) return;
    _eventTypesRevision = revision;
    unawaited(() async {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs.getKeys().where((key) => key.startsWith('cached_events_')).toList();
      for (final key in keys) await prefs.remove(key);
      _yearlyEventsCache.clear();
      if (TrialModeService().isTrialMode) {
        _syncTrialEventsFromMemory();
      } else {
        await fetchEventsFromJava(
          targetYear: _focusedDay.year,
          silent: true,
          force: true,
        );
      }
    }());
  }

  @override
  void didUpdateWidget(covariant CalendarPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final trialService = TrialModeService();
    if (trialService.isTrialMode) {
      _syncTrialEventsFromMemory();
    }
  }

  Future<void> _refreshCalendarData() async {
    if (TrialModeService().isTrialMode) {
      _syncTrialEventsFromMemory();
      return;
    }
    await fetchEventsFromJava(targetYear: _focusedDay.year);
    if (!mounted) return;
    await Future.wait([_loadEventTypeVisibility(), _loadSeasonalEventAsset()]);
  }

  Future<void> _loadEventTypeVisibility() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      for (final type in _searchEventTypes) {
        _eventTypeVisibility[type] =
            prefs.getBool('calendar_event_type_visible_$type') ?? true;
      }
    });
  }

  bool _isEventTypeVisible(DailyEvent event) {
    if (event.eventType == 'Seasonal') {
      return _eventTypeVisibility['Holiday'] ?? true;
    }
    return _eventTypeVisibility[event.eventType] ?? true;
  }

  bool _isNoDueDateTodo(DailyEvent event) => isNoDueDateTodoEvent(event);

  Future<void> _showEventTypeFilterSheet(BuildContext context) async {
    final isJapanese = _activeSettings.language == 'ja';
    await showCupertinoModalPopup<void>(
      context: context,
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return CupertinoActionSheet(
              title: Text(isJapanese ? 'イベントタイプを表示' : 'Event Type Visibility'),
              message: Column(
                mainAxisSize: MainAxisSize.min,
                children: _searchEventTypes.map((type) {
                  final enabled = _eventTypeVisibility[type] ?? true;
                  return Row(
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _getEventColor(type),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _eventTypeLabel(type, isJapanese),
                          style: const TextStyle(fontSize: 16),
                        ),
                      ),
                      CupertinoSwitch(
                        key: ValueKey('event-type-filter-$type'),
                        value: enabled,
                        onChanged: (value) async {
                          setSheetState(() {
                            _eventTypeVisibility[type] = value;
                          });
                          setState(() {});
                          final prefs = await SharedPreferences.getInstance();
                          await prefs.setBool(
                            'calendar_event_type_visible_$type',
                            value,
                          );
                          if (type == 'Holiday') {
                            await SeasonalEventsService.invalidateHolidayCache(
                              year: _focusedDay.year,
                            );
                            _seasonalEventsByYearCache.clear();
                            _seasonalEventsLoadFutures.clear();
                            _seasonalHolidaysLoadedKeys.clear();
                            _seasonalLoadRetryAfter.clear();
                            if (mounted) {
                              unawaited(
                                fetchEventsFromJava(
                                  targetYear: _focusedDay.year,
                                  silent: true,
                                  force: true,
                                ),
                              );
                            }
                          }
                        },
                      ),
                    ],
                  );
                }).toList(),
              ),
              cancelButton: CupertinoActionSheetAction(
                onPressed: () => Navigator.of(sheetContext).pop(),
                isDefaultAction: true,
                child: Text(isJapanese ? '完了' : 'Done'),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _showStartupDialogs() async {
    await _showBirthdayIfNeeded();
    if (mounted) await _showPaydayCelebrationsIfNeeded();
  }

  Future<List<PayrollJob>> _fetchAllPayrollJobs() async {
    if (TrialModeService().isTrialMode) {
      return List<PayrollJob>.from(TrialModeService().jobs);
    }
    final response = await BackendHttpClient.get(
      Uri.parse('$kBackendBaseUrl/api/jobs'),
      headers: _authHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}: ${response.body}');
    }
    return (jsonDecode(response.body) as List<dynamic>)
        .map((item) => PayrollJob.fromJson(item as Map<String, dynamic>))
        .toList();
  }

  Future<List<DailyEvent>> _loadEventsForPayYear(int year) async {
    if (TrialModeService().isTrialMode) {
      return List<DailyEvent>.from(TrialModeService().events);
    }
    try {
      final response = await BackendHttpClient.get(
        Uri.parse('$kBackendBaseUrl/api/events?targetYear=$year'),
        headers: _authHeaders(),
      );
      if (response.statusCode == 200) {
        return (jsonDecode(response.body) as List<dynamic>)
            .map((item) => DailyEvent.fromJson(item as Map<String, dynamic>))
            .toList();
      }
    } catch (_) {}
    return _yearlyEventsCache[year] ?? const <DailyEvent>[];
  }

  Future<double> _workplacePeriodEarnings(
    PayrollJob job,
    DateTimeRange period,
    Map<int, double> overrides,
    Map<int, List<DailyEvent>> eventsByYear,
  ) async {
    final seen = <String>{};
    var total = 0.0;
    for (var year = period.start.year; year <= period.end.year; year++) {
      final events = eventsByYear[year] ??= await _loadEventsForPayYear(year);
      for (final event in events) {
        if (event.eventType != 'Job' ||
            event.isTodo ||
            !event.isPaidJob ||
            event.jobId != job.id) {
          continue;
        }
        final effective = event.effectiveTimeInTimezone(
          _activeSettings.timezone,
        );
        final date = DateTime(effective.year, effective.month, effective.day);
        if (date.isBefore(period.start) || date.isAfter(period.end)) continue;
        if (!seen.add('${event.id}_${date.toIso8601String()}')) continue;
        total += estimateEventTotalPay(
          event,
          job,
          customTotalPay: event.id == null ? null : overrides[event.id],
          timezone: _activeSettings.timezone,
        );
      }
    }
    return total;
  }

  Future<void> _showPaydayCelebrationsIfNeeded() async {
    if (!mounted || !_activeSettings.enablePayroll) return;
    final settingsByJob = await WorkplacePayStore.loadAll();
    final configured = settingsByJob.entries
        .where((entry) => entry.value.paydayDay != null)
        .toList();
    if (configured.isEmpty) return;
    final List<PayrollJob> jobs;
    try {
      jobs = await _fetchAllPayrollJobs();
    } catch (_) {
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final overrides = await ShiftPayOverrideStore.loadAll();
    final eventsByYear = <int, List<DailyEvent>>{};
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final dateKey =
        '${today.year.toString().padLeft(4, '0')}_${today.month.toString().padLeft(2, '0')}_${today.day.toString().padLeft(2, '0')}';
    for (final entry in configured) {
      if (!mounted) return;
      final job = jobs.where((candidate) => candidate.id == entry.key);
      if (job.isEmpty) continue;
      final paydayDay = entry.value.paydayDay!;
      DateTime? payMonth;
      for (final offset in [0, 1]) {
        final candidate = DateTime(today.year, today.month + offset);
        if (resolveEffectivePayday(
              candidate.year,
              candidate.month,
              paydayDay,
            ) ==
            today) {
          payMonth = candidate;
          break;
        }
      }
      if (payMonth == null) continue;
      final key = 'payday_celebrated_${entry.key}_$dateKey';
      if (prefs.getBool(key) == true) continue;
      try {
        final period = resolvePayPeriodForPayday(
          payYear: payMonth.year,
          payMonth: payMonth.month,
          paydayDay: paydayDay,
          cutoffDay: entry.value.cutoffDay,
        );
        final previousPeriod = resolvePayPeriodForPayday(
          payYear: payMonth.year,
          payMonth: payMonth.month - 1,
          paydayDay: paydayDay,
          cutoffDay: entry.value.cutoffDay,
        );
        final total = await _workplacePeriodEarnings(
          job.first,
          period,
          overrides,
          eventsByYear,
        );
        final previousTotal = await _workplacePeriodEarnings(
          job.first,
          previousPeriod,
          overrides,
          eventsByYear,
        );
        if (!mounted) return;
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _PaydayCelebrationDialog(
            workplaceName: job.first.title,
            period: period,
            total: total,
            previousTotal: previousTotal,
            currency: _activeSettings.currency,
            isJapanese: _activeSettings.language == 'ja',
          ),
        );
        await prefs.setBool(key, true);
      } catch (error) {
        debugPrint('Payday celebration skipped: $error');
      }
    }
  }

  Future<void> _showBirthdayIfNeeded() async {
    final parsed = DateTime.tryParse(_activeSettings.birthday);
    if (parsed == null || !mounted) return;
    final now = DateTime.now();
    final isBirthday =
        parsed.month == now.month &&
        (parsed.day == now.day ||
            (parsed.month == 2 &&
                parsed.day == 29 &&
                now.month == 2 &&
                now.day == 28 &&
                DateTime(
                      now.year + 1,
                      1,
                      1,
                    ).difference(DateTime(now.year, 1, 1)).inDays !=
                    366));
    if (!isBirthday) return;
    final dateKey =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
    final key = 'birthday_celebrated_${widget.username}_$dateKey';
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(key) == true || !mounted) return;
    final age = _activeSettings.showBirthdayAge
        ? (now.year - parsed.year).toString()
        : null;
    await showBirthdayCelebrationDialog(
      context,
      username: widget.username,
      isJapanese: _activeSettings.language == 'ja',
      age: age,
    );
    await prefs.setBool(key, true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    EventTypeService.instance.removeListener(_handleEventTypesChanged);
    _monthPageController.dispose();
    _notificationTimer?.cancel();
    _dayTimelineTimer?.cancel();
    _yearScrollController?.dispose();
    _titleController.dispose();
    _memoController.dispose();
    _deductionController.dispose();
    for (final entry in _allowanceDrafts) {
      entry.dispose();
    }
    _shiftSalaryController.dispose();
    _totalPayController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkDueNotifications();
    }
  }

  double _shiftEarningsPreview() {
    final start = _startTime;
    final end = _endTime;
    final durationMinutes =
        DateTime.utc(end.year, end.month, end.day, end.hour, end.minute)
            .difference(
              DateTime.utc(
                start.year,
                start.month,
                start.day,
                start.hour,
                start.minute,
              ),
            )
            .inMinutes;
    final paidMinutes = durationMinutes <= 0
        ? 0
        : durationMinutes - _breakMinutes.clamp(0, durationMinutes);
    final daysInMonth = DateTime(start.year, start.month + 1, 0).day;
    final daysInYear = DateTime(
      start.year + 1,
      1,
      1,
    ).difference(DateTime(start.year, 1, 1)).inDays;
    final job = _selectedPayrollJob;
    final salaryText = _shiftSalaryController.text.trim();
    final salaryOverride = salaryText.isEmpty
        ? null
        : double.tryParse(salaryText);
    final salary = salaryText.isNotEmpty
        ? (salaryOverride ?? 0)
        : job == null
        ? 0
        : switch (job.salaryType) {
            'YEARLY' => job.salaryAmount / daysInYear,
            'MONTHLY' => job.salaryAmount / daysInMonth,
            'DAILY' => job.salaryAmount,
            _ => job.salaryAmount * paidMinutes / 60,
          };
    final transport = job == null
        ? 0.0
        : switch (job.transportType) {
            'PER_SHIFT' => job.transportAmount,
            'MONTHLY' => job.transportAmount / daysInMonth,
            _ => 0.0,
          };
    final allowances = _allowanceDrafts.fold<double>(
      0,
      (total, entry) =>
          total + (double.tryParse(entry.amountController.text.trim()) ?? 0),
    );
    return salary + transport + allowances;
  }

  Future<PayrollJob?> _fetchPayrollJob(int jobId) async {
    if (TrialModeService().isTrialMode) {
      for (final job in TrialModeService().jobs) {
        if (job.id == jobId) return job;
      }
      return null;
    }
    final response = await BackendHttpClient.get(
      Uri.parse('$kBackendBaseUrl/api/jobs'),
      headers: _authHeaders(),
    );
    if (response.statusCode != 200) {
      throw Exception('HTTP ${response.statusCode}: ${response.body}');
    }
    final jobs = (jsonDecode(response.body) as List<dynamic>).map(
      (item) => PayrollJob.fromJson(item as Map<String, dynamic>),
    );
    for (final job in jobs) {
      if (job.id == jobId) return job;
    }
    return null;
  }

  void _startNotificationChecker() {
    _notificationTimer?.cancel();
    _checkDueNotifications();
    _notificationTimer = Timer.periodic(const Duration(minutes: 5), (_) {
      _checkDueNotifications();
    });
  }

  void _checkDueNotifications() {
    if (!mounted || !_activeSettings.enableNotifications) return;
    final now = DateTime.now();
    final bool isJa = _activeSettings.language == 'ja';

    for (final event in _events) {
      if (!event.isNotificationEnabled || event.isComplete) continue;
      final DateTime baseTime = event.isTodo
          ? (event.isAllDay
                ? DateTime(
                    event.endTimeInTimezone(_activeSettings.timezone).year,
                    event.endTimeInTimezone(_activeSettings.timezone).month,
                    event.endTimeInTimezone(_activeSettings.timezone).day,
                    9,
                    0,
                  )
                : event.endTimeInTimezone(_activeSettings.timezone))
          : (event.isAllDay
                ? DateTime(
                    event
                        .effectiveTimeInTimezone(_activeSettings.timezone)
                        .year,
                    event
                        .effectiveTimeInTimezone(_activeSettings.timezone)
                        .month,
                    event.effectiveTimeInTimezone(_activeSettings.timezone).day,
                    9,
                    0,
                  )
                : event.effectiveTimeInTimezone(_activeSettings.timezone));
      for (final minutes in event.notificationTimes) {
        final DateTime notifyAt = baseTime.subtract(Duration(minutes: minutes));
        final diffSeconds = now.difference(notifyAt).inSeconds;
        if (diffSeconds < 0 || diffSeconds >= 360) continue;
        final key =
            '${event.id ?? event.title}_${minutes}_${notifyAt.toIso8601String()}';
        if (_sentNotificationKeys.contains(key)) continue;
        _sentNotificationKeys.add(key);

        final String timeLabel = DateFormat('HH:mm').format(baseTime);
        final String body = isJa
            ? '開始/期限時刻: $timeLabel (${event.eventType})'
            : 'Starts/Due at $timeLabel (${event.eventType})';
        showBrowserNotification(event.title, body);
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            behavior: SnackBarBehavior.floating,
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 80),
            backgroundColor: const Color(0xFF1C1C1E),
            content: Row(
              children: [
                Icon(
                  CupertinoIcons.bell_fill,
                  color: Theme.of(context).colorScheme.primary,
                  size: 18,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '${event.title} ($timeLabel)',
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }
    }
  }

  final Set<String> _inFlightEventLoads = {};
  final Map<String, DateTime> _lastNonForcedEventLoads = {};

  Future<void> _initLoadEvents() async {
    if (TrialModeService().isTrialMode) {
      _syncTrialEventsFromMemory();
      return;
    }
    await _loadCachedEvents(_focusedDay.year);
    await fetchEventsFromJava(
      targetYear: _focusedDay.year,
      silent: true,
      force: true,
    );
  }

  Future<void> _loadCachedEvents(int year) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = prefs.getString('cached_events_$year');
      if (encoded == null || encoded.isEmpty) return;
      final decoded = jsonDecode(encoded);
      if (decoded is! List) return;
      final cachedEvents = decoded
          .whereType<Map>()
          .map(
            (item) => DailyEvent.fromJson(
              item.map((key, value) => MapEntry(key.toString(), value)),
            ),
          )
          .toList();
      _yearlyEventsCache[year] = List<DailyEvent>.from(cachedEvents);
      if (!mounted ||
          year != _focusedDay.year ||
          _events.isNotEmpty ||
          cachedEvents.isEmpty) {
        return;
      }
      setState(() {
        _events = List<DailyEvent>.from(cachedEvents);
      });
    } catch (_) {}
  }

  Future<void> _loadSeasonalEventAsset() async {
    await SeasonalEventsService.ensureLoaded();
    if (!mounted) return;
    if (TrialModeService().isTrialMode) {
      _syncTrialEventsFromMemory();
      return;
    }
    if (_events.isEmpty) return;

    final years = {..._yearlyEventsCache.keys, _focusedDay.year};
    setState(() {
      for (final year in years) {
        final currentEvents = year == _focusedDay.year
            ? _events
            : _yearlyEventsCache[year] ?? const <DailyEvent>[];
        final existing = currentEvents
            .where(
              (event) =>
                  event.eventType != 'Seasonal' ||
                  (event.id != null && event.id != 0),
            )
            .toList();
        final updated = [
          ...existing,
          ...SeasonalEventsService.generate(
            year: year,
            language: _activeSettings.language,
            timezone: _activeSettings.timezone,
            selectedCountries:
                _activeSettings.seasonalEventCountries ??
                UserAppSettings.defaultSeasonalEventCountries(
                  _activeSettings.timezone,
                  _activeSettings.language,
                ),
            existing: existing,
          ),
        ];
        _yearlyEventsCache[year] = List<DailyEvent>.from(updated);
        if (year == _focusedDay.year) _events = updated;
      }
    });
  }

  Future<void> _saveCachedEvents(int year, List<DailyEvent> events) async {
    _yearlyEventsCache[year] = List<DailyEvent>.from(events);
    try {
      final prefs = await SharedPreferences.getInstance();
      final encoded = jsonEncode(events.map((e) => e.toJson()).toList());
      await prefs.setString('cached_events_$year', encoded);
    } catch (_) {}
  }

  String _ownBirthdaySettingKey(String userId, int year) =>
      'own_birthday_age_setting_${userId}_$year';

  String _ownBirthdayPayloadKey(String userId, int year, bool showAge) =>
      'own_birthday_payload_${userId}_${year}_${showAge ? "age" : "noage"}';

  Future<List<DailyEvent>?> _loadOwnBirthdayCache(
    String userId,
    int year,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final setting =
          prefs.getBool(_ownBirthdaySettingKey(userId, year)) ??
          _activeSettings.showBirthdayAge;
      if (setting != _activeSettings.showBirthdayAge) return null;
      final raw = prefs.getString(
        _ownBirthdayPayloadKey(userId, year, setting),
      );
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      if (decoded is! List) return null;
      return decoded
          .whereType<Map>()
          .map((item) => DailyEvent.fromJson(
                item.map((key, value) => MapEntry(key.toString(), value)),
              ))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveOwnBirthdayCache(
    String userId,
    int year,
    List<DailyEvent> events,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final showAge = _activeSettings.showBirthdayAge;
      await prefs.setBool(_ownBirthdaySettingKey(userId, year), showAge);
      await prefs.setString(
        _ownBirthdayPayloadKey(userId, year, showAge),
        jsonEncode(events.map((event) => event.toJson()).toList()),
      );
    } catch (_) {}
  }

  Future<void> _loadYearEventsSilently(
    int year, {
    bool force = false,
  }) async {
    await fetchEventsFromJava(
      targetYear: year,
      silent: true,
      force: force,
    );
  }

  Future<void> _showCalendarAddActions(
    BuildContext context,
    DateTime initialDate,
  ) async {
    final isJapanese = _activeSettings.language == 'ja';
    final action = await showCupertinoModalPopup<String>(
      context: context,
      builder: (context) => CupertinoActionSheet(
        actions: [
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context, 'event'),
            child: Text(isJapanese ? '新規予定' : 'New Event'),
          ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(context, 'job'),
            child: Text(isJapanese ? '勤務予定を追加' : 'Add Job Shift'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          onPressed: () => Navigator.pop(context),
          child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
    if (!context.mounted || action == null) return;
    if (action == 'event') {
      await _showAddEventDialog(context, initialDate);
      return;
    }

    try {
      final selection = await showCalendarJobSelector(
        context: context,
        backendBaseUrl: kBackendBaseUrl,
        authToken: widget.authToken,
        currency: _activeSettings.currency,
        isJapanese: isJapanese,
      );
      if (selection != null && context.mounted) {
        await _showAddEventDialog(
          context,
          initialDate,
          initialEventType: 'Job',
          initialJob: selection.job,
          initialSingleShift: selection.isSingleShift,
        );
      }
    } catch (error) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            isJapanese
                ? '勤務先を読み込めませんでした: $error'
                : 'Could not load jobs: $error',
          ),
        ),
      );
    }
  }

  Future<void> _navigateCalendarPeriod(int offset) async {
    final currentDate = _isDayView ? _selectedDay : _focusedDay;
    final targetDate = _isDayView
        ? DateTime(
            currentDate.year,
            currentDate.month,
            currentDate.day + offset,
          )
        : DateTime(currentDate.year, currentDate.month + offset, 1);
    setState(() {
      _focusedDay = targetDate;
      if (_isDayView) _selectedDay = targetDate;
    });
    _syncMonthPageController(targetDate);
    await _loadYearEventsSilently(targetDate.year);
  }

  Future<void> _openEventDetails(BuildContext context, DailyEvent event) async {
    final isJapanese = _activeSettings.language == 'ja';
    DailyEvent? updatedEvent;
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute<Map<String, dynamic>>(
        builder: (detailContext) => EventDetailPage(
          event: event,
          authToken: widget.authToken,
          isJapanese: isJapanese,
          appTimezone: _activeSettings.timezone,
          currency: _activeSettings.currency,
          onNotificationPermissionGranted: _registerWebPushSubscription,
          onDelete: (id) => _deleteEvent(id),
          onDeleteOptimistic: (deletedEvent, {required bool includeFuture}) {
            setState(() {
              _events.removeWhere(
                (e) => e.matchesDeletedEvent(
                  deletedEvent,
                  includeFuture: includeFuture,
                ),
              );
            });
            unawaited(_saveCachedEvents(_focusedDay.year, _events));
          },
          onDeleteFailed: () {
            unawaited(
              fetchEventsFromJava(targetYear: _focusedDay.year, silent: true),
            );
          },
          onUpdate: ([savedEvent]) {
            if (savedEvent != null) {
              updatedEvent = savedEvent;
              final targetDate = savedEvent.isTodo
                  ? savedEvent.displayEndTime
                  : (savedEvent.displayStartTime ??
                      savedEvent.displayEndTime);
              final targetYear = targetDate.year;
              final yearChanged = targetYear != _focusedDay.year;
              setState(() {
                final index = _events.indexWhere(
                  (item) => item.id == savedEvent.id,
                );
                if (index >= 0) {
                  _events[index] = savedEvent;
                } else {
                  _events.add(savedEvent);
                }
                for (final entry in _yearlyEventsCache.entries) {
                  final cachedIndex = entry.value.indexWhere(
                    (item) => item.id == savedEvent.id,
                  );
                  if (cachedIndex >= 0) {
                    entry.value[cachedIndex] = savedEvent;
                  }
                }
                if (targetYear != _focusedDay.year) {
                  _focusedDay = DateTime(
                    targetYear,
                    _focusedDay.month,
                    _focusedDay.day,
                  );
                  _selectedDay = targetDate;
                }
              });
              _syncMonthPageController(
                targetDate,
                animate: false,
              );
              if (!yearChanged) {
                unawaited(_saveCachedEvents(targetYear, _events));
              }
              if (yearChanged || !_yearlyEventsCache.containsKey(targetYear)) {
                unawaited(
                  fetchEventsFromJava(
                    targetYear: targetYear,
                    silent: true,
                    force: true,
                  ),
                );
              }
            }
          },
          onViewTimeline: () {
            final eventDate = event.isTodo
                ? event.endTimeInTimezone(_activeSettings.timezone)
                : event.effectiveTimeInTimezone(_activeSettings.timezone);
            final selectedDate = DateTime(
              eventDate.year,
              eventDate.month,
              eventDate.day,
            );
            final yearChanged = selectedDate.year != _focusedDay.year;
            setState(() {
              _timelineReturnEvent = event;
              _selectedDay = selectedDate;
              _focusedDay = selectedDate;
              _isYearView = false;
              _isDayView = true;
            });
            Navigator.pop(detailContext);
            if (yearChanged) {
              unawaited(_loadYearEventsSilently(selectedDate.year));
            }
          },
          onEdit: (currentEventType) async {
            final editTz = event.startTimezone.trim().isNotEmpty
                ? event.startTimezone
                : _activeSettings.timezone;
            final bool? isUpdated = await _showAddEventDialog(
              detailContext,
              event.effectiveTimeInTimezone(editTz),
              eventToEdit: event,
              initialEventType: currentEventType,
            );
            if (isUpdated == true && detailContext.mounted) {
              globalLoading.value = false;
              final DailyEvent? newlySavedEvent =
                  updatedEvent ??
                  _events.cast<DailyEvent?>().firstWhere(
                    (item) => item?.id == event.id,
                    orElse: () => null,
                  );
              final DateTime targetDate = newlySavedEvent != null
                  ? newlySavedEvent.effectiveTimeInTimezone(
                      _activeSettings.timezone,
                    )
                  : event.effectiveTimeInTimezone(_activeSettings.timezone);
              Navigator.of(detailContext).pop(<String, dynamic>{
                'edited': true,
                'targetDate': targetDate,
              });
              return true;
            }
            return false;
          },
          allEventTypes: _eventTypes,
          onEventTypeChanged: (newType) {
            setState(() => _eventType = newType);
          },
        ),
      ),
    );
    if (result?['edited'] == true && result?['targetDate'] is DateTime) {
      final DateTime targetDate = result!['targetDate'] as DateTime;
      final DateTime normalized = DateTime(
        targetDate.year,
        targetDate.month,
        targetDate.day,
      );
      if (mounted) {
        setState(() {
          _focusedDay = normalized;
          _selectedDay = normalized;
          _isYearView = false;
          _isDayView = false;
        });
        _syncMonthPageController(normalized, animate: false);
      }
      try {
        await fetchEventsFromJava(
          targetYear: normalized.year,
          force: true,
        );
      } finally {
        if (mounted) {
          globalLoading.value = false;
        }
      }
    }
  }

  Future<bool?> _showAddEventDialog(
    BuildContext context,
    DateTime initialDate, {
    DailyEvent? eventToEdit,
    String? initialEventType,
    PayrollJob? initialJob,
    bool initialSingleShift = false,
    DateTime? initialStartTime,
  }) async {
    final themeColors = AppThemePalette.of(context);
    final bool isEditing = eventToEdit != null;
    final bool isJapanese = _activeSettings.language == 'ja';
    _titleController.text =
        initialJob?.title ?? (isEditing ? eventToEdit.title : '');
    _memoController.text =
        initialJob?.place ?? (isEditing ? eventToEdit.description : '');
    _jobId = initialJob?.id ?? (isEditing ? eventToEdit.jobId : null);
    _selectedPayrollJob = initialJob;
    _isPaidJob = isEditing ? eventToEdit.isPaidJob : true;
    _isTodo = _activeSettings.enableTodoList
        ? (isEditing ? eventToEdit.isTodo : false)
        : false;
    _setDue = _isTodo && isEditing
        ? (eventToEdit.setDue && !isNoDueDateTodoEvent(eventToEdit))
        : false;
    _setDueTime = (_isTodo && isEditing)
        ? (_setDue && !eventToEdit.isAllDay)
        : false;
    _isComplete = isEditing ? eventToEdit.isComplete : false;
    _isNotificationEnabled = isEditing
        ? (!(_isTodo && !_setDue) && eventToEdit.isNotificationEnabled)
        : false;
    _notificationTimes = isEditing
        ? (eventToEdit.notificationTimes.toSet().toList()..sort())
        : [15];
    _breakMinutes = isEditing ? eventToEdit.breakMinutes : 0;
    _deductionController.text = isEditing
        ? _formatPayrollAmount(eventToEdit.deductionAmount)
        : '0';
    for (final entry in _allowanceDrafts) {
      entry.dispose();
    }
    _allowanceDrafts = isEditing
        ? eventToEdit.allowanceEntries
              .map(
                (entry) => _AllowanceDraft(
                  name: entry.name,
                  amount: _formatPayrollAmount(entry.amount),
                ),
              )
              .toList()
        : [];
    if (isEditing &&
        _allowanceDrafts.isEmpty &&
        eventToEdit.allowanceType != 'NONE' &&
        eventToEdit.allowanceAmount > 0) {
      _allowanceDrafts.add(
        _AllowanceDraft(
          name: switch (eventToEdit.allowanceType) {
            'MEAL' => _activeSettings.language == 'ja' ? '賄い' : 'Meal',
            'BONUS' => _activeSettings.language == 'ja' ? 'ボーナス' : 'Bonus',
            _ => _activeSettings.language == 'ja' ? 'その他' : 'Other',
          },
          amount: _formatPayrollAmount(eventToEdit.allowanceAmount),
        ),
      );
    }
    _shiftSalaryController.text = isEditing && eventToEdit.shiftSalary != null
        ? _formatPayrollAmount(eventToEdit.shiftSalary!)
        : '';
    _totalPayController.clear();
    _workplacePay = const WorkplacePaySettings();
    _workplacePayLoadedJobId = null;
    if (isEditing && eventToEdit.id != null) {
      unawaited(
        ShiftPayOverrideStore.get(eventToEdit.id!).then((value) {
          if (value != null) {
            _totalPayController.text = _formatPayrollAmount(value);
          }
        }),
      );
    }
    _startTimezone = (isEditing && isKnownTimezone(eventToEdit.startTimezone))
        ? eventToEdit.startTimezone
        : _defaultUserTimezone();
    _endTimezone = (isEditing && isKnownTimezone(eventToEdit.endTimezone))
        ? eventToEdit.endTimezone
        : _startTimezone;
    if (isEditing && eventToEdit.isTodo) {
      final todoTz = eventToEdit.timezone.trim().isNotEmpty
          ? eventToEdit.timezone
          : _activeSettings.timezone;
      if (isKnownTimezone(todoTz)) {
        _endTimezone = todoTz;
        _startTimezone = todoTz;
      }
    }
    final DateTime now = DateTime.now();
    final DateTime? previousStartTime = isEditing
        ? (eventToEdit.isTodo
              ? eventToEdit.endTimeInTimezone(_endTimezone)
              : eventToEdit.startTimeInTimezone(_startTimezone))
        : null;
    final DateTime? previousEndTime = isEditing
        ? eventToEdit.endTimeInTimezone(_endTimezone)
        : null;
    _startTime =
        previousStartTime ??
        initialStartTime ??
        DateTime(
          initialDate.year,
          initialDate.month,
          initialDate.day,
          now.hour,
          0,
        );
    _endTime = previousEndTime ?? _startTime.add(const Duration(hours: 1));
    _eventType =
        initialEventType ?? (isEditing ? eventToEdit.eventType : 'Task');
    _selectedJobSummary = initialJob != null
        ? '${initialJob.title}${initialJob.place.isEmpty ? '' : ' • ${initialJob.place}'}'
        : initialSingleShift
        ? (isJapanese ? '単発シフト' : 'Single shift')
        : (_jobId == null ? null : (isJapanese ? '勤務先に連携済み' : 'Linked job'));
    _isAllDay = isEditing ? eventToEdit.isAllDay : false;
    _isRepeating = isEditing ? eventToEdit.isRepeating : false;
    _repeatType =
        (_isRepeating &&
            isEditing &&
            eventToEdit.repeatType != null &&
            _repeatOptions.contains(eventToEdit.repeatType))
        ? eventToEdit.repeatType!
        : (_isRepeating ? 'Daily' : 'None');
    _repeatDays = isEditing && eventToEdit.repeatDays != null
        ? eventToEdit.repeatDays!
              .split(',')
              .map((day) => day.trim().toUpperCase())
              .where(_repeatDayTokens.contains)
              .toSet()
        : {};
    final storedCustomFrequency = isEditing
        ? eventToEdit.customRepeatFrequency?.toUpperCase()
        : null;
    _customRepeatFrequency =
        storedCustomFrequency != null &&
            _customRepeatFrequencies.contains(storedCustomFrequency)
        ? storedCustomFrequency
        : 'WEEKLY';
    _customRepeatInterval = isEditing
        ? (eventToEdit.customRepeatInterval ?? 1)
        : 1;
    _customRepeatMonths = isEditing
        ? _parseRepeatNumberSet(eventToEdit.customRepeatMonths, maximum: 12)
        : {};
    if (_customRepeatMonths.isEmpty) {
      _customRepeatMonths.add(_startTime.month);
    }
    _customRepeatMonthDays = isEditing
        ? _parseRepeatNumberSet(eventToEdit.customRepeatMonthDays, maximum: 31)
        : {};
    if (_customRepeatMonthDays.isEmpty) {
      _customRepeatMonthDays.add(_startTime.day);
    }
    _customRepeatMonthlyUsesWeekday =
        isEditing &&
        eventToEdit.customRepeatWeekOfMonth != null &&
        eventToEdit.customRepeatWeekday != null;
    final storedWeekOfMonth = isEditing
        ? eventToEdit.customRepeatWeekOfMonth
        : null;
    _customRepeatWeekOfMonth =
        storedWeekOfMonth != null &&
            storedWeekOfMonth >= 1 &&
            storedWeekOfMonth <= 4
        ? storedWeekOfMonth
        : ((_startTime.day - 1) ~/ 7 + 1).clamp(1, 4).toInt();
    final storedWeekday = isEditing
        ? eventToEdit.customRepeatWeekday?.toUpperCase()
        : null;
    _customRepeatWeekday =
        storedWeekday != null && _repeatDayTokens.contains(storedWeekday)
        ? storedWeekday
        : _repeatDayToken(_startTime);
    if (_repeatType == 'CUSTOM' && _repeatDays.isEmpty) {
      _repeatDays.add(_repeatDayToken(_startTime));
    }
    _endOn = isEditing
        ? (eventToEdit.endOn ?? (eventToEdit.repeatEndOn != null))
        : false;

    if (isEditing && eventToEdit.repeatEndOn != null) {
      _repeatEndDate = DailyEvent.convertUtcToTimezone(
        eventToEdit.repeatEndOn!,
        eventToEdit.startTimezone,
      );
    } else {
      _repeatEndDate = initialDate.add(const Duration(days: 1));
    }
    String?
    activePicker; // 'startDate', 'startTime', 'startTz', 'endDate', 'endTime', 'endTz', 'repeatEnd'
    var initialJobLookupStarted = false;
    String repeatDisplayLabel(String value) {
      if (isJapanese) {
        switch (value) {
          case 'Daily':
            return '毎日';
          case 'Weekly':
            return '毎週';
          case 'Biweekly':
            return '2週間ごと';
          case 'Monthly':
            return '毎月';
          case 'Yearly':
            return '毎年';
          case 'CUSTOM':
            return 'カスタム';
          case 'None':
          default:
            return 'しない';
        }
      }
      switch (value) {
        case 'Daily':
          return 'Every Day';
        case 'Weekly':
          return 'Every Week';
        case 'Biweekly':
          return 'Every 2 Weeks';
        case 'Monthly':
          return 'Every Month';
        case 'Yearly':
          return 'Every Year';
        case 'CUSTOM':
          return 'Custom';
        case 'None':
        default:
          return 'Never';
      }
    }

    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          void togglePicker(String key) {
            setDialogState(() {
              activePicker = (activePicker == key) ? null : key;
            });
          }

          Future<void> chooseJobProfile() async {
            try {
              final selection = await showCalendarJobSelector(
                context: context,
                backendBaseUrl: kBackendBaseUrl,
                authToken: widget.authToken,
                currency: _activeSettings.currency,
                isJapanese: isJapanese,
              );
              if (selection == null) return;
              final job = selection.job;
              setDialogState(() {
                _eventType = 'Job';
                _jobId = job?.id;
                _selectedPayrollJob = job;
                _selectedJobSummary = job == null
                    ? (isJapanese ? '単発シフト' : 'Single shift')
                    : '${job.title}${job.place.isEmpty ? '' : ' • ${job.place}'}';
                if (job != null) {
                  _titleController.text = job.title;
                  _memoController.text = job.place;
                }
                activePicker = null;
              });
            } catch (error) {
              if (!context.mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    isJapanese
                        ? '勤務先を読み込めませんでした: $error'
                        : 'Could not load jobs: $error',
                  ),
                ),
              );
            }
          }

          Future<void> chooseBreakMinutes() async {
            final selected = await showCupertinoModalPopup<String>(
              context: context,
              builder: (sheetContext) => CupertinoActionSheet(
                title: Text(isJapanese ? '休憩時間' : 'Break Time'),
                actions: [
                  for (final minutes in [0, 15, 30, 45, 60, 90])
                    CupertinoActionSheetAction(
                      onPressed: () =>
                          Navigator.pop(sheetContext, minutes.toString()),
                      child: Text(isJapanese ? '$minutes分' : '$minutes min'),
                    ),
                  CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(sheetContext, 'custom'),
                    child: Text(isJapanese ? 'カスタム...' : 'Custom...'),
                  ),
                ],
                cancelButton: CupertinoActionSheetAction(
                  isDefaultAction: true,
                  onPressed: () => Navigator.pop(sheetContext),
                  child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                ),
              ),
            );
            if (selected == null || !context.mounted) return;
            if (selected != 'custom') {
              setDialogState(() => _breakMinutes = int.parse(selected));
              return;
            }

            final controller = TextEditingController(
              text: _breakMinutes.toString(),
            );
            final entered = await showCupertinoDialog<String>(
              context: context,
              builder: (dialogContext) => CupertinoAlertDialog(
                title: Text(isJapanese ? '休憩時間を入力' : 'Custom Break Time'),
                content: Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: CupertinoTextField(
                    controller: controller,
                    autofocus: true,
                    keyboardType: TextInputType.number,
                    placeholder: isJapanese ? '分' : 'Minutes',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                actions: [
                  CupertinoDialogAction(
                    onPressed: () => Navigator.pop(dialogContext),
                    child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                  ),
                  CupertinoDialogAction(
                    onPressed: () =>
                        Navigator.pop(dialogContext, controller.text),
                    child: Text(isJapanese ? '完了' : 'Done'),
                  ),
                ],
              ),
            );
            controller.dispose();
            if (entered == null || !context.mounted) return;
            final minutes = int.tryParse(entered.trim());
            if (minutes == null || minutes < 0 || minutes > 1440) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    isJapanese
                        ? '0〜1440分の休憩時間を入力してください'
                        : 'Enter a break between 0 and 1440 minutes.',
                  ),
                ),
              );
              return;
            }
            setDialogState(() => _breakMinutes = minutes);
          }

          String notificationLabel(int minutes) {
            if (minutes == 0) {
              return isJapanese ? '予定の時刻' : 'At time of event';
            }
            if (minutes < 60) {
              return isJapanese ? '$minutes分前' : '$minutes min before';
            }
            if (minutes % 60 == 0 && minutes < 1440) {
              final hours = minutes ~/ 60;
              return isJapanese
                  ? '$hours時間前'
                  : '$hours hour${hours == 1 ? '' : 's'} before';
            }
            if (minutes == 1440) return isJapanese ? '1日前' : '1 day before';
            return isJapanese ? '$minutes分前' : '$minutes min before';
          }

          Future<void> chooseNotificationTime({int? current}) async {
            const presets = [0, 5, 10, 15, 30, 60, 120, 180, 360, 720, 1440];
            final selectedOption = await showCupertinoModalPopup<int>(
              context: context,
              builder: (actionContext) => CupertinoActionSheet(
                title: Text(isJapanese ? '通知タイミング' : 'Notification Time'),
                actions: [
                  for (final minutes in {...presets, ?current}.toList()..sort())
                    if (minutes == current ||
                        !_notificationTimes.contains(minutes))
                      CupertinoActionSheetAction(
                        onPressed: () => Navigator.pop(actionContext, minutes),
                        child: Text(notificationLabel(minutes)),
                      ),
                  CupertinoActionSheetAction(
                    onPressed: () => Navigator.pop(actionContext, -1),
                    child: Text(isJapanese ? 'カスタム...' : 'Custom...'),
                  ),
                ],
                cancelButton: CupertinoActionSheetAction(
                  isDefaultAction: true,
                  onPressed: () => Navigator.pop(actionContext),
                  child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                ),
              ),
            );
            if (selectedOption == null || !context.mounted) return;
            var selected = selectedOption;
            if (selectedOption == -1) {
              final controller = TextEditingController();
              final entered = await showCupertinoDialog<String>(
                context: context,
                builder: (dialogContext) => CupertinoAlertDialog(
                  title: Text(
                    isJapanese ? '何分前に通知しますか？' : 'Custom Notification Time',
                  ),
                  content: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: CupertinoTextField(
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      placeholder: isJapanese ? '分前' : 'Minutes before',
                      style: const TextStyle(fontSize: 16),
                    ),
                  ),
                  actions: [
                    CupertinoDialogAction(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: Text(isJapanese ? 'キャンセル' : 'Cancel'),
                    ),
                    CupertinoDialogAction(
                      onPressed: () =>
                          Navigator.pop(dialogContext, controller.text.trim()),
                      child: Text(isJapanese ? '完了' : 'Done'),
                    ),
                  ],
                ),
              );
              controller.dispose();
              if (entered == null || !context.mounted) return;
              final parsed = int.tryParse(entered);
              if (parsed == null || parsed < 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      isJapanese
                          ? '0以上の分数を入力してください'
                          : 'Enter a whole number of minutes, zero or greater.',
                    ),
                  ),
                );
                return;
              }
              selected = parsed;
            }
            final times = [..._notificationTimes];
            if (current != null) times.remove(current);
            if (times.contains(selected)) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    isJapanese
                        ? '同じ通知タイミングは追加できません'
                        : 'That notification time is already selected.',
                  ),
                ),
              );
              return;
            }
            times.add(selected);
            times.sort();
            setDialogState(() {
              _notificationTimes = times;
            });
          }

          Future<void> handleSubmit() async {
            if (!_isTodo && _eventType == 'Job') {
              final deduction = double.tryParse(
                _deductionController.text.trim(),
              );
              final allowances = _allowanceDrafts.map((entry) {
                final name = sanitizeInputText(entry.nameController.text);
                final amount = double.tryParse(
                  entry.amountController.text.trim(),
                );
                return name.isEmpty ||
                        !isWithinInputLimit(name, 80) ||
                        amount == null ||
                        !amount.isFinite ||
                        amount < 0
                    ? null
                    : amount;
              });
              final shiftSalaryText = _shiftSalaryController.text.trim();
              final shiftSalary = shiftSalaryText.isEmpty
                  ? null
                  : double.tryParse(shiftSalaryText);
              final totalPayText = _totalPayController.text.trim();
              final totalPay = totalPayText.isEmpty
                  ? null
                  : double.tryParse(totalPayText);
              if (deduction == null ||
                  !deduction.isFinite ||
                  deduction < 0 ||
                  allowances.contains(null) ||
                  (_isPaidJob &&
                      totalPayText.isNotEmpty &&
                      (totalPay == null ||
                          !totalPay.isFinite ||
                          totalPay < 0)) ||
                  (_isPaidJob &&
                      shiftSalaryText.isNotEmpty &&
                      (shiftSalary == null ||
                          !shiftSalary.isFinite ||
                          shiftSalary < 0))) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      isJapanese
                          ? '給与額、控除額、手当金額は0以上の数値を入力してください'
                          : 'Enter valid non-negative salary, deduction, and allowance amounts.',
                    ),
                  ),
                );
                return;
              }
            }
            final invalidCustomRepeat =
                _isRepeating &&
                _repeatType == 'CUSTOM' &&
                (_customRepeatInterval < 1 ||
                    (_customRepeatFrequency == 'YEARLY' &&
                        (_customRepeatInterval > 100 ||
                            _customRepeatMonths.isEmpty)) ||
                    (_customRepeatFrequency == 'MONTHLY' &&
                        (_customRepeatInterval > 12 ||
                            (_customRepeatMonthlyUsesWeekday
                                ? (_customRepeatWeekOfMonth < 1 ||
                                      _customRepeatWeekOfMonth > 4 ||
                                      !_repeatDayTokens.contains(
                                        _customRepeatWeekday,
                                      ))
                                : _customRepeatMonthDays.isEmpty))) ||
                    (_customRepeatFrequency == 'WEEKLY' &&
                        (_customRepeatInterval > 52 || _repeatDays.isEmpty)) ||
                    (_customRepeatFrequency == 'DAILY' &&
                        _customRepeatInterval > 365));
            if (!_isTodo && invalidCustomRepeat) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  behavior: SnackBarBehavior.floating,
                  content: Text(
                    isJapanese
                        ? '繰り返し設定を確認してください'
                        : 'Check the custom repeat settings.',
                  ),
                ),
              );
              return;
            }
            _normalizeModalTimeRange();
            if (isEditing && eventToEdit.id != null) {
              globalLoading.value = true;
              final bool success = await _updateEvent(
                eventToEdit.id!,
                _startTime,
                _endTime,
              );
              if (success && context.mounted) {
                await _persistTotalPayOverride(eventToEdit.id);
                if (!context.mounted) return;
                Navigator.pop(context, true);
              }
            } else {
              await _makeNewEvents(_startTime, _endTime);
            }
          }

          Widget buildGroupedCard(List<Widget> children) {
            return Container(
              decoration: BoxDecoration(
                color: themeColors.surface,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (int i = 0; i < children.length; i++) ...[
                    children[i],
                    if (i < children.length - 1)
                      Divider(
                        height: 1,
                        thickness: 0.5,
                        indent: 16,
                        color: themeColors.hairline,
                      ),
                  ],
                ],
              ),
            );
          }

          Widget buildApplePill({
            required String label,
            required bool isActive,
            required VoidCallback onTap,
            IconData? icon,
          }) {
            return GestureDetector(
              onTap: onTap,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isActive
                      ? themeColors.accent.withOpacity(0.14)
                      : themeColors.secondarySurface,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(
                        icon,
                        size: 13,
                        color: isActive
                            ? themeColors.accent
                            : themeColors.secondaryText,
                      ),
                      const SizedBox(width: 4),
                    ],
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: isActive
                            ? themeColors.accent
                            : themeColors.secondaryText,
                      ),
                    ),
                  ],
                ),
              ),
            );
          }

          Widget buildResponsivePickerRow({
            required String label,
            required List<Widget> pills,
            required bool isVeryNarrow,
          }) {
            if (isVeryNarrow) {
              return Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 10,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(fontSize: 15, color: themeColors.text),
                    ),
                    const SizedBox(height: 8),
                    Wrap(spacing: 6, runSpacing: 6, children: pills),
                  ],
                ),
              );
            }
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Text(
                    label,
                    style: TextStyle(fontSize: 15, color: themeColors.text),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 6,
                      runSpacing: 6,
                      children: pills,
                    ),
                  ),
                ],
              ),
            );
          }

          Widget buildInlineDatePicker({
            required String pickerKey,
            required DateTime currentDate,
            required bool expanded,
            required void Function(DateTime picked) onDateChanged,
            DateTime? minimumDate,
            DateTime? maximumDate,
          }) {
            return InlineCalendarDatePicker(
              key: ValueKey(pickerKey),
              selectedDate: currentDate,
              onDateChanged: onDateChanged,
              isJapanese: isJapanese,
              expanded: expanded,
              minimumDate: minimumDate ?? DateTime(1920, 1, 1),
              maximumDate: maximumDate ?? DateTime(2100, 12, 31),
            );
          }

          final String datePattern = isJapanese ? 'yyyy/MM/dd' : 'MMM d, yyyy';

          if (_jobId != null &&
              _selectedPayrollJob == null &&
              !initialJobLookupStarted) {
            initialJobLookupStarted = true;
            final jobId = _jobId!;
            unawaited(() async {
              try {
                final job = await _fetchPayrollJob(jobId);
                if (!context.mounted || _jobId != jobId) return;
                if (job == null) {
                  throw StateError(
                    'Linked job was not present in the job list',
                  );
                }
                setDialogState(() {
                  _selectedPayrollJob = job;
                  _selectedJobSummary =
                      '${job.title}${job.place.isEmpty ? '' : ' • ${job.place}'}';
                });
              } catch (error) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      isJapanese
                          ? '勤務先を読み込めませんでした: $error'
                          : 'Could not load linked job: $error',
                    ),
                  ),
                );
              }
            }());
          }

          if (_jobId != null && _workplacePayLoadedJobId != _jobId) {
            final payJobId = _jobId!;
            _workplacePayLoadedJobId = payJobId;
            unawaited(
              WorkplacePayStore.load(payJobId).then((settings) {
                if (!context.mounted || _jobId != payJobId) return;
                setDialogState(() => _workplacePay = settings);
              }),
            );
          }

          Future<void> chooseWorkplacePay() async {
            final jobId = _jobId;
            if (jobId == null) return;
            final result = await showWorkplacePaySettingsSheet(
              context,
              initial: _workplacePay,
              isJapanese: isJapanese,
            );
            if (result == null) return;
            await WorkplacePayStore.save(jobId, result);
            if (!context.mounted) return;
            setDialogState(() => _workplacePay = result);
          }

          return Padding(
            padding: EdgeInsets.only(
              bottom: MediaQuery.of(context).viewInsets.bottom,
            ),
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(20),
              ),
              child: Container(
                height: MediaQuery.of(context).size.height * 0.94,
                color: themeColors.groupedBackground,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final bool isVeryNarrow = constraints.maxWidth < 365;
                    final double outerPadding = isVeryNarrow ? 12.0 : 16.0;

                    return Column(
                      children: [
                        // Apple Calendar Top Drag Handle + Navigation Bar
                        Container(
                          color: const Color(0xFFF9F9FB),
                          padding: const EdgeInsets.only(
                            top: 8,
                            bottom: 4,
                            left: 8,
                            right: 8,
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: 36,
                                height: 5,
                                decoration: BoxDecoration(
                                  color: const Color(0xFFC7C7CC),
                                  borderRadius: BorderRadius.circular(3),
                                ),
                              ),
                              Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  CupertinoButton(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: Text(
                                      isJapanese ? 'キャンセル' : 'Cancel',
                                      style: TextStyle(
                                        color: themeColors.accent,
                                        fontSize: 16,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    isEditing
                                        ? (isJapanese ? '予定を編集' : 'Edit Event')
                                        : (isJapanese ? '新規予定' : 'New Event'),
                                    style: TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.w600,
                                      color: themeColors.text,
                                    ),
                                  ),
                                  CupertinoButton(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                    ),
                                    onPressed: handleSubmit,
                                    child: Text(
                                      isEditing
                                          ? (isJapanese ? '更新' : 'Update')
                                          : (isJapanese ? '追加' : 'Add'),
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: themeColors.accent,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          height: 1,
                          thickness: 0.5,
                          color: Color(0xFFD1D1D6),
                        ),

                        // Scrollable Grouped Cards
                        Expanded(
                          child: SingleChildScrollView(
                            physics: const BouncingScrollPhysics(),
                            padding: EdgeInsets.fromLTRB(
                              outerPadding,
                              16,
                              outerPadding,
                              40,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                // Card 1: Title & Notes (Apple Calendar style)
                                buildGroupedCard([
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 4,
                                    ),
                                    child: TextField(
                                      controller: _titleController,
                                      maxLength: eventTitleMaxLength,
                                      maxLengthEnforcement:
                                          MaxLengthEnforcement.enforced,
                                      inputFormatters: const [
                                        SafeTextInputFormatter(),
                                        CodePointLengthFormatter(
                                          eventTitleMaxLength,
                                        ),
                                      ],
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: themeColors.text,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: isJapanese ? 'タイトル' : 'Title',
                                        hintStyle: TextStyle(
                                          color:
                                              CupertinoColors.placeholderText,
                                        ),
                                        border: InputBorder.none,
                                        counterText: '',
                                      ),
                                      onChanged: (_) => setDialogState(() {}),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 4,
                                    ),
                                    child: TextField(
                                      controller: _memoController,
                                      maxLines: 3,
                                      minLines: 1,
                                      maxLength: eventNotesMaxLength,
                                      maxLengthEnforcement:
                                          MaxLengthEnforcement.enforced,
                                      inputFormatters: const [
                                        SafeTextInputFormatter(),
                                        CodePointLengthFormatter(
                                          eventNotesMaxLength,
                                        ),
                                      ],
                                      style: TextStyle(
                                        fontSize: 16,
                                        color: themeColors.secondaryText,
                                      ),
                                      decoration: InputDecoration(
                                        hintText: isJapanese ? 'メモ' : 'Notes',
                                        hintStyle: TextStyle(
                                          color:
                                              CupertinoColors.placeholderText,
                                        ),
                                        border: InputBorder.none,
                                        counterText: '',
                                      ),
                                    ),
                                  ),
                                ]),
                                const SizedBox(height: 16),

                                // Card 2: To-Do List Sync Toggle (if enabled)
                                if (_activeSettings.enableTodoList) ...[
                                  buildGroupedCard([
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  isJapanese
                                                      ? 'To-Do リストに追加'
                                                      : 'Add to To-Do List',
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    color: themeColors.text,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  _isTodo
                                                      ? (isJapanese
                                                            ? '期限日・時刻のみ使用し To-Do と同期'
                                                            : 'Uses Due Date / Time & syncs with To-Do')
                                                      : (isJapanese
                                                            ? '通常のカレンダー予定'
                                                            : 'Standard calendar event'),
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    color: themeColors
                                                        .secondaryText,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                          CupertinoSwitch(
                                            value: _isTodo,
                                            onChanged: (bool value) {
                                              setDialogState(() {
                                                _isTodo = value;
                                                activePicker = null;
                                                if (_isTodo) {
                                                  _isRepeating = false;
                                                  _repeatType = 'None';
                                                  _setDue = true;
                                                  _setDueTime = false;
                                                  _isAllDay = true;
                                                  _endTime = DateTime(
                                                    _endTime.year,
                                                    _endTime.month,
                                                    _endTime.day,
                                                    23,
                                                    59,
                                                    59,
                                                  );
                                                } else {
                                                  _setDueTime = false;
                                                  _isAllDay = false;
                                                }
                                              });
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ]),
                                  const SizedBox(height: 16),
                                ],

                                // Card 3: All-day, Starts, Ends / Due Date & Timezone
                                buildGroupedCard([
                                  if (_isTodo)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        key: const ValueKey('todo-set-due'),
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              isJapanese ? '期限を設定' : 'Set Due',
                                              style: TextStyle(
                                                fontSize: 15,
                                                color: themeColors.text,
                                              ),
                                            ),
                                          ),
                                          CupertinoSwitch(
                                            value: _setDue,
                                            onChanged: (value) {
                                              setDialogState(() {
                                                _setDue = value;
                                                if (value) {
                                                  _isAllDay = !_setDueTime;
                                                } else {
                                                  _setDueTime = false;
                                                  _isAllDay = true;
                                                  activePicker = null;
                                                  _isNotificationEnabled =
                                                      false;
                                                  _notificationTimes = [15];
                                                }
                                                  _normalizeModalTimeRange();
                                              });
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  if (!_isTodo || _setDue)
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            _isTodo
                                                ? (isJapanese
                                                      ? '期限時刻を設定'
                                                      : 'Set Due Time')
                                                : (isJapanese
                                                      ? '終日'
                                                      : 'All-day'),
                                            style: TextStyle(
                                              fontSize: 15,
                                              color: themeColors.text,
                                            ),
                                          ),
                                          CupertinoSwitch(
                                            value: _isTodo
                                                ? _setDueTime
                                                : _isAllDay,
                                            onChanged: (bool value) {
                                              setDialogState(() {
                                                activePicker = null;
                                                if (_isTodo) {
                                                  _setDueTime = value;
                                                  _isAllDay = !_setDueTime;
                                                  if (!_setDueTime) {
                                                    _endTime = DateTime(
                                                      _endTime.year,
                                                      _endTime.month,
                                                      _endTime.day,
                                                      23,
                                                      59,
                                                      59,
                                                    );
                                                  } else if (previousEndTime !=
                                                      null) {
                                                    _endTime = DateTime(
                                                      _endTime.year,
                                                      _endTime.month,
                                                      _endTime.day,
                                                      previousEndTime.hour,
                                                      previousEndTime.minute,
                                                    );
                                                  } else {
                                                    final target =
                                                        DateTime.now().add(
                                                          const Duration(
                                                            hours: 1,
                                                          ),
                                                        );
                                                    _endTime = DateTime(
                                                      _endTime.year,
                                                      _endTime.month,
                                                      _endTime.day,
                                                      target.hour,
                                                      target.minute,
                                                    );
                                                  }
                                                } else {
                                                  _isAllDay = value;
                                                  if (_isAllDay) {
                                                    _startTime = DateTime(
                                                      _startTime.year,
                                                      _startTime.month,
                                                      _startTime.day,
                                                      0,
                                                      0,
                                                      0,
                                                    );
                                                    _endTime = DateTime(
                                                      _endTime.year,
                                                      _endTime.month,
                                                      _endTime.day,
                                                      23,
                                                      59,
                                                      59,
                                                    );
                                                  } else if (previousStartTime !=
                                                          null &&
                                                      previousEndTime != null) {
                                                    _startTime = DateTime(
                                                      _startTime.year,
                                                      _startTime.month,
                                                      _startTime.day,
                                                      previousStartTime.hour,
                                                      previousStartTime.minute,
                                                    );
                                                    _endTime = DateTime(
                                                      _endTime.year,
                                                      _endTime.month,
                                                      _endTime.day,
                                                      previousEndTime.hour,
                                                      previousEndTime.minute,
                                                    );
                                                  } else {
                                                    final currentNow =
                                                        DateTime.now();
                                                    _startTime = DateTime(
                                                      _startTime.year,
                                                      _startTime.month,
                                                      _startTime.day,
                                                      currentNow.hour,
                                                      0,
                                                    );
                                                    _endTime = _startTime.add(
                                                      const Duration(hours: 1),
                                                    );
                                                  }
                                                }
                                                _normalizeModalTimeRange();
                                              });
                                            },
                                          ),
                                        ],
                                      ),
                                    ),

                                  // Starts Row (Standard Event)
                                  if (!_isTodo) ...[
                                    buildResponsivePickerRow(
                                      label: isJapanese ? '開始' : 'Starts',
                                      isVeryNarrow: isVeryNarrow,
                                      pills: [
                                        buildApplePill(
                                          label: DateFormat(
                                            datePattern,
                                          ).format(_startTime),
                                          isActive: activePicker == 'startDate',
                                          onTap: () =>
                                              togglePicker('startDate'),
                                        ),
                                        if (!_isAllDay)
                                          buildApplePill(
                                            label: DateFormat(
                                              'HH:mm',
                                            ).format(_startTime),
                                            isActive: false,
                                            onTap: () => setDialogState(() {
                                              activePicker =
                                                  activePicker == 'startTime'
                                                  ? null
                                                  : 'startTime';
                                            }),
                                          ),
                                      ],
                                    ),
                                    buildInlineDatePicker(
                                      pickerKey: 'startDate',
                                      currentDate: _startTime,
                                      expanded: activePicker == 'startDate',
                                      onDateChanged: (picked) {
                                        setDialogState(() {
                                          _startTime = DateTime(
                                            picked.year,
                                            picked.month,
                                            picked.day,
                                            _isAllDay ? 0 : _startTime.hour,
                                            _isAllDay ? 0 : _startTime.minute,
                                          );
                                          if (_endTime.isBefore(_startTime)) {
                                            _endTime = _isAllDay
                                                ? DateTime(
                                                    picked.year,
                                                    picked.month,
                                                    picked.day,
                                                    23,
                                                    59,
                                                    59,
                                                  )
                                                : _startTime.add(
                                                    const Duration(hours: 1),
                                                  );
                                          }
                                          _normalizeModalTimeRange();
                                        });
                                      },
                                    ),
                                    AnimatedSize(
                                      duration: const Duration(
                                        milliseconds: 180,
                                      ),
                                      child: activePicker == 'startTime'
                                          ? Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                SizedBox(
                                                  height: 180,
                                                  child: CupertinoDatePicker(
                                                    mode:
                                                        CupertinoDatePickerMode
                                                            .time,
                                                    minuteInterval: 5,
                                                    initialDateTime: DateTime(_startTime.year, _startTime.month, _startTime.day, _startTime.hour, (_startTime.minute ~/ 5) * 5),
                                                    use24hFormat: true,
                                                    onDateTimeChanged: (value) {
                                                      setDialogState(() {
                                                        final duration =
                                                            _endTime.difference(
                                                              _startTime,
                                                            );
                                                        _startTime = DateTime(
                                                          _startTime.year,
                                                          _startTime.month,
                                                          _startTime.day,
                                                          value.hour,
                                                          value.minute,
                                                        );
                                                        _endTime = _startTime.add(
                                                          duration.isNegative
                                                              ? const Duration(
                                                                  hours: 1,
                                                                )
                                                              : duration,
                                                        );
                                                      });
                                                      _normalizeModalTimeRange();
                                                    },
                                                  ),
                                                ),
                                                GestureDetector(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onTap: () async {
                                                    final selected =
                                                        await showAppleTimezonePicker(
                                                          context,
                                                          currentTimezone:
                                                              _startTimezone,
                                                          isJapanese:
                                                              isJapanese,
                                                        );
                                                    if (selected != null) {
                                                      setDialogState(() {
                                                        _startTimezone =
                                                            selected;
                                                        _endTimezone = selected;
                                                        _normalizeModalTimeRange();
                                                      });
                                                    }
                                                  },
                                                  child: SizedBox(
                                                    height: 44,
                                                    child: Row(
                                                      children: [
                                                        const Icon(
                                                          Icons.public,
                                                          size: 18,
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Text(
                                                          isJapanese
                                                              ? 'タイムゾーン'
                                                              : 'Timezone',
                                                        ),
                                                        const Spacer(),
                                                        Text(
                                                          formatTimezoneCityCountry(
                                                            _startTimezone,
                                                            isJapanese:
                                                                isJapanese,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        const Icon(
                                                          Icons.chevron_right,
                                                          size: 18,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],

                                  // Ends / Due Row
                                  if (!_isTodo || _setDue) ...[
                                    buildResponsivePickerRow(
                                      label: _isTodo
                                          ? (isJapanese ? '期限' : 'Due')
                                          : (isJapanese ? '終了' : 'Ends'),
                                      isVeryNarrow: isVeryNarrow,
                                      pills: [
                                        buildApplePill(
                                          label: DateFormat(
                                            datePattern,
                                          ).format(_endTime),
                                          isActive: activePicker == 'endDate',
                                          onTap: () => togglePicker('endDate'),
                                        ),
                                        if ((!_isTodo && !_isAllDay) ||
                                            (_isTodo && _setDueTime))
                                          buildApplePill(
                                            label: DateFormat(
                                              'HH:mm',
                                            ).format(_endTime),
                                            isActive: false,
                                            onTap: () => setDialogState(() {
                                              activePicker =
                                                  activePicker == 'endTime'
                                                  ? null
                                                  : 'endTime';
                                            }),
                                          ),
                                      ],
                                    ),
                                    buildInlineDatePicker(
                                      pickerKey: 'endDate',
                                      currentDate: _endTime,
                                      expanded: _isTodo
                                          ? _setDue
                                          : activePicker == 'endDate',
                                      onDateChanged: (picked) {
                                        setDialogState(() {
                                          final bool keepAllDay = _isTodo
                                              ? !_setDueTime
                                              : _isAllDay;
                                          _endTime = DateTime(
                                            picked.year,
                                            picked.month,
                                            picked.day,
                                            keepAllDay ? 23 : _endTime.hour,
                                            keepAllDay ? 59 : _endTime.minute,
                                            keepAllDay ? 59 : 0,
                                          );
                                          if (!_isTodo &&
                                              _startTime.isAfter(_endTime)) {
                                            _startTime = keepAllDay
                                                ? DateTime(
                                                    picked.year,
                                                    picked.month,
                                                    picked.day,
                                                    0,
                                                    0,
                                                    0,
                                                  )
                                                : _endTime.subtract(
                                                    const Duration(hours: 1),
                                                  );
                                          }
                                          _normalizeModalTimeRange();
                                        });
                                      },
                                    ),
                                    AnimatedSize(
                                      duration: const Duration(
                                        milliseconds: 180,
                                      ),
                                      child: activePicker == 'endTime'
                                          ? Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                SizedBox(
                                                  height: 180,
                                                  child: CupertinoDatePicker(
                                                    mode:
                                                        CupertinoDatePickerMode
                                                            .time,
                                                    minuteInterval: 5,
                                                    initialDateTime: DateTime(_endTime.year, _endTime.month, _endTime.day, _endTime.hour, (_endTime.minute ~/ 5) * 5),
                                                    use24hFormat: true,
                                                    onDateTimeChanged: (value) {
                                                      setDialogState(() {
                                                        _endTime = DateTime(
                                                          _endTime.year,
                                                          _endTime.month,
                                                          _endTime.day,
                                                          value.hour,
                                                          value.minute,
                                                        );
                                                        _normalizeModalTimeRange();
                                                      });
                                                    },
                                                  ),
                                                ),
                                                GestureDetector(
                                                  behavior:
                                                      HitTestBehavior.opaque,
                                                  onTap: () async {
                                                    final selected =
                                                        await showAppleTimezonePicker(
                                                          context,
                                                          currentTimezone:
                                                              _endTimezone,
                                                          isJapanese:
                                                              isJapanese,
                                                        );
                                                    if (selected != null) {
                                                      setDialogState(() {
                                                        _endTimezone = selected;
                                                        if (_isTodo)
                                                          _startTimezone =
                                                              selected;
                                                        _normalizeModalTimeRange();
                                                      });
                                                    }
                                                  },
                                                  child: SizedBox(
                                                    height: 44,
                                                    child: Row(
                                                      children: [
                                                        const Icon(
                                                          Icons.public,
                                                          size: 18,
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Text(
                                                          isJapanese
                                                              ? 'タイムゾーン'
                                                              : 'Timezone',
                                                        ),
                                                        const Spacer(),
                                                        Text(
                                                          formatTimezoneCityCountry(
                                                            _endTimezone,
                                                            isJapanese:
                                                                isJapanese,
                                                          ),
                                                        ),
                                                        const SizedBox(
                                                          width: 4,
                                                        ),
                                                        const Icon(
                                                          Icons.chevron_right,
                                                          size: 18,
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            )
                                          : const SizedBox.shrink(),
                                    ),
                                  ],
                                ]),
                                const SizedBox(height: 16),

                                // Card 4: Repeat (Apple Calendar style)
                                if (!_isTodo) ...[
                                  buildGroupedCard([
                                    // Repeat Picker
                                    GestureDetector(
                                      behavior: HitTestBehavior.opaque,
                                      onTap: () async {
                                        setDialogState(
                                          () => activePicker = null,
                                        );
                                        final currentOpt = _isRepeating
                                            ? _repeatType
                                            : 'None';
                                        final selected =
                                            await showCupertinoModalPopup<
                                              String
                                            >(
                                              context: context,
                                              builder: (ctx) => CupertinoActionSheet(
                                                title: Text(
                                                  isJapanese
                                                      ? '繰り返し'
                                                      : 'Repeat',
                                                ),
                                                actions: ['None', ..._repeatOptions].map((
                                                  opt,
                                                ) {
                                                  return CupertinoActionSheetAction(
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          ctx,
                                                        ).pop(opt),
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        Text(
                                                          repeatDisplayLabel(
                                                            opt,
                                                          ),
                                                        ),
                                                        if (currentOpt ==
                                                            opt) ...[
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          Icon(
                                                            CupertinoIcons
                                                                .checkmark,
                                                            size: 17,
                                                            color:
                                                                CupertinoColors
                                                                    .activeBlue,
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  );
                                                }).toList(),
                                                cancelButton:
                                                    CupertinoActionSheetAction(
                                                      isDefaultAction: true,
                                                      onPressed: () =>
                                                          Navigator.of(
                                                            ctx,
                                                          ).pop(null),
                                                      child: Text(
                                                        isJapanese
                                                            ? 'キャンセル'
                                                            : 'Cancel',
                                                      ),
                                                    ),
                                              ),
                                            );
                                        if (selected == null) return;
                                        setDialogState(() {
                                          if (selected == 'None') {
                                            _isRepeating = false;
                                            _repeatType = 'None';
                                            _endOn = false;
                                          } else {
                                            _isRepeating = true;
                                            _repeatType = selected;
                                            if (selected == 'CUSTOM' &&
                                                _repeatDays.isEmpty) {
                                              _repeatDays.add(
                                                _repeatDayToken(_startTime),
                                              );
                                            }
                                            final minYearlyEnd = DateTime(
                                              _startTime.year + 1,
                                              _startTime.month,
                                              _startTime.day,
                                            );
                                            if (_repeatType == 'Yearly' &&
                                                _repeatEndDate.isBefore(
                                                  minYearlyEnd,
                                                )) {
                                              _repeatEndDate = minYearlyEnd;
                                            }
                                          }
                                        });
                                      },
                                      child: Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              isJapanese ? '繰り返し' : 'Repeat',
                                              style: TextStyle(
                                                fontSize: 15,
                                                color: themeColors.text,
                                              ),
                                            ),
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  repeatDisplayLabel(
                                                    _isRepeating
                                                        ? _repeatType
                                                        : 'None',
                                                  ),
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    color: themeColors
                                                        .secondaryText,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Icon(
                                                  CupertinoIcons
                                                      .chevron_up_chevron_down,
                                                  size: 16,
                                                  color:
                                                      themeColors.secondaryText,
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (_isRepeating &&
                                        _repeatType == 'CUSTOM') ...[
                                      CupertinoButton(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                        onPressed: () async {
                                          final selected =
                                              await showCupertinoModalPopup<
                                                String
                                              >(
                                                context: context,
                                                builder: (pickerContext) =>
                                                    CupertinoActionSheet(
                                                      title: Text(
                                                        isJapanese
                                                            ? '頻度'
                                                            : 'Frequency',
                                                      ),
                                                      actions: _customRepeatFrequencies.map((
                                                        frequency,
                                                      ) {
                                                        final label =
                                                            switch (frequency) {
                                                              'YEARLY' =>
                                                                isJapanese
                                                                    ? '毎年'
                                                                    : 'Yearly',
                                                              'MONTHLY' =>
                                                                isJapanese
                                                                    ? '毎月'
                                                                    : 'Monthly',
                                                              'WEEKLY' =>
                                                                isJapanese
                                                                    ? '毎週'
                                                                    : 'Weekly',
                                                              _ =>
                                                                isJapanese
                                                                    ? '毎日'
                                                                    : 'Daily',
                                                            };
                                                        return CupertinoActionSheetAction(
                                                          onPressed: () =>
                                                              Navigator.pop(
                                                                pickerContext,
                                                                frequency,
                                                              ),
                                                          child: Text(label),
                                                        );
                                                      }).toList(),
                                                      cancelButton:
                                                          CupertinoActionSheetAction(
                                                            isDefaultAction:
                                                                true,
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  pickerContext,
                                                                ),
                                                            child: Text(
                                                              isJapanese
                                                                  ? 'キャンセル'
                                                                  : 'Cancel',
                                                            ),
                                                          ),
                                                    ),
                                              );
                                          if (selected == null ||
                                              !context.mounted) {
                                            return;
                                          }
                                          setDialogState(
                                            () => _customRepeatFrequency =
                                                selected,
                                          );
                                        },
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              isJapanese ? '頻度' : 'Frequency',
                                              style: TextStyle(
                                                color: themeColors.text,
                                                fontSize: 15,
                                              ),
                                            ),
                                            Row(
                                              children: [
                                                Text(
                                                  switch (_customRepeatFrequency) {
                                                    'YEARLY' =>
                                                      isJapanese
                                                          ? '毎年'
                                                          : 'Yearly',
                                                    'MONTHLY' =>
                                                      isJapanese
                                                          ? '毎月'
                                                          : 'Monthly',
                                                    'WEEKLY' =>
                                                      isJapanese
                                                          ? '毎週'
                                                          : 'Weekly',
                                                    _ =>
                                                      isJapanese
                                                          ? '毎日'
                                                          : 'Daily',
                                                  },
                                                  style: TextStyle(
                                                    color: themeColors
                                                        .secondaryText,
                                                    fontSize: 15,
                                                  ),
                                                ),
                                                const SizedBox(width: 6),
                                                Icon(
                                                  CupertinoIcons
                                                      .chevron_up_chevron_down,
                                                  size: 16,
                                                  color:
                                                      themeColors.secondaryText,
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      CupertinoButton(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 10,
                                        ),
                                        onPressed: () async {
                                          final maximum =
                                              switch (_customRepeatFrequency) {
                                                'YEARLY' => 100,
                                                'MONTHLY' => 12,
                                                'WEEKLY' => 52,
                                                _ => 365,
                                              };
                                          final selected =
                                              await _chooseCustomRepeatInterval(
                                                context,
                                                _customRepeatInterval,
                                                maximum,
                                                isJapanese,
                                              );
                                          if (selected == null ||
                                              !context.mounted) {
                                            return;
                                          }
                                          setDialogState(
                                            () => _customRepeatInterval =
                                                selected,
                                          );
                                        },
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              isJapanese ? '間隔' : 'Interval',
                                              style: TextStyle(
                                                color: themeColors.text,
                                                fontSize: 15,
                                              ),
                                            ),
                                            Text(
                                              isJapanese
                                                  ? '$_customRepeatInterval 回'
                                                  : 'Every $_customRepeatInterval',
                                              style: TextStyle(
                                                color:
                                                    themeColors.secondaryText,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (_customRepeatFrequency == 'YEARLY')
                                        CupertinoButton(
                                          key: const ValueKey(
                                            'custom-repeat-months',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          onPressed: () async {
                                            final selected =
                                                await showCustomRepeatMultiSelectSheet(
                                                  context: context,
                                                  title: isJapanese
                                                      ? '月を選択'
                                                      : 'Select Months',
                                                  values: List<int>.generate(
                                                    12,
                                                    (index) => index + 1,
                                                  ),
                                                  labels: isJapanese
                                                      ? _monthLabelsJa
                                                      : _monthLabelsEn,
                                                  initialSelection:
                                                      _customRepeatMonths,
                                                  columns: 3,
                                                  isJapanese: isJapanese,
                                                );
                                            if (selected == null ||
                                                !context.mounted) {
                                              return;
                                            }
                                            setDialogState(
                                              () => _customRepeatMonths =
                                                  selected,
                                            );
                                          },
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      isJapanese
                                                          ? '月'
                                                          : 'Months',
                                                      style: TextStyle(
                                                        color: CupertinoColors
                                                            .label
                                                            .resolveFrom(
                                                              context,
                                                            ),
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      _customRepeatMonths
                                                              .isEmpty
                                                          ? (isJapanese
                                                                ? '月を選択'
                                                                : 'Select months')
                                                          : _customRepeatSelectionSummary(
                                                              _customRepeatMonths,
                                                              isJapanese
                                                                  ? _monthLabelsJa
                                                                  : _monthLabelsEn,
                                                            ),
                                                      maxLines: 2,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: CupertinoColors
                                                            .secondaryLabel
                                                            .resolveFrom(
                                                              context,
                                                            ),
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Icon(
                                                CupertinoIcons.chevron_down,
                                                size: 16,
                                                color: CupertinoColors
                                                    .secondaryLabel
                                                    .resolveFrom(context),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (_customRepeatFrequency == 'MONTHLY')
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          child: CupertinoSegmentedControl<bool>(
                                            groupValue:
                                                _customRepeatMonthlyUsesWeekday,
                                            children: {
                                              false: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                child: Text(
                                                  isJapanese
                                                      ? '日付'
                                                      : 'Days of month',
                                                ),
                                              ),
                                              true: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 8,
                                                    ),
                                                child: Text(
                                                  isJapanese ? '曜日' : 'Weekday',
                                                ),
                                              ),
                                            },
                                            onValueChanged: (value) {
                                              setDialogState(
                                                () =>
                                                    _customRepeatMonthlyUsesWeekday =
                                                        value,
                                              );
                                            },
                                          ),
                                        ),
                                      if (_customRepeatFrequency == 'MONTHLY' &&
                                          !_customRepeatMonthlyUsesWeekday)
                                        CupertinoButton(
                                          key: const ValueKey(
                                            'custom-repeat-month-days',
                                          ),
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          onPressed: () async {
                                            final dayLabels =
                                                List<String>.generate(
                                                  31,
                                                  (index) => '${index + 1}',
                                                );
                                            final selected =
                                                await showCustomRepeatMultiSelectSheet(
                                                  context: context,
                                                  title: isJapanese
                                                      ? '日付を選択'
                                                      : 'Select Days',
                                                  values: List<int>.generate(
                                                    31,
                                                    (index) => index + 1,
                                                  ),
                                                  labels: dayLabels,
                                                  initialSelection:
                                                      _customRepeatMonthDays,
                                                  columns: 7,
                                                  isJapanese: isJapanese,
                                                );
                                            if (selected == null ||
                                                !context.mounted) {
                                              return;
                                            }
                                            setDialogState(
                                              () => _customRepeatMonthDays =
                                                  selected,
                                            );
                                          },
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      isJapanese
                                                          ? '日付'
                                                          : 'Days of month',
                                                      style: TextStyle(
                                                        color: CupertinoColors
                                                            .label
                                                            .resolveFrom(
                                                              context,
                                                            ),
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 4),
                                                    Text(
                                                      _customRepeatMonthDays
                                                              .isEmpty
                                                          ? (isJapanese
                                                                ? '日付を選択'
                                                                : 'Select days')
                                                          : _customRepeatSelectionSummary(
                                                              _customRepeatMonthDays,
                                                              List<
                                                                String
                                                              >.generate(
                                                                31,
                                                                (index) =>
                                                                    '${index + 1}',
                                                              ),
                                                            ),
                                                      maxLines: 1,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: TextStyle(
                                                        color: CupertinoColors
                                                            .secondaryLabel
                                                            .resolveFrom(
                                                              context,
                                                            ),
                                                        fontSize: 13,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Icon(
                                                CupertinoIcons.chevron_down,
                                                size: 16,
                                                color: CupertinoColors
                                                    .secondaryLabel
                                                    .resolveFrom(context),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (_customRepeatFrequency == 'MONTHLY' &&
                                          _customRepeatMonthlyUsesWeekday)
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 4,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: CupertinoButton(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 8,
                                                      ),
                                                  onPressed: () async {
                                                    final selected = await showCupertinoModalPopup<int>(
                                                      context: context,
                                                      builder: (pickerContext) => CupertinoActionSheet(
                                                        title: Text(
                                                          isJapanese
                                                              ? '月の週'
                                                              : 'Week of month',
                                                        ),
                                                        actions: List<Widget>.generate(4, (
                                                          index,
                                                        ) {
                                                          final week =
                                                              index + 1;
                                                          return CupertinoActionSheetAction(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  pickerContext,
                                                                  week,
                                                                ),
                                                            child: Text(
                                                              isJapanese
                                                                  ? '第$week週'
                                                                  : '$week${week == 1
                                                                        ? 'st'
                                                                        : week == 2
                                                                        ? 'nd'
                                                                        : week == 3
                                                                        ? 'rd'
                                                                        : 'th'}',
                                                            ),
                                                          );
                                                        }),
                                                        cancelButton:
                                                            CupertinoActionSheetAction(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                    pickerContext,
                                                                  ),
                                                              child: Text(
                                                                isJapanese
                                                                    ? 'キャンセル'
                                                                    : 'Cancel',
                                                              ),
                                                            ),
                                                      ),
                                                    );
                                                    if (selected != null &&
                                                        context.mounted) {
                                                      setDialogState(
                                                        () =>
                                                            _customRepeatWeekOfMonth =
                                                                selected,
                                                      );
                                                    }
                                                  },
                                                  child: Text(
                                                    isJapanese
                                                        ? '第$_customRepeatWeekOfMonth週'
                                                        : '$_customRepeatWeekOfMonth${_customRepeatWeekOfMonth == 1
                                                              ? 'st'
                                                              : _customRepeatWeekOfMonth == 2
                                                              ? 'nd'
                                                              : _customRepeatWeekOfMonth == 3
                                                              ? 'rd'
                                                              : 'th'} week',
                                                  ),
                                                ),
                                              ),
                                              Expanded(
                                                child: CupertinoButton(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 8,
                                                      ),
                                                  onPressed: () async {
                                                    final selected = await showCupertinoModalPopup<String>(
                                                      context: context,
                                                      builder: (pickerContext) => CupertinoActionSheet(
                                                        title: Text(
                                                          isJapanese
                                                              ? '曜日'
                                                              : 'Day of week',
                                                        ),
                                                        actions: List<Widget>.generate(
                                                          _repeatDayTokens
                                                              .length,
                                                          (
                                                            index,
                                                          ) => CupertinoActionSheetAction(
                                                            onPressed: () =>
                                                                Navigator.pop(
                                                                  pickerContext,
                                                                  _repeatDayTokens[index],
                                                                ),
                                                            child: Text(
                                                              isJapanese
                                                                  ? _repeatDayLabelsJa[index]
                                                                  : _repeatDayLabelsEn[index],
                                                            ),
                                                          ),
                                                        ),
                                                        cancelButton:
                                                            CupertinoActionSheetAction(
                                                              onPressed: () =>
                                                                  Navigator.pop(
                                                                    pickerContext,
                                                                  ),
                                                              child: Text(
                                                                isJapanese
                                                                    ? 'キャンセル'
                                                                    : 'Cancel',
                                                              ),
                                                            ),
                                                      ),
                                                    );
                                                    if (selected != null &&
                                                        context.mounted) {
                                                      setDialogState(
                                                        () =>
                                                            _customRepeatWeekday =
                                                                selected,
                                                      );
                                                    }
                                                  },
                                                  child: Text(
                                                    isJapanese
                                                        ? _repeatDayLabelsJa[_repeatDayTokens
                                                              .indexOf(
                                                                _customRepeatWeekday,
                                                              )]
                                                        : _repeatDayLabelsEn[_repeatDayTokens
                                                              .indexOf(
                                                                _customRepeatWeekday,
                                                              )],
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      if (_customRepeatFrequency == 'WEEKLY')
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            12,
                                            8,
                                            12,
                                            10,
                                          ),
                                          child: Row(
                                            children: List.generate(
                                              _repeatDayTokens.length,
                                              (index) {
                                                final token =
                                                    _repeatDayTokens[index];
                                                final isSelected = _repeatDays
                                                    .contains(token);
                                                final label = isJapanese
                                                    ? _repeatDayLabelsJa[index]
                                                    : _repeatDayLabelsEn[index];
                                                return Expanded(
                                                  child: Padding(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                          horizontal: 2,
                                                        ),
                                                    child: GestureDetector(
                                                      behavior: HitTestBehavior
                                                          .opaque,
                                                      onTap: () {
                                                        setDialogState(() {
                                                          if (isSelected) {
                                                            _repeatDays.remove(
                                                              token,
                                                            );
                                                          } else {
                                                            _repeatDays.add(
                                                              token,
                                                            );
                                                          }
                                                        });
                                                      },
                                                      child: AnimatedContainer(
                                                        duration:
                                                            const Duration(
                                                              milliseconds: 150,
                                                            ),
                                                        height: 34,
                                                        decoration: BoxDecoration(
                                                          color: isSelected
                                                              ? const Color(
                                                                  0xFFFF3B30,
                                                                )
                                                              : const Color(
                                                                  0xFFF2F2F7,
                                                                ),
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                18,
                                                              ),
                                                        ),
                                                        alignment:
                                                            Alignment.center,
                                                        child: Text(
                                                          label,
                                                          style: TextStyle(
                                                            color: isSelected
                                                                ? themeColors
                                                                      .surface
                                                                : Colors
                                                                      .black87,
                                                            fontSize: 12,
                                                            fontWeight:
                                                                FontWeight.w600,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                );
                                              },
                                            ),
                                          ),
                                        ),
                                    ],
                                    if (_isRepeating) ...[
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 8,
                                        ),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              isJapanese
                                                  ? '繰り返し終了日'
                                                  : 'End Repeat',
                                              style: TextStyle(
                                                fontSize: 15,
                                                color: themeColors.text,
                                              ),
                                            ),
                                            CupertinoSwitch(
                                              value: _endOn,
                                              onChanged: (val) {
                                                setDialogState(() {
                                                  _endOn = val;
                                                  if (!_endOn &&
                                                      activePicker ==
                                                          'repeatEnd') {
                                                    activePicker = null;
                                                  }
                                                });
                                              },
                                            ),
                                          ],
                                        ),
                                      ),
                                      if (_endOn) ...[
                                        buildResponsivePickerRow(
                                          label: isJapanese
                                              ? '終了日'
                                              : 'End Date',
                                          isVeryNarrow: isVeryNarrow,
                                          pills: [
                                            buildApplePill(
                                              label: DateFormat(
                                                datePattern,
                                              ).format(_repeatEndDate),
                                              isActive:
                                                  activePicker == 'repeatEnd',
                                              onTap: () =>
                                                  togglePicker('repeatEnd'),
                                            ),
                                          ],
                                        ),
                                        buildInlineDatePicker(
                                          pickerKey: 'repeatEnd',
                                          currentDate: _repeatEndDate,
                                          expanded: activePicker == 'repeatEnd',
                                          minimumDate: _startTime,
                                          onDateChanged: (picked) {
                                            setDialogState(() {
                                              _repeatEndDate = picked;
                                            });
                                          },
                                        ),
                                      ],
                                    ],
                                  ]),
                                  const SizedBox(height: 16),
                                ],

                                // Card 5: Calendar / Event Type (Apple Calendar colored dot style)
                                buildGroupedCard([
                                  // Calendar / Event Type Picker
                                  GestureDetector(
                                    behavior: HitTestBehavior.opaque,
                                    onTap:
                                        (_eventType == 'Holiday' ||
                                            _eventType == 'Seasonal')
                                        ? null
                                        : () async {
                                            setDialogState(
                                              () => activePicker = null,
                                            );
                                            final allTypes = _eventTypes;
                                            final currentType =
                                                allTypes.contains(_eventType)
                                                ? _eventType
                                                : _eventTypes.first;
                                            final selected = await showCupertinoModalPopup<String>(
                                              context: context,
                                              builder: (ctx) => CupertinoActionSheet(
                                                title: Text(
                                                  isJapanese
                                                      ? 'カレンダー種類を選択'
                                                      : 'Select Calendar',
                                                ),
                                                actions: allTypes.map((
                                                  String type,
                                                ) {
                                                  return CupertinoActionSheetAction(
                                                    onPressed: () =>
                                                        Navigator.of(
                                                          ctx,
                                                        ).pop(type),
                                                    child: Row(
                                                      mainAxisAlignment:
                                                          MainAxisAlignment
                                                              .center,
                                                      children: [
                                                        Container(
                                                          width: 10,
                                                          height: 10,
                                                          decoration:
                                                              BoxDecoration(
                                                                color:
                                                                    _getEventColor(
                                                                      type,
                                                                    ),
                                                                shape: BoxShape
                                                                    .circle,
                                                              ),
                                                        ),
                                                        const SizedBox(
                                                          width: 8,
                                                        ),
                                                        Text(
                                                          _eventTypeLabel(
                                                            type,
                                                            isJapanese,
                                                          ),
                                                        ),
                                                        if (currentType ==
                                                            type) ...[
                                                          const SizedBox(
                                                            width: 8,
                                                          ),
                                                          Icon(
                                                            CupertinoIcons
                                                                .checkmark,
                                                            size: 17,
                                                            color:
                                                                CupertinoColors
                                                                    .activeBlue,
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                  );
                                                }).toList(),
                                                cancelButton:
                                                    CupertinoActionSheetAction(
                                                      isDefaultAction: true,
                                                      onPressed: () =>
                                                          Navigator.of(
                                                            ctx,
                                                          ).pop(null),
                                                      child: Text(
                                                        isJapanese
                                                            ? 'キャンセル'
                                                            : 'Cancel',
                                                      ),
                                                    ),
                                              ),
                                            );
                                            if (selected == 'Job') {
                                              if (_eventType != 'Job') {
                                                setDialogState(() {
                                                  _eventType = 'Job';
                                                  _isPaidJob = true;
                                                  _jobId = null;
                                                  _selectedPayrollJob = null;
                                                  _selectedJobSummary = null;
                                                  _shiftSalaryController
                                                      .clear();
                                                });
                                              }
                                              await chooseJobProfile();
                                            } else if (selected != null) {
                                              setDialogState(() {
                                                _eventType = selected;
                                                _jobId = null;
                                                _selectedPayrollJob = null;
                                                _selectedJobSummary = null;
                                                _breakMinutes = 0;
                                                _deductionController.text = '0';
                                                for (final entry
                                                    in _allowanceDrafts) {
                                                  entry.dispose();
                                                }
                                                _allowanceDrafts = [];
                                                _shiftSalaryController.clear();
                                              });
                                            }
                                          },
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 12,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            isJapanese ? 'カレンダー種類' : 'Calendar',
                                            style: TextStyle(
                                              fontSize: 15,
                                              color: themeColors.text,
                                            ),
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Container(
                                                width: 10,
                                                height: 10,
                                                decoration: BoxDecoration(
                                                  color: _getEventColor(
                                                    _eventType,
                                                  ),
                                                  shape: BoxShape.circle,
                                                ),
                                              ),
                                              const SizedBox(width: 8),
                                              Text(
                                                _eventTypeLabel(
                                                  _eventType,
                                                  isJapanese,
                                                ),
                                                style: TextStyle(
                                                  fontSize: 15,
                                                  color:
                                                      themeColors.secondaryText,
                                                ),
                                              ),
                                              if (_eventType != 'Holiday' &&
                                                  _eventType != 'Seasonal') ...[
                                                const SizedBox(width: 6),
                                                Icon(
                                                  CupertinoIcons
                                                      .chevron_up_chevron_down,
                                                  size: 16,
                                                  color:
                                                      themeColors.secondaryText,
                                                ),
                                              ],
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ]),
                                if (_eventType == 'Job') ...[
                                  const SizedBox(height: 8),
                                  buildGroupedCard([
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Text(
                                            isJapanese ? '給与計算対象' : 'Paid job',
                                            style: TextStyle(
                                              fontSize: 15,
                                              color: themeColors.text,
                                            ),
                                          ),
                                          CupertinoSwitch(
                                            key: const ValueKey(
                                              'edit-paid-job-switch',
                                            ),
                                            value: _isPaidJob,
                                            onChanged: (val) {
                                              setDialogState(
                                                () => _isPaidJob = val,
                                              );
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                  ]),
                                  const SizedBox(height: 8),
                                  Opacity(
                                    key: const ValueKey('paid-job-fields'),
                                    opacity: _isPaidJob ? 1.0 : 0.4,
                                    child: IgnorePointer(
                                      ignoring: !_isPaidJob,
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.stretch,
                                        children: [
                                          buildGroupedCard([
                                            GestureDetector(
                                              behavior: HitTestBehavior.opaque,
                                              onTap: chooseJobProfile,
                                              child: Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 13,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Icon(
                                                      CupertinoIcons
                                                          .briefcase_fill,
                                                      color: themeColors.accent,
                                                      size: 18,
                                                    ),
                                                    const SizedBox(width: 10),
                                                    Expanded(
                                                      child: Text(
                                                        _selectedJobSummary ??
                                                            (isJapanese
                                                                ? '勤務先を選択'
                                                                : 'Select Job'),
                                                        style: TextStyle(
                                                          fontSize: 15,
                                                          color: themeColors
                                                              .secondaryText,
                                                        ),
                                                      ),
                                                    ),
                                                    Icon(
                                                      CupertinoIcons
                                                          .chevron_up_chevron_down,
                                                      size: 16,
                                                      color: themeColors
                                                          .secondaryText,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ]),
                                          if (_jobId != null) ...[
                                            const SizedBox(height: 8),
                                            buildGroupedCard([
                                              GestureDetector(
                                                key: const ValueKey(
                                                  'workplace-pay-settings-tile',
                                                ),
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: chooseWorkplacePay,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 13,
                                                      ),
                                                  child: Row(
                                                    children: [
                                                      Icon(
                                                        CupertinoIcons.calendar,
                                                        color:
                                                            themeColors.accent,
                                                        size: 18,
                                                      ),
                                                      const SizedBox(width: 10),
                                                      Expanded(
                                                        child: Text(
                                                          _workplacePay.paydayDay ==
                                                                      null &&
                                                                  _workplacePay
                                                                          .cutoffDay ==
                                                                      null
                                                              ? (isJapanese
                                                                    ? '締め日・給料日を設定'
                                                                    : 'Set cutoff & payday')
                                                              : formatWorkplacePaySummary(
                                                                  _workplacePay,
                                                                  isJapanese:
                                                                      isJapanese,
                                                                ),
                                                          style: TextStyle(
                                                            fontSize: 15,
                                                            color: themeColors
                                                                .secondaryText,
                                                          ),
                                                        ),
                                                      ),
                                                      Icon(
                                                        CupertinoIcons
                                                            .chevron_right,
                                                        size: 16,
                                                        color: themeColors
                                                            .secondaryText,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ]),
                                          ],
                                          if (!_isTodo &&
                                              _eventType == 'Job' &&
                                              _isPaidJob) ...[
                                            const SizedBox(height: 8),
                                            buildGroupedCard([
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 8,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        isJapanese
                                                            ? 'このシフトの給与額'
                                                            : 'Shift Salary',
                                                        style: TextStyle(
                                                          fontSize: 15,
                                                          color:
                                                              themeColors.text,
                                                        ),
                                                      ),
                                                    ),
                                                    Text(
                                                      _activeSettings
                                                                  .currency ==
                                                              'JPY'
                                                          ? '¥'
                                                          : '\$',
                                                      style: TextStyle(
                                                        color: themeColors
                                                            .secondaryText,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    SizedBox(
                                                      width: 124,
                                                      child: CupertinoTextField(
                                                        controller:
                                                            _shiftSalaryController,
                                                        enabled: _isPaidJob,
                                                        onChanged: (_) =>
                                                            setDialogState(
                                                              () {},
                                                            ),
                                                        textAlign:
                                                            TextAlign.right,
                                                        keyboardType:
                                                            const TextInputType.numberWithOptions(
                                                              decimal: true,
                                                            ),
                                                        placeholder: '0',
                                                        decoration:
                                                            const BoxDecoration(),
                                                        style: TextStyle(
                                                          fontSize: 16,
                                                          color: _isPaidJob
                                                              ? themeColors.text
                                                              : themeColors
                                                                    .secondaryText,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ]),
                                          ],
                                          if (!_isTodo) ...[
                                            const SizedBox(height: 8),
                                            buildGroupedCard([
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 8,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        isJapanese
                                                            ? '給与総額'
                                                            : 'Total Pay',
                                                        style: TextStyle(
                                                          fontSize: 15,
                                                          color:
                                                              themeColors.text,
                                                        ),
                                                      ),
                                                    ),
                                                    Text(
                                                      _activeSettings
                                                                  .currency ==
                                                              'JPY'
                                                          ? '¥'
                                                          : '\$',
                                                      style: TextStyle(
                                                        color: themeColors
                                                            .secondaryText,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    SizedBox(
                                                      width: 124,
                                                      child: CupertinoTextField(
                                                        key: const ValueKey(
                                                          'shift-total-pay-field',
                                                        ),
                                                        controller:
                                                            _totalPayController,
                                                        enabled: _isPaidJob,
                                                        onChanged: (_) =>
                                                            setDialogState(
                                                              () {},
                                                            ),
                                                        textAlign:
                                                            TextAlign.right,
                                                        keyboardType:
                                                            const TextInputType.numberWithOptions(
                                                              decimal: true,
                                                            ),
                                                        placeholder:
                                                            _formatPayrollAmount(
                                                              _shiftEarningsPreview(),
                                                            ),
                                                        decoration:
                                                            const BoxDecoration(),
                                                        style: TextStyle(
                                                          fontSize: 16,
                                                          color: _isPaidJob
                                                              ? themeColors.text
                                                              : themeColors
                                                                    .secondaryText,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ]),
                                          ],
                                          if (!_isTodo) ...[
                                            const SizedBox(height: 8),
                                            buildGroupedCard([
                                              GestureDetector(
                                                behavior:
                                                    HitTestBehavior.opaque,
                                                onTap: chooseBreakMinutes,
                                                child: Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 13,
                                                      ),
                                                  child: Row(
                                                    mainAxisAlignment:
                                                        MainAxisAlignment
                                                            .spaceBetween,
                                                    children: [
                                                      Text(
                                                        isJapanese
                                                            ? '休憩時間'
                                                            : 'Break Time',
                                                        style: TextStyle(
                                                          fontSize: 15,
                                                          color:
                                                              themeColors.text,
                                                        ),
                                                      ),
                                                      Row(
                                                        children: [
                                                          Text(
                                                            isJapanese
                                                                ? '$_breakMinutes分'
                                                                : '$_breakMinutes min',
                                                            style: TextStyle(
                                                              fontSize: 15,
                                                              color: themeColors
                                                                  .secondaryText,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 6,
                                                          ),
                                                          Icon(
                                                            CupertinoIcons
                                                                .chevron_up_chevron_down,
                                                            size: 16,
                                                            color: themeColors
                                                                .secondaryText,
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 8,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Expanded(
                                                      child: Text(
                                                        isJapanese
                                                            ? '天引き'
                                                            : 'Deduction',
                                                        style: TextStyle(
                                                          fontSize: 15,
                                                          color:
                                                              themeColors.text,
                                                        ),
                                                      ),
                                                    ),
                                                    Text(
                                                      _activeSettings
                                                                  .currency ==
                                                              'JPY'
                                                          ? '¥'
                                                          : '\$',
                                                      style: TextStyle(
                                                        color: themeColors
                                                            .secondaryText,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    SizedBox(
                                                      width: 124,
                                                      child: CupertinoTextField(
                                                        controller:
                                                            _deductionController,
                                                        enabled: _isPaidJob,
                                                        textAlign:
                                                            TextAlign.right,
                                                        keyboardType:
                                                            const TextInputType.numberWithOptions(
                                                              decimal: true,
                                                            ),
                                                        placeholder: '0',
                                                        decoration:
                                                            const BoxDecoration(),
                                                        style: TextStyle(
                                                          fontSize: 16,
                                                          color:
                                                              themeColors.text,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              for (
                                                var index = 0;
                                                index < _allowanceDrafts.length;
                                                index++
                                              )
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 16,
                                                        vertical: 9,
                                                      ),
                                                  child: Column(
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: CupertinoTextField(
                                                              controller:
                                                                  _allowanceDrafts[index]
                                                                      .nameController,
                                                              placeholder:
                                                                  isJapanese
                                                                  ? '手当名'
                                                                  : 'Allowance name',
                                                              maxLength: 80,
                                                              onChanged: (_) =>
                                                                  setDialogState(
                                                                    () {},
                                                                  ),
                                                              decoration:
                                                                  const BoxDecoration(),
                                                              style: TextStyle(
                                                                fontSize: 16,
                                                                color:
                                                                    themeColors
                                                                        .text,
                                                              ),
                                                            ),
                                                          ),
                                                          CupertinoButton(
                                                            padding:
                                                                const EdgeInsets.only(
                                                                  left: 8,
                                                                ),
                                                            onPressed: () {
                                                              setDialogState(() {
                                                                _allowanceDrafts[index]
                                                                    .dispose();
                                                                _allowanceDrafts
                                                                    .removeAt(
                                                                      index,
                                                                    );
                                                              });
                                                            },
                                                            child: const Icon(
                                                              CupertinoIcons
                                                                  .minus_circle,
                                                              color: CupertinoColors
                                                                  .destructiveRed,
                                                              size: 20,
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              isJapanese
                                                                  ? '手当 ${index + 1}'
                                                                  : 'Allowance ${index + 1}',
                                                              style: TextStyle(
                                                                fontSize: 13,
                                                                color: themeColors
                                                                    .secondaryText,
                                                              ),
                                                            ),
                                                          ),
                                                          Text(
                                                            _activeSettings
                                                                        .currency ==
                                                                    'JPY'
                                                                ? '¥'
                                                                : '\$',
                                                            style: TextStyle(
                                                              color: themeColors
                                                                  .secondaryText,
                                                            ),
                                                          ),
                                                          const SizedBox(
                                                            width: 6,
                                                          ),
                                                          SizedBox(
                                                            width: 124,
                                                            child: CupertinoTextField(
                                                              controller:
                                                                  _allowanceDrafts[index]
                                                                      .amountController,
                                                              textAlign:
                                                                  TextAlign
                                                                      .right,
                                                              keyboardType:
                                                                  const TextInputType.numberWithOptions(
                                                                    decimal:
                                                                        true,
                                                                  ),
                                                              placeholder: '0',
                                                              onChanged: (_) =>
                                                                  setDialogState(
                                                                    () {},
                                                                  ),
                                                              decoration:
                                                                  const BoxDecoration(),
                                                              style: TextStyle(
                                                                fontSize: 16,
                                                                color:
                                                                    themeColors
                                                                        .text,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 12,
                                                      vertical: 2,
                                                    ),
                                                child: CupertinoButton(
                                                  alignment:
                                                      Alignment.centerLeft,
                                                  onPressed: () =>
                                                      setDialogState(
                                                        () => _allowanceDrafts
                                                            .add(
                                                              _AllowanceDraft(),
                                                            ),
                                                      ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      const Icon(
                                                        CupertinoIcons
                                                            .add_circled,
                                                        size: 18,
                                                      ),
                                                      const SizedBox(width: 7),
                                                      Text(
                                                        isJapanese
                                                            ? '手当を追加'
                                                            : 'Add Allowance',
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ),
                                            ]),
                                            const SizedBox(height: 8),
                                            buildGroupedCard([
                                              Padding(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 16,
                                                      vertical: 13,
                                                    ),
                                                child: Row(
                                                  mainAxisAlignment:
                                                      MainAxisAlignment
                                                          .spaceBetween,
                                                  children: [
                                                    Text(
                                                      isJapanese
                                                          ? '合計給与'
                                                          : 'Total Shift Earnings',
                                                      style: TextStyle(
                                                        fontSize: 15,
                                                        color: themeColors.text,
                                                      ),
                                                    ),
                                                    Text(
                                                      NumberFormat.currency(
                                                        locale: isJapanese
                                                            ? 'ja_JP'
                                                            : 'en_US',
                                                        name: _activeSettings
                                                            .currency,
                                                        symbol:
                                                            _activeSettings
                                                                    .currency ==
                                                                'JPY'
                                                            ? '¥'
                                                            : '\$',
                                                        decimalDigits:
                                                            _activeSettings
                                                                    .currency ==
                                                                'JPY'
                                                            ? 0
                                                            : 2,
                                                      ).format(
                                                        _shiftEarningsPreview(),
                                                      ),
                                                      style: TextStyle(
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: themeColors.text,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ]),
                                          ],
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 16),

                                // Card 6: Per-Event Notification Setting
                                if (!_isTodo || _setDue)
                                  buildGroupedCard([
                                    Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 8,
                                      ),
                                      child: Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                Text(
                                                  isJapanese
                                                      ? '通知'
                                                      : 'Notification',
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    color: themeColors.text,
                                                  ),
                                                ),
                                                if (!_activeSettings
                                                        .enableNotifications &&
                                                    _isNotificationEnabled)
                                                  Padding(
                                                    padding:
                                                        const EdgeInsets.only(
                                                          top: 2,
                                                        ),
                                                    child: Text(
                                                      isJapanese
                                                          ? '※設定画面の通知がOFFのため通知されません'
                                                          : 'Global notifications are OFF in Settings',
                                                      style: TextStyle(
                                                        fontSize: 11,
                                                        color:
                                                            themeColors.accent,
                                                      ),
                                                    ),
                                                  ),
                                              ],
                                            ),
                                          ),
                                          CupertinoSwitch(
                                            value: _isNotificationEnabled,
                                            activeTrackColor: const Color(
                                              0xFFFF3B30,
                                            ),
                                            onChanged: (bool val) async {
                                              setDialogState(
                                                () => _isNotificationEnabled =
                                                    val,
                                              );
                                              if (val &&
                                                  _activeSettings
                                                      .enableNotifications) {
                                                final granted =
                                                    await requestBrowserNotificationPermission();
                                                if (granted) {
                                                  try {
                                                    await _registerWebPushSubscription();
                                                  } catch (error) {
                                                    if (!mounted) return;
                                                    ScaffoldMessenger.of(
                                                      context,
                                                    ).showSnackBar(
                                                      SnackBar(
                                                        content: Text(
                                                          isJapanese
                                                              ? 'プッシュ通知を登録できませんでした: $error'
                                                              : 'Could not register push notifications: $error',
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                }
                                              }
                                            },
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (_isNotificationEnabled)
                                      ..._notificationTimes.asMap().entries.map((
                                        entry,
                                      ) {
                                        final index = entry.key;
                                        final minutes = entry.value;
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 8,
                                          ),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Text(
                                                  isJapanese
                                                      ? '通知 ${index + 1}'
                                                      : 'Notification ${index + 1}',
                                                  style: TextStyle(
                                                    fontSize: 15,
                                                    color: themeColors.text,
                                                  ),
                                                ),
                                              ),
                                              CupertinoButton(
                                                padding: EdgeInsets.zero,
                                                onPressed: () =>
                                                    chooseNotificationTime(
                                                      current: minutes,
                                                    ),
                                                child: Row(
                                                  children: [
                                                    Text(
                                                      notificationLabel(
                                                        minutes,
                                                      ),
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        color: themeColors
                                                            .secondaryText,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Icon(
                                                      CupertinoIcons
                                                          .chevron_up_chevron_down,
                                                      size: 16,
                                                      color: themeColors
                                                          .secondaryText,
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (_notificationTimes.length > 1)
                                                CupertinoButton(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        left: 8,
                                                      ),
                                                  onPressed: () {
                                                    setDialogState(() {
                                                      _notificationTimes.remove(
                                                        minutes,
                                                      );
                                                    });
                                                  },
                                                  child: const Icon(
                                                    CupertinoIcons.minus_circle,
                                                    color: CupertinoColors
                                                        .destructiveRed,
                                                    size: 20,
                                                  ),
                                                ),
                                            ],
                                          ),
                                        );
                                      }),
                                    if (_isNotificationEnabled)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 2,
                                        ),
                                        child: CupertinoButton(
                                          alignment: Alignment.centerLeft,
                                          onPressed: () =>
                                              chooseNotificationTime(),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(
                                                CupertinoIcons.add_circled,
                                                size: 18,
                                              ),
                                              const SizedBox(width: 7),
                                              Text(
                                                isJapanese
                                                    ? '通知を追加'
                                                    : 'Add Notification',
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                  ]),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  List<DailyEvent> _mapHolidayRowsToEvents(List<dynamic> rows) {
    final isJapanese = _activeSettings.language == 'ja';
    final mapped = <DailyEvent>[];
    for (final row in rows) {
      if (row is! Map) continue;
      final holiday = Map<String, dynamic>.from(row);
      final dateText = holiday['holiday_date']?.toString();
      if (dateText == null ||
          !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(dateText)) {
        continue;
      }
      final parts = dateText.split('-');
      final date = DateTime(
        int.parse(parts[0]),
        int.parse(parts[1]),
        int.parse(parts[2]),
      );
      final nameEn = holiday['name_en']?.toString();
      final nameJa = holiday['name_ja']?.toString();
      final title = isJapanese
          ? (nameJa == null || nameJa.isEmpty
              ? (nameEn ?? '')
              : nameJa)
          : (nameEn ?? nameJa ?? '');
      if (title.isEmpty) continue;
      final start = DateTime.utc(date.year, date.month, date.day);
      mapped.add(
        DailyEvent.fromJson({
          'title': title,
          'description':
              'Public Holiday (${holiday['country_code'] ?? ''})',
          'eventType': 'Holiday',
          'startTime':
              '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}T00:00:00',
          'endTime':
              '${start.year.toString().padLeft(4, '0')}-${start.month.toString().padLeft(2, '0')}-${start.day.toString().padLeft(2, '0')}T23:59:59',
          'timezone': _activeSettings.timezone,
          'isAllDay': true,
          'isTodo': false,
          'isRepeating': false,
        }),
      );
    }
    return mapped;
  }

  Future<void> fetchEventsFromJava({
    int? targetYear,
    bool silent = false,
    bool force = false,
  }) async {
    if (TrialModeService().isTrialMode) {
      _syncTrialEventsFromMemory(targetYear: targetYear);
      return;
    }
    final int yearToLoad = targetYear ?? _focusedDay.year;
    final String key =
        '$yearToLoad:${_activeSettings.enableTodoList ? "todo" : "notodo"}';

    if (!force) {
      final DateTime now = DateTime.now();
      final DateTime? lastLoad = _lastNonForcedEventLoads[key];
      if (_inFlightEventLoads.contains(key) ||
          (lastLoad != null &&
              now.difference(lastLoad) < const Duration(seconds: 15))) {
        return;
      }
      _inFlightEventLoads.add(key);
    }

    Future<void> loadTask() async {
      try {
        final String baseUrl = kBackendBaseUrl.endsWith('/')
            ? kBackendBaseUrl.substring(0, kBackendBaseUrl.length - 1)
            : kBackendBaseUrl;
        final Uri requestUri = Uri.parse(
          '$baseUrl/api/events?targetYear=$yearToLoad',
        );
        final response = await BackendHttpClient.get(requestUri, headers: _authHeaders());
        if (response.statusCode == 200) {
          List<dynamic> body = jsonDecode(response.body);
          Set<int> highPriorityIds = {};
          if (_activeSettings.enableTodoList) {
            try {
              final todoRes = await BackendHttpClient.get(
                Uri.parse('$kBackendBaseUrl/api/todos'),
                headers: _authHeaders(),
              );
              if (todoRes.statusCode == 200) {
                final List<dynamic> todoList = jsonDecode(todoRes.body);
                for (final item in todoList) {
                  if (item is Map<String, dynamic> &&
                      item['priority']?.toString().toUpperCase() == 'HIGH') {
                    final linkedId = item['linkedEventId'] is int
                        ? item['linkedEventId'] as int
                        : int.tryParse(item['linkedEventId']?.toString() ?? '');
                    if (linkedId != null) highPriorityIds.add(linkedId);
                  }
                }
              }
            } catch (_) {}
          }
          if (!mounted) return;
          final loadedEvents = body
              .map((dynamic item) => DailyEvent.fromJson(item))
              .cast<DailyEvent>()
              .toList();
          final prefs = await SharedPreferences.getInstance();
          final userId =
              prefs.getString('auth_userId') ??
              prefs.getString('auth_username') ??
              '';
          if (userId.isNotEmpty) {
            final ownSeriesId = 'BIRTHDAY_$userId';
            final ownBirthdayEvents = loadedEvents
                .where(
                  (event) =>
                      event.eventType == 'Birthday' &&
                      event.seriesId == ownSeriesId,
                )
                .toList();
            final cachedOwnBirthdays = await _loadOwnBirthdayCache(
              userId,
              yearToLoad,
            );
            if (ownBirthdayEvents.isNotEmpty) {
              await _saveOwnBirthdayCache(
                userId,
                yearToLoad,
                ownBirthdayEvents,
              );
            } else if (cachedOwnBirthdays != null) {
              loadedEvents.addAll(cachedOwnBirthdays);
            }
          }
          if (_eventTypeVisibility['Holiday'] ?? true) {
            try {
              final selectedCountries =
                  _activeSettings.seasonalEventCountries ??
                  UserAppSettings.defaultSeasonalEventCountries(
                    _activeSettings.timezone,
                    _activeSettings.language,
                  );
              final holidays = await SeasonalEventsService.fetchHolidays(
                backendBaseUrl: kBackendBaseUrl,
                authToken: widget.authToken,
                userId: userId,
                year: yearToLoad,
                countries: selectedCountries,
                language: _activeSettings.language,
              );
              loadedEvents.addAll(_mapHolidayRowsToEvents(holidays));
            } catch (e) {
              debugPrint('Failed to load holidays: $e');
            }
          }
          await SeasonalEventsService.ensureLoaded();
          if (!mounted) return;
          loadedEvents.addAll(
            SeasonalEventsService.generate(
              year: yearToLoad,
              language: _activeSettings.language,
              timezone: _activeSettings.timezone,
              selectedCountries:
                  _activeSettings.seasonalEventCountries ??
                  UserAppSettings.defaultSeasonalEventCountries(
                    _activeSettings.timezone,
                    _activeSettings.language,
                  ),
              existing: loadedEvents,
            ),
          );
          await _saveCachedEvents(yearToLoad, loadedEvents);
          if (yearToLoad == _focusedDay.year) {
            final unchanged =
                setEquals(highPriorityIds, _highPriorityTodoEventIds) &&
                jsonEncode(loadedEvents.map((e) => e.toJson()).toList()) ==
                    jsonEncode(_events.map((e) => e.toJson()).toList());
            if (!unchanged) {
              setState(() {
                _events = loadedEvents;
                _highPriorityTodoEventIds = highPriorityIds;
              });
            }
          }
        } else if (response.statusCode == 401) {
          await widget.onLogout();
        } else {
          debugPrint(
            "Failed to load events: ${response.statusCode} -> $requestUri",
          );
          if (mounted && !silent) {
            final messenger = ScaffoldMessenger.maybeOf(context);
            messenger?.hideCurrentSnackBar();
            messenger?.showSnackBar(
              SnackBar(
                content: Text(
                  _activeSettings.language == 'ja'
                      ? '予定の取得に失敗しました（HTTP ${response.statusCode}）'
                      : 'Failed to load events (HTTP ${response.statusCode})',
                ),
              ),
            );
          }
        }
      } catch (e) {
        debugPrint("FLUTTER ERROR: $e");
        if (mounted && !silent) {
          final messenger = ScaffoldMessenger.maybeOf(context);
          messenger?.hideCurrentSnackBar();
          messenger?.showSnackBar(
            SnackBar(
              content: Text(
                _activeSettings.language == 'ja'
                    ? '予定の取得中にエラーが発生しました。'
                    : 'Error loading events.',
              ),
            ),
          );
        }
      }
    }

    try {
      if (silent) {
        await loadTask();
      } else {
        await showLoadingIfNeeded(loadTask);
      }
    } finally {
      if (!force) {
        _inFlightEventLoads.remove(key);
        _lastNonForcedEventLoads[key] = DateTime.now();
      }
    }
  }

  void _syncTrialEventsFromMemory({int? targetYear}) {
    final trialService = TrialModeService();
    if (!trialService.isTrialMode) return;
    final base = List<DailyEvent>.from(trialService.events);
    if (base.isEmpty) return;
    final year = targetYear ?? _focusedDay.year;
    final syncedEvents = [
      ...base,
      ...SeasonalEventsService.generate(
        year: year,
        language: _activeSettings.language,
        timezone: _activeSettings.timezone,
        selectedCountries:
            _activeSettings.seasonalEventCountries ??
            UserAppSettings.defaultSeasonalEventCountries(
              _activeSettings.timezone,
              _activeSettings.language,
            ),
        existing: base,
      ),
    ];
    final highPriorityIds = trialService.todos
        .where(
          (todo) =>
              todo.priority.toUpperCase() == 'HIGH' &&
              todo.linkedEventId != null,
        )
        .map((todo) => todo.linkedEventId!)
        .toSet();
    final unchanged =
        setEquals(highPriorityIds, _highPriorityTodoEventIds) &&
        jsonEncode(syncedEvents.map((event) => event.toJson()).toList()) ==
            jsonEncode(_events.map((event) => event.toJson()).toList());
    if (unchanged || !mounted) return;
    setState(() {
      _events = syncedEvents;
      _highPriorityTodoEventIds = highPriorityIds;
    });
  }

  void _applyTodoCompletionLocally(int? linkedEventId, bool isComplete) {
    if (linkedEventId == null || !mounted) return;
    final index = _events.indexWhere((event) => event.id == linkedEventId);
    if (index == -1) return;
    final updatedEvent = DailyEvent.fromJson({
      ..._events[index].toJson(),
      'isComplete': isComplete,
    });
    setState(() {
      _events[index] = updatedEvent;
    });
    if (!TrialModeService().isTrialMode) {
      unawaited(_saveCachedEvents(_focusedDay.year, _events));
    }
  }

  DailyEvent? _removeTodoEventLocally(int? linkedEventId) {
    if (linkedEventId == null || !mounted) return null;
    final index = _events.indexWhere((event) => event.id == linkedEventId);
    if (index == -1) return null;
    final removed = _events[index];
    setState(() {
      _events.removeAt(index);
      _highPriorityTodoEventIds.remove(linkedEventId);
    });
    if (!TrialModeService().isTrialMode) {
      unawaited(_saveCachedEvents(_focusedDay.year, _events));
    }
    return removed;
  }

  void _restoreTodoEventLocally(
    DailyEvent? event, {
    bool isHighPriority = false,
  }) {
    if (event == null || !mounted) return;
    if (_events.any((existing) => existing.id == event.id)) return;
    setState(() {
      _events.add(event);
      if (isHighPriority && event.id != null) {
        _highPriorityTodoEventIds.add(event.id!);
      }
    });
    if (!TrialModeService().isTrialMode) {
      unawaited(_saveCachedEvents(_focusedDay.year, _events));
    }
  }

  Future<void> _deleteEvent(int id) async {
    if (TrialModeService().isTrialMode) {
      TrialModeService().deleteEvent(id);
      _syncTrialEventsFromMemory();
      return;
    }
    await showLoadingIfNeeded(() async {
      try {
        final response = await BackendHttpClient.delete(
          Uri.parse('$kBackendBaseUrl/api/events/$id'),
          headers: _authHeaders(),
        );
        if (response.statusCode == 200 || response.statusCode == 204) {
          await fetchEventsFromJava(force: true);
          if (mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                behavior: SnackBarBehavior.floating,
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 100),
                backgroundColor: const Color(0xFF1C1C1E),
                content: Text(
                  _activeSettings.language == 'ja'
                      ? '予定を削除しました'
                      : 'Event deleted',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            );
          }
        } else {
          debugPrint(
            "Failed to delete event. Status code: ${response.statusCode}",
          );
        }
      } catch (e) {
        debugPrint("ERROR deleting event: $e");
      }
    });
  }

  String _formatToBackendIso(DateTime dateTime) {
    String base = dateTime.toIso8601String().split('.')[0];
    String ms = (dateTime.millisecond).toString().padLeft(3, '0');
    return '$base.$ms';
  }

  String _formatAllDayIso(DateTime dateTime, {bool endOfDay = false}) {
    final date =
        '${dateTime.year.toString().padLeft(4, '0')}-'
        '${dateTime.month.toString().padLeft(2, '0')}-'
        '${dateTime.day.toString().padLeft(2, '0')}';
    return '${date}T${endOfDay ? '23:59:59' : '00:00:00'}.000';
  }

  String _formatPayrollAmount(double amount) {
    return amount.toStringAsFixed(_activeSettings.currency == 'JPY' ? 0 : 2);
  }

  void _normalizeModalTimeRange() {
    if (_isTodo) return;
    if (_isAllDay) {
      final startDate = DateTime(
        _startTime.year,
        _startTime.month,
        _startTime.day,
      );
      final endDate = DateTime(
        _endTime.year,
        _endTime.month,
        _endTime.day,
      );
      if (endDate.isBefore(startDate)) {
        _endTime = DateTime(
          _startTime.year,
          _startTime.month,
          _startTime.day,
          _endTime.hour,
          _endTime.minute,
          _endTime.second,
        );
      }
      return;
    }

    final startUtc = DailyEvent.convertTimezoneToUtc(
      _startTime,
      _startTimezone,
    );
    final endUtc = DailyEvent.convertTimezoneToUtc(
      _endTime,
      _endTimezone,
    );
    if (endUtc.difference(startUtc) < const Duration(minutes: 1)) {
      final targetEndUtc = startUtc.add(const Duration(hours: 1));
      _endTime = DailyEvent.convertUtcToTimezone(
        targetEndUtc,
        _endTimezone,
      );
    }
  }

  Map<String, dynamic> _buildEventPayload(
    DateTime startTime,
    DateTime endTime,
  ) {
    final isAllDayEvent = _isTodo ? !_setDueTime : _isAllDay;
    final title = sanitizeInputText(_titleController.text);
    final allowanceEntries = _allowanceDrafts
        .map(
          (entry) => ShiftAllowanceEntry(
            name: sanitizeInputText(entry.nameController.text),
            amount: double.tryParse(entry.amountController.text.trim()) ?? 0,
          ),
        )
        .toList();
    final allowanceTotal = allowanceEntries.fold<double>(
      0,
      (total, entry) => total + entry.amount,
    );
    return {
      'title': title.isEmpty
          ? (_activeSettings.language == 'ja' ? '新規予定' : 'New Event')
          : title,
      'description': sanitizeInputText(_memoController.text),
      'startTime': _isTodo
          ? null
          : isAllDayEvent
          ? _formatAllDayIso(startTime)
          : _formatToBackendIso(startTime),
      'dueDate': _isTodo && !_setDue
          ? null
          : (_isTodo
                ? (isAllDayEvent
                      ? _formatAllDayIso(endTime, endOfDay: true)
                      : _formatToBackendIso(endTime))
                : null),
      'endTime': _isTodo && !_setDue
          ? null
          : isAllDayEvent
          ? _formatAllDayIso(endTime, endOfDay: true)
          : _formatToBackendIso(endTime),
      'setDue': _isTodo ? _setDue : false,
      'dueTimeOn': _isTodo ? (_setDue && _setDueTime) : false,
      'dueTime': _isTodo && _setDue && _setDueTime
          ? DateFormat('HH:mm').format(endTime)
          : null,
      'eventType': _eventType,
      'isPaidJob': _eventType == 'Job' ? _isPaidJob : true,
      'jobId': _eventType == 'Job' ? _jobId : null,
      'shiftSalary': _eventType == 'Job' && !_isTodo && _isPaidJob
          ? double.tryParse(_shiftSalaryController.text.trim())
          : null,
      'breakMinutes': _eventType == 'Job' && !_isTodo ? _breakMinutes : 0,
      'deductionAmount': _eventType == 'Job' && !_isTodo
          ? double.parse(_deductionController.text.trim())
          : 0,
      'allowanceType':
          _eventType == 'Job' && !_isTodo && allowanceEntries.isNotEmpty
          ? 'OTHER'
          : 'NONE',
      'allowanceAmount': _eventType == 'Job' && !_isTodo ? allowanceTotal : 0,
      'allowanceEntries': _eventType == 'Job' && !_isTodo
          ? allowanceEntries.map((entry) => entry.toJson()).toList()
          : <Map<String, dynamic>>[],
      'timezone': _isTodo ? _endTimezone : _startTimezone,
      'startTimezone': _startTimezone,
      'endTimezone': _endTimezone,
      'isAllDay': _isTodo ? !_setDueTime : _isAllDay,
      'isRepeating': _isTodo ? false : _isRepeating,
      'repeatType': (_isTodo || !_isRepeating) ? 'None' : _repeatType,
      'repeatDays':
          !_isTodo &&
              _isRepeating &&
              _repeatType == 'CUSTOM' &&
              _customRepeatFrequency == 'WEEKLY'
          ? _repeatDayTokens.where(_repeatDays.contains).join(',')
          : null,
      'customRepeatFrequency':
          !_isTodo && _isRepeating && _repeatType == 'CUSTOM'
          ? _customRepeatFrequency
          : null,
      'customRepeatInterval':
          !_isTodo && _isRepeating && _repeatType == 'CUSTOM'
          ? _customRepeatInterval
          : null,
      'customRepeatMonths':
          !_isTodo &&
              _isRepeating &&
              _repeatType == 'CUSTOM' &&
              _customRepeatFrequency == 'YEARLY'
          ? (_customRepeatMonths.toList()..sort()).join(',')
          : null,
      'customRepeatMonthDays':
          !_isTodo &&
              _isRepeating &&
              _repeatType == 'CUSTOM' &&
              _customRepeatFrequency == 'MONTHLY' &&
              !_customRepeatMonthlyUsesWeekday
          ? (_customRepeatMonthDays.toList()..sort()).join(',')
          : null,
      'customRepeatWeekOfMonth':
          !_isTodo &&
              _isRepeating &&
              _repeatType == 'CUSTOM' &&
              _customRepeatFrequency == 'MONTHLY' &&
              _customRepeatMonthlyUsesWeekday
          ? _customRepeatWeekOfMonth
          : null,
      'customRepeatWeekday':
          !_isTodo &&
              _isRepeating &&
              _repeatType == 'CUSTOM' &&
              _customRepeatFrequency == 'MONTHLY' &&
              _customRepeatMonthlyUsesWeekday
          ? _customRepeatWeekday
          : null,
      'endOn': (!_isTodo && _isRepeating) ? _endOn : false,
      'repeatEndOn': (!_isTodo && _isRepeating && _endOn)
          ? _formatToBackendIso(
              DateTime(
                _repeatEndDate.year,
                _repeatEndDate.month,
                _repeatEndDate.day,
                23,
                59,
                59,
              ),
            )
          : null,
      'isTodo': _isTodo,
      'isComplete': _isTodo ? _isComplete : false,
      'isNotificationEnabled': (!_isTodo || _setDue) && _isNotificationEnabled,
      'notificationMinutesBefore': _notificationTimes.first,
      'notificationTimes': _notificationTimes,
    };
  }

  Future<void> _persistTotalPayOverride(int? eventId) async {
    if (eventId == null || TrialModeService().isTrialMode) return;
    final value = _eventType == 'Job' && !_isTodo && _isPaidJob
        ? double.tryParse(_totalPayController.text.trim())
        : null;
    await ShiftPayOverrideStore.set(
      eventId,
      value != null && value.isFinite && value >= 0 ? value : null,
    );
  }

  Future<void> _makeNewEvents(DateTime startTime, DateTime endTime) async {
    if (TrialModeService().isTrialMode) {
      final payload = _buildEventPayload(startTime, endTime);
      TrialModeService().addEvent(DailyEvent.fromJson(payload));
      _syncTrialEventsFromMemory();
      if (mounted) Navigator.pop(context, true);
      return;
    }
    await showLoadingIfNeeded(() async {
      try {
        final response = await BackendHttpClient.post(
          Uri.parse('$kBackendBaseUrl/api/events/'),
          headers: _authHeaders(json: true),
          body: jsonEncode(_buildEventPayload(startTime, endTime)),
        );
        if (response.statusCode == 200 || response.statusCode == 201) {
          try {
            final decoded = jsonDecode(response.body);
            final createdId = decoded is Map<String, dynamic>
                ? (decoded['id'] as num?)?.toInt()
                : null;
            await _persistTotalPayOverride(createdId);
          } catch (_) {}
          if (_focusedDay.year != startTime.year && mounted) {
            setState(() {
              _focusedDay = DateTime(startTime.year, _focusedDay.month, _focusedDay.day);
            });
          }
          await fetchEventsFromJava(
            targetYear: startTime.year,
            silent: true,
            force: true,
          );
          if (mounted) Navigator.pop(context, true);
        } else {
          debugPrint(
            "Failed to save event. Status code: ${response.statusCode}",
          );
          debugPrint("Response body: ${response.body}");
        }
      } catch (e) {
        debugPrint("EXCEPTION caught while saving event: $e");
      }
    });
  }

  Future<bool> _updateEvent(
    int id,
    DateTime startTime,
    DateTime endTime,
  ) async {
    if (TrialModeService().isTrialMode) {
      final payload = _buildEventPayload(startTime, endTime);
      payload['id'] = id;
      TrialModeService().updateEvent(DailyEvent.fromJson(payload));
      _syncTrialEventsFromMemory();
      return true;
    }
    bool isSuccess = false;
    await showLoadingIfNeeded(() async {
      try {
        final response = await BackendHttpClient.put(
          Uri.parse('$kBackendBaseUrl/api/events/$id'),
          headers: _authHeaders(json: true),
          body: jsonEncode(_buildEventPayload(startTime, endTime)),
        );
        if (response.statusCode == 200 || response.statusCode == 204) {
          if (mounted) {
            DailyEvent? savedEvent;
            if (response.statusCode == 200 && response.body.isNotEmpty) {
              try {
                savedEvent = DailyEvent.fromJson(
                  jsonDecode(response.body) as Map<String, dynamic>,
                );
              } catch (_) {}
            }
            if (_isTodo && !_setDue) {
              _events.removeWhere((event) => event.id == id);
            } else if (_isTodo && _setDue) {
              final index = _events.indexWhere((event) => event.id == id);
              if (index >= 0) {
                final existing = _events[index];
                _events[index] = DailyEvent(
                  id: existing.id,
                  title: existing.title,
                  description: existing.description,
                  startTime: null,
                  endTime: endTime.toUtc(),
                  eventType: existing.eventType,
                  timezone: existing.timezone,
                  startTimezone: existing.startTimezone,
                  endTimezone: existing.endTimezone,
                  isAllDay: !_setDueTime,
                  isRepeating: false,
                  repeatType: 'None',
                  isPaidJob: existing.isPaidJob,
                  jobId: existing.jobId,
                  breakMinutes: existing.breakMinutes,
                  deductionAmount: existing.deductionAmount,
                  allowanceType: existing.allowanceType,
                  allowanceAmount: existing.allowanceAmount,
                  shiftSalary: existing.shiftSalary,
                  isTodo: true,
                  setDue: true,
                  linkedTodoId: existing.linkedTodoId,
                  isComplete: existing.isComplete,
                  isNotificationEnabled: existing.isNotificationEnabled,
                  notificationMinutesBefore: existing.notificationMinutesBefore,
                  notificationTimes: existing.notificationTimes,
                );
              }
            } else if (savedEvent != null) {
              final index = _events.indexWhere((event) => event.id == id);
              if (index >= 0) {
                _events[index] = savedEvent;
              } else {
                _events.add(savedEvent);
              }
            }
            setState(() {});
            if (_focusedDay.year == startTime.year) {
              unawaited(_saveCachedEvents(_focusedDay.year, _events));
            }
            if (_focusedDay.year != startTime.year && mounted) {
              setState(() {
                _focusedDay = DateTime(startTime.year, _focusedDay.month, _focusedDay.day);
              });
            }
            await fetchEventsFromJava(
              targetYear: startTime.year,
              silent: true,
              force: true,
            );
          }
          isSuccess = true;
        } else {
          debugPrint(
            "Failed to update event. Status code: ${response.statusCode}",
          );
          isSuccess = false;
        }
      } catch (e) {
        debugPrint("EXCEPTION caught while updating event: $e");
        isSuccess = false;
      }
    });
    return isSuccess;
  }

  Future<T> showLoadingIfNeeded<T>(Future<T> Function() task) async {
    bool isShown = false;
    Timer timer = Timer(const Duration(milliseconds: 100), () {
      isShown = true;
      globalLoading.value = true;
    });

    try {
      return await task();
    } finally {
      timer.cancel();
      if (isShown) {
        globalLoading.value = false;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final themeColors = AppThemePalette.of(context);
    final appleRed = themeColors.accent;
    final appleBg = themeColors.pageBackground;
    final appleGroupedBg = themeColors.groupedBackground;
    final appleHairline = themeColors.hairline;
    final appleSecondaryLabel = themeColors.secondaryText;
    final appleSurface = themeColors.surface;

    final List<String> tabKeys = ['calendar'];
    if (_activeSettings.enableTodoList) tabKeys.add('todo');
    if (_activeSettings.enablePayroll) tabKeys.add('payroll');
    tabKeys.add('settings');

    if (_currentTabIndex >= tabKeys.length) {
      _currentTabIndex = 0;
    }
    final String activeTab = tabKeys[_currentTabIndex];
    final bool isJapanese = _activeSettings.language == 'ja';

    Future<void> openAppleSearchMenu(
      BuildContext anchorContext,
      double screenWidth,
    ) async {
      String localQuery = '';
      bool isSearchByName = true;
      final TextEditingController searchController = TextEditingController();
      final future = showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        backgroundColor: Colors.transparent,
        builder: (sheetContext) {
          return FractionallySizedBox(
            heightFactor: 0.9,
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: Scaffold(
                backgroundColor: appleGroupedBg,
                body: StatefulBuilder(
                  builder: (sheetContext, menuSetState) {
                    final q = localQuery.trim().toLowerCase();
                    final suggestions =
                        _events.where((event) {
                          if (!_isEventTypeVisible(event) ||
                              _isNoDueDateTodo(event) ||
                              q.isEmpty) {
                            return false;
                          }
                          if (isSearchByName) {
                            return event.title.toLowerCase().contains(q) ||
                                SeasonalEventsService.localizedTitle(
                                  event,
                                  isJapanese: isJapanese,
                                ).toLowerCase().contains(q) ||
                                event.description.toLowerCase().contains(q) ||
                                event.eventType.toLowerCase().contains(q) ||
                                _eventTypeLabel(
                                  event.eventType,
                                  isJapanese,
                                ).toLowerCase().contains(q);
                          }
                          if (q == 'holiday') {
                            return event.eventType == 'Holiday' ||
                                event.eventType == 'Seasonal';
                          }
                          return event.eventType.toLowerCase().startsWith(q);
                        }).toList()..sort(
                          (a, b) => a
                              .effectiveTimeInTimezone(_activeSettings.timezone)
                              .compareTo(
                                b.effectiveTimeInTimezone(
                                  _activeSettings.timezone,
                                ),
                              ),
                        );

                    final Map<DateTime, List<DailyEvent>> grouped = {};
                    for (final event in suggestions) {
                      final dt = event.effectiveTimeInTimezone(
                        _activeSettings.timezone,
                      );
                      final day = DateTime(dt.year, dt.month, dt.day);
                      grouped.putIfAbsent(day, () => []).add(event);
                    }

                    return Column(
                      children: [
                        Container(
                          padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                          decoration: BoxDecoration(
                            color: appleSurface,
                            border: Border(
                              bottom: BorderSide(color: appleHairline),
                            ),
                          ),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: isSearchByName
                                        ? CupertinoSearchTextField(
                                            controller: searchController,
                                            autofocus: true,
                                            style: TextStyle(
                                              fontSize: 16,
                                              color: themeColors.text,
                                            ),
                                            placeholder: isJapanese
                                                ? 'タイトル・メモ・種類で検索'
                                                : 'Search title, notes, or type',
                                            onChanged: (v) => menuSetState(
                                              () => localQuery = v,
                                            ),
                                            onSuffixTap: () {
                                              searchController.clear();
                                              menuSetState(
                                                () => localQuery = '',
                                              );
                                            },
                                          )
                                        : GestureDetector(
                                            onTap: () async {
                                              final selected =
                                                  await showCupertinoModalPopup<
                                                    String
                                                  >(
                                                    context: sheetContext,
                                                    builder: (ctx) => CupertinoActionSheet(
                                                      title: Text(
                                                        isJapanese
                                                            ? '種類を選択'
                                                            : 'Select a type',
                                                      ),
                                                      actions: _searchEventTypes
                                                          .map((
                                                            String typeName,
                                                          ) {
                                                            return CupertinoActionSheetAction(
                                                              onPressed: () =>
                                                                  Navigator.of(
                                                                    ctx,
                                                                  ).pop(
                                                                    typeName,
                                                                  ),
                                                              child: Text(
                                                                _eventTypeLabel(
                                                                  typeName,
                                                                  isJapanese,
                                                                ),
                                                              ),
                                                            );
                                                          })
                                                          .toList(),
                                                      cancelButton:
                                                          CupertinoActionSheetAction(
                                                            isDefaultAction:
                                                                true,
                                                            onPressed: () =>
                                                                Navigator.of(
                                                                  ctx,
                                                                ).pop(),
                                                            child: Text(
                                                              isJapanese
                                                                  ? 'キャンセル'
                                                                  : 'Cancel',
                                                            ),
                                                          ),
                                                    ),
                                                  );
                                              if (selected != null) {
                                                menuSetState(
                                                  () => localQuery = selected,
                                                );
                                              }
                                            },
                                            child: Container(
                                              height: 36,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: appleGroupedBg,
                                                borderRadius:
                                                    BorderRadius.circular(10),
                                              ),
                                              alignment: Alignment.centerLeft,
                                              child: Text(
                                                localQuery.isEmpty
                                                    ? (isJapanese
                                                          ? '種類を選択'
                                                          : 'Select a type')
                                                    : _eventTypeLabel(
                                                        localQuery,
                                                        isJapanese,
                                                      ),
                                                style: TextStyle(
                                                  color: localQuery.isEmpty
                                                      ? CupertinoColors
                                                            .placeholderText
                                                      : themeColors.text,
                                                ),
                                              ),
                                            ),
                                          ),
                                  ),
                                  CupertinoButton(
                                    padding: const EdgeInsets.only(left: 8),
                                    onPressed: () =>
                                        Navigator.of(sheetContext).pop(),
                                    child: Text(
                                      isJapanese ? 'キャンセル' : 'Cancel',
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              CupertinoSlidingSegmentedControl<bool>(
                                groupValue: isSearchByName,
                                padding: const EdgeInsets.all(2),
                                children: {
                                  true: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      isJapanese ? 'タイトル' : 'Title',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: themeColors.text,
                                      ),
                                    ),
                                  ),
                                  false: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 4,
                                    ),
                                    child: Text(
                                      isJapanese ? '種類' : 'Type',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: themeColors.text,
                                      ),
                                    ),
                                  ),
                                },
                                onValueChanged: (value) {
                                  if (value != null) {
                                    menuSetState(() {
                                      isSearchByName = value;
                                      localQuery = '';
                                      searchController.clear();
                                    });
                                  }
                                },
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: localQuery.trim().isEmpty
                              ? Center(
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        CupertinoIcons.search,
                                        size: 36,
                                        color: appleSecondaryLabel,
                                      ),
                                      const SizedBox(height: 8),
                                      Text(
                                        isSearchByName
                                            ? (isJapanese
                                                  ? '検索語を入力して予定を探す'
                                                  : 'Type to search events')
                                            : (isJapanese
                                                  ? '種類を選択してください'
                                                  : 'Select a type'),
                                        style: TextStyle(
                                          color: appleSecondaryLabel,
                                        ),
                                      ),
                                    ],
                                  ),
                                )
                              : suggestions.isEmpty
                              ? Center(
                                  child: Text(
                                    isJapanese
                                        ? '該当する予定がありません'
                                        : 'No matching events',
                                    style: TextStyle(
                                      color: appleSecondaryLabel,
                                    ),
                                  ),
                                )
                              : ListView(
                                  padding: const EdgeInsets.all(12),
                                  children: [
                                    for (final entry
                                        in grouped.entries.toList()..sort(
                                          (a, b) => a.key.compareTo(b.key),
                                        ))
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 12,
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                bottom: 6,
                                              ),
                                              child: Text(
                                                isJapanese
                                                    ? '${entry.key.year}年${entry.key.month}月${entry.key.day}日'
                                                    : DateFormat(
                                                        'EEE, MMM d, yyyy',
                                                      ).format(entry.key),
                                                style: TextStyle(
                                                  color: appleSecondaryLabel,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                            ClipRRect(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              child: Container(
                                                color: appleSurface,
                                                child: Column(
                                                  children: [
                                                    for (
                                                      var i = 0;
                                                      i < entry.value.length;
                                                      i++
                                                    )
                                                      Column(
                                                        children: [
                                                          if (i > 0)
                                                            Divider(
                                                              height: 1,
                                                              color:
                                                                  appleHairline,
                                                            ),
                                                          InkWell(
                                                            onTap: () async {
                                                              final event =
                                                                  entry
                                                                      .value[i];
                                                              Navigator.pop(
                                                                sheetContext,
                                                              );
                                                              final target = event
                                                                  .effectiveTimeInTimezone(
                                                                    _activeSettings
                                                                        .timezone,
                                                                  );
                                                              final bool
                                                              yearChanged =
                                                                  target.year !=
                                                                  _focusedDay
                                                                      .year;
                                                              setState(() {
                                                                _selectedDay =
                                                                    target;
                                                                _focusedDay =
                                                                    target;
                                                                _isDayView =
                                                                    false;
                                                                _timelineReturnEvent =
                                                                    null;
                                                              });
                                                              if (yearChanged) {
                                                                await _loadYearEventsSilently(
                                                                  target.year,
                                                                );
                                                              }
                                                            },
                                                            child: Container(
                                                              constraints:
                                                                  const BoxConstraints(
                                                                    minHeight:
                                                                        56,
                                                                  ),
                                                              child: Row(
                                                                children: [
                                                                  Container(
                                                                    width: 4,
                                                                    height: 56,
                                                                    color: _getEventColor(
                                                                      entry
                                                                          .value[i]
                                                                          .eventType,
                                                                    ),
                                                                  ),
                                                                  const SizedBox(
                                                                    width: 10,
                                                                  ),
                                                                  Expanded(
                                                                    child: Padding(
                                                                      padding: const EdgeInsets.symmetric(
                                                                        vertical:
                                                                            8,
                                                                      ),
                                                                      child: Column(
                                                                        crossAxisAlignment:
                                                                            CrossAxisAlignment.start,
                                                                        children: [
                                                                          Text(
                                                                            SeasonalEventsService.localizedTitle(
                                                                              entry.value[i],
                                                                              isJapanese: isJapanese,
                                                                            ),
                                                                            maxLines:
                                                                                1,
                                                                            overflow:
                                                                                TextOverflow.ellipsis,
                                                                            style: TextStyle(
                                                                              fontWeight: FontWeight.w600,
                                                                              color: themeColors.text,
                                                                            ),
                                                                          ),
                                                                          if (entry
                                                                              .value[i]
                                                                              .description
                                                                              .trim()
                                                                              .isNotEmpty)
                                                                            Text(
                                                                              entry.value[i].description,
                                                                              maxLines: 1,
                                                                              overflow: TextOverflow.ellipsis,
                                                                              style: TextStyle(
                                                                                fontSize: 12,
                                                                                color: appleSecondaryLabel,
                                                                              ),
                                                                            ),
                                                                        ],
                                                                      ),
                                                                    ),
                                                                  ),
                                                                  const SizedBox(
                                                                    width: 8,
                                                                  ),
                                                                  Text(
                                                                    entry
                                                                            .value[i]
                                                                            .isAllDay
                                                                        ? (isJapanese
                                                                              ? '終日'
                                                                              : 'All day')
                                                                        : DateFormat(
                                                                            'HH:mm',
                                                                          ).format(
                                                                            entry.value[i].effectiveTimeInTimezone(
                                                                              _activeSettings.timezone,
                                                                            ),
                                                                          ),
                                                                    style: TextStyle(
                                                                      fontSize:
                                                                          12,
                                                                      color:
                                                                          appleSecondaryLabel,
                                                                    ),
                                                                  ),
                                                                  const SizedBox(
                                                                    width: 12,
                                                                  ),
                                                                ],
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      );
      await future.whenComplete(searchController.dispose);
    }

    Widget buildAppleTopHeader(double screenWidth) {
      final bool isPhone = screenWidth < 600;
      final bool isCompact = screenWidth < 400;
      final String yearText = '${_focusedDay.year}';
      final String monthTitle = isJapanese
          ? (_isDayView
                ? DateFormat('M月d日').format(_selectedDay)
                : DateFormat('M月').format(_focusedDay))
          : (_isDayView
                ? DateFormat('EEE, MMM d').format(_selectedDay)
                : DateFormat('MMMM').format(_focusedDay));

      String nonCalendarTitle = isJapanese ? 'To-Do リスト' : 'To-Do List';
      if (activeTab == 'payroll')
        nonCalendarTitle = isJapanese ? '給与計算' : 'Payroll';
      if (activeTab == 'settings')
        nonCalendarTitle = isJapanese ? '設定' : 'Settings';

      return ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: themeColors.surface.withOpacity(0.92),
              border: Border(
                bottom: BorderSide(color: appleHairline, width: 0.5),
              ),
            ),
            child: SafeArea(
              bottom: false,
              minimum: EdgeInsets.only(top: isPhone ? 16 : 0),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  isCompact ? 12 : 16,
                  isPhone ? 10 : 6,
                  isCompact ? 8 : 12,
                  8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Padding(
                      padding: EdgeInsets.only(
                        bottom: (activeTab == 'calendar' && _isYearView)
                            ? 0
                            : 6,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            CupertinoIcons.calendar,
                            size: 16,
                            color: appleRed,
                          ),
                          SizedBox(width: 6),
                          Text(
                            'MyManager',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.2,
                              color: themeColors.text,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (activeTab == 'calendar' && !_isYearView)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          if (_isDayView && _timelineReturnEvent != null)
                            CupertinoButton(
                              key: const ValueKey('day-timeline-back-to-event'),
                              padding: const EdgeInsets.symmetric(
                                vertical: 6,
                                horizontal: 2,
                              ),
                              minSize: 32,
                              onPressed: () {
                                final event = _timelineReturnEvent!;
                                setState(() => _timelineReturnEvent = null);
                                unawaited(_openEventDetails(context, event));
                              },
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    CupertinoIcons.chevron_left,
                                    size: 15,
                                    color: appleRed,
                                  ),
                                  const SizedBox(width: 2),
                                  Text(
                                    isJapanese ? '予定' : 'Event',
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: appleRed,
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () {
                                _yearScrollController?.dispose();
                                _yearScrollController = null;
                                setState(() {
                                  _timelineReturnEvent = null;
                                  _isYearView = true;
                                  _isDayView = false;
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 6,
                                  horizontal: 2,
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      CupertinoIcons.chevron_left,
                                      size: 15,
                                      color: appleRed,
                                    ),
                                    const SizedBox(width: 2),
                                    Text(
                                      isJapanese ? '$yearText年' : yearText,
                                      style: TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        color: appleRed,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          SizedBox(width: isCompact ? 6 : 10),
                          // Month or timeline date with previous / next navigation
                          Expanded(
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    monthTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: _isDayView
                                          ? (isCompact ? 15 : 17)
                                          : (isCompact ? 22 : 28),
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.6,
                                      color: themeColors.text,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 2),
                                if (_isYearView) CupertinoButton(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  minSize: 24,
                                  onPressed: () => _navigateCalendarPeriod(-1),
                                  child: Icon(
                                    CupertinoIcons.chevron_left,
                                    size: 15,
                                    color: appleSecondaryLabel,
                                  ),
                                ),
                                if (_isYearView) CupertinoButton(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 2,
                                  ),
                                  minSize: 24,
                                  onPressed: () => _navigateCalendarPeriod(1),
                                  child: Icon(
                                    CupertinoIcons.chevron_right,
                                    size: 15,
                                    color: appleSecondaryLabel,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          //Apple Red Action Icons (Serch, Add +)
                          Builder(
                            builder: (btnCtx) => CupertinoButton(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minSize: 44,
                              onPressed: () =>
                                  openAppleSearchMenu(btnCtx, screenWidth),
                              child: Icon(
                                CupertinoIcons.search,
                                color: appleRed,
                                size: 27,
                              ),
                            ),
                          ),
                          if (activeTab == 'calendar')
                            CupertinoButton(
                              key: const ValueKey('calendar-event-type-filter'),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              minSize: 44,
                              onPressed: () =>
                                  _showEventTypeFilterSheet(context),
                              child: Icon(
                                Icons.filter_list,
                                color: appleRed,
                                size: 24,
                              ),
                            ),
                          const SizedBox(width: 4),
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 4,
                            ),
                            minSize: 44,
                            onPressed: globalLoading.value
                                ? null
                                : () => _showCalendarAddActions(
                                    context,
                                    _selectedDay,
                                  ),
                            child: Icon(
                              CupertinoIcons.plus,
                              color: appleRed,
                              size: 30,
                            ),
                          ),
                        ],
                      )
                    else if (activeTab != 'calendar')
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                nonCalendarTitle,
                                style: TextStyle(
                                  fontSize: isCompact ? 24 : 28,
                                  fontWeight: FontWeight.w700,
                                  letterSpacing: -0.6,
                                  color: themeColors.text,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget buildAppleDayCell(
      DateTime day, {
      required bool isSelected,
      required bool isToday,
      required bool isOutside,
    }) {
      Color? circleColor;
      Color textColor = isOutside
          ? themeColors.secondaryText.withOpacity(0.55)
          : themeColors.text;
      FontWeight weight = FontWeight.w400;

      if (isSelected && isToday) {
        circleColor = appleRed;
        textColor = themeColors.onAccent;
        weight = FontWeight.w700;
      } else if (isSelected) {
        circleColor = appleRed;
        textColor = themeColors.onAccent;
        weight = FontWeight.w700;
      } else if (isToday) {
        textColor = appleRed;
        weight = FontWeight.w700;
      }

      return Container(
        decoration: BoxDecoration(
          border: Border(top: BorderSide(color: appleHairline, width: 0.5)),
        ),
        alignment: Alignment.topCenter,
        padding: const EdgeInsets.only(top: 4),
        child: Container(
          width: 32,
          height: 32,
          decoration: circleColor != null
              ? BoxDecoration(color: circleColor, shape: BoxShape.circle)
              : null,
          alignment: Alignment.center,
          child: Text(
            '${day.day}',
            style: TextStyle(
              fontSize: 16,
              fontWeight: weight,
              color: textColor,
            ),
          ),
        ),
      );
    }

    Widget buildAppleMonthGrid(double availableWidth, {DateTime? displayMonth}) {
      final bool isCompact = availableWidth < 400;
      const List<String> enWeekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
      const List<String> jaWeekdays = ['日', '月', '火', '水', '木', '金', '土'];

      return Container(
        color: appleBg,
        padding: const EdgeInsets.only(bottom: 4),
        child: TableCalendar<DailyEvent>(
          firstDay: DateTime(_kCalendarMinYear, 1, 1),
          lastDay: DateTime(_kCalendarMaxYear, 12, 31),
          focusedDay: displayMonth ?? _focusedDay,
          calendarFormat: CalendarFormat.month,
          sixWeekMonthsEnforced: false,
          availableGestures: AvailableGestures.none,
          availableCalendarFormats: const {
            CalendarFormat.month: 'Month',
          },
          headerVisible: false,
          daysOfWeekHeight: 26,
          rowHeight: isCompact ? 46 : 52,
          selectedDayPredicate: (day) => isSameDay(_selectedDay, day),
          eventLoader: (day) {
            final dayStart = DateTime(day.year, day.month, day.day, 0, 0, 0);
            final nextDayStart = DateTime(day.year, day.month, day.day + 1);
            final events = _events.where((event) {
              if (_isNoDueDateTodo(event) || !_isEventTypeVisible(event)) {
                return false;
              }
              if (event.isTodo) {
                return isSameDay(
                  event.endTimeInTimezone(_activeSettings.timezone),
                  day,
                );
              }
              if (event.isAllDay) {
                final selectedDate = DateTime(day.year, day.month, day.day);
                final startDate =
                    event.displayStartTime ?? event.displayEndTime;
                final endDate = event.displayEndTime;
                return !selectedDate.isBefore(startDate) &&
                    !selectedDate.isAfter(endDate);
              }
              return event
                      .effectiveTimeInTimezone(_activeSettings.timezone)
                      .isBefore(nextDayStart) &&
                  _effectiveEndTimeInTimezone(
                    event,
                    _activeSettings.timezone,
                  ).isAfter(dayStart);
            }).toList();
            events.addAll(_crossYearSeasonalEventsForDay(day));
            return _deduplicateEventsForDay(
              events.where(_isEventTypeVisible).toList(),
            );
          },
          onDaySelected: (selectedDay, focusedDay) {
            final yearChanged = selectedDay.year != _focusedDay.year;
            setState(() {
              _selectedDay = selectedDay;
              _focusedDay = focusedDay;
              _isDayView = false;
              _timelineReturnEvent = null;
            });
            _syncMonthPageController(focusedDay);
            if (yearChanged) {
              unawaited(_loadYearEventsSilently(selectedDay.year));
            }
          },
          onPageChanged: (focusedDay) {
            if (_isSyncingMonthPage) return;
            final yearChanged = focusedDay.year != _focusedDay.year;
            setState(() => _focusedDay = focusedDay);
            if (yearChanged) {
              unawaited(_loadYearEventsSilently(focusedDay.year));
            } else {
              unawaited(
                fetchEventsFromJava(targetYear: focusedDay.year, silent: true),
              );
            }
          },
          calendarBuilders: CalendarBuilders<DailyEvent>(
            dowBuilder: (context, day) {
              final int idx = day.weekday % 7;
              final bool isWeekend = idx == 0 || idx == 6;
              return Center(
                child: Text(
                  isJapanese ? jaWeekdays[idx] : enWeekdays[idx],
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: isWeekend
                        ? appleSecondaryLabel
                        : const Color(0xFF3C3C43),
                  ),
                ),
              );
            },
            defaultBuilder: (context, day, focusedDay) => buildAppleDayCell(
              day,
              isSelected: false,
              isToday: false,
              isOutside: false,
            ),
            todayBuilder: (context, day, focusedDay) => buildAppleDayCell(
              day,
              isSelected: false,
              isToday: true,
              isOutside: false,
            ),
            selectedBuilder: (context, day, focusedDay) => buildAppleDayCell(
              day,
              isSelected: true,
              isToday: isSameDay(day, DateTime.now()),
              isOutside: false,
            ),
            outsideBuilder: (context, day, focusedDay) => buildAppleDayCell(
              day,
              isSelected: false,
              isToday: false,
              isOutside: true,
            ),
            markerBuilder: (context, date, events) {
              if (events.isEmpty) return const SizedBox.shrink();
              return Positioned(
                bottom: 4,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: events.take(3).map((dailyEvent) {
                    if (dailyEvent.eventType == 'Holiday' ||
                        dailyEvent.eventType == 'Seasonal') {
                      return Container(
                        margin: const EdgeInsets.symmetric(horizontal: 1.5),
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.black26, width: 0.5),
                        ),
                        child: Icon(
                          Icons.star_rounded,
                          size: 8,
                          color: _getEventColor('Holiday'),
                        ),
                      );
                    }
                    return Container(
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      width: 5.5,
                      height: 5.5,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _getEventColor(dailyEvent.eventType),
                      ),
                    );
                  }).toList(),
                ),
              );
            },
          ),
        ),
      );
    }

    Widget buildAppleYearGrid(
      double availableWidth, {
      double topPadding = 0.0,
    }) {
      final DateTime now = DateTime.now();
      final bool isCompact = availableWidth < 400;
      final double horizontalPad = isCompact ? 14.0 : 20.0;
      final double colGap = isCompact ? 12.0 : 18.0;
      final double rowGap = isCompact ? 12.0 : 16.0;
      final double monthColWidth =
          (availableWidth - (horizontalPad * 2) - (colGap * 2)) / 3.0;
      final double dayCellSize = (monthColWidth / 7.0).clamp(11.0, 22.0);
      final double monthHeaderHeight = isCompact ? 22.0 : 26.0;
      final double monthCellHeight = monthHeaderHeight + (dayCellSize * 6.0);
      final double yearHeaderHeight = isCompact ? 42.0 : 48.0;
      final double yearBlockHeight =
          yearHeaderHeight +
          10.0 +
          (monthCellHeight * 4.0) +
          (rowGap * 3.0) +
          28.0;

      const int minYear = 1920;
      const int maxYear = 2100;
      final int initialIndex = (_focusedDay.year - minYear).clamp(
        0,
        maxYear - minYear,
      );
      _yearScrollController ??= ScrollController(
        initialScrollOffset: initialIndex * yearBlockHeight,
      );

      Widget buildMiniMonth(int year, int month) {
        final bool isCurrentMonth = (year == now.year && month == now.month);
        final String monthLabel = isJapanese
            ? '$month月'
            : DateFormat('MMM').format(DateTime(year, month, 1));
        final int firstWeekdayOffset =
            DateTime(year, month, 1).weekday % 7; // 0 = Sun
        final int daysInMonth = DateTime(year, month + 1, 0).day;

        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () async {
            final DateTime targetDate = (year == now.year && month == now.month)
                ? now
                : DateTime(year, month, 1);
            final bool yearChanged = year != _focusedDay.year;
            setState(() {
              _focusedDay = targetDate;
              _selectedDay = targetDate;
              _isYearView = false;
              _isDayView = false;
              _timelineReturnEvent = null;
            });
            _syncMonthPageController(targetDate);
            if (yearChanged) {
              await _loadYearEventsSilently(targetDate.year);
            }
          },
          child: SizedBox(
            width: monthColWidth,
            height: monthCellHeight,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: monthHeaderHeight,
                  child: Text(
                    monthLabel,
                    style: TextStyle(
                      fontSize: isCompact ? 15 : 17,
                      fontWeight: FontWeight.w700,
                      color: isCurrentMonth ? appleRed : themeColors.text,
                    ),
                  ),
                ),
                for (int week = 0; week < 6; week++)
                  Row(
                    children: [
                      for (int dow = 0; dow < 7; dow++)
                        Builder(
                          builder: (_) {
                            final int cellIndex = week * 7 + dow;
                            final int dayNum =
                                cellIndex - firstWeekdayOffset + 1;
                            if (dayNum < 1 || dayNum > daysInMonth) {
                              return SizedBox(
                                width: dayCellSize,
                                height: dayCellSize,
                              );
                            }
                            final bool isTodayCell =
                                (year == now.year &&
                                month == now.month &&
                                dayNum == now.day);
                            return Container(
                              width: dayCellSize,
                              height: dayCellSize,
                              decoration: isTodayCell
                                  ? BoxDecoration(
                                      color: appleRed,
                                      shape: BoxShape.circle,
                                    )
                                  : null,
                              alignment: Alignment.center,
                              child: Text(
                                '$dayNum',
                                style: TextStyle(
                                  fontSize: isCompact ? 8.5 : 10.0,
                                  fontWeight: isTodayCell
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  color: isTodayCell
                                      ? themeColors.onAccent
                                      : themeColors.secondaryText,
                                  height: 1.0,
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      }

      return Container(
        color: appleBg,
        child: ListView.builder(
          padding: EdgeInsets.only(top: topPadding),
          controller: _yearScrollController,
          physics: const AlwaysScrollableScrollPhysics(
            parent: BouncingScrollPhysics(),
          ),
          itemExtent: yearBlockHeight,
          itemCount: maxYear - minYear + 1,
          itemBuilder: (context, index) {
            final int year = minYear + index;
            final bool isCurrentYear = year == now.year;
            return Padding(
              padding: EdgeInsets.symmetric(horizontal: horizontalPad),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: yearHeaderHeight,
                    child: Align(
                      alignment: Alignment.bottomLeft,
                      child: Text(
                        isJapanese ? '$year年' : '$year',
                        style: TextStyle(
                          fontSize: isCompact ? 30 : 34,
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.8,
                          color: isCurrentYear ? appleRed : themeColors.text,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (int row = 0; row < 4; row++) ...[
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (int col = 0; col < 3; col++)
                          buildMiniMonth(year, row * 3 + col + 1),
                      ],
                    ),
                    if (row < 3) SizedBox(height: rowGap),
                  ],
                ],
              ),
            );
          },
        ),
      );
    }

    Widget buildSelectedDayAgenda() {
      final bool isSelectedToday = isSameDay(_selectedDay, DateTime.now());
      final String dayHeader = isJapanese
          ? '${DateFormat('M月d日').format(_selectedDay)}${isSelectedToday ? ' ・ 今日' : ''}'
          : '${DateFormat('EEEE, MMM d').format(_selectedDay).toUpperCase()}${isSelectedToday ? ' • TODAY' : ''}';

      return Container(
        color: appleGroupedBg,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
              decoration: BoxDecoration(
                color: appleGroupedBg,
                border: Border(
                  top: BorderSide(color: appleHairline, width: 0.5),
                  bottom: BorderSide(color: appleHairline, width: 0.5),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    dayHeader,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.4,
                      color: isSelectedToday ? appleRed : appleSecondaryLabel,
                    ),
                  ),
                  if (_selectedEvents.isNotEmpty)
                    Text(
                      isJapanese
                          ? '${_selectedEvents.length}件'
                          : '${_selectedEvents.length} ${_selectedEvents.length == 1 ? 'event' : 'events'}',
                      style: TextStyle(
                        fontSize: 12,
                        color: appleSecondaryLabel,
                      ),
                    ),
                ],
              ),
            ),
            _selectedEvents.isEmpty
                ? Expanded(
                    child: ListView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      children: [
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 36,
                            horizontal: 16,
                          ),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                          Text(
                            isJapanese ? '予定なし' : 'No Events',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w500,
                              color: appleSecondaryLabel,
                            ),
                          ),
                          const SizedBox(height: 6),
                          CupertinoButton(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 4,
                            ),
                            onPressed: globalLoading.value
                                ? null
                                : () => _showCalendarAddActions(
                                    context,
                                    _selectedDay,
                                  ),
                            child: Text(
                              isJapanese ? '+ 予定を追加' : '+ New Event',
                              style: TextStyle(fontSize: 14, color: appleRed),
                            ),
                          ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                : Expanded(
                    child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 100),
                    itemCount: _selectedEvents.length,
                    physics: const AlwaysScrollableScrollPhysics(
                      parent: BouncingScrollPhysics(),
                    ),
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final event = _selectedEvents[index];
                      final Color eventColor = _getEventColor(event.eventType);
                      if (event.isTodo || event.isAllDay) {
                        return Material(
                          key: ValueKey(
                            'compact-calendar-row-${event.id ?? index}',
                          ),
                          color: appleSurface,
                          borderRadius: BorderRadius.circular(10),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(10),
                            onTap: () =>
                                unawaited(_openEventDetails(context, event)),
                            child: SizedBox(
                              height: 40,
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      (event.eventType == 'Holiday' ||
                                              event.eventType == 'Seasonal')
                                          ? Icons.star_rounded
                                          : Icons.event,
                                      size: 17,
                                      color:
                                          (event.eventType == 'Holiday' ||
                                              event.eventType == 'Seasonal')
                                          ? _getEventColor('Holiday')
                                          : eventColor,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        SeasonalEventsService.localizedTitle(
                                          event,
                                          isJapanese: isJapanese,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 15,
                                          fontWeight: FontWeight.w600,
                                          color: themeColors.text,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      event.isTodo
                                          ? 'Todo'
                                          : (isJapanese ? '終日' : 'All-Day'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: appleSecondaryLabel,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        );
                      }
                      final bool isHighPriorityTodo =
                          event.isTodo &&
                          event.id != null &&
                          _highPriorityTodoEventIds.contains(event.id);

                      final String primaryTime = event.isTodo
                          ? (event.isAllDay
                                ? (isJapanese ? '期限' : 'Due')
                                : DateFormat('HH:mm').format(
                                    event.endTimeInTimezone(
                                      _activeSettings.timezone,
                                    ),
                                  ))
                          : (event.isAllDay
                                ? (isJapanese ? '終日' : 'All-day')
                                : DateFormat('HH:mm').format(
                                    event.effectiveTimeInTimezone(
                                      _activeSettings.timezone,
                                    ),
                                  ));

                      final String secondaryTime = event.isTodo
                          ? (event.isAllDay
                                ? (isJapanese ? 'タスク' : 'To-Do')
                                : event.timezone.split('/').last)
                          : (event.isAllDay
                                ? _eventTypeLabel(event.eventType, isJapanese)
                                : DateFormat('HH:mm').format(
                                    event.endTimeInTimezone(
                                      _activeSettings.timezone,
                                    ),
                                  ));

                      return Material(
                        color: appleSurface,
                        borderRadius: BorderRadius.circular(12),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () =>
                              unawaited(_openEventDetails(context, event)),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 11,
                            ),
                            child: Row(
                              children: [
                                // Apple Calendar Left Vertical Color Bar
                                Container(
                                  width: 4,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    color: eventColor,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          if (event.eventType == 'Holiday' ||
                                              event.eventType ==
                                                  'Seasonal') ...[
                                            Icon(
                                              Icons.star_rounded,
                                              size: 16,
                                              color: _getEventColor('Holiday'),
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          if (event.isTodo) ...[
                                            Icon(
                                              event.isComplete
                                                  ? CupertinoIcons
                                                        .checkmark_circle_fill
                                                  : CupertinoIcons.circle,
                                              size: 16,
                                              color: eventColor,
                                            ),
                                            const SizedBox(width: 6),
                                          ],
                                          Expanded(
                                            child: Text(
                                              SeasonalEventsService.localizedTitle(
                                                event,
                                                isJapanese: isJapanese,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                                color:
                                                    (event.isTodo &&
                                                        event.isComplete)
                                                    ? appleSecondaryLabel
                                                    : themeColors.text,
                                                decoration:
                                                    (event.isTodo &&
                                                        event.isComplete)
                                                    ? TextDecoration.lineThrough
                                                    : TextDecoration.none,
                                              ),
                                            ),
                                          ),
                                          if (isHighPriorityTodo) ...[
                                            const SizedBox(width: 6),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: appleRed.withOpacity(
                                                  0.12,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                isJapanese ? '高' : 'HIGH',
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: appleRed,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      if (event.description.trim().isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          event.description.trim(),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            color: appleSecondaryLabel,
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    Text(
                                      primaryTime,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: themeColors.secondaryText,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      secondaryTime,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: appleSecondaryLabel,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
          ],
        ),
      );
    }

    Widget buildDayTimeline(double availableWidth, {double topPadding = 0}) {
      const double hourHeight = 72;
      const double timeColumnWidth = 52;
      String timelineTimeLabel(DailyEvent event) {
        if (event.isTodo) {
          final label = isJapanese ? '期限' : 'Due';
          return '$label ${DateFormat('HH:mm').format(event.endTimeInTimezone(_activeSettings.timezone))}';
        }
        final start = event.startTimeInTimezone(_activeSettings.timezone);
        final end = event.endTimeInTimezone(_activeSettings.timezone);
        return '${DateFormat('HH:mm').format(start)} – ${DateFormat('HH:mm').format(end)}';
      }

      final dayStart = DateTime(
        _selectedDay.year,
        _selectedDay.month,
        _selectedDay.day,
      );
      final dayEnd = dayStart.add(const Duration(days: 1));
      final allDayEvents = _selectedEvents
          .where((event) => event.isAllDay && !event.isTodo)
          .toList();
      final dueTodos = _selectedEvents
          .where((event) => event.isTodo && !event.isComplete)
          .toList();
      final timedEvents =
          _selectedEvents
              .where((event) => !event.isAllDay && !event.isTodo)
              .toList()
            ..sort(
              (first, second) => first
                  .effectiveTimeInTimezone(_activeSettings.timezone)
                  .compareTo(
                    second.effectiveTimeInTimezone(_activeSettings.timezone),
                  ),
            );
      final laneEndMinutes = <int>[];
      final blocks = <_CalendarTimelineBlock>[];

      for (final event in timedEvents) {
        final start = event.isTodo
            ? event.endTimeInTimezone(_activeSettings.timezone)
            : event.startTimeInTimezone(_activeSettings.timezone);
        final end = event.isTodo
            ? start.add(const Duration(minutes: 30))
            : (() {
                final rawEnd =
                    event.endTimeInTimezone(_activeSettings.timezone);
                return !rawEnd.isAfter(start)
                    ? start.add(const Duration(hours: 1))
                    : rawEnd;
              })();
        final startMinute = start.isBefore(dayStart)
            ? 0
            : start.hour * 60 + start.minute;
        var endMinute = !end.isBefore(dayEnd)
            ? 24 * 60
            : end.hour * 60 + end.minute;
        if (endMinute <= startMinute) {
          if (startMinute >= 24 * 60) continue;
          endMinute = (startMinute + 60).clamp(0, 24 * 60);
        }

        var lane = laneEndMinutes.indexWhere(
          (laneEnd) => laneEnd <= startMinute,
        );
        if (lane == -1) {
          lane = laneEndMinutes.length;
          laneEndMinutes.add(endMinute);
        } else {
          laneEndMinutes[lane] = endMinute;
        }
        blocks.add(
          _CalendarTimelineBlock(
            event: event,
            startMinute: startMinute,
            endMinute: endMinute,
            lane: lane,
          ),
        );
      }

      final timelineHeight = 24 * hourHeight;
      final laneCount = math.max(1, laneEndMinutes.length);
      final laneWidth =
          math.max(0, availableWidth - timeColumnWidth - 8) / laneCount;
      final now = DateTime.now();
      final showCurrentTime = isSameDay(_selectedDay, now);
      final allDayLabel = isJapanese ? '終日' : 'All-Day';

      Widget buildPinnedChip(DailyEvent event) {
        final color = _getEventColor(event.eventType);
        return GestureDetector(
          onTap: () => unawaited(_openEventDetails(context, event)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withOpacity(0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (event.eventType == 'Holiday' ||
                    event.eventType == 'Seasonal') ...[
                  Icon(
                    Icons.star_rounded,
                    size: 13,
                    color: _getEventColor('Holiday'),
                  ),
                  const SizedBox(width: 4),
                ],
                Flexible(
                  child: Text(
                    SeasonalEventsService.localizedTitle(
                      event,
                      isJapanese: isJapanese,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: color,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      }

      Widget buildPinnedRow(
        String label,
        List<DailyEvent> items,
        bool expanded,
        VoidCallback onToggle,
      ) {
        final visible = expanded ? items : items.take(3).toList();
        final remaining = expanded ? 0 : items.length - visible.length;
        return Container(
          width: double.infinity,
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: appleSurface,
            border: Border(
              bottom: BorderSide(color: appleHairline, width: 0.5),
            ),
          ),
          child: Row(
            children: [
              SizedBox(
                width: timeColumnWidth - 12,
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: appleSecondaryLabel,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              for (final event in visible) ...[
                Flexible(child: buildPinnedChip(event)),
                const SizedBox(width: 6),
              ],
              if (remaining > 0)
                GestureDetector(
                  key: ValueKey('timeline-pinned-overflow-$label'),
                  onTap: onToggle,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: appleSecondaryLabel.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '+$remaining',
                      style: TextStyle(
                        color: appleSecondaryLabel,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              if (expanded && items.length > 3)
                GestureDetector(
                  onTap: onToggle,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: appleSecondaryLabel.withOpacity(0.16),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      '-',
                      style: TextStyle(
                        color: appleSecondaryLabel,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        );
      }

      return Container(
        color: appleBg,
        padding: EdgeInsets.only(top: topPadding),
        child: Column(
          children: [
            if (allDayEvents.isNotEmpty)
              buildPinnedRow(
                allDayLabel,
                allDayEvents,
                _timelineAllDayExpanded,
                () => setState(
                  () => _timelineAllDayExpanded = !_timelineAllDayExpanded,
                ),
              ),
            if (dueTodos.isNotEmpty)
              buildPinnedRow(
                'Todo',
                dueTodos,
                _timelineTodosExpanded,
                () => setState(
                  () => _timelineTodosExpanded = !_timelineTodosExpanded,
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (details) {
                    final tappedMinute =
                        (details.localPosition.dy / hourHeight * 60).floor();
                    final hour = (tappedMinute ~/ 60).clamp(0, 23);
                    final startTime = dayStart.add(Duration(hours: hour));
                    unawaited(
                      _showAddEventDialog(
                        context,
                        dayStart,
                        initialStartTime: startTime,
                      ),
                    );
                  },
                  child: SizedBox(
                    height: timelineHeight,
                    child: Stack(
                      children: [
                        Positioned.fill(child: Container(color: appleSurface)),
                        for (int hour = 0; hour < 24; hour++)
                          Positioned(
                            top: hour * hourHeight,
                            left: 0,
                            right: 0,
                            height: hourHeight,
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: timeColumnWidth,
                                  child: Padding(
                                    padding: const EdgeInsets.only(
                                      top: 2,
                                      right: 8,
                                    ),
                                    child: Text(
                                      '${hour.toString().padLeft(2, '0')}:00',
                                      textAlign: TextAlign.right,
                                      style: TextStyle(
                                        color: appleSecondaryLabel,
                                        fontSize: 11,
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Container(
                                    height: 0.5,
                                    color: appleHairline,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        for (final block in blocks)
                          Positioned(
                            top: block.startMinute / 60 * hourHeight + 1,
                            left: timeColumnWidth + block.lane * laneWidth + 2,
                            width: math.max(30, laneWidth - 4).toDouble(),
                            height: math
                                .max(
                                  30,
                                  (block.endMinute - block.startMinute) /
                                      60 *
                                      hourHeight,
                                )
                                .toDouble(),
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onTap: () => unawaited(
                                _openEventDetails(context, block.event),
                              ),
                              child: Container(
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  color: _getEventColor(
                                    block.event.eventType,
                                  ).withOpacity(0.16),
                                  border: Border(
                                    left: BorderSide(
                                      color: _getEventColor(
                                        block.event.eventType,
                                      ),
                                      width: 3,
                                    ),
                                  ),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: ClipRect(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        SeasonalEventsService.localizedTitle(
                                          block.event,
                                          isJapanese: isJapanese,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                          color: themeColors.secondaryText,
                                        ),
                                      ),
                                      Text(
                                        timelineTimeLabel(block.event),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: appleSecondaryLabel,
                                        ),
                                      ),
                                      Text(
                                        _eventTypeLabel(
                                          block.event.eventType,
                                          isJapanese,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          color: appleSecondaryLabel,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (showCurrentTime)
                          Positioned(
                            top: (now.hour * 60 + now.minute) / 60 * hourHeight,
                            left: timeColumnWidth - 2,
                            right: 0,
                            child: Row(
                              children: [
                                Container(
                                  width: 6,
                                  height: 6,
                                  decoration: BoxDecoration(
                                    color: appleRed,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                Expanded(
                                  child: Container(height: 2, color: appleRed),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    Widget buildAppleBottomBar(double screenWidth) {
      final bool isPhone = screenWidth < 600;
      return ClipRect(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            decoration: BoxDecoration(
              color: themeColors.surface.withOpacity(0.92),
              border: Border(top: BorderSide(color: appleHairline, width: 0.5)),
            ),
            child: SafeArea(
              top: false,
              minimum: EdgeInsets.only(bottom: isPhone ? 18 : 0),
              child: Padding(
                padding: EdgeInsets.only(top: isPhone ? 4 : 0),
                child: SizedBox(
                  height: 54,
                  child: Row(
                    children: [
                      Expanded(
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: List.generate(tabKeys.length, (index) {
                            final key = tabKeys[index];
                            final bool selected = index == _currentTabIndex;
                            late IconData icon;
                            late String label;
                            switch (key) {
                              case 'todo':
                                icon = selected
                                    ? CupertinoIcons.checkmark_circle_fill
                                    : CupertinoIcons.checkmark_circle;
                                label = isJapanese ? 'タスク' : 'To-Do';
                                break;
                              case 'payroll':
                                icon = selected
                                    ? CupertinoIcons.money_dollar_circle_fill
                                    : CupertinoIcons.money_dollar_circle;
                                label = isJapanese ? '給与' : 'Payroll';
                                break;
                              case 'settings':
                                icon = selected
                                    ? CupertinoIcons.gear_solid
                                    : CupertinoIcons.gear;
                                label = isJapanese ? '設定' : 'Settings';
                                break;
                              case 'calendar':
                              default:
                                icon = selected
                                    ? CupertinoIcons.calendar_today
                                    : CupertinoIcons.calendar;
                                label = isJapanese ? 'カレンダー' : 'Calendar';
                                break;
                            }
                            return Expanded(
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                // Re-selecting Calendar always returns to today's month.
                                onTap: () async {
                                  if (key == 'calendar') {
                                    final now = DateTime.now();
                                    final bool yearChanged =
                                        now.year != _focusedDay.year;
                                    setState(() {
                                      _currentTabIndex = index;
                                      _isYearView = false;
                                      _isDayView = false;
                                      _timelineReturnEvent = null;
                                      _focusedDay = now;
                                      _selectedDay = now;
                                    });
                                    _syncMonthPageController(now);
                                    if (activeTab != 'calendar' ||
                                        yearChanged) {
                                      await _loadYearEventsSilently(now.year);
                                    }
                                  } else if (key == 'payroll' &&
                                      activeTab == 'payroll') {
                                    await _payrollPageKey.currentState
                                        ?.resetToToday();
                                  } else {
                                    setState(() => _currentTabIndex = index);
                                    if (key == 'calendar') {
                                      await _loadYearEventsSilently(
                                        _focusedDay.year,
                                      );
                                    }
                                  }
                                },
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 2,
                                    vertical: 4,
                                  ),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        icon,
                                        size: 22,
                                        color: selected
                                            ? appleRed
                                            : appleSecondaryLabel,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        label,
                                        maxLines: 1,
                                        softWrap: false,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 10,
                                          fontWeight: selected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: selected
                                              ? appleRed
                                              : appleSecondaryLabel,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final bool isPhone = constraints.maxWidth < 600;
        final double safeTop = math.max(
          MediaQuery.paddingOf(context).top,
          isPhone ? 16.0 : 0,
        );
        final bool isCompactHeader = activeTab == 'calendar' && _isYearView;
        final double headerHeight =
            safeTop +
            (isPhone ? 10.0 : 6.0) +
            8.0 +
            (isCompactHeader ? 22.0 : 72.0);
        return Scaffold(
          backgroundColor: appleGroupedBg,
          body: Stack(
            children: [
              Positioned.fill(
                child: activeTab == 'settings'
                    ? Padding(
                        padding: EdgeInsets.only(top: headerHeight),
                        child: SettingsPage(
                          backendBaseUrl: kBackendBaseUrl,
                          authToken: widget.authToken,
                          username: widget.username,
                          initialSettings: _activeSettings,
                          initialThemePreset: widget.themePreset,
                          onThemePresetChanged: widget.onThemePresetChanged,
                          onNotificationPermissionGranted:
                              _registerWebPushSubscription,
                          onSettingsUpdated: (updated) async {
                            if (TrialModeService().isTrialMode) {
                              TrialModeService().updateSettings(updated);
                            }
                            final birthdayAgeChanged =
                                updated.showBirthdayAge !=
                                _activeSettings.showBirthdayAge;
                            final languageOrCurrencyChanged =
                                updated.language != _activeSettings.language ||
                                updated.currency != _activeSettings.currency;
                              final timezoneChanged =
                                  updated.timezone != _activeSettings.timezone;
                            final seasonalCountriesChanged = !listEquals(
                              updated.seasonalEventCountries,
                              _activeSettings.seasonalEventCountries,
                            );
                            setState(() {
                              _activeSettings = updated;
                              BackendAvailabilityService
                                      .instance.activeUserLanguage.value =
                                  updated.language == 'ja' ? 'ja' : 'en';
                              if (isKnownTimezone(updated.timezone)) {
                                _startTimezone = updated.timezone;
                                _endTimezone = updated.timezone;
                              }
                              final updatedTabKeys = [
                                'calendar',
                                if (updated.enableTodoList) 'todo',
                                if (updated.enablePayroll) 'payroll',
                                'settings',
                              ];
                              final settingsIdx = updatedTabKeys.indexOf(
                                'settings',
                              );
                              if (settingsIdx != -1) {
                                _currentTabIndex = settingsIdx;
                              }
                            });
                            final shouldInvalidateHolidayCache =
                                languageOrCurrencyChanged ||
                                seasonalCountriesChanged;
                            final shouldClearYearlyCache =
                                languageOrCurrencyChanged ||
                                timezoneChanged ||
                                seasonalCountriesChanged;
                            final shouldRefetchEvents =
                                birthdayAgeChanged ||
                                shouldClearYearlyCache;

                            if (shouldClearYearlyCache) {
                              _yearlyEventsCache.clear();
                            }
                            if (shouldInvalidateHolidayCache) {
                              await SeasonalEventsService.invalidateHolidayCache(
                                year: _focusedDay.year,
                              );
                            }
                            if (shouldRefetchEvents) {
                              Future<void> runFetch() async {
                                if (languageOrCurrencyChanged) {
                                  globalLoading.value = true;
                                }
                                try {
                                  await fetchEventsFromJava(
                                    targetYear: _focusedDay.year,
                                    silent: true,
                                    force: timezoneChanged,
                                  );
                                } finally {
                                  if (languageOrCurrencyChanged) {
                                    globalLoading.value = false;
                                  }
                                }
                              }
                              if (timezoneChanged ||
                                  seasonalCountriesChanged) {
                                await runFetch();
                              } else {
                                unawaited(runFetch());
                              }
                            }
                          },
                          onLogout: () async {
                            final authState = context
                                .findAncestorStateOfType<_AuthGatePageState>();
                            if (authState != null) {
                              await authState._logout();
                            } else {
                              await widget.onLogout();
                            }
                          },
                        ),
                      )
                    : activeTab == 'todo'
                    ? Padding(
                        padding: EdgeInsets.only(top: headerHeight),
                        child: TodoListPage(
                          backendBaseUrl: kBackendBaseUrl,
                          authToken: widget.authToken,
                          defaultTimezone: _defaultUserTimezone(),
                          isJapanese: isJapanese,
                          onTodoChanged: () => fetchEventsFromJava(force: true),
                          onTodoCompletionToggled: (todo) {
                            _applyTodoCompletionLocally(
                              todo.linkedEventId,
                              todo.isComplete,
                            );
                          },
                          onTodoDeleted: (todo) {
                            _lastDeletedTodoEvent = _removeTodoEventLocally(
                              todo.linkedEventId,
                            );
                          },
                          onTodoRestored: (todo) {
                            _restoreTodoEventLocally(
                              _lastDeletedTodoEvent,
                              isHighPriority:
                                  todo.priority.toUpperCase() == 'HIGH',
                            );
                            _lastDeletedTodoEvent = null;
                          },
                        ),
                      )
                    : activeTab == 'payroll'
                    ? Padding(
                        padding: EdgeInsets.only(top: headerHeight),
                        child: PayrollPage(
                          key: _payrollPageKey,
                          events: _events,
                          currency: _activeSettings.currency,
                          isJapanese: isJapanese,
                          backendBaseUrl: kBackendBaseUrl,
                          authToken: widget.authToken,
                          onYearChanged: (year) =>
                              _loadYearEventsSilently(year),
                        ),
                      )
                    : _isYearView
                    ? _PullDownRefresh(
                        onRefresh: _refreshCalendarData,
                        child: buildAppleYearGrid(
                          constraints.maxWidth,
                          topPadding: headerHeight,
                        ),
                      )
                    : _isDayView
                    ? _PullDownRefresh(
                        onRefresh: _refreshCalendarData,
                        child: buildDayTimeline(
                          constraints.maxWidth,
                          topPadding: headerHeight,
                        ),
                      )
                    : Padding(
                        padding: EdgeInsets.only(top: headerHeight),
                        child: Column(
                          children: [
                            AnimatedContainer(
                              duration: const Duration(milliseconds: 200),
                              curve: Curves.easeOutCubic,
                              height:
                                  26.0 +
                                  ((constraints.maxWidth < 400 ? 46.0 : 52.0) *
                                      _weeksInMonth(_focusedDay)) +
                                  4.0,
                              child: ScrollConfiguration(
                                behavior:
                                    const MaterialScrollBehavior().copyWith(
                                  dragDevices: {
                                    PointerDeviceKind.touch,
                                    PointerDeviceKind.mouse,
                                    PointerDeviceKind.trackpad,
                                  },
                                ),
                                child: PageView.builder(
                                  controller: _monthPageController,
                                  scrollDirection: Axis.vertical,
                                  itemCount: 1212,
                                  onPageChanged: (index) {
                                    if (_isSyncingMonthPage) return;
                                    final focusedDay =
                                        _monthForIndex(index);
                                    final yearChanged =
                                        focusedDay.year != _focusedDay.year;
                                    setState(() =>
                                        _focusedDay = focusedDay);
                                    if (yearChanged) {
                                      unawaited(
                                        _loadYearEventsSilently(
                                          focusedDay.year,
                                        ),
                                      );
                                    } else {
                                      unawaited(
                                        fetchEventsFromJava(
                                          targetYear: focusedDay.year,
                                          silent: true,
                                        ),
                                      );
                                    }
                                  },
                                  itemBuilder: (context, index) =>
                                      buildAppleMonthGrid(
                                    constraints.maxWidth,
                                    displayMonth: _monthForIndex(index),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: _PullDownRefresh(
                                onRefresh: _refreshCalendarData,
                                child: buildSelectedDayAgenda(),
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: buildAppleTopHeader(constraints.maxWidth),
              ),
            ],
          ),
          bottomNavigationBar: buildAppleBottomBar(constraints.maxWidth),
        );
      },
    );
  }
}
