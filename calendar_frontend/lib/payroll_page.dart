import 'package:calendar_frontend/event_model.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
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

class PayrollPage extends StatefulWidget {
  final List<DailyEvent> events;
  final String currency;
  final bool isJapanese;
  final String username;
  final Future<void> Function(int year) onYearChanged;

  const PayrollPage({
    super.key,
    required this.events,
    required this.currency,
    required this.isJapanese,
    required this.username,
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

  bool get _isJapanese => widget.isJapanese;
  bool get _isYen => widget.currency == 'JPY';

  @override
  void initState() {
    super.initState();
    _loadHourlyRate();
  }

  @override
  void dispose() {
    _rateController.dispose();
    super.dispose();
  }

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

  List<DailyEvent> get _monthShifts {
    return widget.events.where((event) {
        if (calculateWorkShiftHours(event) <= 0) return false;
        final start = event.displayStartTime;
        return start != null &&
            start.year == _month.year &&
            start.month == _month.month;
      }).toList()
      ..sort((a, b) => a.displayStartTime!.compareTo(b.displayStartTime!));
  }

  String _formatMoney(double amount) {
    return NumberFormat.currency(
      locale: _isJapanese ? 'ja_JP' : 'en_US',
      name: widget.currency,
      symbol: _isYen ? '¥' : '\$',
      decimalDigits: _isYen ? 0 : 2,
    ).format(amount);
  }

  String _formatDate(DateTime date) => _isJapanese
      ? DateFormat('M月d日 (E)', 'ja').format(date)
      : DateFormat('EEE, MMM d').format(date);

  String _formatTime(DateTime date) => DateFormat('HH:mm').format(date);

  Future<void> _changeMonth(int offset) async {
    final nextMonth = DateTime(_month.year, _month.month + offset);
    final yearChanged = nextMonth.year != _month.year;
    setState(() => _month = nextMonth);
    if (yearChanged) await widget.onYearChanged(nextMonth.year);
  }

  @override
  Widget build(BuildContext context) {
    final shifts = _monthShifts;
    final totalHours = shifts.fold<double>(
      0,
      (total, event) => total + calculateWorkShiftHours(event),
    );
    final totalPay = totalHours * _hourlyRate;
    final monthTitle = _isJapanese
        ? DateFormat('yyyy年M月', 'ja').format(_month)
        : DateFormat('MMMM yyyy').format(_month);

    return Container(
      color: _appleGroupedBg,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          Row(
            children: [
              CupertinoButton(
                padding: const EdgeInsets.all(8),
                minSize: 36,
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
                minSize: 36,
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
                  _isJapanese ? '今月の見込み' : 'MONTHLY ESTIMATE',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  _formatMoney(totalPay),
                  style: const TextStyle(
                    fontSize: 32,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _isJapanese
                      ? '${totalHours.toStringAsFixed(2)} 時間 • ${shifts.length} シフト'
                      : '${totalHours.toStringAsFixed(2)} hours • ${shifts.length} shifts',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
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
                  _isJapanese ? '時給' : 'HOURLY RATE',
                  style: const TextStyle(
                    color: _appleSecondaryLabel,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.5,
                  ),
                ),
                Row(
                  children: [
                    Text(
                      _isYen ? '¥' : '\$',
                      style: const TextStyle(fontSize: 20),
                    ),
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
          const SizedBox(height: 22),
          Text(
            _isJapanese ? '勤務シフト' : 'WORK SHIFTS',
            style: const TextStyle(
              color: _appleSecondaryLabel,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          if (shifts.isEmpty)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                _isJapanese
                    ? 'この月の勤務シフトはありません。カレンダーで「Job」予定を追加してください。'
                    : 'No work shifts this month. Add calendar events with the “Job” type to estimate pay.',
                style: const TextStyle(
                  color: _appleSecondaryLabel,
                  height: 1.4,
                ),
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
                  for (var index = 0; index < shifts.length; index++) ...[
                    _buildShiftRow(shifts[index]),
                    if (index < shifts.length - 1)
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
                ? '予定された Job シフトと時給から算出した税引前の概算です。'
                : 'Estimate uses scheduled Job shifts and your hourly rate; taxes and deductions are not included.',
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

  Widget _buildShiftRow(DailyEvent event) {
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
