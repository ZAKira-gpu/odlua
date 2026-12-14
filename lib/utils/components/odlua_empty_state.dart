// ─────────────────────────────────────────
// Component: OdluaEmptyState
// Description: Unified branded empty state widget for Odlua using
//              custom illustrations (No Meals, No Requests, No Orders,
//              No Messages, Coming Soon In Your Area).
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/utils/constants/image_strings.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

enum EmptyStateType {
  noMealsNearby,
  noRequestsYet,
  noOrdersYet,
  noMessages,
  comingSoonInYourArea,
}

class OdluaEmptyState extends StatelessWidget {
  final String imagePath;
  final String title;
  final String? badgeLabel;
  final String? description;
  final String? actionLabel;
  final VoidCallback? onAction;
  final IconData? actionIcon;
  final String? secondaryActionPrompt;
  final String? secondaryActionLabel;
  final IconData? secondaryActionIcon;
  final VoidCallback? onSecondaryAction;
  final double imageWidth;
  final double imageHeight;
  final EdgeInsetsGeometry padding;

  const OdluaEmptyState({
    super.key,
    required this.imagePath,
    required this.title,
    this.badgeLabel,
    this.description,
    this.actionLabel,
    this.onAction,
    this.actionIcon,
    this.secondaryActionPrompt,
    this.secondaryActionLabel,
    this.secondaryActionIcon,
    this.onSecondaryAction,
    this.imageWidth = 180,
    this.imageHeight = 144,
    this.padding = const EdgeInsets.all(AppSpacing.s24),
  });

  /// Factory for "No Meals Nearby" (Screen 2 Home / Category / Dishes Search)
  factory OdluaEmptyState.noMealsNearby({
    Key? key,
    String? title,
    String? description,
    String? actionLabel,
    VoidCallback? onAction,
    IconData? actionIcon,
    double imageWidth = 144,
    double imageHeight = 116,
    EdgeInsetsGeometry padding = const EdgeInsets.all(AppSpacing.s16),
  }) {
    return OdluaEmptyState(
      key: key,
      imagePath: NImages.emptyNoMealsNearbyPng,
      title: title ?? 'no_meals_nearby_yet'.tr(),
      description: description ?? 'be_first_to_share_description'.tr(),
      actionLabel: actionLabel,
      onAction: onAction,
      actionIcon: actionIcon,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      padding: padding,
    );
  }

  /// Factory for "No Requests Yet" (Screen 8 Activity requests & shares)
  factory OdluaEmptyState.noRequestsYet({
    Key? key,
    String? title,
    String? description,
    String? actionLabel,
    VoidCallback? onAction,
    IconData? actionIcon,
    double imageWidth = 180,
    double imageHeight = 144,
    EdgeInsetsGeometry padding = const EdgeInsets.all(AppSpacing.s24),
  }) {
    return OdluaEmptyState(
      key: key,
      imagePath: NImages.emptyNoRequestsYetPng,
      title: title ?? 'no_requests_yet'.tr(),
      description: description ?? 'no_requests_desc'.tr(),
      actionLabel: actionLabel,
      onAction: onAction,
      actionIcon: actionIcon,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      padding: padding,
    );
  }

  /// Factory for "No Orders Yet" (Screen 8 Chef Dashboard Orders / Client Orders)
  factory OdluaEmptyState.noOrdersYet({
    Key? key,
    String? title,
    String? description,
    String? actionLabel,
    VoidCallback? onAction,
    IconData? actionIcon,
    double imageWidth = 180,
    double imageHeight = 144,
    EdgeInsetsGeometry padding = const EdgeInsets.all(AppSpacing.s24),
  }) {
    return OdluaEmptyState(
      key: key,
      imagePath: NImages.emptyNoOrdersYetPng,
      title: title ?? 'no_orders_found'.tr(),
      description: description ?? 'orders_will_appear_here'.tr(),
      actionLabel: actionLabel,
      onAction: onAction,
      actionIcon: actionIcon,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      padding: padding,
    );
  }

  /// Factory for "No Messages" (Screen 5 Chat conversation list)
  factory OdluaEmptyState.noMessages({
    Key? key,
    String? title,
    String? description,
    String? actionLabel,
    VoidCallback? onAction,
    IconData? actionIcon,
    double imageWidth = 180,
    double imageHeight = 144,
    EdgeInsetsGeometry padding = const EdgeInsets.all(AppSpacing.s24),
  }) {
    return OdluaEmptyState(
      key: key,
      imagePath: NImages.emptyNoMessagesPng,
      title: title ?? 'start_a_conversation'.tr(),
      description: description ?? 'no_messages_yet'.tr(),
      actionLabel: actionLabel,
      onAction: onAction,
      actionIcon: actionIcon,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      padding: padding,
    );
  }

  /// Factory for "Coming Soon In Your Area" (Location modal / Out of radius / Empty Taste & Discover)
  factory OdluaEmptyState.comingSoonInYourArea({
    Key? key,
    String? title,
    String? badgeLabel,
    String? description,
    String? actionLabel,
    VoidCallback? onAction,
    IconData? actionIcon,
    String? secondaryActionPrompt,
    String? secondaryActionLabel,
    IconData? secondaryActionIcon,
    VoidCallback? onSecondaryAction,
    double imageWidth = 180,
    double imageHeight = 144,
    EdgeInsetsGeometry padding = const EdgeInsets.all(AppSpacing.s24),
  }) {
    return OdluaEmptyState(
      key: key,
      imagePath: NImages.emptyComingSoonPng,
      title: title ?? 'coming_soon_in_your_area'.tr(),
      badgeLabel: badgeLabel,
      description: description ?? 'coming_soon_in_your_area_desc'.tr(),
      actionLabel: actionLabel,
      onAction: onAction,
      actionIcon: actionIcon,
      secondaryActionPrompt: secondaryActionPrompt,
      secondaryActionLabel: secondaryActionLabel,
      secondaryActionIcon: secondaryActionIcon,
      onSecondaryAction: onSecondaryAction,
      imageWidth: imageWidth,
      imageHeight: imageHeight,
      padding: padding,
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textPrimary = isDark ? Colors.white : const Color(0xFF173B2F);
    final textSecondary = isDark ? Colors.white70 : const Color(0xFF6B7280);

    return Center(
      child: SingleChildScrollView(
        padding: padding,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Illustration
            Image.asset(
              imagePath,
              width: imageWidth,
              height: imageHeight,
              fit: BoxFit.contain,
              errorBuilder: (_, __, ___) => Container(
                width: 80,
                height: 80,
                decoration: const BoxDecoration(
                  color: Color(0xFFFBEFD6),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.restaurant_menu_rounded,
                  color: Color(0xFF173B2F),
                  size: 36,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.s12),

            // Badge (optional)
            if (badgeLabel != null && badgeLabel!.isNotEmpty) ...[
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFFBEFD6),
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: const Color(0xFFF6D99E)),
                ),
                child: Text(
                  badgeLabel!,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF173B2F),
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.s10),
            ],

            // Title
            Text(
              title,
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w900,
                color: textPrimary,
                letterSpacing: -0.3,
              ),
              textAlign: TextAlign.center,
            ),

            // Description
            if (description != null && description!.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.s8),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 320),
                child: Text(
                  description!,
                  style: TextStyle(
                    fontSize: 13.5,
                    color: textSecondary,
                    height: 1.4,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ],

            // Action Button
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: AppSpacing.s12),
              ElevatedButton.icon(
                onPressed: onAction,
                icon: actionIcon != null
                    ? Icon(actionIcon, size: 18)
                    : const SizedBox.shrink(),
                label: Text(
                  actionLabel!,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: mainColor,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  elevation: 0,
                ),
              ),
            ],

            // Secondary Seller Waitlist CTA (below primary Explore Share button)
            if (secondaryActionLabel != null &&
                onSecondaryAction != null) ...[
              const SizedBox(height: AppSpacing.s16),
              if (secondaryActionPrompt != null &&
                  secondaryActionPrompt!.isNotEmpty) ...[
                Text(
                  secondaryActionPrompt!,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: textSecondary,
                    fontWeight: FontWeight.w500,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.s8),
              ],
              OutlinedButton.icon(
                onPressed: onSecondaryAction,
                icon: Icon(
                  secondaryActionIcon ?? Icons.storefront_outlined,
                  size: 18,
                  color: mainColor,
                ),
                label: Text(
                  secondaryActionLabel!,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: mainColor,
                  ),
                ),
                style: OutlinedButton.styleFrom(
                  foregroundColor: mainColor,
                  side: BorderSide(color: mainColor.withValues(alpha: 0.4)),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
