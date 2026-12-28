// ─────────────────────────────────────────
// Widget: CategoriesHubWidget
// Description: The 3 main category hub cards on the Homepage (Share, Taste, Discover).
//              Matched to the official Odlua Brand Kit colors:
//                - Share:    bg #FBEFD6, shape #F6D99E, iconBox #FBE6BC, accent #F4B14C
//                - Taste:    bg #F7E6D8, shape #EFCBB2, iconBox #F6DCCB, accent #D9845B
//                - Discover: bg #E7EDDD, shape #CCDBBE, iconBox #DCE7D1, accent #6E9A5A
//              Fully responsive across all phone screen widths and text scales.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/dishes/dishes_screen/dishes_screens.dart';
import 'package:odlua/layout/taste/taste_page.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class CategoriesHubWidget extends StatelessWidget {
  const CategoriesHubWidget({super.key});

  void _openCategory(BuildContext context, String category) {
    if (category == 'taste') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const TastePage()));
      return;
    }
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DishesScreen(
          initialFilter: category,
          lockedCategory: category,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPad = screenWidth < 360 ? 12.0 : AppSpacing.screenMarginLarge;
    final gap = screenWidth < 360 ? 6.0 : 8.0;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPad),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final cardWidth = (constraints.maxWidth - gap * 2) / 3;
          final textScale =
              MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.3);
          final cardHeight =
              (cardWidth * 1.55 * (0.88 + 0.12 * textScale)).clamp(164.0, 206.0);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // 1. Share — Saffron Brand Kit (#FBEFD6 / #F6D99E / #FBE6BC / #F4B14C)
              Expanded(
                child: _HubCard(
                  cardHeight: cardHeight,
                  cardWidth: cardWidth,
                  photoPath:
                      'assets/illustrations/category_row/hub_share_photo.jpg',
                  badgeIcon: _ShareHouseIcon(
                    color: const Color(0xFF173B2F),
                    accentColor: const Color(0xFFF4B14C),
                    size: cardWidth < 105 ? 16 : 18,
                  ),
                  title: 'hub_share'.tr(),
                  subtitle: 'hub_share_desc'.tr(),
                  bgTint: shareTint, // #FBEFD6
                  shapeColor: const Color(0xFFF6D99E),
                  iconBoxColor: chipShare, // #FBE6BC
                  accentColor: accentColor, // #F4B14C
                  isComingSoon: false,
                  onTap: () => _openCategory(context, 'share'),
                ),
              ),
              SizedBox(width: gap),

              // 2. Taste — Terracotta Brand Kit (#F7E6D8 / #EFCBB2 / #F6DCCB / #D9845B)
              Expanded(
                child: _HubCard(
                  cardHeight: cardHeight,
                  cardWidth: cardWidth,
                  photoPath:
                      'assets/illustrations/category_row/hub_taste_photo.jpg',
                  badgeIcon: _TasteChefIcon(
                    color: secondaryColor, // #D9845B
                    size: cardWidth < 105 ? 16 : 18,
                  ),
                  title: 'tab_taste'.tr(),
                  subtitle: 'hub_taste_desc'.tr(),
                  bgTint: tasteTint, // #F7E6D8
                  shapeColor: const Color(0xFFEFCBB2),
                  iconBoxColor: chipTaste, // #F6DCCB
                  accentColor: secondaryColor, // #D9845B
                  isComingSoon: false,
                  onTap: () => _openCategory(context, 'taste'),
                ),
              ),
              SizedBox(width: gap),

              // 3. Discover — Sage Brand Kit (#E7EDDD / #CCDBBE / #DCE7D1 / #6E9A5A)
              Expanded(
                child: _HubCard(
                  cardHeight: cardHeight,
                  cardWidth: cardWidth,
                  photoPath:
                      'assets/illustrations/category_row/hub_discover_photo.jpg',
                  badgeIcon: Icon(
                    Icons.shopping_cart_outlined,
                    color: discoveryColor, // #6E9A5A
                    size: cardWidth < 105 ? 15 : 17,
                  ),
                  title: 'tab_discover'.tr(),
                  subtitle: 'hub_discover_desc'.tr(),
                  bgTint: discTint, // #E7EDDD
                  shapeColor: const Color(0xFFCCDBBE),
                  iconBoxColor: chipDisc, // #DCE7D1
                  accentColor: discoveryColor, // #6E9A5A
                  isComingSoon: false,
                  onTap: () => _openCategory(context, 'discover'),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HubCard extends StatelessWidget {
  final double cardHeight;
  final double cardWidth;
  final String photoPath;
  final Widget badgeIcon;
  final String title;
  final String subtitle;
  final Color bgTint;
  final Color shapeColor;
  final Color iconBoxColor;
  final Color accentColor;
  final bool isComingSoon;
  final VoidCallback onTap;

  const _HubCard({
    required this.cardHeight,
    required this.cardWidth,
    required this.photoPath,
    required this.badgeIcon,
    required this.title,
    required this.subtitle,
    required this.bgTint,
    required this.shapeColor,
    required this.iconBoxColor,
    required this.accentColor,
    required this.isComingSoon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isCompact = cardWidth < 106;
    final photoHeight = cardHeight * 0.66;
    final panelTop = cardHeight * 0.52;
    final iconSize = isCompact ? 22.0 : 24.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        height: cardHeight,
        decoration: BoxDecoration(
          color: bgTint,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: shapeColor, width: 1.3),
          boxShadow: [
            BoxShadow(
              color: mainColor.withValues(alpha: 0.06),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            children: [
              // 1. Top background food photo (70% of widget height)
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: photoHeight,
                child: Image.asset(
                  photoPath,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    color: bgTint,
                    child: Icon(Icons.restaurant_rounded, color: accentColor),
                  ),
                ),
              ),

              // Subtle top-right "Soon" pill when coming soon
              if (isComingSoon)
                Positioned(
                  top: 6,
                  right: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: bgTint.withValues(alpha: 0.94),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: shapeColor, width: 0.9),
                    ),
                    child: Text(
                      'soon'.tr(),
                      style: TextStyle(
                        fontSize: isCompact ? 8.0 : 8.5,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                        letterSpacing: 0.1,
                      ),
                    ),
                  ),
                ),

              // 2. Curved Brand-Kit pastel lower panel with title, subtitle, and category icon
              Positioned(
                top: panelTop,
                left: 0,
                right: 0,
                bottom: 0,
                child: ClipPath(
                  clipper: const _CurvedTopArchClipper(archHeight: 11),
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0.0, 0.45, 1.0],
                        colors: [
                          surfaceColor,
                          bgTint,
                          shapeColor.withValues(alpha: 0.72),
                        ],
                      ),
                    ),
                    padding: EdgeInsets.fromLTRB(
                      isCompact ? 5 : 7,
                      isCompact ? 8 : 9,
                      isCompact ? 5 : 7,
                      isCompact ? 5 : 6,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Align(
                            alignment: Alignment.topCenter,
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.topCenter,
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  maxWidth: (cardWidth - (isCompact ? 10 : 14))
                                      .clamp(60.0, 200.0),
                                ),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 6,
                                            height: 6,
                                            decoration: BoxDecoration(
                                              color: accentColor,
                                              shape: BoxShape.circle,
                                            ),
                                          ),
                                          const SizedBox(width: 4),
                                          Text(
                                            title,
                                            textAlign: TextAlign.center,
                                            maxLines: 1,
                                            style: TextStyle(
                                              fontSize: isCompact ? 13.5 : 15.0,
                                              fontWeight: FontWeight.w900,
                                              color: textPrimary,
                                              letterSpacing: -0.3,
                                              height: 1.1,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    // Fixed 2-line slot so all three cards
                                    // scale identically (no size mismatch).
                                    SizedBox(
                                      height: (isCompact ? 9.4 : 10.0) * 1.15 * 2 + 1,
                                      child: Text(
                                        subtitle,
                                        textAlign: TextAlign.center,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: isCompact ? 9.4 : 10.0,
                                          fontWeight: FontWeight.w600,
                                          color: textSecondary,
                                          height: 1.15,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 3),

                        // Category icon placed at the bottom instead of an arrow
                        Container(
                          width: iconSize,
                          height: iconSize,
                          decoration: BoxDecoration(
                            color: iconBoxColor,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: accentColor.withValues(alpha: 0.75),
                              width: 1.4,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: accentColor.withValues(alpha: 0.22),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Center(child: badgeIcon),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Clips a convex arch along the top edge so the lower pastel surface curves smoothly into the photo.
class _CurvedTopArchClipper extends CustomClipper<Path> {
  final double archHeight;

  const _CurvedTopArchClipper({this.archHeight = 15});

  @override
  Path getClip(Size size) {
    final path = Path()
      ..moveTo(0, archHeight)
      ..quadraticBezierTo(
          size.width / 2, -archHeight * 0.45, size.width, archHeight)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    return path;
  }

  @override
  bool shouldReclip(covariant _CurvedTopArchClipper oldClipper) {
    return oldClipper.archHeight != archHeight;
  }
}

/// House outline with circular exchange arcs inside for the Share badge.
class _ShareHouseIcon extends StatelessWidget {
  final Color color;
  final Color accentColor;
  final double size;

  const _ShareHouseIcon({
    required this.color,
    required this.accentColor,
    required this.size,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _ShareHousePainter(color, accentColor)),
    );
  }
}

class _ShareHousePainter extends CustomPainter {
  final Color color;
  final Color accentColor;

  const _ShareHousePainter(this.color, this.accentColor);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final housePath = Path()
      ..moveTo(w * 0.14, h * 0.46)
      ..lineTo(w * 0.50, h * 0.14)
      ..lineTo(w * 0.86, h * 0.46)
      ..moveTo(w * 0.24, h * 0.41)
      ..lineTo(w * 0.24, h * 0.84)
      ..lineTo(w * 0.76, h * 0.84)
      ..lineTo(w * 0.76, h * 0.41);
    canvas.drawPath(housePath, stroke);

    final center = Offset(w * 0.50, h * 0.60);
    final rect = Rect.fromCircle(center: center, radius: w * 0.15);
    final arcPaint = Paint()
      ..color = accentColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    canvas.drawArc(rect, -2.6, 2.3, false, arcPaint);
    canvas.drawArc(rect, 0.55, 2.3, false, arcPaint);
  }

  @override
  bool shouldRepaint(covariant _ShareHousePainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.accentColor != accentColor;
}

/// Chef toque outline with small fork silhouette inside for the Taste badge.
class _TasteChefIcon extends StatelessWidget {
  final Color color;
  final double size;

  const _TasteChefIcon({required this.color, required this.size});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _TasteChefPainter(color)),
    );
  }
}

class _TasteChefPainter extends CustomPainter {
  final Color color;

  const _TasteChefPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    final hat = Path()
      ..moveTo(w * 0.30, h * 0.72)
      ..lineTo(w * 0.70, h * 0.72)
      ..lineTo(w * 0.70, h * 0.85)
      ..lineTo(w * 0.30, h * 0.85)
      ..close()
      ..moveTo(w * 0.30, h * 0.72)
      ..lineTo(w * 0.29, h * 0.57)
      ..cubicTo(w * 0.12, h * 0.55, w * 0.13, h * 0.28, w * 0.33, h * 0.29)
      ..cubicTo(w * 0.38, h * 0.14, w * 0.62, h * 0.14, w * 0.67, h * 0.29)
      ..cubicTo(w * 0.87, h * 0.28, w * 0.88, h * 0.55, w * 0.71, h * 0.57)
      ..lineTo(w * 0.70, h * 0.72);
    canvas.drawPath(hat, stroke);

    final forkPaint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(w * 0.50, h * 0.42), Offset(w * 0.50, h * 0.65), forkPaint);
    canvas.drawLine(Offset(w * 0.43, h * 0.37), Offset(w * 0.43, h * 0.47), forkPaint);
    canvas.drawLine(Offset(w * 0.57, h * 0.37), Offset(w * 0.57, h * 0.47), forkPaint);
    canvas.drawLine(Offset(w * 0.43, h * 0.47), Offset(w * 0.57, h * 0.47), forkPaint);
  }

  @override
  bool shouldRepaint(covariant _TasteChefPainter oldDelegate) =>
      oldDelegate.color != color;
}
