// ─────────────────────────────────────────
// Widget: CompactDishCard
// Description: Compact horizontal card for Explore screen (Screen 2):
//              - Square thumbnail on side (92x92)
//              - 3 text lines: Dish name, Seller + distance, Category pill + price
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class CompactDishCard extends StatelessWidget {
  final Dish dish;
  final VoidCallback onTap;

  const CompactDishCard({
    super.key,
    required this.dish,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isNew = dish.isNew && dish.isShareMeal; // NEW only on Share
    final isAlreadyShared = dish.isAlreadyShared;
    final isShare = dish.isShareMeal;
    final isTaste = dish.isTasteItem;
    final isDiscover = dish.isDiscoverItem;
    final isEod = dish.isEndOfDayBox && !isAlreadyShared;

    Color catBg;
    Color catBorder;
    String catLabel;
    if (isShare) {
      catBg = const Color(0xFFFBEFD6);
      catBorder = const Color(0xFFF6D99E);
      catLabel = dish.availabilityType == 'exchange' ? 'exchange'.tr() : 'hub_share'.tr();
    } else if (isTaste) {
      catBg = const Color(0xFFF7E6D8);
      catBorder = const Color(0xFFEFCBB2);
      catLabel = 'tab_taste'.tr();
    } else {
      catBg = const Color(0xFFE7EDDD);
      catBorder = const Color(0xFFCCDBBE);
      catLabel = 'tab_discover'.tr();
    }
    final cardBg = isEod
        ? (isTaste
            ? const Color(0xFFF7E6D8)
            : (isDiscover ? const Color(0xFFE7EDDD) : const Color(0xFFFBEFD6)))
        : surfaceColor;
    final cardBorder = isEod
        ? (isTaste
            ? const Color(0xFFD9845B).withValues(alpha: 0.7)
            : (isDiscover
                ? const Color(0xFF6E9A5A).withValues(alpha: 0.7)
                : const Color(0xFFF4B14C).withValues(alpha: 0.7)))
        : mainColor.withValues(alpha: 0.08);

    final double liveDist = LocationService().getDistanceToTarget(
      lat: dish.latitude,
      lng: dish.longitude,
      postalCode: dish.postalCode,
      city: dish.city,
      countryCode: dish.effectiveCountryCode,
    );
    final double resolvedDist = liveDist >= 0
        ? liveDist
        : (dish.hasDistance && dish.distance >= 0 ? dish.distance : -1.0);
    final distanceStr = resolvedDist >= 0
        ? ' · ~${LocationService().formatDistance(resolvedDist, approximate: dish.isApproximateLocation)}'
        : '';

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 92),
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: cardBorder, width: isEod ? 1.5 : 1),
          boxShadow: [
            BoxShadow(
              color: mainColor.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Row(
          children: [
            // Side Thumbnail
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  SizedBox(
                    width: 78,
                    height: 78,
                    child: Opacity(
                      opacity: isAlreadyShared ? 0.62 : 1.0,
                      child: dish.mainImageUrl.isNotEmpty &&
                              !dish.mainImageUrl.contains('assets')
                          ? CachedNetworkImage(memCacheWidth: 600, 
                              imageUrl: dish.mainImageUrl,
                              fit: BoxFit.cover,
                              placeholder: (_, __) => _buildBowlPlaceholder(),
                              errorWidget: (_, __, ___) => _buildBowlPlaceholder(),
                            )
                          : _buildBowlPlaceholder(),
                    ),
                  ),

                  // NEW badge (only on active dishes <12h) vs Shared already stamp on old/claimed share meals
                  if (isAlreadyShared)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.18),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 3),
                          decoration: BoxDecoration(
                            color: const Color(0xFF173B2F)
                                .withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(
                                color: const Color(0xFFFBF8F0)
                                    .withValues(alpha: 0.7),
                                width: 0.8),
                          ),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              '${'already_shared'.tr()} ♥',
                              maxLines: 1,
                              style: const TextStyle(
                                color: Color(0xFFFBF8F0),
                                fontSize: 8.5,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.2,
                              ),
                            ),
                          ),
                        ),
                      ),
                    )
                  else if (isNew)
                    Positioned(
                      top: 4,
                      left: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4B14C),
                          borderRadius: BorderRadius.circular(5),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.15),
                              blurRadius: 3,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(
                            color: Color(0xFF173B2F),
                            fontSize: 8.5,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: AppSpacing.s12),

            // Text Info (3 lines)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Line 1: Dish name
                  Text(
                    dish.name,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                      letterSpacing: -0.2,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 3),

                  // Line 2: Seller name (clickable to view profile) + distance
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: dish.chefId.trim().isEmpty
                        ? null
                        : () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ChefProfileScreen(
                                  chefId: dish.chefId,
                                  isShareCook: isShare,
                                ),
                              ),
                            );
                          },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 2),
                      child: Text(
                        '${dish.chefName}$distanceStr',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: textSecondary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),

                  // Line 3: Category badge pill + Price
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                        decoration: BoxDecoration(
                          color: catBg,
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: catBorder),
                        ),
                        child: Text(
                          catLabel,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                      ),
                      const Spacer(),
                      if (isAlreadyShared)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade200,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            'already_shared'.tr(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Colors.grey.shade700,
                            ),
                          ),
                        )
                      else if (isShare || dish.isSharing || dish.price == 0)
                        const SizedBox.shrink() // label already in the pill
                      else
                        Text(
                          '€${dish.price.toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                            color: Color(0xFF3B6D11),
                          ),
                        ),
                      const SizedBox(width: 4),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBowlPlaceholder() {
    return Container(
      color: const Color(0xFFFBEFD6),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '///',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w900,
                color: Color(0xFF173B2F),
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 32,
              height: 14,
              decoration: const BoxDecoration(
                color: Color(0xFF173B2F),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
