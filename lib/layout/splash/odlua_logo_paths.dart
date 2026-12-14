import 'dart:math' as math;
import 'package:flutter/material.dart';

// ── Colors ───────────────────────────────────────────────────────────────────
const Color kOdluaGreen   = Color(0xFF173B2F);
const Color kOdluaCream   = Color(0xFFF7F2E2);
const Color kOdluaSaffron = Color(0xFFF4B14C);

// ── ViewBox & Center constants ───────────────────────────────────────────────
const double kLogoVbWidth  = 1200.0;
const double kLogoVbHeight = 394.0;
const Offset kLogoOCenter  = Offset(175.0, 234.8);
const double kLogoDefaultWidth  = 250.0;
const double kLogoDefaultHeight = kLogoDefaultWidth * (kLogoVbHeight / kLogoVbWidth);

/// Creates an affine 2D transform matrix scaled around [originX, originY]
/// and translated by [shiftX, shiftY].
Matrix4 createAffine2DMatrix({
  required double originX,
  required double originY,
  required double shiftX,
  required double shiftY,
  required double scale,
}) {
  return Matrix4.identity()
    ..setEntry(0, 0, scale)
    ..setEntry(1, 1, scale)
    ..setEntry(0, 3, originX * (1.0 - scale) + shiftX)
    ..setEntry(1, 3, originY * (1.0 - scale) + shiftY);
}

/// Fast SVG path parser for polygon paths (M, L, Z).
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
        currentCmd = 'L'; // Subsequent coordinates default to lineTo
      } else if (currentCmd == 'L' && coords.length == 2) {
        path.lineTo(coords[0], coords[1]);
        coords.clear();
      }
    }
  }
  return path;
}

// ── Raw SVG path strings from odlua-splash-app.html / logo-wordmark-on-dark.svg
const String _kRawPathO =
    'M271.66 140.32 L265.40 135.42 L261.29 132.84 L255.02 129.55 L247.69 126.62 '
    'L235.88 123.25 L225.68 121.36 L217.62 120.46 L208.32 120.10 L195.79 120.28 '
    'L178.44 122.25 L162.15 125.94 L149.27 130.30 L148.48 131.02 L148.91 131.55 '
    'L158.57 129.41 L170.74 127.98 L184.16 128.16 L190.42 129.05 L198.83 131.13 '
    'L208.68 134.81 L216.37 138.93 L223.71 143.62 L231.94 149.99 L240.53 158.22 '
    'L250.41 169.85 L255.67 177.36 L261.64 187.74 L266.19 198.12 L268.84 207.25 '
    'L270.23 216.73 L270.41 221.20 L269.70 228.36 L267.98 235.52 L266.04 240.71 '
    'L260.82 250.55 L257.56 255.20 L251.98 262.00 L242.68 271.49 L220.13 292.24 '
    'L191.86 320.34 L185.77 325.71 L180.05 330.29 L173.25 334.80 L166.09 338.37 '
    'L159.65 340.38 L155.53 340.92 L149.63 340.92 L144.08 340.27 L138.35 338.52 '
    'L127.62 333.19 L118.67 327.03 L108.11 317.65 L98.06 306.02 L93.87 300.12 '
    'L88.43 291.35 L82.13 278.82 L77.80 266.83 L75.97 260.03 L73.93 249.48 '
    'L73.22 241.07 L73.22 233.37 L73.93 224.60 L75.15 217.09 L77.62 207.60 '
    'L80.27 199.55 L83.10 192.75 L87.53 184.16 L92.11 176.83 L97.16 169.85 '
    'L103.10 162.87 L111.33 154.64 L111.58 153.56 L110.62 153.42 L103.28 157.61 '
    'L89.68 168.24 L81.63 175.93 L75.54 182.73 L67.96 192.75 L60.87 204.21 '
    'L54.64 217.09 L50.96 227.11 L49.17 233.01 L46.38 246.08 L45.48 254.85 '
    'L45.48 264.33 L46.56 273.63 L48.27 280.79 L51.78 289.92 L55.36 296.90 '
    'L60.62 304.95 L67.31 313.36 L76.80 322.84 L87.71 331.32 L99.16 338.20 '
    'L107.04 341.81 L120.10 346.18 L129.76 348.25 L144.44 349.86 L157.86 350.04 '
    'L170.56 348.97 L185.41 346.36 L200.45 341.88 L214.04 336.41 L225.14 331.04 '
    'L238.92 322.95 L253.95 312.36 L263.97 304.05 L271.84 296.72 L279.00 289.02 '
    'L288.41 276.32 L293.67 267.19 L298.25 256.46 L301.05 247.87 L303.69 234.45 '
    'L304.59 225.14 L304.59 214.05 L303.52 203.31 L300.94 190.61 L297.32 179.33 '
    'L293.82 170.92 L287.48 159.11 L279.00 147.66 L276.50 144.80Z';

const String _kRawPathCrescent =
    'M254.38 119.57 L252.16 117.67 L243.57 112.37 L234.62 107.90 L228.00 105.14 '
    'L217.80 101.60 L211.00 99.85 L195.61 97.20 L187.56 96.66 L176.47 96.66 '
    'L167.16 97.38 L152.13 99.99 L134.95 105.21 L120.10 111.55 L106.68 118.74 '
    'L93.62 127.55 L84.67 134.78 L78.41 140.50 L70.36 149.09 L63.63 157.32 '
    'L55.61 169.31 L51.78 176.11 L47.49 185.06 L44.69 192.75 L44.44 195.44 '
    'L45.48 195.94 L46.91 194.90 L60.87 178.97 L77.69 162.69 L85.21 156.25 '
    'L107.93 138.10 L119.38 130.20 L125.47 126.54 L134.24 122.11 L147.12 116.63 '
    'L161.08 112.34 L174.32 109.55 L191.32 107.76 L202.95 107.76 L216.73 108.83 '
    'L230.51 111.44 L241.96 115.02 L253.77 120.03 L254.27 120.00Z';

const String _kRawPathD =
    'M562.49 46.66 L556.96 44.74 L538.64 44.87 L535.65 45.85 L531.61 48.36 '
    'L529.60 50.49 L527.69 54.12 L526.71 58.59 L526.49 152.32 L526.07 153.04 '
    'L524.79 152.45 L515.84 143.80 L504.13 135.36 L490.49 128.21 L481.97 124.71 '
    'L470.89 121.60 L459.18 119.51 L449.38 118.66 L434.89 119.09 L422.32 120.96 '
    'L407.41 124.76 L393.99 130.34 L385.04 135.11 L375.88 141.37 L368.85 147.21 '
    'L358.63 157.86 L350.02 169.79 L345.89 176.82 L340.61 187.90 L337.03 197.69 '
    'L333.92 210.05 L332.00 225.18 L331.79 233.70 L332.85 246.69 L334.26 254.79 '
    'L337.24 266.08 L341.42 277.15 L346.70 287.59 L354.24 299.31 L360.97 307.40 '
    'L368.00 314.43 L373.33 318.99 L381.85 325.17 L393.57 331.65 L400.59 334.88 '
    'L409.97 338.16 L421.47 341.10 L428.93 342.34 L442.13 343.40 L451.51 343.40 '
    'L459.39 342.77 L469.40 341.10 L477.71 339.06 L489.21 334.88 L496.03 331.65 '
    'L505.62 326.28 L511.58 322.19 L520.53 314.65 L526.07 309.11 L526.71 309.75 '
    'L526.71 326.58 L527.43 331.26 L529.86 336.37 L533.95 340.12 L539.27 342.13 '
    'L556.53 342.13 L562.49 340.12 L565.26 338.04 L567.52 335.10 L569.40 330.41 '
    'L569.95 326.58 L569.74 58.16 L568.67 53.90 L566.33 49.86ZM444.48 156.16 '
    'L450.87 156.16 L459.18 157.01 L471.53 160.33 L479.84 163.78 L485.17 166.64 '
    'L497.52 175.75 L503.70 181.93 L508.00 187.26 L512.82 194.50 L516.44 201.32 '
    'L518.91 207.28 L520.61 213.03 L522.02 219.64 L523.08 228.80 L522.87 237.53 '
    'L521.64 245.63 L519.76 252.87 L516.44 261.60 L513.88 266.72 L508.90 274.60 '
    'L500.50 284.40 L489.64 293.22 L483.89 296.71 L475.58 300.76 L469.19 303.01 '
    'L459.60 305.27 L446.18 306.34 L439.37 305.91 L431.91 304.68 L419.13 300.76 '
    'L414.44 298.63 L406.99 294.28 L396.33 285.89 L387.73 276.09 L382.62 268.42 '
    'L379.97 263.52 L376.82 255.64 L374.31 247.33 L373.11 241.15 L372.48 233.06 '
    'L372.69 224.96 L373.33 220.28 L375.80 210.05 L377.50 205.15 L380.19 198.97 '
    'L384.11 192.16 L388.62 185.55 L393.35 180.01 L401.66 172.26 L408.90 167.10 '
    'L414.65 163.78 L422.32 160.54 L429.99 158.24 L436.38 157.01Z';

const String _kRawPathL =
    'M613.83 44.74 L608.72 46.49 L604.89 49.64 L602.59 53.26 L601.26 58.59 '
    'L601.26 328.28 L602.24 332.33 L603.69 335.52 L606.38 338.72 L608.72 340.38 '
    'L614.05 342.13 L630.45 342.34 L636.84 340.38 L640.16 337.65 L642.97 333.82 '
    'L644.51 327.00 L644.30 58.16 L643.57 54.76 L641.19 50.28 L638.54 47.64 '
    'L635.35 45.77 L629.38 44.53Z';

const String _kRawPathU =
    'M683.28 124.20 L681.06 126.54 L679.70 128.89 L677.95 135.07 L677.95 246.05 '
    'L678.81 256.49 L682.09 273.53 L686.52 286.31 L692.99 298.88 L701.81 310.81 '
    'L709.48 318.69 L718.00 325.42 L728.23 331.69 L736.96 335.91 L746.12 339.19 '
    'L757.84 342.17 L764.87 343.40 L779.35 344.68 L789.58 344.47 L802.79 343.40 '
    'L821.32 339.23 L832.82 334.84 L840.92 330.67 L849.01 325.60 L859.45 316.99 '
    'L864.56 311.66 L872.10 302.08 L876.71 294.83 L879.86 288.66 L883.01 281.41 '
    'L886.16 271.83 L889.27 256.06 L890.34 241.37 L890.34 134.85 L889.23 130.38 '
    'L886.51 125.69 L882.24 122.33 L877.77 120.79 L860.30 120.79 L856.47 121.90 '
    'L852.63 124.41 L849.52 128.25 L848.29 131.02 L847.52 134.64 L847.52 245.63 '
    'L846.88 252.02 L844.79 261.39 L842.45 268.21 L838.36 276.30 L833.85 283.12 '
    'L826.43 291.21 L820.89 295.56 L814.08 299.69 L806.62 303.06 L799.80 305.10 '
    'L793.20 306.34 L783.19 306.98 L775.94 306.55 L767.85 305.10 L758.69 302.12 '
    'L752.09 298.92 L745.27 294.41 L736.54 286.31 L733.25 282.27 L728.91 275.24 '
    'L725.71 268.85 L723.50 262.67 L721.41 252.44 L720.56 244.56 L720.64 135.49 '
    'L720.00 131.23 L717.92 126.97 L715.45 124.20 L711.40 121.69 L708.42 120.79 '
    'L691.16 120.79 L685.84 122.45Z';

const String _kRawPathA =
    'M945.09 153.60 L938.87 160.84 L931.58 171.07 L924.47 184.49 L920.72 193.86 '
    'L917.52 204.72 L915.05 218.15 L914.41 225.81 L914.41 238.17 L916.12 251.80 '
    'L917.56 258.62 L921.78 272.04 L925.96 281.84 L931.33 291.43 L938.65 301.86 '
    'L942.53 306.55 L951.48 315.50 L958.72 321.16 L967.88 327.43 L977.68 332.71 '
    'L988.12 337.10 L997.70 340.12 L1007.72 342.34 L1017.30 343.62 L1033.92 344.04 '
    'L1043.29 343.40 L1059.27 340.25 L1068.85 337.10 L1076.74 333.78 L1082.91 330.62 '
    'L1094.42 323.29 L1105.07 314.43 L1110.82 308.55 L1111.46 309.32 L1111.46 327.64 '
    'L1112.44 332.54 L1114.53 336.80 L1117.85 340.29 L1122.11 342.42 L1124.67 342.98 '
    'L1141.71 342.98 L1147.46 341.32 L1151.08 338.50 L1154.23 333.39 L1155.56 328.07 '
    'L1155.56 133.57 L1154.79 129.95 L1153.64 127.18 L1150.23 122.71 L1147.03 120.62 '
    'L1141.92 119.09 L1125.09 119.09 L1120.41 120.54 L1118.06 121.94 L1114.57 125.48 '
    'L1112.44 129.53 L1111.46 134.21 L1111.46 153.17 L1110.82 154.20 L1101.45 145.08 '
    'L1091.86 137.75 L1083.98 132.72 L1073.33 127.44 L1064.38 124.07 L1053.52 121.18 '
    'L1042.87 119.30 L1031.36 118.45 L1018.15 118.88 L1010.06 119.94 L993.66 123.69 '
    'L984.28 126.97 L972.78 132.34 L961.06 139.67 L951.69 147.21ZM1024.76 156.37 '
    'L1035.20 156.37 L1041.80 157.01 L1052.03 159.27 L1060.76 162.59 L1067.15 165.78 '
    'L1073.97 170.13 L1080.14 174.90 L1085.26 179.80 L1090.20 185.55 L1094.97 192.16 '
    'L1098.21 197.91 L1101.40 204.72 L1103.62 210.90 L1106.13 224.32 L1106.47 229.86 '
    'L1105.92 240.73 L1103.49 252.44 L1101.19 259.05 L1098.29 265.44 L1092.80 274.38 '
    'L1089.52 278.64 L1083.13 285.67 L1077.80 290.15 L1072.48 294.07 L1066.30 297.77 '
    'L1059.69 300.88 L1050.32 304.04 L1037.54 306.34 L1023.48 306.34 L1014.75 304.93 '
    'L1007.50 303.06 L995.36 297.77 L988.33 293.47 L982.37 288.87 L972.99 279.28 '
    'L968.60 273.53 L964.26 266.50 L959.87 256.49 L957.78 250.10 L956.38 243.50 '
    'L955.53 236.47 L955.53 227.52 L956.38 219.64 L957.78 213.25 L959.91 206.64 '
    'L963.24 198.97 L966.47 193.22 L971.59 185.77 L975.12 181.51 L984.92 172.26 '
    'L996.43 164.72 L1002.82 161.74 L1009.21 159.48 L1017.73 157.39Z';

// ── Pre-parsed paths (cached in memory) ──────────────────────────────────────
final Path kPathO        = parseSvgPath(_kRawPathO);
final Path kPathCrescent = parseSvgPath(_kRawPathCrescent);
final Path kPathD        = parseSvgPath(_kRawPathD);
final Path kPathL        = parseSvgPath(_kRawPathL);
final Path kPathU        = parseSvgPath(_kRawPathU);
final Path kPathA        = parseSvgPath(_kRawPathA);

final List<Path> kLetterPaths = [kPathD, kPathL, kPathU, kPathA];
final List<Rect> kLetterBounds = kLetterPaths.map((p) => p.getBounds()).toList();

// Reusable static sweep path and paints to eliminate allocations during 60/120fps animation
final Path _reusableSweepPath = Path();
final Paint _cachedCreamPaint   = Paint()..style = PaintingStyle.fill;
final Paint _cachedSaffronPaint = Paint()..style = PaintingStyle.fill;
final Paint _cachedLetterPaint  = Paint()..style = PaintingStyle.fill;

Path _getSweepWedge(Offset center, double radius, double startAngle, double sweepAngle) {
  _reusableSweepPath.reset();
  _reusableSweepPath.moveTo(center.dx, center.dy);
  if (sweepAngle >= 2 * math.pi - 0.001) {
    _reusableSweepPath.addOval(Rect.fromCircle(center: center, radius: radius));
    return _reusableSweepPath;
  }
  if (sweepAngle <= 0.0001) {
    return _reusableSweepPath;
  }
  if (sweepAngle <= math.pi) {
    _reusableSweepPath.arcTo(Rect.fromCircle(center: center, radius: radius), startAngle, sweepAngle, false);
  } else {
    _reusableSweepPath.arcTo(Rect.fromCircle(center: center, radius: radius), startAngle, math.pi, false);
    _reusableSweepPath.arcTo(Rect.fromCircle(center: center, radius: radius), startAngle + math.pi, sweepAngle - math.pi, false);
  }
  _reusableSweepPath.close();
  return _reusableSweepPath;
}

/// Zero-allocation CustomPainter rendering the authentic Odlua wordmark with exact SVG vector paths.
class OdluaLogoPainter extends CustomPainter {
  final double oProgress;
  final double crescentProgress;
  final bool crescentVisible;
  final double letter0Progress;
  final double letter1Progress;
  final double letter2Progress;
  final double letter3Progress;
  final bool isLetterVerticalRise;
  final double logoOpacity;
  final Color logoColor;

  const OdluaLogoPainter({
    required this.oProgress,
    required this.crescentProgress,
    required this.crescentVisible,
    required this.letter0Progress,
    required this.letter1Progress,
    required this.letter2Progress,
    required this.letter3Progress,
    required this.isLetterVerticalRise,
    this.logoOpacity = 1.0,
    this.logoColor = kOdluaCream,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (logoOpacity <= 0.0) return;

    final scale = size.width / kLogoVbWidth;
    canvas.save();
    canvas.scale(scale, scale);

    _cachedCreamPaint.color = logoColor.withValues(alpha: logoOpacity);
    _cachedSaffronPaint.color = kOdluaSaffron.withValues(alpha: logoOpacity);

    // 1. Draw O
    if (oProgress > 0.0) {
      if (oProgress >= 1.0) {
        canvas.drawPath(kPathO, _cachedCreamPaint);
      } else {
        const startA = 258.0 * math.pi / 180.0;
        final sweepA = 2 * math.pi * oProgress.clamp(0.0, 1.0);
        final wedge = _getSweepWedge(kLogoOCenter, 250.0, startA, sweepA);
        canvas.save();
        canvas.clipPath(wedge);
        canvas.drawPath(kPathO, _cachedCreamPaint);
        canvas.restore();
      }
    }

    // 2. Draw Crescent
    if (crescentVisible && crescentProgress > 0.0) {
      if (crescentProgress >= 1.0) {
        canvas.drawPath(kPathCrescent, _cachedSaffronPaint);
      } else {
        const startA = 182.0 * math.pi / 180.0;
        final sweepA = (140.0 * math.pi / 180.0) * crescentProgress.clamp(0.0, 1.0);
        final wedge = _getSweepWedge(kLogoOCenter, 250.0, startA, sweepA);
        canvas.save();
        canvas.clipPath(wedge);
        canvas.drawPath(kPathCrescent, _cachedSaffronPaint);
        canvas.restore();
      }
    }

    // 3. Draw Letters (d, l, u, a) with direct inline transforms
    _drawLetter(canvas, 0, letter0Progress);
    _drawLetter(canvas, 1, letter1Progress);
    _drawLetter(canvas, 2, letter2Progress);
    _drawLetter(canvas, 3, letter3Progress);

    canvas.restore();
  }

  void _drawLetter(Canvas canvas, int index, double p) {
    if (p <= 0.001) return;

    double op;
    double dx = 0.0;
    double dy = 0.0;

    if (isLetterVerticalRise) {
      if (p < 0.7) {
        final frac = p / 0.7;
        op = frac;
        final ty = 0.28 + (-0.015 - 0.28) * frac;
        dy = kLetterBounds[index].height * ty;
      } else {
        final frac = (p - 0.7) / 0.3;
        op = 1.0;
        final ty = -0.015 * (1.0 - frac);
        dy = kLetterBounds[index].height * ty;
      }
    } else {
      if (p < 0.7) {
        final frac = p / 0.7;
        op = frac;
        final tx = -0.18 * (1.0 - frac);
        dx = kLetterBounds[index].width * tx;
      } else {
        op = 1.0;
        dx = 0.0;
      }
    }

    final alpha = (logoOpacity * op).clamp(0.0, 1.0);
    if (alpha <= 0.001) return;

    _cachedLetterPaint.color = logoColor.withValues(alpha: alpha);
    if (dx != 0.0 || dy != 0.0) {
      canvas.save();
      canvas.translate(dx, dy);
      canvas.drawPath(kLetterPaths[index], _cachedLetterPaint);
      canvas.restore();
    } else {
      canvas.drawPath(kLetterPaths[index], _cachedLetterPaint);
    }
  }

  @override
  bool shouldRepaint(OdluaLogoPainter old) {
    return old.oProgress != oProgress ||
        old.crescentProgress != crescentProgress ||
        old.crescentVisible != crescentVisible ||
        old.letter0Progress != letter0Progress ||
        old.letter1Progress != letter1Progress ||
        old.letter2Progress != letter2Progress ||
        old.letter3Progress != letter3Progress ||
        old.isLetterVerticalRise != isLetterVerticalRise ||
        old.logoOpacity != logoOpacity ||
        old.logoColor != logoColor;
  }
}
