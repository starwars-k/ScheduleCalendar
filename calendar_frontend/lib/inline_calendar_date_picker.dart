import 'package:calendar_frontend/app_theme.dart';
import 'package:flutter/material.dart';

class InlineCalendarDatePicker extends StatefulWidget {
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateChanged;
  final bool isJapanese;
  final bool expanded;
  final DateTime? minimumDate;
  final DateTime? maximumDate;

  const InlineCalendarDatePicker({
    super.key,
    required this.selectedDate,
    required this.onDateChanged,
    required this.isJapanese,
    required this.expanded,
    this.minimumDate,
    this.maximumDate,
  });

  @override
  State<InlineCalendarDatePicker> createState() =>
      _InlineCalendarDatePickerState();
}

class _InlineCalendarDatePickerState extends State<InlineCalendarDatePicker> {
  late DateTime _visibleMonth;

  static const _englishMonths = [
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
  static const _englishWeekdays = [
    'Sun',
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
  ];
  static const _japaneseWeekdays = ['日', '月', '火', '水', '木', '金', '土'];

  @override
  void initState() {
    super.initState();
    _visibleMonth = _monthOf(widget.selectedDate);
  }

  @override
  void didUpdateWidget(covariant InlineCalendarDatePicker oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_sameMonth(oldWidget.selectedDate, widget.selectedDate)) {
      _visibleMonth = _monthOf(widget.selectedDate);
    }
  }

  DateTime _monthOf(DateTime date) => DateTime(date.year, date.month);

  DateTime _dateOnly(DateTime date) =>
      DateTime(date.year, date.month, date.day);

  bool _sameDay(DateTime first, DateTime second) =>
      first.year == second.year &&
      first.month == second.month &&
      first.day == second.day;

  bool _sameMonth(DateTime first, DateTime second) =>
      first.year == second.year && first.month == second.month;

  bool _isWithinRange(DateTime date) {
    final day = _dateOnly(date);
    final minimum = widget.minimumDate;
    final maximum = widget.maximumDate;
    return (minimum == null || !day.isBefore(_dateOnly(minimum))) &&
        (maximum == null || !day.isAfter(_dateOnly(maximum)));
  }

  bool _canNavigate(int monthOffset) {
    final targetMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + monthOffset,
    );
    final firstDay = targetMonth;
    final lastDay = DateTime(targetMonth.year, targetMonth.month + 1, 0);
    final minimum = widget.minimumDate;
    final maximum = widget.maximumDate;
    return (minimum == null || !lastDay.isBefore(_dateOnly(minimum))) &&
        (maximum == null || !firstDay.isAfter(_dateOnly(maximum)));
  }

  void _changeMonth(int offset) {
    if (!_canNavigate(offset)) return;
    setState(() {
      _visibleMonth = DateTime(
        _visibleMonth.year,
        _visibleMonth.month + offset,
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final monthTitle = widget.isJapanese
        ? '${_visibleMonth.year}年${_visibleMonth.month}月'
        : '${_englishMonths[_visibleMonth.month - 1]} ${_visibleMonth.year}';
    final weekdayLabels = widget.isJapanese
        ? _japaneseWeekdays
        : _englishWeekdays;
    final firstWeekday =
        DateTime(_visibleMonth.year, _visibleMonth.month, 1).weekday %
        DateTime.daysPerWeek;
    final daysInMonth = DateTime(
      _visibleMonth.year,
      _visibleMonth.month + 1,
      0,
    ).day;

    return AnimatedSize(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeInOut,
      alignment: Alignment.topCenter,
      child: widget.expanded
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          IconButton(
                            tooltip: widget.isJapanese
                                ? '前の月'
                                : 'Previous month',
                            visualDensity: VisualDensity.compact,
                            onPressed: _canNavigate(-1)
                                ? () => _changeMonth(-1)
                                : null,
                            icon: const Icon(Icons.chevron_left_rounded),
                          ),
                          Expanded(
                            child: Text(
                              monthTitle,
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: palette.text,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: widget.isJapanese ? '次の月' : 'Next month',
                            visualDensity: VisualDensity.compact,
                            onPressed: _canNavigate(1)
                                ? () => _changeMonth(1)
                                : null,
                            icon: const Icon(Icons.chevron_right_rounded),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          for (var weekday = 0; weekday < 7; weekday++)
                            Expanded(
                              child: Center(
                                child: Text(
                                  weekdayLabels[weekday],
                                  style: TextStyle(
                                    color: palette.secondaryText,
                                    fontSize: widget.isJapanese ? 12 : 11,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate:
                            const SliverGridDelegateWithFixedCrossAxisCount(
                              crossAxisCount: 7,
                            ),
                        itemCount: 42,
                        itemBuilder: (context, index) {
                          final dayNumber = index - firstWeekday + 1;
                          if (dayNumber < 1 || dayNumber > daysInMonth) {
                            return const SizedBox.shrink();
                          }
                          final date = DateTime(
                            _visibleMonth.year,
                            _visibleMonth.month,
                            dayNumber,
                          );
                          final isSelected = _sameDay(
                            date,
                            widget.selectedDate,
                          );
                          final isToday = _sameDay(date, DateTime.now());
                          final isEnabled = _isWithinRange(date);
                          final indicatorBorder = isToday
                              ? (isSelected ? palette.onAccent : palette.accent)
                              : Colors.transparent;

                          return Semantics(
                            button: true,
                            enabled: isEnabled,
                            selected: isSelected,
                            label:
                                '${widget.isJapanese ? '${date.year}年${date.month}月${date.day}日' : '${_englishMonths[date.month - 1]} ${date.day}, ${date.year}'}${isToday ? (widget.isJapanese ? '、今日' : ', today') : ''}',
                            child: InkWell(
                              customBorder: const CircleBorder(),
                              onTap: isEnabled
                                  ? () => widget.onDateChanged(date)
                                  : null,
                              child: Center(
                                child: Container(
                                  width: 36,
                                  height: 36,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? palette.accent
                                        : Colors.transparent,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: indicatorBorder,
                                      width: 1.5,
                                    ),
                                  ),
                                  child: Text(
                                    '$dayNumber',
                                    style: TextStyle(
                                      color: !isEnabled
                                          ? palette.secondaryText.withOpacity(
                                              0.45,
                                            )
                                          : isSelected
                                          ? palette.onAccent
                                          : isToday
                                          ? palette.accent
                                          : palette.text,
                                      fontSize: 14,
                                      fontWeight: isSelected || isToday
                                          ? FontWeight.w600
                                          : FontWeight.normal,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ),
            )
          : const SizedBox(width: double.infinity, height: 0),
    );
  }
}
