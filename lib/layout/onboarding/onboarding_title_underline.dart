// ─────────────────────────────────────────
// Onboarding Title with Saffron Underline
// Implements: title_before + title_highlight (with 4.5 pt Saffron brush stroke underneath) + title_after
// ─────────────────────────────────────────

import 'package:flutter/material.dart';

class OnboardingTitleWithUnderline extends StatelessWidget {
  final String before;
  final String highlight;
  final String after;
  final bool isArabic;

  const OnboardingTitleWithUnderline({
    super.key,
    required this.before,
    required this.highlight,
    required this.after,
    this.isArabic = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleStyle = TextStyle(
      fontSize: 29,
      fontWeight: FontWeight.w900,
      color: const Color(0xFF173B2F),
      height: isArabic ? 1.35 : 1.12,
      letterSpacing: isArabic ? 0.0 : -0.6,
    );

    return Text.rich(
      TextSpan(
        style: titleStyle,
        children: [
          if (before.isNotEmpty) TextSpan(text: before),
          if (highlight.isNotEmpty)
            WidgetSpan(
              alignment: PlaceholderAlignment.baseline,
              baseline: TextBaseline.alphabetic,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  // Saffron curved brush stroke underneath the word
                  Positioned(
                    left: -2,
                    right: -2,
                    bottom: isArabic ? -2 : -3.5,
                    height: 8,
                    child: CustomPaint(
                      painter: _SaffronBrushUnderlinePainter(),
                    ),
                  ),
                  Text(
                    highlight,
                    style: titleStyle,
                  ),
                ],
              ),
            ),
          if (after.isNotEmpty) TextSpan(text: after),
        ],
      ),
      textAlign: isArabic ? TextAlign.right : TextAlign.left,
    );
  }
}

class _SaffronBrushUnderlinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFF4B14C)
      ..strokeWidth = 4.5
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..moveTo(2, size.height - 3)
      ..quadraticBezierTo(
        size.width * 0.5,
        size.height + 2.5,
        size.width - 2,
        size.height - 2,
      );

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
