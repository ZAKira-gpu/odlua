// ─────────────────────────────────────────
// Shared UI pieces for the Taste & Discover business onboarding.
// ─────────────────────────────────────────

import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

abstract final class BoColors {
  static const bg = Color(0xFFF7F2E2);
  static const card = Color(0xFFFFFDF8);
  static const green = Color(0xFF173B2F);
  static const greenLight = Color(0xFF265E4B);
  static const terracotta = Color(0xFFD9845B);
  static const sage = Color(0xFF6E9A5A);
  static const border = Color(0xFFEDE3C8);
  static const muted = Color(0xFF3F544B);
  static const text = Color(0xFF173B2F);
  static const tasteTint = Color(0xFFF7E6D8);
  static const tasteBorder = Color(0xFFEBC8B0);
  static const discTint = Color(0xFFE7EDDD);
  static const discBorder = Color(0xFFC9D8BC);
  static const shareTint = Color(0xFFFBEFD6);
}

/// "← Start selling" + 5-segment progress + "Step x of 5".
class BoStepHeader extends StatelessWidget {
  final int step;
  final int total;
  final VoidCallback onBack;
  final String titleKey;

  const BoStepHeader({
    super.key,
    required this.step,
    required this.onBack,
    this.total = 5,
    this.titleKey = 'bo_start_selling',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              BoCircleButton(
                icon: Directionality.of(context) == ui.TextDirection.rtl
                    ? Icons.arrow_forward_rounded
                    : Icons.arrow_back_rounded,
                onTap: onBack,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  titleKey.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: BoColors.text,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: List.generate(total, (i) {
              final active = i < step;
              return Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  height: 4,
                  margin: EdgeInsetsDirectional.only(end: i == total - 1 ? 0 : 6),
                  decoration: BoxDecoration(
                    color: active ? BoColors.terracotta : BoColors.border,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              );
            }),
          ),
          const SizedBox(height: 10),
          Text(
            'bo_step_of'.tr(args: ['$step', '$total']),
            style: const TextStyle(fontSize: 12, color: BoColors.muted),
          ),
        ],
      ),
    );
  }
}

class BoCircleButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final Color background;
  const BoCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.background = BoColors.card,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: background,
      shape: const CircleBorder(side: BorderSide(color: BoColors.border)),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(icon, size: 21, color: BoColors.text),
        ),
      ),
    );
  }
}

class BoPrimaryButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final Color color;

  const BoPrimaryButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.color = BoColors.green,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      height: 48,
      child: ElevatedButton(
        onPressed: loading ? null : onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: color,
          disabledBackgroundColor: color.withValues(alpha: 0.45),
          elevation: 0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.4),
              )
            : Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFFF7F2E2),
                ),
              ),
      ),
    );
  }
}

class BoCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color color;
  final Color borderColor;
  final double borderWidth;

  const BoCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.onTap,
    this.color = BoColors.card,
    this.borderColor = BoColors.border,
    this.borderWidth = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: BorderSide(color: borderColor, width: borderWidth),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}

class BoChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;
  final bool showCheck;

  const BoChip({
    super.key,
    required this.label,
    required this.selected,
    this.onTap,
    this.showCheck = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
        decoration: BoxDecoration(
          color: selected ? BoColors.green : BoColors.card,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: selected ? BoColors.green : BoColors.border),
        ),
        child: Text(
          showCheck && selected ? '✓ $label' : label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w700,
            color: selected ? const Color(0xFFF7F2E2) : BoColors.text,
          ),
        ),
      ),
    );
  }
}

/// Title + subtitle shown at the top of each step.
class BoStepTitle extends StatelessWidget {
  final String title;
  final String subtitle;
  const BoStepTitle({super.key, required this.title, required this.subtitle});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: 24,
            fontWeight: FontWeight.w800,
            color: BoColors.text,
            letterSpacing: -0.4,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          subtitle,
          style: const TextStyle(fontSize: 13.5, color: BoColors.muted, height: 1.35),
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}

void boSnack(BuildContext context, String message, {bool error = true}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        behavior: SnackBarBehavior.floating,
        backgroundColor: error ? const Color(0xFFA4512C) : BoColors.green,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
}
