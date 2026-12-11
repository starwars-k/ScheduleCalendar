import 'dart:math' as math;
import 'package:flutter/material.dart';

Future<void> showBirthdayCelebrationDialog(
  BuildContext context, {
  required String username,
  required bool isJapanese,
  String? age,
}) => showDialog<void>(
  context: context,
  barrierDismissible: false,
  builder: (_) =>
      _BirthdayDialog(username: username, isJapanese: isJapanese, age: age),
);

class _BirthdayDialog extends StatefulWidget {
  final String username;
  final bool isJapanese;
  final String? age;
  const _BirthdayDialog({
    required this.username,
    required this.isJapanese,
    this.age,
  });
  @override
  State<_BirthdayDialog> createState() => _BirthdayDialogState();
}

class _BirthdayDialogState extends State<_BirthdayDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      Positioned.fill(
        child: CustomPaint(painter: _ConfettiPainter(_controller)),
      ),
      Center(
        child: AlertDialog(
          title: const Text('🎉'),
          content: Text(
            widget.isJapanese
                ? '${widget.username}さん、お誕生日おめでとうございます！'
                : 'Happy Birthday ${widget.username}!',
          ),
          actions: [
            if (widget.age != null)
              Text(widget.isJapanese ? '${widget.age}歳' : 'Age ${widget.age}'),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(widget.isJapanese ? '閉じる' : 'OK'),
            ),
          ],
        ),
      ),
    ],
  );
}

class _ConfettiPainter extends CustomPainter {
  final Animation<double> animation;
  _ConfettiPainter(this.animation) : super(repaint: animation);
  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(7);
    for (var i = 0; i < 80; i++) {
      final x = random.nextDouble() * size.width;
      final y =
          (random.nextDouble() * size.height + animation.value * size.height) %
          size.height;
      final paint = Paint()
        ..color = [Colors.pink, Colors.amber, Colors.blue, Colors.green][i % 4];
      canvas.drawRect(Rect.fromLTWH(x, y, 5, 10), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => true;
}
