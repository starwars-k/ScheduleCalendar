import 'package:calendar_frontend/app_theme.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

Color _contrastOn(Color bg) =>
    ThemeData.estimateBrightnessForColor(bg) == Brightness.dark
        ? Colors.white
        : const Color(0xFF1A1A1A);

class PayrollTutorialPage extends StatefulWidget {
  const PayrollTutorialPage({
    super.key,
    required this.isJapanese,
    required this.currency,
  });

  final bool isJapanese;
  final String currency;

  @override
  State<PayrollTutorialPage> createState() => _PayrollTutorialPageState();
}

class _PayrollTutorialPageState extends State<PayrollTutorialPage> {
  int _slide = 0;
  final _frameKey = GlobalKey();
  final _gearKey = GlobalKey();
  final _addJobKey = GlobalKey();
  final _calendarAddKey = GlobalKey();
  final _shiftKey = GlobalKey();
  final _cafeJobKey = GlobalKey();
  final _ringKey = GlobalKey();
  final _earnedKey = GlobalKey();

  String _formatAmount(num amount, {bool withDecimals = false}) {
    final code = widget.currency.toUpperCase();
    if (code == 'JPY') {
      return '¥${amount.toInt().toString().replaceAllMapped(RegExp(r'(\d)(?=(\d{3})+(?!\d))'), (m) => '${m[1]},')}';
    }
    if (code == 'USD') {
      return '\$${amount.toStringAsFixed(withDecimals ? 2 : 0)}';
    }
    if (code == 'EUR') {
      return '€${amount.toStringAsFixed(withDecimals ? 2 : 0)}';
    }
    return '$code ${amount.toStringAsFixed(2)}';
  }

  GlobalKey _targetKey(int slide) {
    switch (slide) {
      case 0:
        return _gearKey;
      case 1:
        return _addJobKey;
      case 2:
        return _calendarAddKey;
      case 3:
        return _shiftKey;
      case 4:
        return _cafeJobKey;
      case 5:
        return _ringKey;
      default:
        return _earnedKey;
    }
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('payroll_tutorial_completed', true);
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _skip() => _finish();

  @override
  Widget build(BuildContext context) {
    final palette = AppThemePalette.of(context);
    final slide = _slide;

    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: palette.groupedBackground,
        body: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${slide + 1}/7',
                        style: TextStyle(
                          color: palette.text,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _skip,
                      child: Text(
                        widget.isJapanese ? 'スキップ' : 'Skip',
                        style: TextStyle(
                          color: _contrastOn(palette.surface),
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final frameWidth = constraints.maxWidth > 520
                        ? 390.0
                        : (constraints.maxWidth - 24).clamp(280.0, 390.0);
                    return Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: frameWidth,
                          maxHeight: constraints.maxHeight,
                        ),
                        child: Container(
                          width: frameWidth,
                          margin: const EdgeInsets.symmetric(horizontal: 12),
                          clipBehavior: Clip.antiAlias,
                          decoration: BoxDecoration(
                            color: palette.surface,
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: palette.hairline,
                              width: 1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.12),
                                blurRadius: 18,
                                offset: const Offset(0, 8),
                              ),
                            ],
                          ),
                          child: AbsorbPointer(
                            absorbing: true,
                            child: _PreviewWithHighlight(
                              slide: slide,
                              isJapanese: widget.isJapanese,
                              palette: palette,
                              amount: _formatAmount,
                              frameKey: _frameKey,
                              targetKey: _targetKey(slide),
                              child: _mockScreen(slide, palette),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
              _descriptionCard(palette),
              _bottomBar(palette),
            ],
          ),
        ),
      ),
    );
  }

  Widget _descriptionCard(AppThemePalette palette) {
    final item = _slideCopy()[_slide];
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.hairline),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            item.title,
            style: TextStyle(
              color: _contrastOn(palette.surface),
              fontSize: 16,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            item.description,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: _contrastOn(palette.surface).withValues(alpha: 0.72),
              fontSize: 13,
              height: 1.35,
            ),
          ),
        ],
      ),
    );
  }

  List<_SlideCopy> _slideCopy() {
    if (widget.isJapanese) {
      return const [
        _SlideCopy('勤務先設定を開く', 'まず右上の歯車アイコン（勤務先設定）から、勤務先や時給・交通費を設定します。'),
        _SlideCopy('新規勤務先を追加', '「+ 新規勤務先を追加」を押して、勤務先名・時給（または月給）・交通費・税率を登録します。'),
        _SlideCopy('イベント追加ボタン', 'カレンダー画面右上の「＋」ボタンから、シフト（勤務予定）を追加できます。'),
        _SlideCopy('勤務予定を追加を選択', '選択肢から「勤務予定を追加」を選ぶと、登録済みの勤務先と紐づいたシフトを作成できます。'),
        _SlideCopy(
          '勤務先を選択',
          '一覧から勤務先（例：Cafe Barista (Part-time)）を選び、日時・休憩時間を入力して保存すると給与に自動反映されます。',
        ),
        _SlideCopy(
          '給与計算の反映を確認',
          '給与ページでは円形グラフ・勤務時間・給料見込をまとめて確認でき、シフト追加のたびに自動で更新されます。',
        ),
        _SlideCopy('給料実績を編集', '表の「給料実績」をタップすると、振込額や手取りなどの実績金額を手動で上書き編集できます。'),
      ];
    }
    return const [
      _SlideCopy(
        'Open Job Settings',
        'Start by tapping the top-right gear icon to configure your jobs, rates, and allowances.',
      ),
      _SlideCopy(
        'Add a New Job',
        'Tap "+ Add New Job" to register the workplace name, hourly/monthly rate, transportation, and tax rate.',
      ),
      _SlideCopy(
        'Tap the Add Button',
        'From the Calendar tab, use the "+" button at the top right to add a shift.',
      ),
      _SlideCopy(
        'Choose Add Job Shift',
        'Select "Add Job Shift" from the menu to create a shift linked to one of your saved jobs.',
      ),
      _SlideCopy(
        'Select a Job',
        'Choose a job (e.g., Cafe Barista (Part-time)), set the shift time and break, and save to update payroll automatically.',
      ),
      _SlideCopy(
        'Review Calculated Pay',
        'The Payroll page shows your progress ring, hours worked, and projected pay, updating automatically with each shift.',
      ),
      _SlideCopy(
        'Edit Earned Pay',
        'Tap the "Earned" cell in the Pay by Job table to manually adjust your actual earned pay.',
      ),
    ];
  }

  Widget _bottomBar(AppThemePalette palette) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      child: Row(
        children: [
          SizedBox(
            width: 72,
            child: TextButton(
              onPressed: _slide == 0 ? null : () => setState(() => _slide--),
              child: Text(
                widget.isJapanese ? '戻る' : 'Back',
                style: TextStyle(
                  color: _slide == 0
                      ? palette.text.withValues(alpha: 0.45)
                      : palette.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          Expanded(
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: List.generate(7, (index) {
                final active = index == _slide;
                return AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  width: active ? 16 : 7,
                  height: 7,
                  margin: const EdgeInsets.symmetric(horizontal: 2),
                  decoration: BoxDecoration(
                    color: active
                        ? palette.accent
                        : palette.secondaryText.withValues(alpha: 0.58),
                    borderRadius: BorderRadius.circular(4),
                    border: active
                        ? Border.all(
                            color: _contrastOn(palette.accent).withValues(alpha: 0.55),
                            width: 1,
                          )
                        : null,
                  ),
                );
              }),
            ),
          ),
          SizedBox(
            width: 72,
            child: CupertinoButton(
              padding: EdgeInsets.zero,
              color: palette.accent,
              borderRadius: BorderRadius.circular(12),
              onPressed: _slide == 6 ? _finish : () => setState(() => _slide++),
              child: Text(
                _slide == 6
                    ? (widget.isJapanese ? '完了' : 'Done')
                    : (widget.isJapanese ? '次へ' : 'Next'),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: _contrastOn(palette.accent),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mockScreen(int slide, AppThemePalette palette) {
    switch (slide) {
      case 0:
      case 5:
      case 6:
        return _mockPayrollScreen(slide, palette);
      case 1:
        return _mockJobSettings(palette);
      case 2:
        return _mockCalendar(palette, withSheet: false);
      case 3:
        return _mockCalendar(palette, withSheet: true);
      default:
        return _mockJobSelector(palette);
    }
  }

  Widget _mockHeader(
    String title,
    AppThemePalette palette, {
    Widget? trailing,
  }) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Row(
        children: [
          Expanded(
            child: Text(
              title,
              style: TextStyle(
                color: palette.text,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (trailing != null) trailing,
        ],
      ),
    );
  }

  Widget _mockPayrollScreen(int slide, AppThemePalette palette) {
    final ja = widget.isJapanese;
    return Stack(
      key: ValueKey(slide),
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            _mockHeader(
              ja ? '給与計算' : 'Payroll',
              palette,
              trailing: Container(
                key: _gearKey,
                width: 34,
                height: 34,
                alignment: Alignment.center,
                child: Icon(CupertinoIcons.gear, color: palette.accent),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 7),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: palette.surface,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: Text(
                        ja ? 'Yearly  /  Monthly' : 'Yearly  /  Monthly',
                        style: TextStyle(fontSize: 12, color: palette.text),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: palette.accent.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      ja ? '目標達成' : 'Goal',
                      style: TextStyle(fontSize: 11, color: palette.accent),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            if (slide == 6)
              Expanded(child: _mockPayTable(palette, _earnedKey))
            else
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                  child: Column(
                    children: [
                      Container(
                        key: _ringKey,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            Text(
                              ja ? '今日までの給料' : 'Earned to date',
                              style: TextStyle(
                                color: palette.secondaryText,
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(height: 6),
                            SizedBox(
                              width: 104,
                              height: 104,
                              child: Stack(
                                alignment: Alignment.center,
                                children: [
                                  SizedBox(
                                    width: 104,
                                    height: 104,
                                    child: CircularProgressIndicator(
                                      value: slide == 5 ? 0.72 : 0.42,
                                      strokeWidth: 10,
                                      color: palette.accent,
                                      backgroundColor:
                                          palette.text.withValues(alpha: 0.16),
                                    ),
                                  ),
                                  Text(
                                    _formatAmount(slide == 5 ? 28800 : 16800),
                                    style: TextStyle(
                                      color: palette.text,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Expanded(
                                  child: _metric(
                                    ja ? '勤務時間' : 'Hours',
                                    '18.5h',
                                    palette,
                                  ),
                                ),
                                Expanded(
                                  child: _metric(
                                    ja ? '給料見込' : 'Projected',
                                    _formatAmount(28800),
                                    palette,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      _mockPayTable(palette, _earnedKey),
                    ],
                  ),
                ),
              ),
            _mockBottomTabs(palette, selected: 2),
          ],
        ),
      ],
    );
  }

  Widget _metric(String label, String value, AppThemePalette palette) {
    return Column(
      children: [
        Text(
          label,
          style: TextStyle(color: palette.secondaryText, fontSize: 11),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: TextStyle(color: palette.text, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }

  Widget _mockPayTable(AppThemePalette palette, Key earnedKey) {
    final ja = widget.isJapanese;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            ja ? '勤務先別給与' : 'PAY BY JOB',
            style: TextStyle(
              color: palette.secondaryText,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            ja
                ? '勤務先 | 給与 | 時間 | 結果 | 給料実績'
                : 'Job | Rate | Hours | Projected | Earned',
            style: TextStyle(
              color: palette.text,
              fontSize: 9,
              fontWeight: FontWeight.w700,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          const Divider(height: 10),
          Row(
            children: [
              const Expanded(
                flex: 3,
                child: Text(
                  'Cafe Barista',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10),
                ),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  _formatAmount(1550),
                  style: const TextStyle(fontSize: 10),
                ),
              ),
              const Expanded(
                flex: 1,
                child: Text('18h', style: TextStyle(fontSize: 10)),
              ),
              Expanded(
                flex: 2,
                child: Text(
                  _formatAmount(28800),
                  style: const TextStyle(fontSize: 10),
                ),
              ),
              Expanded(
                flex: 2,
                child: Container(
                  key: earnedKey,
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  decoration: BoxDecoration(
                    color: palette.accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    _formatAmount(26800),
                    style: TextStyle(
                      fontSize: 10,
                      color: palette.accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _mockJobSettings(AppThemePalette palette) {
    final ja = widget.isJapanese;
    return Column(
      children: [
        _mockHeader(ja ? '給与・仕事設定' : 'Job Settings', palette),
        const SizedBox(height: 8),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  children: [
                    Icon(CupertinoIcons.briefcase_fill, size: 20),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Cafe Barista (Part-time)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Container(
            key: _addJobKey,
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 13),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: palette.accent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              ja ? '+ 新規勤務先を追加' : '+ Add New Job',
              style: TextStyle(
                color: _contrastOn(palette.accent),
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _mockCalendar(AppThemePalette palette, {required bool withSheet}) {
    final ja = widget.isJapanese;
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            _mockHeader(
              ja ? '2026年12月' : 'December 2026',
              palette,
              trailing: Container(
                key: _calendarAddKey,
                width: 34,
                height: 34,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: palette.accent,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  CupertinoIcons.add,
                  color: Colors.white,
                  size: 20,
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: GridView.builder(
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: 35,
                  itemBuilder: (context, index) {
                    final day = index - 1;
                    final chip = day == 26;
                    return Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: chip
                            ? palette.accent.withValues(alpha: 0.12)
                            : palette.surface,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        day < 1 || day > 31 ? '' : '$day',
                        style: TextStyle(fontSize: 10, color: palette.text),
                      ),
                    );
                  },
                ),
              ),
            ),
            _mockBottomTabs(palette, selected: 0),
          ],
        ),
        if (withSheet)
          Align(
            alignment: Alignment.bottomCenter,
            child: Container(
              margin: const EdgeInsets.fromLTRB(10, 0, 10, 54),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(18),
                boxShadow: const [
                  BoxShadow(color: Colors.black26, blurRadius: 12),
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _choiceRow(
                    CupertinoIcons.calendar,
                    ja ? '予定を追加' : 'Add Event',
                    palette,
                  ),
                  const Divider(height: 16),
                  _choiceRow(
                    CupertinoIcons.briefcase_fill,
                    ja ? '勤務予定を追加' : 'Add Job Shift',
                    palette,
                    targetKey: _shiftKey,
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _choiceRow(
    IconData icon,
    String label,
    AppThemePalette palette, {
    Key? targetKey,
  }) {
    return Container(
      key: targetKey,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: palette.groupedBackground,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: palette.accent),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                color: palette.text,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _mockJobSelector(AppThemePalette palette) {
    final ja = widget.isJapanese;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        _mockCalendar(palette, withSheet: false),
        Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 120),
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                ja ? '勤務先を選択' : 'Select a Job',
                style: TextStyle(
                  color: palette.text,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 10),
              Container(
                key: _cafeJobKey,
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: palette.groupedBackground,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  'Cafe Barista (Part-time)',
                  style: TextStyle(
                    color: palette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Opacity(
                opacity: 0.35,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: palette.groupedBackground,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text('Convenience Store'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _mockBottomTabs(AppThemePalette palette, {required int selected}) {
    final ja = widget.isJapanese;
    final labels = ja
        ? ['カレンダー', 'タスク', '給与', '設定']
        : ['Calendar', 'Tasks', 'Payroll', 'Settings'];
    final icons = [
      CupertinoIcons.calendar,
      CupertinoIcons.check_mark_circled,
      CupertinoIcons.money_dollar,
      CupertinoIcons.gear,
    ];
    return Container(
      height: 54,
      decoration: BoxDecoration(
        color: palette.surface,
        border: Border(top: BorderSide(color: palette.hairline)),
      ),
      child: Row(
        children: List.generate(labels.length, (index) {
          final active = index == selected;
          return Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  icons[index],
                  size: 18,
                  color: active ? palette.accent : palette.secondaryText,
                ),
                const SizedBox(height: 2),
                Text(
                  labels[index],
                  style: TextStyle(
                    fontSize: 9,
                    color: active ? palette.accent : palette.secondaryText,
                    fontWeight: active ? FontWeight.w700 : FontWeight.normal,
                  ),
                ),
              ],
            ),
          );
        }),
      ),
    );
  }
}

class _SlideCopy {
  final String title;
  final String description;
  const _SlideCopy(this.title, this.description);
}

class _PreviewWithHighlight extends StatefulWidget {
  const _PreviewWithHighlight({
    required this.slide,
    required this.isJapanese,
    required this.palette,
    required this.amount,
    required this.child,
    required this.frameKey,
    required this.targetKey,
  });

  final int slide;
  final bool isJapanese;
  final AppThemePalette palette;
  final String Function(num amount, {bool withDecimals}) amount;
  final Widget child;
  final GlobalKey frameKey;
  final GlobalKey targetKey;

  @override
  State<_PreviewWithHighlight> createState() =>
      _PreviewWithHighlightState();
}

class _PreviewWithHighlightState extends State<_PreviewWithHighlight> {
  Rect? _rect;
  Size _lastSize = Size.zero;
  int _lastSlide = -1;
  bool _lastIsJapanese = false;

  @override
  void didUpdateWidget(covariant _PreviewWithHighlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.slide != widget.slide ||
        oldWidget.isJapanese != widget.isJapanese ||
        oldWidget.targetKey != widget.targetKey ||
        oldWidget.frameKey != widget.frameKey) {
      _rect = null;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
  }

  void _measure() {
    if (!mounted) return;
    final frameContext = widget.frameKey.currentContext;
    final targetContext = widget.targetKey.currentContext;
    if (frameContext == null || targetContext == null) return;
    final frameBox = frameContext.findRenderObject();
    final targetBox = targetContext.findRenderObject();
    if (frameBox is! RenderBox ||
        targetBox is! RenderBox ||
        !frameBox.hasSize ||
        !targetBox.hasSize) {
      return;
    }
    final frameOrigin = frameBox.localToGlobal(Offset.zero);
    final targetOrigin = targetBox.localToGlobal(Offset.zero);
    final targetSize = targetBox.size;
    final frameSize = frameBox.size;
    var rect = Rect.fromLTWH(
      targetOrigin.dx - frameOrigin.dx - 3,
      targetOrigin.dy - frameOrigin.dy - 3,
      targetSize.width + 6,
      targetSize.height + 6,
    );
    rect = Rect.fromLTWH(
      rect.left.clamp(0, frameSize.width - rect.width).toDouble(),
      rect.top.clamp(0, frameSize.height - rect.height).toDouble(),
      rect.width.clamp(0, frameSize.width).toDouble(),
      rect.height.clamp(0, frameSize.height).toDouble(),
    );
    if (_rect != rect) {
      setState(() => _rect = rect);
    }
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(constraints.maxWidth, constraints.maxHeight);
        if (size != _lastSize ||
            widget.slide != _lastSlide ||
            widget.isJapanese != _lastIsJapanese) {
          _lastSize = size;
          _lastSlide = widget.slide;
          _lastIsJapanese = widget.isJapanese;
          WidgetsBinding.instance.addPostFrameCallback((_) => _measure());
        }
        final surfaceBrightness =
            ThemeData.estimateBrightnessForColor(widget.palette.groupedBackground);
        final scrimOpacity =
            surfaceBrightness == Brightness.dark ? 0.62 : 0.52;
        return Stack(
          key: widget.frameKey,
          fit: StackFit.expand,
          children: [
            widget.child,
            IgnorePointer(
              child: CustomPaint(
                size: Size.infinite,
                painter: _CutoutScrimPainter(
                  frameRect: Rect.fromLTWH(0, 0, size.width, size.height),
                  targetRect: _rect,
                  opacity: scrimOpacity,
                ),
              ),
            ),
            if (_rect != null)
              IgnorePointer(
                child: Stack(
                  children: [
                    Positioned(
                      left: _rect!.left,
                      top: _rect!.top,
                      width: _rect!.width,
                      height: _rect!.height,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: const Color(0xFFFFFFFF),
                            width: 3,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFFFFD54F).withValues(alpha: 0.75),
                              blurRadius: 8,
                              spreadRadius: 1,
                            ),
                          ],
                        ),
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(9),
                            border: Border.all(
                              color: const Color(0xFFFFD54F),
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                    _arrowBadge(_rect!, size.width, size.height),
                  ],
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _arrowBadge(Rect rect, double width, double height) {
    const badgeSize = 36.0;
    const gap = 10.0;
    IconData icon;
    double left;
    double top;

    if (rect.left >= badgeSize + gap) {
      icon = CupertinoIcons.arrow_right;
      left = rect.left - badgeSize - gap;
      top = rect.top + (rect.height - badgeSize) / 2;
    } else if (rect.top >= badgeSize + gap) {
      icon = CupertinoIcons.arrow_down;
      left = rect.center.dx - badgeSize / 2;
      top = rect.top - badgeSize - gap;
    } else if (rect.right + badgeSize + gap <= width) {
      icon = CupertinoIcons.arrow_left;
      left = rect.right + gap;
      top = rect.top + (rect.height - badgeSize) / 2;
    } else {
      icon = CupertinoIcons.arrow_up;
      left = rect.center.dx - badgeSize / 2;
      top = rect.bottom + gap;
    }

    left = left.clamp(8.0, (width - badgeSize - 8).clamp(8.0, width)).toDouble();
    top = top.clamp(8.0, (height - badgeSize - 8).clamp(8.0, height)).toDouble();
    return Positioned(
      left: left,
      top: top,
      width: badgeSize,
      height: badgeSize,
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFFFC107),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 2),
          boxShadow: const [
            BoxShadow(
              color: Color(0x66000000),
              blurRadius: 6,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Icon(
          icon,
          color: const Color(0xFF1A1A1A),
          size: 22,
        ),
      ),
    );
  }
}

class _CutoutScrimPainter extends CustomPainter {
  const _CutoutScrimPainter({
    required this.frameRect,
    required this.targetRect,
    required this.opacity,
  });

  final Rect frameRect;
  final Rect? targetRect;
  final double opacity;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(frameRect);
    if (targetRect != null) {
      path.addRRect(
        RRect.fromRectAndRadius(
          targetRect!,
          const Radius.circular(12),
        ),
      );
    }
    canvas.drawPath(
      path,
      Paint()..color = Colors.black.withValues(alpha: opacity),
    );
  }

  @override
  bool shouldRepaint(covariant _CutoutScrimPainter oldDelegate) {
    return oldDelegate.frameRect != frameRect ||
        oldDelegate.targetRect != targetRect ||
        oldDelegate.opacity != opacity;
  }
}
