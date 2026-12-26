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
  final GlobalKey? targetKey;
  final VoidCallback? onTargetTap;
  final VoidCallback? onOpenJobSettings;
  final VoidCallback? onOpenShiftAdd;

  const PayrollTutorialOverlay({
    super.key,
    required this.isJapanese,
    required this.onSkip,
    required this.onDone,
    this.targetKey,
    this.onTargetTap,
    this.onOpenJobSettings,
    this.onOpenShiftAdd,
  });

  @override
  State<PayrollTutorialOverlay> createState() => _PayrollTutorialOverlayState();
}

class _PayrollTutorialOverlayState extends State<PayrollTutorialOverlay> {
  Rect? _targetRect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateTargetRect());
  }

  @override
  void didUpdateWidget(PayrollTutorialOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateTargetRect());
  }

  void _updateTargetRect() {
    final context = widget.targetKey?.currentContext;
    if (context == null) return;
    final box = context.findRenderObject() as RenderBox?;
    if (box == null || !box.hasSize) return;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    if (mounted && rect != _targetRect) setState(() => _targetRect = rect);
  }

  Future<void> _handleSkip() async {
    await PayrollTutorialController.instance.skip();
    widget.onSkip();
  }

  @override
  Widget build(BuildContext context) {
    final step = PayrollTutorialController.instance.step.clamp(1, 4);
    final title = widget.isJapanese
        ? switch (step) {
            1 => '勤務先を登録',
            2 => '新規勤務先を追加',
            3 => 'シフトを追加',
            _ => '給料・目標を確認',
          }
        : switch (step) {
            1 => 'Add a Job',
            2 => 'Add a New Job',
            3 => 'Add a Shift',
            _ => 'Review Earnings',
          };
    final instruction = widget.isJapanese
        ? switch (step) {
            1 => '右上の歯車アイコンをタップ',
            2 => '＋ 新規勤務先を追加 をタップ',
            3 => 'カレンダーへ進んでシフトを追加',
            _ => '給料の内訳と目標を確認して完了',
          }
        : switch (step) {
            1 => 'Tap the gear icon at the top right',
            2 => 'Tap + Add New Job',
            3 => 'Go to the calendar and add a shift',
            _ => 'Review earnings and tap Done',
          };
    final skip = widget.isJapanese
        ? 'スキップ（本アカウントへ戻る）'
        : 'Skip (Return to Account)';

    final size = MediaQuery.sizeOf(context);
    final rect = _targetRect;
    var calloutTop = 96.0;
    if (rect != null) {
      calloutTop = rect.bottom + 18 < size.height - 180
          ? rect.bottom + 18
          : rect.top - 150;
      calloutTop = calloutTop.clamp(96.0, size.height - 180).toDouble();
    }

    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: CustomPaint(
                painter: _TutorialBarrierPainter(targetRect: rect),
              ),
            ),
          ),
          if (rect != null)
            Positioned(
              left: rect.left - 6,
              top: rect.top - 6,
              width: rect.width + 12,
              height: rect.height + 12,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTap: widget.onTargetTap,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.amber, width: 4),
                    borderRadius: BorderRadius.circular(
                      rect.height > rect.width ? rect.height / 2 : 14,
                    ),
                  ),
                ),
              ),
            ),
          Positioned(
            top: calloutTop,
            left: 16,
            right: 16,
            child: Container(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.amber, width: 2),
                boxShadow: const [
                  BoxShadow(
                    color: Colors.black26,
                    blurRadius: 12,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: Row(
                children: [
                  const Icon(Icons.arrow_upward, color: Colors.amber, size: 30),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '$step/4  $title',
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            fontSize: 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(instruction),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 8,
            right: 16,
            child: Material(
              color: Colors.white,
              elevation: 8,
              borderRadius: BorderRadius.circular(20),
              child: TextButton(
                onPressed: _handleSkip,
                child: Text(
                  skip,
                  style: const TextStyle(
                    color: Colors.red,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TutorialBarrierPainter extends CustomPainter {
  final Rect? targetRect;

  _TutorialBarrierPainter({required this.targetRect});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.black.withValues(alpha: 0.68);
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _TutorialBarrierPainter oldDelegate) =>
      oldDelegate.targetRect != targetRect;
}
