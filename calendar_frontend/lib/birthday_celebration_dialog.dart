import 'dart:math' as math;
import 'package:flutter/material.dart';

Future<void> showBirthdayCelebrationDialog(
  BuildContext context, {
  required String username,
  required bool isJapanese,
  String? age,
}) => showGeneralDialog<void>(
  context: context,
  barrierDismissible: false,
  barrierColor: Colors.transparent,
  transitionDuration: const Duration(milliseconds: 350),
  pageBuilder: (dialogContext, animation, secondaryAnimation) =>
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
        child: ColoredBox(color: Colors.black.withValues(alpha: 0.48)),
      ),
      Positioned.fill(
        child: IgnorePointer(
          child: CustomPaint(painter: _ConfettiPainter(_controller)),
        ),
      ),
      Center(
        child: SizedBox(
          width: math.min(440.0, MediaQuery.sizeOf(context).width - 32),
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: DecoratedBox(
                  decoration: const BoxDecoration(
                    gradient: RadialGradient(
                      colors: [
                        Color(0xDDF7D794),
                        Color(0x99E8A5C1),
                        Color(0x334A2A3A),
                        Colors.transparent,
                      ],
                      stops: [0.0, 0.42, 0.72, 1.0],
                    ),
                  ),
                ),
              ),
              Container(
                margin: const EdgeInsets.all(24),
                padding: const EdgeInsets.fromLTRB(28, 28, 28, 24),
                decoration: BoxDecoration(
                  color: const Color(0xE61A1519),
                  borderRadius: BorderRadius.circular(28),
                  border: Border.all(
                    width: 1.5,
                    color: Colors.white.withValues(alpha: 0.42),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0x66F7D794),
                      blurRadius: 32,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text('🎉', style: TextStyle(fontSize: 58)),
                    const SizedBox(height: 10),
                    Text(
                      widget.isJapanese
                          ? '${widget.username}さん、お誕生日おめでとうございます！'
                          : 'Happy Birthday ${widget.username}!',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                        height: 1.35,
                      ),
                    ),
                    if (widget.age != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0x33F7D794),
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(
                            color: const Color(0xAAF7D794),
                          ),
                        ),
                        child: Text(
                          widget.isJapanese ? '${widget.age}歳' : 'Age ${widget.age}',
                          style: const TextStyle(
                            color: Color(0xFFFFE7A3),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF2A1A12),
                        backgroundColor: const Color(0xFFF5D79A),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 12,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                      ),
                      child: Text(widget.isJapanese ? '閉じる' : 'OK'),
                    ),
                  ],
                ),
              ),
              Positioned.fill(
                child: IgnorePointer(
                  child: CustomPaint(painter: _ShimmerPainter(_controller)),
                ),
              ),
            ],
          ),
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
    const colors = [
      Color(0xFFF7D794),
      Color(0xFFE8C07B),
      Color(0xFFFFB36B),
      Color(0xFFF19BA8),
      Color(0xFFFF8066),
      Color(0xFF74C8E8),
      Color(0xFF58BFA8),
      Color(0xFFE9A43A),
    ];
    for (var i = 0; i < 95; i++) {
      final x = random.nextDouble() * size.width;
      final speed = 0.35 + random.nextDouble() * 0.75;
      final y =
          (random.nextDouble() * size.height +
              animation.value * size.height * speed) %
          size.height;
      final width = 4 + random.nextDouble() * 7;
      final height = 8 + random.nextDouble() * 14;
      final tumble = random.nextDouble() * math.pi * 2 +
          animation.value * math.pi * (1.2 + random.nextDouble());
      final sx = (math.cos(tumble) * 0.65 + 0.35).abs();
      canvas.save();
      canvas.translate(x, y);
      canvas.scale(sx, 1);
      canvas.rotate(tumble * 0.35);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(center: Offset.zero, width: width, height: height),
          const Radius.circular(2),
        ),
        Paint()..color = colors[i % colors.length].withValues(alpha: 0.9),
      );
      canvas.restore();
    }
    for (var i = 0; i < 55; i++) {
      final x = random.nextDouble() * size.width;
      final y =
          (random.nextDouble() * size.height +
              animation.value * size.height * (0.18 + random.nextDouble() * 0.3)) %
          size.height;
      final twinkle = 0.45 + (math.sin(animation.value * math.pi * 2 +
              i * 0.75) *
          0.5 +
          0.5) *
          0.55;
      final radius = 3 + random.nextDouble() * 4;
      final glow = Paint()
        ..color = const Color(0xFFFFE5A3).withValues(alpha: 0.22 * twinkle)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5);
      canvas.drawCircle(Offset(x, y), radius * 2.2, glow);
      final path = Path()
        ..moveTo(x, y - radius * 1.8)
        ..quadraticBezierTo(x + radius * 0.25, y - radius * 0.25, x + radius * 1.8, y)
        ..quadraticBezierTo(x + radius * 0.25, y + radius * 0.25, x, y + radius * 1.8)
        ..quadraticBezierTo(x - radius * 0.25, y + radius * 0.25, x - radius * 1.8, y)
        ..quadraticBezierTo(x - radius * 0.25, y - radius * 0.25, x, y - radius * 1.8);
      canvas.drawPath(
        path,
        Paint()..color = const Color(0xFFFFEFC2).withValues(alpha: twinkle),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) => true;
}

class _ShimmerPainter extends CustomPainter {
  final Animation<double> animation;
  _ShimmerPainter(this.animation) : super(repaint: animation);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Rect.fromLTWH(24, 24, size.width - 48, size.height - 48);
    final rrect = RRect.fromRectAndRadius(
      rect,
      const Radius.circular(28),
    );
    final gradient = SweepGradient(
      center: Alignment.center,
      startAngle: animation.value * math.pi * 2,
      colors: const [
        Colors.transparent,
        Colors.transparent,
        Color(0x80FFF1B8),
        Color(0xFFF8E7B4),
        Colors.transparent,
        Colors.transparent,
      ],
      stops: const [0.0, 0.55, 0.68, 0.78, 0.91, 1.0],
    );
    final paint = Paint()
      ..shader = gradient.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    canvas.drawRRect(rrect, paint);
  }

  @override
  bool shouldRepaint(covariant _ShimmerPainter oldDelegate) => true;
}
