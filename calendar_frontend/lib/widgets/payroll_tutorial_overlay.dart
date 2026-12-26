import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:calendar_frontend/trial_mode_service.dart';

class PayrollTutorialController extends ChangeNotifier {
  PayrollTutorialController._();
  static final instance = PayrollTutorialController._();

  bool isActive = false;
  int step = 1;
  bool enteredFromGuide = false;
  bool _switchedToTrial = false;

  void start({required bool enteredFromGuide}) {
    this.enteredFromGuide = enteredFromGuide;
    step = 1;
    isActive = true;
    if (!TrialModeService().isTrialMode) {
      TrialModeService().startTrial();
      _switchedToTrial = true;
    }
    notifyListeners();
  }

  void advance(int nextStep) {
    if (!isActive) return;
    step = nextStep.clamp(1, 4);
    notifyListeners();
  }

  Future<void> skip() async {
    if (_switchedToTrial) {
      TrialModeService().exitTrial();
    }
    _switchedToTrial = false;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('payroll_tutorial_completed', true);
    isActive = false;
    enteredFromGuide = false;
    step = 1;
    notifyListeners();
  }

  Future<void> finish() => skip();
}

class PayrollTutorialOverlay extends StatefulWidget {
  final bool isJapanese;
  final VoidCallback onSkip;
  final VoidCallback onDone;
  final VoidCallback? onOpenJobSettings;
  final VoidCallback? onOpenShiftAdd;

  const PayrollTutorialOverlay({
    super.key,
    required this.isJapanese,
    required this.onSkip,
    required this.onDone,
    this.onOpenJobSettings,
    this.onOpenShiftAdd,
  });

  @override
  State<PayrollTutorialOverlay> createState() => _PayrollTutorialOverlayState();
}

class _PayrollTutorialOverlayState extends State<PayrollTutorialOverlay> {
  int _step = 0;

  static const _englishTitles = [
    'Add a Job',
    'Log Your Shifts',
    'Track Earnings & Goals',
  ];
  static const _englishDescriptions = [
    "Tap the gear icon at the top right to add your workplace, hourly rate, and allowances.",
    "Create an event with type 'Job' on the calendar to automatically calculate your shifts.",
    'Switch between Yearly and Monthly views to check earnings to date, hours worked, projected pay, and your goal.',
  ];
  static const _japaneseTitles = [
    '勤務先を登録',
    'シフトを追加',
    '給料・目標を確認',
  ];
  static const _japaneseDescriptions = [
    '右上の歯車アイコンから勤務先・時給・交通費を登録できます。',
    'カレンダーで種別「仕事 (Job)」を選んでシフトを登録すると自動で集計されます。',
    '「年収 / 月給」の切り替えや、今日までの給料・勤務時間・給料見込・目標金額を確認できます。',
  ];

  @override
  Widget build(BuildContext context) {
    final titles = widget.isJapanese ? _japaneseTitles : _englishTitles;
    final descriptions =
        widget.isJapanese ? _japaneseDescriptions : _englishDescriptions;
    final skip = widget.isJapanese ? 'スキップ' : 'Skip';
    final next = widget.isJapanese ? '次へ' : 'Next';
    final done = widget.isJapanese ? '完了' : 'Done';
    final openJobSettings =
        widget.isJapanese ? '歯車アイコンをタップ' : 'Tap the gear icon';
    final openShiftAdd =
        widget.isJapanese ? 'カレンダーへ進む' : 'Go to Calendar';

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              '${_step + 1}/3',
              textAlign: TextAlign.right,
              style: Theme.of(context).textTheme.labelMedium,
            ),
            const SizedBox(height: 12),
            Text(
              titles[_step],
              style: Theme.of(context).textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 12),
            Text(
              descriptions[_step],
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            Row(
              children: [
                TextButton(
                  onPressed: widget.onSkip,
                  child: Text(skip),
                ),
                const Spacer(),
                if (_step == 0)
                  ElevatedButton(
                    onPressed: null,
                    child: Text(openJobSettings),
                  )
                else if (_step == 1) ...[
                  if (widget.onOpenShiftAdd != null)
                    ElevatedButton(
                      onPressed: widget.onOpenShiftAdd,
                      child: Text(openShiftAdd),
                    ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: () => setState(() => _step++),
                    child: Text(next),
                  ),
                ] else
                  ElevatedButton(
                    onPressed: widget.onDone,
                    child: Text(done),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
