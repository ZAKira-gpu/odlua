// ─────────────────────────────────────────
// Onboarding Symbol & Background Painters
// Implements the Logo-O with linear gradient (#DCE5D2 → #33604A)
// and animated Saffron Crescent Arc (25% → 50% → 75% → 100%).
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:odlua/layout/onboarding/onboarding_symbol_paths.dart';

/// Fast SVG path parser for polygon/path commands (M, L, Z).
Path parseSvgPath(String d) {
  final path = Path()..fillType = PathFillType.evenOdd;
  final regExp = RegExp(r'([MLZ])|([+-]?(?:\d*\.\d+|\d+)(?:[eE][+-]?\d+)?)');
  final matches = regExp.allMatches(d);

  String currentCmd = '';
  final coords = <double>[];

  for (final m in matches) {
    final str = m.group(0)!;
    if (str == 'M' || str == 'L' || str == 'Z') {
      currentCmd = str;
      if (str == 'Z') {
        path.close();
      }
    } else {
      coords.add(double.parse(str));
      if (currentCmd == 'M' && coords.length == 2) {
        path.moveTo(coords[0], coords[1]);
        coords.clear();
        currentCmd = 'L';
      } else if (currentCmd == 'L' && coords.length == 2) {
        path.lineTo(coords[0], coords[1]);
        coords.clear();
      }
    }
  }
  return path;
}

final Path _cachedOBodyPath = parseSvgPath(kOnboardingPathOBody);
final Path _cachedArcPath = parseSvgPath(kOnboardingPathSaffronArc);

/// Custom painter for the big Odlua Logo-O on onboarding screens
class OnboardingLogoPainter extends CustomPainter {
  final double arcProgress; // 0.25 on S1, 0.50 on S2, 0.75 on S3, 1.0 on S4

  OnboardingLogoPainter({required this.arcProgress});

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    // Scale from 1024x1024 viewBox down to size.width x size.height
    final scale = size.width / 1024.0;
    canvas.scale(scale, scale);

    // 1. O-Body with Linear Gradient from top-left #DCE5D2 to bottom #33604A
    // Direction x 0 → 0.3, y 0 → 1
    final oGradient = const LinearGradient(
      begin: Alignment(-1.0, -1.0),
      end: Alignment(-0.4, 1.0),
      colors: [Color(0xFFDCE5D2), Color(0xFF33604A)],
    ).createShader(const Rect.fromLTWH(0, 0, 1024, 1024));

    final oPaint = Paint()
      ..shader = oGradient
      ..style = PaintingStyle.fill;

    canvas.drawPath(_cachedOBodyPath, oPaint);

    // 2. Base Saffron Arc (25% opacity always visible)
    final arcBasePaint = Paint()
      ..color = const Color(0xFFF4B14C).withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;

    canvas.drawPath(_cachedArcPath, arcBasePaint);

    // 3. Active Saffron Arc (reveals left to right from x=41.0 to 801.2)
    final revealWidth = (801.2 - 41.0) * arcProgress.clamp(0.0, 1.0);
    final clipRect = Rect.fromLTWH(0, 0, 41.0 + revealWidth, 1024);

    canvas.save();
    canvas.clipRect(clipRect);

    final arcActivePaint = Paint()
      ..color = const Color(0xFFF4B14C)
      ..style = PaintingStyle.fill;

    canvas.drawPath(_cachedArcPath, arcActivePaint);
    canvas.restore();

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant OnboardingLogoPainter oldDelegate) {
    return oldDelegate.arcProgress != arcProgress;
  }
}

/// 5 Saffron background dots with decorative halos as per SPEZIFIKATION.md
class OnboardingBackgroundDots extends StatelessWidget {
  const OnboardingBackgroundDots({super.key});

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: CustomPaint(
        size: Size.infinite,
        painter: _BackgroundDotsPainter(),
      ),
    );
  }
}

class _BackgroundDotsPainter extends CustomPainter {
  const _BackgroundDotsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dotPaint = Paint()
      ..color = const Color(0xFFF4B14C)
      ..style = PaintingStyle.fill;

    final haloPaint = Paint()
      ..color = const Color(0xFFF4B14C).withValues(alpha: 0.25)
      ..style = PaintingStyle.fill;

    final scaleX = size.width / 390.0;
    final scaleY = size.height / 844.0;

    // Dot 1: (38, 125) with halo radius 10
    final p1 = Offset(38 * scaleX, 125 * scaleY);
    canvas.drawCircle(p1, 10, haloPaint);
    canvas.drawCircle(p1, 3.5, dotPaint);

    // Dot 2: (361, 193) radius 4
    final p2 = Offset(361 * scaleX, 193 * scaleY);
    canvas.drawCircle(p2, 4, dotPaint);

    // Dot 3: (350, 310) radius 3
    final p3 = Offset(350 * scaleX, 310 * scaleY);
    canvas.drawCircle(p3, 3, dotPaint);

    // Dot 4: (338, 442) with halo radius 10
    final p4 = Offset(338 * scaleX, 442 * scaleY);
    canvas.drawCircle(p4, 10, haloPaint);
    canvas.drawCircle(p4, 3.5, dotPaint);

    // Dot 5: (32, 468) radius 3
    final p5 = Offset(32 * scaleX, 468 * scaleY);
    canvas.drawCircle(p5, 3, dotPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
