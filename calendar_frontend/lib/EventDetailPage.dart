import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/calendar_job_selector.dart';
import 'package:calendar_frontend/main.dart';
import 'package:calendar_frontend/notification_service.dart';
import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/input_limits.dart';

import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'dart:async';
import 'dart:convert';

class EventDetailPage extends StatefulWidget {
  final DailyEvent event;
  final String authToken;
  final Function() onUpdate;
  final Function(int) onDelete;
  final Function(String) onEdit;
  final VoidCallback onViewTimeline;
  final List<String> allEventTypes;
  final Function(String) onEventTypeChanged;
  final bool isJapanese;
  final String currency;

  const EventDetailPage({
    super.key,
    required this.event,
    required this.authToken,
    required this.onDelete,
    required this.onUpdate,
    required this.onEdit,
    required this.onViewTimeline,
    required this.allEventTypes,
    required this.onEventTypeChanged,
    this.isJapanese = false,
    this.currency = 'USD',
  });

  @override
  State<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends State<EventDetailPage> {
  late String _eventType;
  late String _eventTitle;
  late String _eventDescription;
  late int? _jobId;
  late int _breakMinutes;
  late double _deductionAmount;
  late String _allowanceType;
  late double _allowanceAmount;
  late bool _isNotificationEnabled;
  late int _notificationMinutesBefore;
  late final TextEditingController _deductionController;
  late final TextEditingController _allowanceController;
  late final TextEditingController _shiftSalaryController;
  static const String _baseUrl = kBackendBaseUrl;

  AppThemePalette get _palette => AppThemePalette.of(context);
  Color get _appleRed => _palette.accent;
  Color get _appleGroupedBg => _palette.groupedBackground;
  Color get _appleHairline => _palette.hairline;
  Color get _appleSecondaryLabel => _palette.secondaryText;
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

  Map<String, String> _headers({bool json = false}) {
    final headers = <String, String>{
      'Authorization': 'Bearer ${widget.authToken}',
      'Accept-Language': widget.isJapanese ? 'ja' : 'en',
    };
    if (json) {
      headers['Content-Type'] = 'application/json';
    }
    return headers;
  }

  Color _getEventColor(String type) {
    switch (type) {
      case 'Task':
        return Colors.blueAccent;
      case 'Job':
        return Colors.greenAccent;
      case 'Class':
        return Colors.orangeAccent;
      case 'Birthday':
        return Colors.pinkAccent;
      case 'Personal':
        return Colors.purpleAccent;
      default:
        return Colors.grey;
    }
  }

  String _eventTypeLabel(String type) {
    if (!widget.isJapanese) return type;
    switch (type) {
      case 'Task':
        return 'タスク';
      case 'Job':
        return '仕事';
      case 'Class':
        return '授業';
      case 'Birthday':
        return '誕生日';
      case 'Personal':
        return '個人';
      case 'Holiday':
        return '祝日';
      default:
        return type;
    }
  }

  String get _displayEventType {
    if (_eventType.trim().isNotEmpty) return _eventType;
    if (widget.allEventTypes.isNotEmpty) return widget.allEventTypes.first;
    return widget.isJapanese ? '不明' : 'Unknown';
  }

  @override
  void initState() {
    super.initState();
    _eventType = widget.event.eventType;
    _eventTitle = widget.event.title;
    _eventDescription = widget.event.description;
    _jobId = widget.event.jobId;
    _breakMinutes = widget.event.breakMinutes;
    _deductionAmount = widget.event.deductionAmount;
    _allowanceType = widget.event.allowanceType;
    _allowanceAmount = widget.event.allowanceAmount;
    _deductionController = TextEditingController(
      text: _formatPayrollAmount(_deductionAmount),
    );
    _allowanceController = TextEditingController(
      text: _formatPayrollAmount(_allowanceAmount),
    );
    _shiftSalaryController = TextEditingController(
      text: widget.event.shiftSalary == null
          ? ''
          : _formatPayrollAmount(widget.event.shiftSalary!),
    );
    _isNotificationEnabled = widget.event.isNotificationEnabled;
    _notificationMinutesBefore = widget.event.notificationMinutesBefore;
  }

  @override
  void dispose() {
    _deductionController.dispose();
    _allowanceController.dispose();
    _shiftSalaryController.dispose();
    super.dispose();
  }

  String _formatPayrollAmount(double amount) =>
      amount.toStringAsFixed(widget.currency == 'JPY' ? 0 : 2);

  String _repeatSummary() {
    final event = widget.event;
    final isJa = widget.isJapanese;
    final frequency = event.customRepeatFrequency?.toUpperCase() ?? 'WEEKLY';
    final interval = event.customRepeatInterval ?? 1;
    final start = event.displayStartTime ?? event.displayEndTime;

    String summary;
    if (event.repeatType == 'CUSTOM') {
      switch (frequency) {
        case 'YEARLY':
          final months =
              (event.customRepeatMonths ?? '')
                  .split(',')
                  .map((value) => int.tryParse(value.trim()))
                  .whereType<int>()
                  .where((month) => month >= 1 && month <= 12)
                  .toList()
                ..sort();
          final monthNames = isJa
              ? _monthLabelsJa
              : const [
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
          final selectedMonths = months
              .map((month) => monthNames[month - 1])
              .join(isJa ? '、' : ', ');
          summary = isJa
              ? '$interval年ごと、$selectedMonthsの${start.day}日'
              : 'Every $interval ${interval == 1 ? 'year' : 'years'} on $selectedMonths, day ${start.day}';
          break;
        case 'MONTHLY':
          final monthDays =
              (event.customRepeatMonthDays ?? '')
                  .split(',')
                  .map((value) => int.tryParse(value.trim()))
                  .whereType<int>()
                  .where((day) => day >= 1 && day <= 31)
                  .toList()
                ..sort();
          if (event.customRepeatWeekOfMonth != null &&
              event.customRepeatWeekday != null) {
            final week = event.customRepeatWeekOfMonth!;
            final weekdayIndex = _repeatDayTokens.indexOf(
              event.customRepeatWeekday!.toUpperCase(),
            );
            final weekday = weekdayIndex < 0
                ? ''
                : (isJa
                      ? _repeatDayLabelsJa[weekdayIndex]
                      : _repeatDayLabelsEn[weekdayIndex]);
            summary = isJa
                ? '$intervalか月ごと、第$week週$weekday'
                : 'Every $interval ${interval == 1 ? 'month' : 'months'} on the ${_ordinal(week)} $weekday';
          } else {
            final days = monthDays.join(isJa ? '日、' : ', ');
            summary = isJa
                ? '$intervalか月ごと、$days日'
                : 'Every $interval ${interval == 1 ? 'month' : 'months'} on day $days';
          }
          break;
        case 'WEEKLY':
          final weekdayIndices =
              (event.repeatDays ?? '')
                  .split(',')
                  .map(
                    (day) => _repeatDayTokens.indexOf(day.trim().toUpperCase()),
                  )
                  .where((index) => index >= 0)
                  .toSet()
                  .toList()
                ..sort();
          final weekdays = weekdayIndices
              .map(
                (index) => isJa
                    ? _repeatDayLabelsJa[index]
                    : _repeatDayLabelsEn[index],
              )
              .join(isJa ? '、' : ', ');
          summary = isJa
              ? '$interval週間ごと、$weekdays'
              : 'Every $interval ${interval == 1 ? 'week' : 'weeks'} on $weekdays';
          break;
        case 'DAILY':
          summary = isJa
              ? '$interval日ごと'
              : 'Every $interval ${interval == 1 ? 'day' : 'days'}';
          break;
        default:
          summary = isJa ? '曜日指定' : 'Custom weekly';
      }
    } else {
      summary = switch (event.repeatType) {
        'Daily' => isJa ? '毎日' : 'Every day',
        'Weekly' => isJa ? '毎週' : 'Every week',
        'Biweekly' => isJa ? '2週間ごと' : 'Every 2 weeks',
        'Monthly' => isJa ? '毎月' : 'Every month',
        'Yearly' => isJa ? '毎年' : 'Every year',
        _ => event.repeatType ?? (isJa ? '繰り返し' : 'Repeats'),
      };
    }

    final repeatEndOn = event.repeatEndOn;
    if ((event.endOn ?? (repeatEndOn != null)) && repeatEndOn != null) {
      final localEnd = DailyEvent.convertUtcToTimezone(
        repeatEndOn,
        event.startTimezone,
      );
      final date = DateFormat.yMMMd(isJa ? 'ja' : 'en').format(localEnd);
      summary = isJa ? '$summary（$dateまで）' : '$summary · Until $date';
    }
    return summary;
  }

  String _ordinal(int number) {
    if (widget.isJapanese) return '$number';
    if (number % 100 >= 11 && number % 100 <= 13) return '${number}th';
    return switch (number % 10) {
      1 => '${number}st',
      2 => '${number}nd',
      3 => '${number}rd',
      _ => '${number}th',
    };
  }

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

  Future<void> _deleteSingleEvent() async {
    try {
      final response = await http.delete(
        Uri.parse('$_baseUrl/api/events/${widget.event.id}'),
        headers: _headers(),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        widget.onDelete(widget.event.id!);
        if (mounted) Navigator.pop(context);
      } else {
        debugPrint("Failed to delete event: ${response.statusCode}");
      }
    } catch (e) {
      debugPrint("Connection Error: $e");
    }
  }

  Future<void> _deleteFutureEvents() async {
    try {
      final response = await http.delete(
        Uri.parse('$_baseUrl/api/events/future/${widget.event.id}'),
        headers: _headers(),
      );
      if (response.statusCode == 200 || response.statusCode == 204) {
        widget.onDelete(widget.event.id!);
        if (mounted) Navigator.pop(context);
      } else {
        debugPrint("Failed to delete future events: ${response.statusCode}");
      }
    } catch (e) {
      debugPrint("Connection Error: $e");
    }
  }

  void _onDeleteButtonPressed() {
    final bool isSeriesEvent =
        widget.event.isRepeating == true && widget.event.seriesId != null;
    if (isSeriesEvent) {
      showCupertinoModalPopup<void>(
        context: context,
        builder: (BuildContext sheetContext) => CupertinoActionSheet(
          title: Text(widget.isJapanese ? '予定を削除' : 'Delete Event'),
          message: Text(
            widget.isJapanese ? 'これは繰り返しの予定です。' : 'This is a repeating event.',
          ),
          actions: [
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheetContext);
                _deleteSingleEvent();
              },
              child: Text(
                widget.isJapanese ? 'この予定のみ削除' : 'Delete This Event Only',
              ),
            ),
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheetContext);
                _deleteFutureEvents();
              },
              child: Text(
                widget.isJapanese
                    ? 'これ以降の予定をすべて削除'
                    : 'Delete All Future Events',
              ),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(sheetContext),
            child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
          ),
        ),
      );
    } else {
      showCupertinoModalPopup<void>(
        context: context,
        builder: (BuildContext sheetContext) => CupertinoActionSheet(
          title: Text(widget.isJapanese ? '予定を削除' : 'Delete Event'),
          actions: [
            CupertinoActionSheetAction(
              isDestructiveAction: true,
              onPressed: () {
                Navigator.pop(sheetContext);
                _deleteSingleEvent();
              },
              child: Text(widget.isJapanese ? '予定を削除' : 'Delete Event'),
            ),
          ],
          cancelButton: CupertinoActionSheetAction(
            isDefaultAction: true,
            onPressed: () => Navigator.pop(sheetContext),
            child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
          ),
        ),
      );
    }
  }

  Future<bool> _updateEventOnServer() async {
    final shiftSalaryText = _shiftSalaryController.text.trim();
    final shiftSalary = shiftSalaryText.isEmpty
        ? null
        : double.tryParse(shiftSalaryText);
    if (_eventType == 'Job' &&
        !widget.event.isTodo &&
        _jobId == null &&
        shiftSalaryText.isNotEmpty &&
        (shiftSalary == null || !shiftSalary.isFinite || shiftSalary < 0)) {
      _showShiftPayrollMessage(
        widget.isJapanese
            ? 'シフト給与額は0以上の数値を入力してください'
            : 'Enter a valid non-negative shift salary.',
      );
      return false;
    }

    var succeeded = false;
    await showLoadingIfNeeded(() async {
      try {
        final title = sanitizeInputText(_eventTitle);
        final Map<String, dynamic> eventData = {
          'title': title.isEmpty
              ? (widget.isJapanese ? '新規予定' : 'New Event')
              : title,
          'description': sanitizeInputText(_eventDescription),
          'eventType': _eventType,
          'jobId': _eventType == 'Job' ? _jobId : null,
          'shiftSalary':
              _eventType == 'Job' && !widget.event.isTodo && _jobId == null
              ? shiftSalary
              : null,
          'breakMinutes': _eventType == 'Job' && !widget.event.isTodo
              ? _breakMinutes
              : 0,
          'deductionAmount': _eventType == 'Job' && !widget.event.isTodo
              ? _deductionAmount
              : 0,
          'allowanceType': _eventType == 'Job' && !widget.event.isTodo
              ? _allowanceType
              : 'NONE',
          'allowanceAmount': _eventType == 'Job' && !widget.event.isTodo
              ? _allowanceAmount
              : 0,
          'startTime': widget.event.isTodo
              ? null
              : widget.event.displayStartTime?.toIso8601String(),
          'endTime': widget.event.displayEndTime.toIso8601String(),
          'timezone': widget.event.timezone,
          'startTimezone': widget.event.startTimezone,
          'endTimezone': widget.event.endTimezone,
          'isAllDay': widget.event.isAllDay,
          'isRepeating': widget.event.isRepeating,
          'repeatType': widget.event.repeatType ?? 'None',
          'repeatDays': widget.event.repeatDays,
          'customRepeatFrequency': widget.event.customRepeatFrequency,
          'customRepeatInterval': widget.event.customRepeatInterval,
          'customRepeatMonths': widget.event.customRepeatMonths,
          'customRepeatMonthDays': widget.event.customRepeatMonthDays,
          'customRepeatWeekOfMonth': widget.event.customRepeatWeekOfMonth,
          'customRepeatWeekday': widget.event.customRepeatWeekday,
          'endOn': widget.event.endOn ?? (widget.event.repeatEndOn != null),
          'repeatEndOn': widget.event.repeatEndOn != null
              ? DailyEvent.convertUtcToTimezone(
                  widget.event.repeatEndOn!,
                  widget.event.startTimezone,
                ).toIso8601String()
              : null,
          'isTodo': widget.event.isTodo,
          'isComplete': widget.event.isComplete,
          'isNotificationEnabled': _isNotificationEnabled,
          'notificationMinutesBefore': _notificationMinutesBefore,
        };
        final response = await http.put(
          Uri.parse('$_baseUrl/api/events/${widget.event.id}'),
          headers: _headers(json: true),
          body: jsonEncode(eventData),
        );
        if (response.statusCode == 200 || response.statusCode == 204) {
          widget.onUpdate();
          succeeded = true;
        } else if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                widget.isJapanese
                    ? '予定の更新に失敗しました (${response.statusCode})'
                    : 'Failed to update event (${response.statusCode})',
              ),
            ),
          );
        }
      } catch (e) {
        debugPrint("Error updating event: $e");
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              behavior: SnackBarBehavior.floating,
              content: Text(
                widget.isJapanese
                    ? '通信エラーで予定を更新できませんでした'
                    : 'Could not update event due to a network error',
              ),
            ),
          );
        }
      }
    });
    return succeeded;
  }

  Future<void> _selectLinkedJob() async {
    try {
      final job = await showCalendarJobSelector(
        context: context,
        backendBaseUrl: _baseUrl,
        authToken: widget.authToken,
        currency: widget.currency,
        isJapanese: widget.isJapanese,
      );
      if (job == null || !mounted) return;

      final previousJobId = _jobId;
      final previousTitle = _eventTitle;
      final previousDescription = _eventDescription;
      setState(() {
        _jobId = job.id;
        _eventTitle = job.title;
        _eventDescription = job.place;
      });
      if (!await _updateEventOnServer() && mounted) {
        setState(() {
          _jobId = previousJobId;
          _eventTitle = previousTitle;
          _eventDescription = previousDescription;
        });
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            widget.isJapanese
                ? '勤務先を読み込めませんでした: $error'
                : 'Could not load jobs: $error',
          ),
        ),
      );
    }
  }

  Future<void> _selectBreakMinutes() async {
    final selected = await showCupertinoModalPopup<int>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(widget.isJapanese ? '休憩時間' : 'Break Time'),
        actions: [
          for (final minutes in [0, 15, 30, 45, 60, 90])
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext, minutes),
              child: Text(widget.isJapanese ? '$minutes分' : '$minutes min'),
            ),
          CupertinoActionSheetAction(
            onPressed: () => Navigator.pop(sheetContext, -1),
            child: Text(widget.isJapanese ? 'カスタム...' : 'Custom...'),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    var minutes = selected;
    if (selected == -1) {
      final controller = TextEditingController(text: _breakMinutes.toString());
      final entered = await showCupertinoDialog<String>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(widget.isJapanese ? '休憩時間を入力' : 'Custom Break Time'),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: CupertinoTextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              placeholder: widget.isJapanese ? '分' : 'Minutes',
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
            ),
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(dialogContext, controller.text),
              child: Text(widget.isJapanese ? '完了' : 'Done'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (entered == null || !mounted) return;
      final parsed = int.tryParse(entered.trim());
      if (parsed == null || parsed < 0 || parsed > 1440) {
        _showShiftPayrollMessage(
          widget.isJapanese
              ? '0〜1440分の休憩時間を入力してください'
              : 'Enter a break between 0 and 1440 minutes.',
        );
        return;
      }
      minutes = parsed;
    }
    await _persistShiftPayrollDetails(breakMinutes: minutes);
  }

  Future<void> _selectAllowanceType() async {
    final selected = await showCupertinoModalPopup<String>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(widget.isJapanese ? '手当種類' : 'Allowance Type'),
        actions: [
          for (final type in ['NONE', 'MEAL', 'BONUS', 'OTHER'])
            CupertinoActionSheetAction(
              onPressed: () => Navigator.pop(sheetContext, type),
              child: Text(_allowanceTypeLabel(type)),
            ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.pop(sheetContext),
          child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
        ),
      ),
    );
    if (selected == null || !mounted) return;
    await _persistShiftPayrollDetails(allowanceType: selected);
  }

  String _allowanceTypeLabel(String type) => switch (type) {
    'MEAL' => widget.isJapanese ? '賄い' : 'Meal',
    'BONUS' => widget.isJapanese ? 'ボーナス' : 'Bonus',
    'OTHER' => widget.isJapanese ? 'その他' : 'Other',
    _ => widget.isJapanese ? 'なし' : 'None',
  };

  Future<void> _persistShiftPayrollDetails({
    int? breakMinutes,
    String? allowanceType,
  }) async {
    final deduction = double.tryParse(_deductionController.text.trim());
    final allowance = double.tryParse(_allowanceController.text.trim());
    final shiftSalaryText = _shiftSalaryController.text.trim();
    final shiftSalary = shiftSalaryText.isEmpty
        ? null
        : double.tryParse(shiftSalaryText);
    if (deduction == null ||
        allowance == null ||
        !deduction.isFinite ||
        !allowance.isFinite ||
        deduction < 0 ||
        allowance < 0 ||
        (_jobId == null &&
            shiftSalaryText.isNotEmpty &&
            (shiftSalary == null ||
                !shiftSalary.isFinite ||
                shiftSalary < 0))) {
      _showShiftPayrollMessage(
        widget.isJapanese
            ? '給与額、控除額、手当金額は0以上の数値を入力してください'
            : 'Enter valid non-negative salary, deduction, and allowance amounts.',
      );
      return;
    }

    final previousBreakMinutes = _breakMinutes;
    final previousDeductionAmount = _deductionAmount;
    final previousAllowanceType = _allowanceType;
    final previousAllowanceAmount = _allowanceAmount;
    final previousShiftSalary = _shiftSalaryController.text;
    final nextAllowanceType = allowanceType ?? _allowanceType;
    final nextAllowanceAmount = nextAllowanceType == 'NONE' ? 0.0 : allowance;
    setState(() {
      _breakMinutes = breakMinutes ?? _breakMinutes;
      _deductionAmount = deduction;
      _allowanceType = nextAllowanceType;
      _allowanceAmount = nextAllowanceAmount;
      _shiftSalaryController.text = shiftSalary == null
          ? ''
          : _formatPayrollAmount(shiftSalary);
      _deductionController.text = _formatPayrollAmount(_deductionAmount);
      _allowanceController.text = _formatPayrollAmount(_allowanceAmount);
    });
    if (!await _updateEventOnServer() && mounted) {
      setState(() {
        _breakMinutes = previousBreakMinutes;
        _deductionAmount = previousDeductionAmount;
        _allowanceType = previousAllowanceType;
        _allowanceAmount = previousAllowanceAmount;
        _shiftSalaryController.text = previousShiftSalary;
        _deductionController.text = _formatPayrollAmount(
          previousDeductionAmount,
        );
        _allowanceController.text = _formatPayrollAmount(
          previousAllowanceAmount,
        );
      });
    }
  }

  void _showShiftPayrollMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Widget _buildTimelinePreviewCard() {
    // Determine the start/end DateTimes (display time already applied).
    final end = widget.event.displayEndTime;
    final start = widget.event.displayStartTime ?? end;
    final isJa = widget.isJapanese;
    final eventColor = _getEventColor(_eventType);
    final isAllDay = widget.event.isAllDay;

    // ---------------------------------------------------------------------
    // Compute the visible hour window (±1 hour) clamped to [0, 24].
    // For all‑day events we simply show the full 24‑hour range.
    // ---------------------------------------------------------------------
    // ---------------------------------------------------------------------
    // Visible hour window: [eventStart - 1h, eventEnd + 1h] expressed in
    // whole hours and clamped to the start day's [00:00, 24:00]. Overnight
    // events are clipped at midnight; zero-duration timed events use the
    // single hour containing their start.
    // ---------------------------------------------------------------------
    final dayStart = DateTime(start.year, start.month, start.day);
    final startMinutes = start.difference(dayStart).inMinutes;
    final endMinutes = end.difference(dayStart).inMinutes.clamp(0, 1440).toInt();
    final bool hasRange = !isAllDay && endMinutes > startMinutes;
    final int windowStartHour;
    final int windowEndHour;
    if (hasRange) {
      windowStartHour = (startMinutes - 60).clamp(0, 1380).toInt() ~/ 60;
      windowEndHour = (endMinutes + 60).clamp(0, 1440) ~/ 60;
    } else if (!isAllDay) {
      windowStartHour = (startMinutes ~/ 60).clamp(0, 23).toInt();
      windowEndHour = windowStartHour + 1;
    } else {
      windowStartHour = 0;
      windowEndHour = 24;
    }

    const double hourHeight = 44.0;
    final double totalHeight = (windowEndHour - windowStartHour) * hourHeight;

    // Event block metrics (timed events only), clamped to the window.
    final double eventTop = isAllDay
        ? 0
        : ((startMinutes - windowStartHour * 60) / 60) * hourHeight;
    double eventHeight = 0;
    if (!isAllDay) {
      // Height of the event block inside the window, clamped so it never
      // overflows. Zero-duration timed events (and events ending exactly
      // at local midnight, where the visible end clamps to 24:00) render
      // a small fixed-height block at their start position.
      final double maxBlockHeight =
          (totalHeight - eventTop).clamp(0.0, totalHeight).toDouble();
      final int durationMinutes = endMinutes - startMinutes;
      final double rawHeight = durationMinutes / 60 * hourHeight;
      eventHeight = durationMinutes > 0
          ? rawHeight.clamp(0.0, maxBlockHeight).toDouble()
          : 24.0.clamp(0.0, maxBlockHeight).toDouble();
    }

    // Current time indicator: red line/dot for events on today's date,
    // shown only while "now" is inside the visible window.
    final now = DateTime.now();
    final bool isToday = !isAllDay &&
        start.year == now.year &&
        start.month == now.month &&
        start.day == now.day;
    double? currentIndicatorOffset;
    if (isToday) {
      final nowMinutes = now
              .difference(DateTime(now.year, now.month, now.day))
              .inMinutes
          .toDouble();
      if (nowMinutes >= windowStartHour * 60 &&
          nowMinutes <= windowEndHour * 60) {
        currentIndicatorOffset =
            (nowMinutes - windowStartHour * 60) / 60 * hourHeight;
      }
    }

    // ---------------------------------------------------------------------
    // Build the timeline preview UI.
    // ---------------------------------------------------------------------
    return GestureDetector(
      key: const ValueKey('event-detail-view-timeline'),
      onTap: widget.onViewTimeline,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: _palette.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _appleHairline, width: 0.5),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Icon(CupertinoIcons.clock, size: 16, color: _appleRed),
                    const SizedBox(width: 6),
                    Text(
                      isJa ? 'タイムラインプレビュー' : 'Timeline Preview',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: _appleSecondaryLabel,
                      ),
                    ),
                  ],
                ),
                Icon(CupertinoIcons.chevron_right, size: 14, color: _appleSecondaryLabel),
              ],
            ),
            const SizedBox(height: 12),
            // Timeline container
            Container(
              height: totalHeight,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Stack(
                children: [
                  // Hourly grid lines and labels. The first slot's line is
                  // omitted: its label row would start above the fixed-height
                  // container and overflow. Hairlines use the theme divider.
                  for (int h = windowStartHour + 1; h < windowEndHour; h++)
                    Positioned(
                      top: (h - windowStartHour) * hourHeight,
                      left: 0,
                      right: 0,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 40,
                            child: Text(
                              '${h.toString().padLeft(2, '0')}:00',
                              style: TextStyle(fontSize: 12, color: _appleSecondaryLabel),
                            ),
                          ),
                          const Expanded(
                            child: Divider(height: 1, thickness: 0.5),
                          ),
                        ],
                      ),
                    ),
                  // All-day events: tinted band spanning the visible day.
                  if (isAllDay)
                    Positioned(
                      top: 8,
                      bottom: 8,
                      left: 0,
                      right: 0,
                      child: Container(
                        decoration: BoxDecoration(
                          color: eventColor.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: eventColor.withValues(alpha: 0.9)),
                        ),
                        alignment: Alignment.center,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              CupertinoIcons.sun_max,
                              size: 14,
                              color: eventColor.withValues(alpha: 0.9),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              isJa ? '終日イベント' : 'All-day event',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: _palette.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Event block
                  if (!isAllDay)
                    Positioned(
                      top: eventTop,
                      left: 48,
                      right: 0,
                      height: eventHeight,
                      child: Container(
                        transform: Matrix4.translationValues(0, -5, 0),
                        decoration: BoxDecoration(
                          color: eventColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: eventColor, width: 1),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                        child: Row(
                          children: [
                            Container(
                              width: 4,
                              color: eventColor,
                            ),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                _eventTitle,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: _palette.text),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '${DateFormat('HH:mm').format(start)} – ${DateFormat('HH:mm').format(end)}',
                              style: TextStyle(fontSize: 11, color: _appleSecondaryLabel),
                            ),
                          ],
                        ),
                      ),
                    ),
                  // Current time indicator
                  if (!isAllDay && currentIndicatorOffset != null)
                    Positioned(
                      top: currentIndicatorOffset,
                      left: 0,
                      right: 0,
                      child: Row(
                        children: [
                          const SizedBox(width: 40),
                          Expanded(
                            child: Container(
                              height: 1,
                              color: Colors.red,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.red),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            // Optional caption (kept from original for accessibility)
            Row(
              children: [
                Text(
                  isJa ? '(±1時間枠)' : '(±1h window)',
                  style: TextStyle(fontSize: 11, color: _appleSecondaryLabel, fontStyle: FontStyle.italic),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }


  Widget _buildShiftPayrollCard() {
    Widget amountField(String label, TextEditingController controller) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(fontSize: 13)),
            const SizedBox(height: 7),
            Row(
              children: [
                Text(
                  widget.currency == 'JPY' ? '¥' : '\$',
                  style: TextStyle(color: _appleSecondaryLabel),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: CupertinoTextField(
                    controller: controller,
                    textAlign: TextAlign.right,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    placeholder: '0',
                    decoration: const BoxDecoration(),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: _palette.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                widget.isJapanese ? 'シフト給与設定' : 'Shift Payroll',
                style: TextStyle(
                  fontSize: 12,
                  color: _appleSecondaryLabel,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          if (_jobId == null) ...[
            amountField(
              widget.isJapanese ? 'このシフトの給与額' : 'Shift Salary',
              _shiftSalaryController,
            ),
            Divider(height: 1, indent: 16, color: _appleHairline),
          ],
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            onPressed: _selectBreakMinutes,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.isJapanese ? '休憩時間' : 'Break Time',
                  style: TextStyle(color: _palette.text, fontSize: 15),
                ),
                Text(
                  widget.isJapanese ? '$_breakMinutes分' : '$_breakMinutes min',
                  style: TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, indent: 16, color: _appleHairline),
          amountField(
            widget.isJapanese ? '天引き' : 'Deduction',
            _deductionController,
          ),
          Divider(height: 1, indent: 16, color: _appleHairline),
          CupertinoButton(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            onPressed: _selectAllowanceType,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  widget.isJapanese ? '手当設定' : 'Allowance Type',
                  style: TextStyle(color: _palette.text, fontSize: 15),
                ),
                Text(
                  _allowanceTypeLabel(_allowanceType),
                  style: TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
          Divider(height: 1, indent: 16, color: _appleHairline),
          amountField(
            widget.isJapanese ? '手当金額' : 'Allowance Amount',
            _allowanceController,
          ),
          CupertinoButton(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
            onPressed: _persistShiftPayrollDetails,
            child: Text(
              widget.isJapanese ? 'シフト給与を保存' : 'Save Shift Payroll',
              style: TextStyle(
                color: _appleRed,
                fontSize: 15,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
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

  Future<void> _saveOnExit() async {
    widget.onUpdate();
  }

  List<String> _buildAppleTimeLines() {
    final end = widget.event.displayEndTime;
    final String dateFmt = widget.isJapanese
        ? 'yyyy年M月d日 (E)'
        : 'EEEE, MMM d, yyyy';
    if (widget.event.isTodo) {
      final String dueText = widget.event.isAllDay
          ? (widget.isJapanese
                ? '期限: ${DateFormat(dateFmt).format(end)} (終日)'
                : 'Due: ${DateFormat(dateFmt).format(end)} (All-day)')
          : (widget.isJapanese
                ? '期限: ${DateFormat(dateFmt).format(end)} ${DateFormat('HH:mm').format(end)} (${widget.event.timezone.split('/').last})'
                : 'Due: ${DateFormat(dateFmt).format(end)} at ${DateFormat('HH:mm').format(end)} (${widget.event.timezone.split('/').last})');
      return [dueText];
    }

    final start = widget.event.displayStartTime ?? end;
    final bool isSameDay =
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;

    if (widget.event.isAllDay && isSameDay) {
      return [
        DateFormat(dateFmt).format(start),
        widget.isJapanese ? '終日' : 'All-day',
      ];
    } else if (widget.event.isAllDay) {
      return [
        '${DateFormat(dateFmt).format(start)} – ${DateFormat(dateFmt).format(end)}',
        widget.isJapanese ? '終日' : 'All-day',
      ];
    } else if (isSameDay) {
      return [
        DateFormat(dateFmt).format(start),
        '${DateFormat('HH:mm').format(start)} (${widget.event.startTimezone.split('/').last}) – ${DateFormat('HH:mm').format(end)} (${widget.event.endTimezone.split('/').last})',
      ];
    } else {
      return [
        '${widget.isJapanese ? '開始' : 'Starts'}: ${DateFormat(dateFmt).format(start)} ${DateFormat('HH:mm').format(start)} (${widget.event.startTimezone.split('/').last})',
        '${widget.isJapanese ? '終了' : 'Ends'}: ${DateFormat(dateFmt).format(end)} ${DateFormat('HH:mm').format(end)} (${widget.event.endTimezone.split('/').last})',
      ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final Color eventColor = _getEventColor(_eventType);
    final List<String> timeLines = _buildAppleTimeLines();
    final bool hasRepeat =
        widget.event.isRepeating && widget.event.repeatType != 'None';

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (didPop) {
          _saveOnExit();
        }
      },
      child: Scaffold(
        backgroundColor: _appleGroupedBg,
        body: Column(
          children: [
            // Apple Calendar Navigation Header
            Container(
              key: const ValueKey('event-detail-header'),
              decoration: BoxDecoration(
                color: _palette.surface,
                border: Border(
                  bottom: BorderSide(color: _appleHairline, width: 0.5),
                ),
              ),
              child: SafeArea(
                minimum: const EdgeInsets.only(top: 8),
                bottom: false,
                child: SizedBox(
                  height: 52,
                  child: Row(
                    children: [
                      SizedBox(
                        width: 112,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            onPressed: () => Navigator.pop(context),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  CupertinoIcons.chevron_left,
                                  size: 20,
                                  color: _appleRed,
                                ),
                                const SizedBox(width: 2),
                                Flexible(
                                  child: Text(
                                    widget.isJapanese
                                        ? 'カレンダー'
                                        : 'Calendar',
                                    maxLines: 1,
                                    softWrap: false,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: _appleRed,
                                      fontSize: 16,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Text(
                            key: const ValueKey('event-detail-header-title'),
                            widget.isJapanese ? '予定の詳細' : 'Event Details',
                            maxLines: 1,
                            softWrap: false,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w600,
                              color: _palette.text,
                            ),
                          ),
                        ),
                      ),
                      SizedBox(
                        width: 112,
                        child: Align(
                          alignment: Alignment.centerRight,
                          child: CupertinoButton(
                            padding: const EdgeInsets.symmetric(horizontal: 14),
                            onPressed: () => widget.onEdit(_eventType),
                            child: Text(
                              widget.isJapanese ? '編集' : 'Edit',
                              style: TextStyle(
                                color: _appleRed,
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),

            // Grouped Content Cards
            Expanded(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 18, 16, 40),
                    children: [
                      // Card 1: Title & Date/Time Summary
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: _palette.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 4,
                                  height: 24,
                                  margin: const EdgeInsets.only(
                                    top: 2,
                                    right: 10,
                                  ),
                                  decoration: BoxDecoration(
                                    color: eventColor,
                                    borderRadius: BorderRadius.circular(2),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    _eventTitle,
                                    style: TextStyle(
                                      fontSize: 21,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.4,
                                      color: _palette.text,
                                    ),
                                  ),
                                ),
                              ],



                            ),
                            const SizedBox(height: 12),
                            for (int i = 0; i < timeLines.length; i++) ...[
                              Text(
                                timeLines[i],
                                style: TextStyle(
                                  fontSize: 15,
                                  color: i == 0
                                      ? _palette.secondaryText
                                      : _appleSecondaryLabel,
                                ),
                              ),
                              if (i < timeLines.length - 1)
                                const SizedBox(height: 3),
                            ],
                            if (hasRepeat) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.repeat,
                                    size: 14,
                                    color: _appleRed,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      widget.isJapanese
                                          ? '繰り返し: ${_repeatSummary()}'
                                          : 'Repeats ${_repeatSummary()}',
                                      softWrap: true,
                                      style: TextStyle(
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                        color: _appleRed,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (_isNotificationEnabled) ...[
                              const SizedBox(height: 6),
                              Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.bell_fill,
                                    size: 14,
                                    color: _appleRed,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    _notificationMinutesBefore == 0
                                        ? (widget.isJapanese
                                              ? '予定の時刻に通知'
                                              : 'Alert at time of event')
                                        : (widget.isJapanese
                                              ? '$_notificationMinutesBefore分前に通知'
                                              : 'Alert $_notificationMinutesBefore min before'),
                                    style: TextStyle(
                                      fontSize: 14,
                                      fontWeight: FontWeight.w500,
                                      color: _appleRed,
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      _buildTimelinePreviewCard(),
                      const SizedBox(height: 16),

                      // Card 2: Calendar / Event Type Picker
                      Container(
                        decoration: BoxDecoration(
                          color: _palette.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () async {
                            final currentType = _displayEventType;
                            final selected =
                                await showCupertinoModalPopup<String>(
                                  context: context,
                                  builder: (ctx) => CupertinoActionSheet(
                                    title: Text(
                                      widget.isJapanese
                                          ? 'カレンダーを選択'
                                          : 'Select Calendar',
                                    ),
                                    actions: widget.allEventTypes.map((
                                      String type,
                                    ) {
                                      return CupertinoActionSheetAction(
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(type),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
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
                                            Text(_eventTypeLabel(type)),
                                            if (currentType == type) ...[
                                              const SizedBox(width: 8),
                                              Icon(
                                                CupertinoIcons.checkmark,
                                                size: 17,
                                                color: _appleRed,
                                              ),
                                            ],
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                    cancelButton: CupertinoActionSheetAction(
                                      isDefaultAction: true,
                                      onPressed: () =>
                                          Navigator.of(ctx).pop(null),
                                      child: Text(
                                        widget.isJapanese ? 'キャンセル' : 'Cancel',
                                      ),
                                    ),
                                  ),
                                );
                            if (selected != null &&
                                (selected != _eventType || selected == 'Job')) {
                              if (!context.mounted) return;
                              final previousType = _eventType;
                              final previousJobId = _jobId;
                              final previousTitle = _eventTitle;
                              final previousDescription = _eventDescription;
                              final previousBreakMinutes = _breakMinutes;
                              final previousDeductionAmount = _deductionAmount;
                              final previousAllowanceType = _allowanceType;
                              final previousAllowanceAmount = _allowanceAmount;
                              final previousShiftSalary =
                                  _shiftSalaryController.text;
                              PayrollJob? selectedJob;
                              if (selected == 'Job') {
                                try {
                                  selectedJob = await showCalendarJobSelector(
                                    context: context,
                                    backendBaseUrl: _baseUrl,
                                    authToken: widget.authToken,
                                    currency: widget.currency,
                                    isJapanese: widget.isJapanese,
                                  );
                                } catch (error) {
                                  if (context.mounted) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        behavior: SnackBarBehavior.floating,
                                        content: Text(
                                          widget.isJapanese
                                              ? '勤務先を読み込めませんでした: $error'
                                              : 'Could not load jobs: $error',
                                        ),
                                      ),
                                    );
                                  }
                                  return;
                                }
                                if (selectedJob == null || !context.mounted) {
                                  return;
                                }
                              }
                              setState(() {
                                _eventType = selected;
                                if (selected == 'Job') {
                                  _jobId = selectedJob!.id;
                                  _eventTitle = selectedJob.title;
                                  _eventDescription = selectedJob.place;
                                } else {
                                  _jobId = null;
                                  _breakMinutes = 0;
                                  _deductionAmount = 0;
                                  _allowanceType = 'NONE';
                                  _allowanceAmount = 0;
                                  _shiftSalaryController.clear();
                                  _deductionController.text = '0';
                                  _allowanceController.text = '0';
                                }
                              });
                              if (await _updateEventOnServer()) {
                                widget.onEventTypeChanged(selected);
                              } else if (mounted) {
                                setState(() {
                                  _eventType = previousType;
                                  _jobId = previousJobId;
                                  _eventTitle = previousTitle;
                                  _eventDescription = previousDescription;
                                  _breakMinutes = previousBreakMinutes;
                                  _deductionAmount = previousDeductionAmount;
                                  _allowanceType = previousAllowanceType;
                                  _allowanceAmount = previousAllowanceAmount;
                                  _shiftSalaryController.text =
                                      previousShiftSalary;
                                  _deductionController.text =
                                      _formatPayrollAmount(
                                        previousDeductionAmount,
                                      );
                                  _allowanceController.text =
                                      _formatPayrollAmount(
                                        previousAllowanceAmount,
                                      );
                                });
                              }
                            }
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 13,
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  widget.isJapanese ? 'カレンダー' : 'Calendar',
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: _palette.text,
                                  ),
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 10,
                                      height: 10,
                                      decoration: BoxDecoration(
                                        color: _getEventColor(_eventType),
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      _eventTypeLabel(_displayEventType),
                                      style: TextStyle(
                                        fontSize: 15,
                                        color: _appleSecondaryLabel,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Icon(
                                      CupertinoIcons.chevron_up_chevron_down,
                                      size: 16,
                                      color: _appleSecondaryLabel,
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      if (_eventType == 'Job') ...[
                        const SizedBox(height: 8),
                        Container(
                          decoration: BoxDecoration(
                            color: _palette.surface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: _selectLinkedJob,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 13,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    CupertinoIcons.briefcase_fill,
                                    size: 18,
                                    color: _appleRed,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _jobId == null
                                          ? (widget.isJapanese
                                                ? '勤務先を選択'
                                                : 'Select Job')
                                          : (_eventDescription.isEmpty
                                                ? _eventTitle
                                                : '$_eventTitle • $_eventDescription'),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 15),
                                    ),
                                  ),
                                  Icon(
                                    CupertinoIcons.chevron_up_chevron_down,
                                    size: 16,
                                    color: _appleSecondaryLabel,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                      if (_eventType == 'Job' && !widget.event.isTodo) ...[
                        const SizedBox(height: 8),
                        _buildShiftPayrollCard(),
                      ],

                      const SizedBox(height: 16),
                      Container(
                        decoration: BoxDecoration(
                          color: _palette.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      widget.isJapanese ? '通知' : 'Notification',
                                      style: TextStyle(fontSize: 15),
                                    ),
                                  ),
                                  CupertinoSwitch(
                                    value: _isNotificationEnabled,
                                    activeTrackColor: _appleRed,
                                    onChanged: (enabled) async {
                                      final previous = _isNotificationEnabled;
                                      setState(
                                        () => _isNotificationEnabled = enabled,
                                      );
                                      if (enabled) {
                                        await requestBrowserNotificationPermission();
                                      }
                                      if (!await _updateEventOnServer() &&
                                          mounted) {
                                        setState(
                                          () =>
                                              _isNotificationEnabled = previous,
                                        );
                                      }
                                    },
                                  ),
                                ],
                              ),
                            ),
                            if (_isNotificationEnabled) ...[
                              Divider(
                                height: 1,
                                indent: 16,
                                color: _appleHairline,
                              ),
                              CupertinoButton(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                onPressed: () async {
                                  final previous = _notificationMinutesBefore;
                                  final selected = await showCupertinoModalPopup<int>(
                                    context: context,
                                    builder: (ctx) => CupertinoActionSheet(
                                      title: Text(
                                        widget.isJapanese ? '通知タイミング' : 'Alert',
                                      ),
                                      actions: [0, 5, 10, 15, 30, 60, 1440].map((
                                        minutes,
                                      ) {
                                        final label = minutes == 0
                                            ? (widget.isJapanese
                                                  ? '予定の時刻'
                                                  : 'At time of event')
                                            : minutes < 60
                                            ? (widget.isJapanese
                                                  ? '$minutes分前'
                                                  : '$minutes min before')
                                            : minutes == 60
                                            ? (widget.isJapanese
                                                  ? '1時間前'
                                                  : '1 hour before')
                                            : (widget.isJapanese
                                                  ? '1日前'
                                                  : '1 day before');
                                        return CupertinoActionSheetAction(
                                          onPressed: () =>
                                              Navigator.of(ctx).pop(minutes),
                                          child: Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.center,
                                            children: [
                                              Text(label),
                                              if (minutes ==
                                                  _notificationMinutesBefore) ...[
                                                const SizedBox(width: 8),
                                                Icon(
                                                  CupertinoIcons.checkmark,
                                                  color: _appleRed,
                                                  size: 17,
                                                ),
                                              ],
                                            ],
                                          ),
                                        );
                                      }).toList(),
                                      cancelButton: CupertinoActionSheetAction(
                                        isDefaultAction: true,
                                        onPressed: () =>
                                            Navigator.of(ctx).pop(null),
                                        child: Text(
                                          widget.isJapanese
                                              ? 'キャンセル'
                                              : 'Cancel',
                                        ),
                                      ),
                                    ),
                                  );
                                  if (selected == null || !mounted) return;
                                  setState(
                                    () => _notificationMinutesBefore = selected,
                                  );
                                  if (!await _updateEventOnServer() &&
                                      mounted) {
                                    setState(
                                      () =>
                                          _notificationMinutesBefore = previous,
                                    );
                                  }
                                },
                                child: Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      widget.isJapanese ? '通知タイミング' : 'Alert',
                                      style: TextStyle(
                                        color: _palette.text,
                                        fontSize: 15,
                                      ),
                                    ),
                                    Row(
                                      children: [
                                        Text(
                                          _notificationMinutesBefore == 0
                                              ? (widget.isJapanese
                                                    ? '予定の時刻'
                                                    : 'At time of event')
                                              : _notificationMinutesBefore < 60
                                              ? (widget.isJapanese
                                                    ? '$_notificationMinutesBefore分前'
                                                    : '$_notificationMinutesBefore min before')
                                              : _notificationMinutesBefore == 60
                                              ? (widget.isJapanese
                                                    ? '1時間前'
                                                    : '1 hour before')
                                              : (widget.isJapanese
                                                    ? '1日前'
                                                    : '1 day before'),
                                          style: TextStyle(
                                            color: _appleSecondaryLabel,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                        Icon(
                                          CupertinoIcons
                                              .chevron_up_chevron_down,
                                          color: _appleSecondaryLabel,
                                          size: 16,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),

                      // Card 3: Notes / Memo
                      if (_eventDescription.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: _palette.surface,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                widget.isJapanese ? 'メモ' : 'Notes',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: _appleSecondaryLabel,
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                _eventDescription,
                                style: TextStyle(
                                  fontSize: 15,
                                  color: _palette.secondaryText,
                                  height: 1.4,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      const SizedBox(height: 24),

                      // Card 4: Apple Calendar Full-Width Red Delete Row
                      Container(
                        decoration: BoxDecoration(
                          color: _palette.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: _onDeleteButtonPressed,
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            child: Center(
                              child: Text(
                                widget.isJapanese ? '予定を削除' : 'Delete Event',
                                style: TextStyle(
                                  color: _appleRed,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
