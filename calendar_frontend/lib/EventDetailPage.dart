import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import 'package:calendar_frontend/event_model.dart';
import 'package:calendar_frontend/calendar_job_selector.dart';
import 'package:calendar_frontend/main.dart';
import 'package:calendar_frontend/notification_service.dart';
import 'package:calendar_frontend/payroll_models.dart';
import 'package:calendar_frontend/app_theme.dart';
import 'package:calendar_frontend/input_limits.dart';
import 'package:calendar_frontend/trial_mode_service.dart';
import 'package:calendar_frontend/seasonal_events_service.dart';
import 'package:calendar_frontend/backend_availability_service.dart';

import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'dart:async';
import 'dart:convert';

class EventDetailPage extends StatefulWidget {
  final DailyEvent event;
  final String authToken;
  final void Function([DailyEvent? savedEvent]) onUpdate;
  final Function(int) onDelete;
  final void Function(DailyEvent event, {required bool includeFuture})?
  onDeleteOptimistic;
  final VoidCallback? onDeleteFailed;
  final Future<bool> Function(String) onEdit;
  final VoidCallback onViewTimeline;
  final List<String> allEventTypes;
  final Function(String) onEventTypeChanged;
  final bool isJapanese;
  final String currency;
  final String? appTimezone;
  final http.Client? httpClient;
  final Future<void> Function()? onNotificationPermissionGranted;

  const EventDetailPage({
    super.key,
    required this.event,
    required this.authToken,
    required this.onDelete,
    this.onDeleteOptimistic,
    this.onDeleteFailed,
    required this.onUpdate,
    required this.onEdit,
    required this.onViewTimeline,
    required this.allEventTypes,
    required this.onEventTypeChanged,
    this.isJapanese = false,
    this.currency = 'USD',
    this.appTimezone,
    this.httpClient,
    this.onNotificationPermissionGranted,
  });

  @override
  State<EventDetailPage> createState() => _EventDetailPageState();
}

class _EventDetailPageState extends State<EventDetailPage> {
  bool _bypassPopSave = false;
  late DailyEvent _displayEvent;
  late String _eventType;
  late String _eventTitle;
  late String _eventDescription;
  late int? _jobId;
  bool get _isPaidJob => widget.event.isPaidJob;
  double? _customTotalPay;
  late bool _isNotificationEnabled;
  late List<int?> _notificationSlots;
  Future<PayrollJob?>? _linkedJobFuture;
  bool _isDeleting = false;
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

  Color _getEventColor(String type) =>
      resolveEventTypeColor(type, _palette.text);

  String _eventTypeLabel(String type) {
    if (type == 'Holiday' || type == 'Seasonal') {
      return widget.isJapanese ? '祝日・行事' : 'Holidays & Seasonal';
    }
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
      case 'Seasonal':
        return '祝日・行事';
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
    _displayEvent = widget.event;
    _eventType = widget.event.eventType;
    _eventTitle = SeasonalEventsService.localizedTitle(
      widget.event,
      isJapanese: widget.isJapanese,
    );
    _eventDescription = widget.event.description;
    _jobId = widget.event.jobId;
    final eventId = widget.event.id;
    if (eventId != null) {
      unawaited(
        ShiftPayOverrideStore.get(eventId).then((value) {
          if (mounted && value != null) {
            setState(() => _customTotalPay = value);
          }
        }),
      );
    }
    _isNotificationEnabled = widget.event.isNotificationEnabled;
    _notificationSlots = [
      ...widget.event.notificationTimes.toSet().toList()..sort(),
      null,
    ];
    if (_jobId != null) {
      _linkedJobFuture = _loadLinkedJob(_jobId!);
    }
  }

  @override
  void dispose() {
    super.dispose();
  }

  List<int> get _selectedNotificationTimes =>
      _notificationSlots.whereType<int>().toList()..sort();

  int get _primaryNotificationTime {
    final times = _selectedNotificationTimes;
    return times.isEmpty ? 15 : times.first;
  }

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

  Future<void> _performOptimisticDelete({required bool includeFuture}) async {
    final eventId = widget.event.id;
    if (eventId == null || _isDeleting) return;
    _isDeleting = true;

    if (widget.onDeleteOptimistic != null) {
      widget.onDeleteOptimistic!(widget.event, includeFuture: includeFuture);
    } else {
      widget.onDelete(eventId);
    }
    if (mounted) {
      Navigator.pop(context);
    }
    if (TrialModeService().isTrialMode) {
      return;
    }
    final uri = includeFuture
        ? Uri.parse('$_baseUrl/api/events/future/$eventId')
        : Uri.parse('$_baseUrl/api/events/$eventId');
    try {
      final response =
          await (widget.httpClient?.delete(uri, headers: _headers()) ??
              BackendHttpClient.delete(uri, headers: _headers()));
      if (response.statusCode != 200 && response.statusCode != 204) {
        debugPrint(
          'Failed to delete ${includeFuture ? 'future events' : 'event'}: ${response.statusCode}',
        );
        if (widget.onDeleteFailed != null) {
          widget.onDeleteFailed!();
        } else {
          widget.onUpdate();
        }
      }
    } catch (e) {
      debugPrint('Connection Error: $e');
      if (widget.onDeleteFailed != null) {
        widget.onDeleteFailed!();
      } else {
        widget.onUpdate();
      }
    }
  }

  Future<void> _deleteSingleEvent() =>
      _performOptimisticDelete(includeFuture: false);

  Future<void> _deleteFutureEvents() =>
      _performOptimisticDelete(includeFuture: true);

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

  void _applySavedEvent(DailyEvent savedEvent) {
    setState(() {
      _displayEvent = savedEvent;
      _eventTitle = SeasonalEventsService.localizedTitle(
        savedEvent,
        isJapanese: widget.isJapanese,
      );
      _eventDescription = savedEvent.description;
      _eventType = savedEvent.eventType;
      _jobId = savedEvent.jobId;
      _isNotificationEnabled = savedEvent.isNotificationEnabled;
      _notificationSlots = [
        ...savedEvent.notificationTimes.toSet().toList()..sort(),
        null,
      ];
    });
  }

  Future<bool> _updateEventOnServer({bool closeAfterSave = false}) async {
    var succeeded = false;
    if (closeAfterSave) {
      globalLoading.value = true;
    }
    await showLoadingIfNeeded(() async {
      try {
        final title = sanitizeInputText(_eventTitle);
        final Map<String, dynamic> eventData = {
          'title': title.isEmpty
              ? (widget.isJapanese ? '新規予定' : 'New Event')
              : title,
          'description': sanitizeInputText(_eventDescription),
          'eventType': _eventType,
          'isPaidJob': _eventType == 'Job' ? _isPaidJob : true,
          'jobId': _eventType == 'Job' ? _jobId : null,
          'shiftSalary': _displayEvent.shiftSalary,
          'breakMinutes': _eventType == 'Job' ? _displayEvent.breakMinutes : 0,
          'deductionAmount': _eventType == 'Job'
              ? _displayEvent.deductionAmount
              : 0,
          'allowanceType': _eventType == 'Job'
              ? _displayEvent.allowanceType
              : 'NONE',
          'allowanceAmount': _eventType == 'Job'
              ? _displayEvent.allowanceAmount
              : 0,
          'allowanceEntries': _eventType == 'Job'
              ? _displayEvent.allowanceEntries
                    .map((entry) => entry.toJson())
                    .toList()
              : <Map<String, dynamic>>[],
          'startTime': _displayEvent.isTodo
              ? null
              : _displayEvent.displayStartTime?.toIso8601String(),
          'endTime': _displayEvent.displayEndTime.toIso8601String(),
          'timezone': _displayEvent.timezone,
          'startTimezone': _displayEvent.startTimezone,
          'endTimezone': _displayEvent.endTimezone,
          'isAllDay': _displayEvent.isAllDay,
          'isRepeating': _displayEvent.isRepeating,
          'repeatType': _displayEvent.repeatType ?? 'None',
          'repeatDays': _displayEvent.repeatDays,
          'customRepeatFrequency': _displayEvent.customRepeatFrequency,
          'customRepeatInterval': _displayEvent.customRepeatInterval,
          'customRepeatMonths': _displayEvent.customRepeatMonths,
          'customRepeatMonthDays': _displayEvent.customRepeatMonthDays,
          'customRepeatWeekOfMonth': _displayEvent.customRepeatWeekOfMonth,
          'customRepeatWeekday': _displayEvent.customRepeatWeekday,
          'endOn': _displayEvent.endOn ?? (_displayEvent.repeatEndOn != null),
          'repeatEndOn': _displayEvent.repeatEndOn != null
              ? DailyEvent.convertUtcToTimezone(
                  _displayEvent.repeatEndOn!,
                  _displayEvent.startTimezone,
                ).toIso8601String()
              : null,
          'isTodo': _displayEvent.isTodo,
          'isComplete': _displayEvent.isComplete,
          'isNotificationEnabled': _isNotificationEnabled,
          'notificationMinutesBefore': _primaryNotificationTime,
          'notificationTimes': _selectedNotificationTimes.isEmpty
              ? [_primaryNotificationTime]
              : _selectedNotificationTimes,
        };
        if (closeAfterSave) {
          final original = _displayEvent.toJson();
          final hasChanges = eventData.entries.any((entry) {
            if (!original.containsKey(entry.key)) return true;
            final originalValue = original[entry.key];
            final nextValue = entry.value;
            if (entry.key == 'endOn') {
              return (originalValue ?? (_displayEvent.repeatEndOn != null)) !=
                  nextValue;
            }
            if (originalValue is num && nextValue is num) {
              return originalValue.toDouble() != nextValue.toDouble();
            }
            return jsonEncode(originalValue) != jsonEncode(nextValue);
          });
          if (!hasChanges) return;
        }
        if (TrialModeService().isTrialMode) {
          final updatedEvent = DailyEvent.fromJson({
            ..._displayEvent.toJson(),
            ...eventData,
            'id': _displayEvent.id,
            'seriesId': _displayEvent.seriesId,
            'repeatEndOn': _displayEvent.repeatEndOn?.toIso8601String(),
          });
          TrialModeService().updateEvent(updatedEvent);
          _applySavedEvent(updatedEvent);
          widget.onUpdate(updatedEvent);
          succeeded = true;
          if (mounted && closeAfterSave) {
            final date = updatedEvent.isTodo
                ? updatedEvent.displayEndTime
                : (updatedEvent.displayStartTime ?? updatedEvent.displayEndTime);
            globalLoading.value = false;
            Navigator.of(context).pop(<String, dynamic>{
              'edited': true,
              'targetDate': date,
            });
          }
          return;
        }
        final uri = Uri.parse('$_baseUrl/api/events/${widget.event.id}');
        final response =
            await (widget.httpClient?.put(
                  uri,
                  headers: _headers(json: true),
                  body: jsonEncode(eventData),
                ) ??
                BackendHttpClient.put(
                  uri,
                  headers: _headers(json: true),
                  body: jsonEncode(eventData),
                ));
        if (widget.httpClient != null) {
          BackendAvailabilityService.instance.handleHttpResponse(
            uri,
            response,
          );
        }
        if (response.statusCode == 200 || response.statusCode == 204) {
          DailyEvent? savedEvent;
          if (response.statusCode == 200 && response.body.isNotEmpty) {
            try {
              savedEvent = DailyEvent.fromJson(
                jsonDecode(response.body) as Map<String, dynamic>,
              );
            } catch (_) {}
          }
          savedEvent ??= DailyEvent.fromJson({
            ...widget.event.toJson(),
            ...eventData,
            'id': widget.event.id,
            'seriesId': widget.event.seriesId,
          });
          if (mounted) _applySavedEvent(savedEvent);
          widget.onUpdate(savedEvent);
          succeeded = true;
          if (mounted && closeAfterSave) {
            final date = savedEvent.isTodo
                ? savedEvent.displayEndTime
                : (savedEvent.displayStartTime ?? savedEvent.displayEndTime);
            Navigator.of(context).pop(<String, dynamic>{
              'edited': true,
              'targetDate': date,
            });
          }
        } else {
          if (closeAfterSave) {
            globalLoading.value = false;
          }
          if (mounted) {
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
        }
      } catch (e) {
        debugPrint("Error updating event: $e");
        if (closeAfterSave) {
          globalLoading.value = false;
        }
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

  Future<PayrollJob?> _loadLinkedJob(int jobId) async {
    if (TrialModeService().isTrialMode) {
      for (final job in TrialModeService().jobs) {
        if (job.id == jobId) return job;
      }
      throw StateError('Linked job $jobId was not found.');
    }
    final uri = Uri.parse('$_baseUrl/api/jobs');
    final response =
        await (widget.httpClient?.get(uri, headers: _headers()) ??
            BackendHttpClient.get(uri, headers: _headers()));
    if (response.statusCode != 200) {
      throw StateError('Could not load jobs (HTTP ${response.statusCode}).');
    }
    final decoded = jsonDecode(response.body);
    if (decoded is! List) {
      throw const FormatException('Expected a list of jobs.');
    }
    for (final item in decoded) {
      if (item is Map<String, dynamic>) {
        final job = PayrollJob.fromJson(item);
        if (job.id == jobId) return job;
      }
    }
    throw StateError('Linked job $jobId was not found.');
  }

  String _formatMoney(double amount) => NumberFormat.currency(
    locale: widget.isJapanese ? 'ja_JP' : 'en_US',
    name: widget.currency,
    symbol: widget.currency == 'JPY' ? '¥' : '\$',
    decimalDigits: widget.currency == 'JPY' ? 0 : 2,
  ).format(amount);

  double _estimatedShiftEarnings(PayrollJob? job) =>
      estimateEventTotalPay(widget.event, job, customTotalPay: _customTotalPay);

  String _salaryTypeLabel(String salaryType) => switch (salaryType) {
    'YEARLY' => widget.isJapanese ? '年給' : 'Yearly',
    'MONTHLY' => widget.isJapanese ? '月給' : 'Monthly',
    'DAILY' => widget.isJapanese ? '日給' : 'Daily',
    _ => widget.isJapanese ? '時給' : 'Hourly',
  };

  String _transportAllowanceSummary(double transport, double allowance) =>
      widget.isJapanese
      ? '交通費 ${_formatMoney(transport)} • 手当 ${_formatMoney(allowance)}'
      : 'Transport ${_formatMoney(transport)} • Allowance ${_formatMoney(allowance)}';

  Widget _buildJobSummaryCard() {
    Widget detail(String label, String value, {bool enabled = true}) => Opacity(
      opacity: enabled ? 1 : 0.45,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(label, style: TextStyle(color: _palette.text)),
            ),
            const SizedBox(width: 12),
            Flexible(
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: TextStyle(color: _appleSecondaryLabel),
              ),
            ),
          ],
        ),
      ),
    );

    return Container(
      decoration: BoxDecoration(
        color: _palette.surface,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 13, 16, 4),
            child: Text(
              widget.isJapanese ? '勤務先の概要' : 'Job Summary',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: _appleSecondaryLabel,
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.isJapanese ? '有給の仕事' : 'Paid job',
                    style: TextStyle(color: _palette.text),
                  ),
                ),
                Container(
                  key: const ValueKey('event-detail-paid-job-status'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _getEventColor('Job').withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _isPaidJob
                        ? (widget.isJapanese ? '給与計算対象' : 'Paid Job')
                        : (widget.isJapanese ? '給与計算対象外' : 'Unpaid Job'),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _isPaidJob ? _palette.text : _appleSecondaryLabel,
                    ),
                  ),
                ),
              ],
            ),
          ),
          if (!_isPaidJob)
            const SizedBox.shrink()
          else if (_jobId == null) ...[
            detail(
              widget.isJapanese ? '勤務先' : 'Workplace',
              _eventDescription.isEmpty ? _eventTitle : _eventDescription,
            ),
            detail(
              widget.isJapanese ? '休憩時間' : 'Break Time',
              widget.isJapanese
                  ? '${widget.event.breakMinutes}分'
                  : '${widget.event.breakMinutes} min',
            ),
            for (final entry in widget.event.allowanceEntries)
              detail(
                entry.name,
                _formatMoney(entry.amount),
                enabled: _isPaidJob,
              ),
            detail(
              widget.isJapanese ? '交通費・手当' : 'Transportation & Allowances',
              _transportAllowanceSummary(
                0,
                widget.event.allowanceType == 'NONE'
                    ? 0
                    : widget.event.allowanceAmount,
              ),
              enabled: _isPaidJob,
            ),
            detail(
              widget.isJapanese ? '当日の推定収入' : 'Estimated Earnings for the Day',
              _formatMoney(_estimatedShiftEarnings(null)),
              enabled: _isPaidJob,
            ),
          ] else
            FutureBuilder<PayrollJob?>(
              future: _linkedJobFuture,
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Padding(
                    padding: const EdgeInsets.all(10),
                    child: Text(
                      widget.isJapanese
                          ? '勤務先情報を読み込めませんでした: ${snapshot.error}'
                          : 'Could not load job summary: ${snapshot.error}',
                      style: TextStyle(color: _appleSecondaryLabel),
                    ),
                  );
                }
                if (!snapshot.hasData) {
                  return const Padding(
                    padding: EdgeInsets.all(16),
                    child: Center(child: CupertinoActivityIndicator()),
                  );
                }
                final job = snapshot.data!;
                final salaryUnit = switch (job.salaryType) {
                  'YEARLY' => widget.isJapanese ? '/年' : '/ yr',
                  'MONTHLY' => widget.isJapanese ? '/月' : '/ mo',
                  'DAILY' => widget.isJapanese ? '/日' : '/ day',
                  _ => widget.isJapanese ? '/時間' : '/ hr',
                };
                final transport = switch (job.transportType) {
                  'PER_SHIFT' => job.transportAmount,
                  'MONTHLY' =>
                    job.transportAmount /
                        DateTime(
                          widget.event.displayEffectiveTime.year,
                          widget.event.displayEffectiveTime.month + 1,
                          0,
                        ).day,
                  _ => 0.0,
                };
                final allowance = widget.event.allowanceType == 'NONE'
                    ? 0.0
                    : widget.event.allowanceAmount;
                return Column(
                  children: [
                    detail(
                      widget.isJapanese ? '勤務先' : 'Workplace',
                      job.place.isEmpty
                          ? job.title
                          : '${job.title} • ${job.place}',
                    ),
                    detail(
                      widget.isJapanese ? '給与' : 'Salary',
                      '${_salaryTypeLabel(job.salaryType)} • ${_formatMoney(job.salaryAmount)} $salaryUnit',
                      enabled: _isPaidJob,
                    ),
                    detail(
                      widget.isJapanese ? '休憩時間' : 'Break Time',
                      widget.isJapanese
                          ? '${widget.event.breakMinutes}分'
                          : '${widget.event.breakMinutes} min',
                    ),
                    for (final entry in widget.event.allowanceEntries)
                      detail(
                        entry.name,
                        _formatMoney(entry.amount),
                        enabled: _isPaidJob,
                      ),
                    detail(
                      widget.isJapanese
                          ? '交通費・手当'
                          : 'Transportation & Allowances',
                      _transportAllowanceSummary(transport, allowance),
                      enabled: _isPaidJob,
                    ),
                    detail(
                      widget.isJapanese
                          ? '当日の推定収入'
                          : 'Estimated Earnings for the Day',
                      _formatMoney(_estimatedShiftEarnings(job)),
                      enabled: _isPaidJob,
                    ),
                  ],
                );
              },
            ),
          const SizedBox(height: 4),
        ],
      ),
    );
  }

  String _notificationLabel(int minutes) {
    if (minutes == 0) {
      return widget.isJapanese ? '予定の時刻' : 'At time of event';
    }
    if (minutes < 60) {
      return widget.isJapanese ? '$minutes分前' : '$minutes min before';
    }
    if (minutes % 1440 == 0) {
      final days = minutes ~/ 1440;
      return widget.isJapanese
          ? '$days日前'
          : '$days day${days == 1 ? '' : 's'} before';
    }
    if (minutes % 60 == 0) {
      final hours = minutes ~/ 60;
      return widget.isJapanese
          ? '$hours時間前'
          : '$hours hour${hours == 1 ? '' : 's'} before';
    }
    return widget.isJapanese ? '$minutes分前' : '$minutes min before';
  }

  Future<void> _selectNotificationTime(int slotIndex) async {
    const options = [0, 5, 10, 15, 30, 60, 120, 180, 360, 720, 1440];
    final current = _notificationSlots[slotIndex];
    final previous = [..._notificationSlots];
    final selectedOption = await showCupertinoModalPopup<int>(
      context: context,
      builder: (sheetContext) => CupertinoActionSheet(
        title: Text(widget.isJapanese ? '通知タイミング' : 'Notification Time'),
        actions: [
          for (final minutes in {...options, ?current}.toList()..sort())
            if (minutes == current ||
                !_selectedNotificationTimes.contains(minutes))
              CupertinoActionSheetAction(
                onPressed: () => Navigator.pop(sheetContext, minutes),
                child: Text(_notificationLabel(minutes)),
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
    if (selectedOption == null || !mounted) return;
    var selected = selectedOption;
    if (selectedOption == -1) {
      final controller = TextEditingController();
      final entered = await showCupertinoDialog<String>(
        context: context,
        builder: (dialogContext) => CupertinoAlertDialog(
          title: Text(
            widget.isJapanese ? '何分前に通知しますか？' : 'Custom Notification Time',
          ),
          content: Padding(
            padding: const EdgeInsets.only(top: 12),
            child: CupertinoTextField(
              controller: controller,
              autofocus: true,
              keyboardType: TextInputType.number,
              placeholder: widget.isJapanese ? '分前' : 'Minutes before',
              style: TextStyle(fontSize: 16, color: _palette.text),
            ),
          ),
          actions: [
            CupertinoDialogAction(
              onPressed: () => Navigator.pop(dialogContext),
              child: Text(widget.isJapanese ? 'キャンセル' : 'Cancel'),
            ),
            CupertinoDialogAction(
              onPressed: () =>
                  Navigator.pop(dialogContext, controller.text.trim()),
              child: Text(widget.isJapanese ? '完了' : 'Done'),
            ),
          ],
        ),
      );
      controller.dispose();
      if (entered == null || !mounted) return;
      final parsed = int.tryParse(entered);
      if (parsed == null || parsed < 0) {
        _showNotificationMessage(
          widget.isJapanese
              ? '0以上の分数を入力してください'
              : 'Enter a whole number of minutes, zero or greater.',
        );
        return;
      }
      selected = parsed;
    }
    final times = _selectedNotificationTimes;
    if (current != null) times.remove(current);
    if (times.contains(selected)) {
      _showNotificationMessage(
        widget.isJapanese
            ? '同じ通知タイミングは追加できません'
            : 'That notification time is already selected.',
      );
      return;
    }
    times.add(selected);
    times.sort();
    setState(() => _notificationSlots = [...times, null]);
    if (!await _updateEventOnServer(closeAfterSave: false) && mounted) {
      setState(() => _notificationSlots = previous);
    }
  }

  void _showNotificationMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
    );
  }

  Future<void> _removeNotificationTime(int minutes) async {
    final previous = _selectedNotificationTimes;
    if (previous.length <= 1) return;
    final next = [...previous]..remove(minutes);
    setState(() => _notificationSlots = [...next, null]);
    if (!await _updateEventOnServer(closeAfterSave: false) && mounted) {
      setState(() => _notificationSlots = [...previous, null]);
    }
  }

  Widget _buildTimelinePreviewCard() {
    // Determine the start/end DateTimes (display time already applied).
    final end = widget.event.displayEndTime;
    final start = widget.event.displayStartTime ?? end;
    final eventColor = _getEventColor(_eventType);
    final isAllDay = widget.event.isAllDay;
    if (isAllDay) return const SizedBox.shrink();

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
    final endMinutes = end
        .difference(dayStart)
        .inMinutes
        .clamp(0, 1440)
        .toInt();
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
      final double maxBlockHeight = (totalHeight - eventTop)
          .clamp(0.0, totalHeight)
          .toDouble();
      final int durationMinutes = endMinutes - startMinutes;
      final double rawHeight = durationMinutes / 60 * hourHeight;
      eventHeight = durationMinutes > 0
          ? rawHeight.clamp(0.0, maxBlockHeight).toDouble()
          : 24.0.clamp(0.0, maxBlockHeight).toDouble();
    }

    // Current time indicator: red line/dot for events on today's date,
    // shown only while "now" is inside the visible window.
    final now = DateTime.now();
    final bool isToday =
        !isAllDay &&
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
                      top: (h - windowStartHour) * hourHeight - 7.2,
                      left: 0,
                      right: 0,
                      child: Row(
                        children: [
                          SizedBox(
                            width: 48,
                            child: Text(
                              '${h.toString().padLeft(2, '0')}:00',
                              style: TextStyle(
                                fontSize: 12,
                                color: _appleSecondaryLabel,
                              ),
                            ),
                          ),
                          const Expanded(
                            child: Divider(height: 1, thickness: 0.5),
                          ),
                        ],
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
                        decoration: BoxDecoration(
                          color: eventColor.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(color: eventColor, width: 1),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 2,
                        ),
                        child: Row(
                          children: [
                            Container(width: 4, color: eventColor),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${DateFormat('HH:mm').format(start)} – ${DateFormat('HH:mm').format(end)}',
                                textAlign: TextAlign.right,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  color: _appleSecondaryLabel,
                                ),
                              ),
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
                          const SizedBox(width: 48),
                          Expanded(
                            child: Container(height: 1, color: _palette.accent),
                          ),
                          const SizedBox(width: 4),
                          Container(
                            width: 6,
                            height: 6,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: _palette.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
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
    final saved = await _updateEventOnServer(closeAfterSave: true);
    if (!saved && mounted) {
      globalLoading.value = false;
      Navigator.of(context).pop();
    }
  }

  List<String> _buildAppleTimeLines() {
    final String dateFmt = widget.isJapanese
        ? 'yyyy年M月d日 (E)'
        : 'EEEE, MMM d, yyyy';
    final end = _displayEvent.displayEndTime;
    if (_displayEvent.isTodo) {
      final String dueText;
      if (_displayEvent.isAllDay) {
        dueText = widget.isJapanese
            ? '期限: ${DateFormat(dateFmt).format(end)} (終日)'
            : 'Due: ${DateFormat(dateFmt).format(end)} (All-day)';
      } else {
        final configuredTz = (widget.appTimezone != null &&
                widget.appTimezone!.trim().isNotEmpty)
            ? widget.appTimezone!.trim()
            : (_displayEvent.timezone.trim().isNotEmpty
                ? _displayEvent.timezone
                : 'UTC');
        final todoTz = _displayEvent.timezone.trim().isNotEmpty
            ? _displayEvent.timezone
            : configuredTz;
        final todoEnd = _displayEvent.endTimeInTimezone(todoTz);
        dueText = widget.isJapanese
            ? '期限: ${DateFormat(dateFmt).format(todoEnd)} ${DateFormat('HH:mm').format(todoEnd)} (${todoTz.split('/').last})'
            : 'Due: ${DateFormat(dateFmt).format(todoEnd)} at ${DateFormat('HH:mm').format(todoEnd)} (${todoTz.split('/').last})';
      }
      return [dueText];
    }

    final start = _displayEvent.displayStartTime ?? end;
    final bool isSameDay =
        start.year == end.year &&
        start.month == end.month &&
        start.day == end.day;

    if (_displayEvent.isAllDay && isSameDay) {
      return [
        DateFormat(dateFmt).format(start),
        widget.isJapanese ? '終日' : 'All-day',
      ];
    } else if (_displayEvent.isAllDay) {
      return [
        '${DateFormat(dateFmt).format(start)} – ${DateFormat(dateFmt).format(end)}',
        widget.isJapanese ? '終日' : 'All-day',
      ];
    }

    final eventStartTz = _displayEvent.startTimezone.trim().isNotEmpty
        ? _displayEvent.startTimezone
        : (widget.appTimezone ?? 'UTC');
    final eventEndTz = _displayEvent.endTimezone.trim().isNotEmpty
        ? _displayEvent.endTimezone
        : eventStartTz;
    final configuredTz = (widget.appTimezone != null &&
            widget.appTimezone!.trim().isNotEmpty)
        ? widget.appTimezone!.trim()
        : eventStartTz;

    final eventStart = _displayEvent.startTimeInTimezone(eventStartTz);
    final eventEnd = _displayEvent.endTimeInTimezone(eventEndTz);
    final eventSameDay =
        eventStart.year == eventEnd.year &&
        eventStart.month == eventEnd.month &&
        eventStart.day == eventEnd.day;
    if (configuredTz != eventStartTz || configuredTz != eventEndTz) {
      final configuredStart =
          _displayEvent.startTimeInTimezone(configuredTz);
      final configuredEnd =
          _displayEvent.endTimeInTimezone(configuredTz);
      return <String>[
        '${widget.isJapanese ? '開始' : 'Starts'}: ${DateFormat(dateFmt).format(configuredStart)} ${DateFormat('HH:mm').format(configuredStart)}',
        '${widget.isJapanese ? '終了' : 'Ends'}: ${DateFormat(dateFmt).format(configuredEnd)} ${DateFormat('HH:mm').format(configuredEnd)}',
        '${DateFormat('HH:mm').format(eventStart)} (${eventStartTz.split('/').last}) – ${DateFormat('HH:mm').format(eventEnd)} (${eventEndTz.split('/').last})',
      ];
    }
    final String eventStartLine = eventSameDay
        ? DateFormat(dateFmt).format(eventStart)
        : '${widget.isJapanese ? '開始' : 'Starts'}: ${DateFormat(dateFmt).format(eventStart)} ${DateFormat('HH:mm').format(eventStart)} (${eventStartTz.split('/').last})';
    final String eventEndLine = eventSameDay
        ? '${DateFormat('HH:mm').format(eventStart)} (${eventStartTz.split('/').last}) – ${DateFormat('HH:mm').format(eventEnd)} (${eventEndTz.split('/').last})'
        : '${widget.isJapanese ? '終了' : 'Ends'}: ${DateFormat(dateFmt).format(eventEnd)} ${DateFormat('HH:mm').format(eventEnd)} (${eventEndTz.split('/').last})';
    return <String>[eventStartLine, eventEndLine];
  }

  @override
  Widget build(BuildContext context) {
    final Color eventColor = _getEventColor(_eventType);
    final List<String> timeLines = _buildAppleTimeLines();
    final int redTimeLineStartIndex =
        timeLines.length == 4 ? 2 : (timeLines.length == 3 ? 2 : -1);
    final bool hasRepeat =
        widget.event.isRepeating && widget.event.repeatType != 'None';

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (bool didPop, dynamic result) {
        if (!didPop && !_isDeleting && !_bypassPopSave) {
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
                            onPressed: () => _saveOnExit(),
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
                                    widget.isJapanese ? 'カレンダー' : 'Calendar',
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
                            widget.event.eventType == 'Holiday' ||
                                    widget.event.eventType == 'Seasonal'
                                ? '${widget.isJapanese ? '祝日・行事' : 'Holidays & Seasonal'} ⭐'
                                : (widget.isJapanese
                                      ? '予定の詳細'
                                      : 'Event Details'),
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
                            onPressed:
                                widget.event.eventType == 'Holiday' ||
                                    widget.event.eventType == 'Seasonal'
                                ? null
                                : () async {
                                    final bool edited =
                                        await widget.onEdit(_eventType);
                                    if (mounted) {
                                      setState(() {
                                        _bypassPopSave = edited;
                                      });
                                    }
                                  },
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
                              if (i >= redTimeLineStartIndex &&
                                  redTimeLineStartIndex >= 0 &&
                                  timeLines.length == 3)
                                FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: Alignment.centerLeft,
                                  child: Text(
                                    timeLines[i],
                                    maxLines: 1,
                                    softWrap: false,
                                    style: TextStyle(
                                      fontSize: 15,
                                      color: _appleRed,
                                    ),
                                  ),
                                )
                              else
                                Text(
                                  timeLines[i],
                                  softWrap: true,
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: i >= redTimeLineStartIndex &&
                                            redTimeLineStartIndex >= 0
                                        ? _appleRed
                                        : (i == 0
                                              ? _palette.secondaryText
                                              : _appleSecondaryLabel),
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
                                  Expanded(
                                    child: Text(
                                      _selectedNotificationTimes
                                          .map(_notificationLabel)
                                          .join(', '),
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
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      if (!widget.event.isAllDay) ...[
                        _buildTimelinePreviewCard(),
                        const SizedBox(height: 16),
                      ] else
                        const SizedBox(height: 8),

                      // Card 2: Calendar / Event Type Picker
                      Container(
                        decoration: BoxDecoration(
                          color: _palette.surface,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: InkWell(
                          key: const ValueKey('event-detail-event-type'),
                          borderRadius: BorderRadius.circular(12),
                          onTap:
                              _eventType == 'Holiday' ||
                                  _eventType == 'Seasonal'
                              ? null
                              : () async {
                                  final currentType = _displayEventType;
                                  final selectableTypes = widget.allEventTypes
                                      .where(
                                        (type) =>
                                            type != 'Holiday' &&
                                            type != 'Seasonal',
                                      )
                                      .toList();
                                  final selected =
                                      await showCupertinoModalPopup<String>(
                                        context: context,
                                        builder: (ctx) => CupertinoActionSheet(
                                          title: Text(
                                            widget.isJapanese
                                                ? 'カレンダーを選択'
                                                : 'Select Calendar',
                                          ),
                                          actions: selectableTypes.map((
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
                                                      color: _getEventColor(
                                                        type,
                                                      ),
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
                                          cancelButton:
                                              CupertinoActionSheetAction(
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
                                  if (selected != null &&
                                      (selected != _eventType ||
                                          selected == 'Job')) {
                                    if (!context.mounted) return;
                                    final previousType = _eventType;
                                    final previousJobId = _jobId;
                                    final previousTitle = _eventTitle;
                                    final previousDescription =
                                        _eventDescription;
                                    final previousJobFuture = _linkedJobFuture;
                                    PayrollJob? selectedJob;
                                    if (selected == 'Job') {
                                      try {
                                        final selection =
                                            await showCalendarJobSelector(
                                              context: context,
                                              backendBaseUrl: _baseUrl,
                                              authToken: widget.authToken,
                                              currency: widget.currency,
                                              isJapanese: widget.isJapanese,
                                            );
                                        if (selection == null ||
                                            !context.mounted) {
                                          return;
                                        }
                                        selectedJob = selection.job;
                                      } catch (error) {
                                        if (context.mounted) {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              behavior:
                                                  SnackBarBehavior.floating,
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
                                      if (!context.mounted) return;
                                    }
                                    setState(() {
                                      _eventType = selected;
                                      if (selected == 'Job') {
                                        _jobId = selectedJob?.id;
                                        if (selectedJob != null) {
                                          _eventTitle = selectedJob.title;
                                          _eventDescription = selectedJob.place;
                                          _linkedJobFuture = Future.value(
                                            selectedJob,
                                          );
                                        } else {
                                          _linkedJobFuture = null;
                                        }
                                      } else {
                                        _jobId = null;
                                        _linkedJobFuture = null;
                                      }
                                    });
                                    if (await _updateEventOnServer(
                                      closeAfterSave: false,
                                    )) {
                                      widget.onEventTypeChanged(selected);
                                    } else if (mounted) {
                                      setState(() {
                                        _eventType = previousType;
                                        _jobId = previousJobId;
                                        _eventTitle = previousTitle;
                                        _eventDescription = previousDescription;
                                        _linkedJobFuture = previousJobFuture;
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
                                    if (_eventType != 'Holiday' &&
                                        _eventType != 'Seasonal') ...[
                                      const SizedBox(width: 6),
                                      Icon(
                                        CupertinoIcons.chevron_up_chevron_down,
                                        size: 16,
                                        color: _appleSecondaryLabel,
                                      ),
                                    ],
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),

                      if (_eventType == 'Job') ...[
                        const SizedBox(height: 8),
                        _buildJobSummaryCard(),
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
                                        final granted =
                                            await requestBrowserNotificationPermission();
                                        if (granted) {
                                          try {
                                            await widget
                                                .onNotificationPermissionGranted
                                                ?.call();
                                          } catch (_) {}
                                        }
                                      }
                                      if (!await _updateEventOnServer(
                                            closeAfterSave: false,
                                          ) &&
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
                              for (
                                var index = 0;
                                index < _notificationSlots.length;
                                index++
                              ) ...[
                                Divider(
                                  height: 1,
                                  indent: 16,
                                  color: _appleHairline,
                                ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: CupertinoButton(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 12,
                                        ),
                                        onPressed: () =>
                                            _selectNotificationTime(index),
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              index ==
                                                      _notificationSlots
                                                              .length -
                                                          1
                                                  ? (widget.isJapanese
                                                        ? '通知を追加'
                                                        : 'Add Notification')
                                                  : (widget.isJapanese
                                                        ? '通知タイミング'
                                                        : 'Alert'),
                                              style: TextStyle(
                                                color: _palette.text,
                                                fontSize: 15,
                                              ),
                                            ),
                                            Row(
                                              children: [
                                                Text(
                                                  _notificationSlots[index] ==
                                                          null
                                                      ? (widget.isJapanese
                                                            ? '選択'
                                                            : 'Select')
                                                      : _notificationLabel(
                                                          _notificationSlots[index]!,
                                                        ),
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
                                    ),
                                    if (_notificationSlots[index] != null &&
                                        _selectedNotificationTimes.length > 1)
                                      CupertinoButton(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                        ),
                                        onPressed: () =>
                                            _removeNotificationTime(
                                              _notificationSlots[index]!,
                                            ),
                                        child: Icon(
                                          CupertinoIcons.minus_circle,
                                          color: _appleSecondaryLabel,
                                          size: 18,
                                        ),
                                      ),
                                  ],
                                ),
                              ],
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

                      if (widget.event.eventType != 'Holiday' &&
                          widget.event.eventType != 'Seasonal')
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
