// ─────────────────────────────────────────
// Shared UI pieces for Taste (customer + seller). Builds on BoColors.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';

abstract final class TsColors {
  static const amber = Color(0xFFF4B14C);
  static const amberTint = Color(0xFFFBEFD6);
  static const noteBg = Color(0xFFFBEFD6);
  static const openGreen = Color(0xFF3E7A1E);
  static const openTint = Color(0xFFE7EDDD);
  static const red = Color(0xFFB3322F);
  static const warnText = Color(0xFF8A5A00);
}

String eur(BuildContext context, num v) {
  final f = NumberFormat.currency(
    locale: context.locale.toString(),
    symbol: '€',
    decimalDigits: 2,
  );
  return f.format(v);
}

String kmLabel(double? km) {
  if (km == null) return '';
  if (km < 1) return '~1 km';
  return '~${km.round()} km';
}

/// Network image with a soft placeholder.
class TsImage extends StatelessWidget {
  final String url;
  final double? width;
  final double? height;
  final BorderRadius radius;
  final BoxFit fit;
  final bool grey;

  const TsImage({
    super.key,
    required this.url,
    this.width,
    this.height,
    this.radius = BorderRadius.zero,
    this.fit = BoxFit.cover,
    this.grey = false,
  });

  @override
  Widget build(BuildContext context) {
    Widget placeholder() => Container(
          width: width,
          height: height,
          color: BoColors.tasteTint,
          alignment: Alignment.center,
          child: const Text('🍽️', style: TextStyle(fontSize: 26)),
        );
    Widget img = url.isEmpty
        ? placeholder()
        : CachedNetworkImage(memCacheWidth: 600, 
            imageUrl: url,
            width: width,
            height: height,
            fit: fit,
            placeholder: (_, __) => Container(width: width, height: height, color: BoColors.tasteTint),
            errorWidget: (_, __, ___) => placeholder(),
          );
    if (grey) {
      img = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0.2126, 0.7152, 0.0722, 0, 0, //
          0, 0, 0, 1, 0,
        ]),
        child: img,
      );
    }
    return ClipRRect(borderRadius: radius, child: img);
  }
}

/// Round initial / logo avatar with a terracotta ring.
class TsAvatar extends StatelessWidget {
  final String image;
  final String initial;
  final double size;
  const TsAvatar({super.key, required this.image, required this.initial, this.size = 56});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(size * 0.05),
      decoration: const BoxDecoration(shape: BoxShape.circle, color: BoColors.terracotta),
      child: Container(
        decoration: const BoxDecoration(shape: BoxShape.circle, color: Color(0xFFF8E9DE)),
        clipBehavior: Clip.antiAlias,
        alignment: Alignment.center,
        child: image.isNotEmpty
            ? CachedNetworkImage(memCacheWidth: 600, 
                imageUrl: image,
                width: size,
                height: size,
                fit: BoxFit.cover,
                errorWidget: (_, __, ___) => _letter(),
              )
            : _letter(),
      ),
    );
  }

  Widget _letter() => Text(
        initial,
        style: TextStyle(
          fontSize: size * 0.42,
          fontWeight: FontWeight.w700,
          color: BoColors.text,
        ),
      );
}

/// Small rounded status label ("New", "Preparing", ...).
class TsPill extends StatelessWidget {
  final String label;
  final Color bg;
  final Color fg;
  const TsPill({super.key, required this.label, required this.bg, this.fg = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(10)),
      child: Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: fg)),
    );
  }
}

/// Outline chip-like button ("Info", "Chat", "+5 min").
class TsOutlineButton extends StatelessWidget {
  final String label;
  final IconData? icon;
  final VoidCallback? onTap;
  final Color bg;
  final Color border;
  final Color fg;
  const TsOutlineButton({
    super.key,
    required this.label,
    this.icon,
    this.onTap,
    this.bg = BoColors.card,
    this.border = BoColors.border,
    this.fg = BoColors.text,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: bg,
      shape: StadiumBorder(side: BorderSide(color: border)),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 15, color: fg),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: fg)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dark green filled small button ("Open", "Mark ready", "Directions").
class TsSmallButton extends StatelessWidget {
  final String label;
  final VoidCallback? onTap;
  final Color color;
  final Color fg;
  const TsSmallButton({
    super.key,
    required this.label,
    this.onTap,
    this.color = BoColors.green,
    this.fg = Colors.white,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Text(label, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: fg)),
        ),
      ),
    );
  }
}

/// − 1 + stepper.
class TsStepper extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  final int min;
  final bool large;
  const TsStepper({super.key, required this.value, required this.onChanged, this.min = 0, this.large = false});

  @override
  Widget build(BuildContext context) {
    Widget btn(IconData i, VoidCallback? f) => InkWell(
          onTap: f,
          customBorder: const CircleBorder(),
          child: Padding(
            padding: EdgeInsets.all(large ? 10 : 6),
            child: Icon(i, size: large ? 20 : 16, color: f == null ? BoColors.border : BoColors.text),
          ),
        );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      decoration: BoxDecoration(
        color: BoColors.card,
        borderRadius: BorderRadius.circular(large ? 16 : 14),
        border: Border.all(color: BoColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          btn(Icons.remove_rounded, value > min ? () => onChanged(value - 1) : null),
          SizedBox(
            width: large ? 26 : 22,
            child: Text('$value',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: large ? 17 : 15, fontWeight: FontWeight.w700, color: BoColors.text)),
          ),
          btn(Icons.add_rounded, () => onChanged(value + 1)),
        ],
      ),
    );
  }
}

/// Simple top bar: circle back + title (+ optional subtitle / trailing).
class TsTopBar extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final bool close;
  final bool centerTitle;
  const TsTopBar({
    super.key,
    required this.title,
    this.subtitle,
    this.trailing,
    this.close = false,
    this.centerTitle = false,
  });

  @override
  Widget build(BuildContext context) {
    final titleW = Column(
      crossAxisAlignment: centerTitle ? CrossAxisAlignment.center : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BoColors.text)),
        if (subtitle != null && subtitle!.isNotEmpty)
          Text(subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
      ],
    );
    return Container(
      decoration: const BoxDecoration(
        color: BoColors.card,
        border: Border(bottom: BorderSide(color: BoColors.border)),
      ),
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            BoCircleButton(
              icon: close ? Icons.close_rounded : Icons.arrow_back_rounded,
              onTap: () => Navigator.maybePop(context),
            ),
            const SizedBox(width: 12),
            Expanded(child: centerTitle ? Center(child: titleW) : titleW),
            if (trailing != null) ...[const SizedBox(width: 8), trailing!] else if (centerTitle)
              const SizedBox(width: 38),
          ],
        ),
      ),
    );
  }
}

/// Radio-style option card used in checkout and the status sheet.
class TsOptionCard extends StatelessWidget {
  final bool selected;
  final Widget child;
  final VoidCallback? onTap;
  final bool disabled;
  const TsOptionCard({super.key, required this.selected, required this.child, this.onTap, this.disabled = false});

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: disabled ? 0.55 : 1,
      child: Material(
        color: BoColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: selected ? BoColors.green : BoColors.border, width: selected ? 2 : 1),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: disabled ? null : onTap,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14), child: child),
        ),
      ),
    );
  }
}

Widget tsRadioDot(bool selected) => Icon(
      selected ? Icons.radio_button_checked_rounded : Icons.radio_button_off_rounded,
      size: 20,
      color: BoColors.text,
    );

/// Pale stylised map with a terracotta pin (no API key needed).
class TsMapPreview extends StatelessWidget {
  final double height;
  const TsMapPreview({super.key, this.height = 110});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: CustomPaint(
        painter: _MapPainter(),
        child: Center(
          child: Container(
            width: 26,
            height: 26,
            decoration: BoxDecoration(
              color: BoColors.terracotta,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 4),
            ),
          ),
        ),
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFFE7EDDD));
    final road = Paint()
      ..color = Colors.white
      ..strokeWidth = 10;
    canvas.drawLine(Offset(size.width * 0.33, 0), Offset(size.width * 0.33, size.height), road);
    canvas.drawLine(Offset(size.width * 0.70, 0), Offset(size.width * 0.70, size.height), road);
    canvas.drawLine(Offset(0, size.height * 0.62), Offset(size.width, size.height * 0.62), road);
    final curve = Path()
      ..moveTo(0, size.height * 0.2)
      ..quadraticBezierTo(size.width * 0.5, size.height * 0.38, size.width, size.height * 0.16);
    canvas.drawPath(
      curve,
      Paint()
        ..color = Colors.white
        ..strokeWidth = 12
        ..style = PaintingStyle.stroke,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Section label used across screens.
class TsSectionTitle extends StatelessWidget {
  final String text;
  final Widget? trailing;
  const TsSectionTitle(this.text, {super.key, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(text,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BoColors.text)),
        ),
        if (trailing != null) trailing!,
      ],
    );
  }
}

Future<bool> tsConfirm(BuildContext context,
    {required String title, required String message, required String confirm}) async {
  final r = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: BoColors.card,
      title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, color: BoColors.text)),
      content: Text(message, style: const TextStyle(color: BoColors.muted)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('cancel'.tr())),
        TextButton(
          onPressed: () => Navigator.pop(ctx, true),
          child: Text(confirm, style: const TextStyle(color: BoColors.terracotta, fontWeight: FontWeight.w700)),
        ),
      ],
    ),
  );
  return r == true;
}

InputDecoration tsInputDecoration(String hint) => InputDecoration(
      hintText: hint,
      counterText: '',
      filled: true,
      fillColor: BoColors.card,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BoColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BoColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: BoColors.green, width: 1.5),
      ),
    );

/// Dashed rounded border (pickup code / disabled payment / add photo).
class TsDashedBox extends StatelessWidget {
  final Widget child;
  final Color color;
  final EdgeInsetsGeometry padding;
  const TsDashedBox({
    super.key,
    required this.child,
    this.color = BoColors.border,
    this.padding = const EdgeInsets.all(14),
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _DashPainter(color),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _DashPainter extends CustomPainter {
  final Color color;
  _DashPainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(16));
    final path = Path()..addRRect(rrect);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final m in path.computeMetrics()) {
      var d = 0.0;
      while (d < m.length) {
        canvas.drawPath(m.extractPath(d, d + 6), paint);
        d += 11;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashPainter old) => old.color != color;
}
