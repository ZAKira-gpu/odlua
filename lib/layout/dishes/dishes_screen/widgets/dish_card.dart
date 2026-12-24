// ─────────────────────────────────────────
// Widget: DishCard
// Description: Reusable card showing dish image, title, price,
//              rating, and chef name. Used in grids and lists.
// Contains: CachedNetworkImage, star rating, favorite toggle
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/client_orders/client_orders_screen.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'package:odlua/utils/location/services/location_obfuscation_service.dart';

class DishCard extends StatelessWidget {
  final Dish dish;
  final VoidCallback onCardTap;
  final VoidCallback onChefNameTap;
  final bool showOrderInfo;
  final OrderInfo? orderInfo;
  final double? height;

  const DishCard({
    super.key,
    required this.dish,
    required this.onCardTap,
    required this.onChefNameTap,
    this.showOrderInfo = false,
    this.orderInfo,
    this.height,
  });

  String _getDistanceRange(double distance) {
    if (distance < 0) return '';
    return LocationObfuscationService.getApproximateDistanceRange(distance);
  }

  /// Returns the full address string: street + city + postal + country.
  /// Falls back to city + postalCode for dishes that predate exactLocation.
  String _getAddressText() {
    // Use approximate address from structured location (includes street, city, postal, country)
    if (dish.approximateAddress != null &&
        dish.approximateAddress!.isNotEmpty) {
      return dish.approximateAddress!;
    }
    // Legacy fallback: city + postalCode
    final parts = <String>[
      if (dish.city?.isNotEmpty == true) dish.city!,
      if (dish.postalCode?.isNotEmpty == true) dish.postalCode!,
    ];
    return parts.join(', ');
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'reserved':
        return Colors.orange;
      case 'confirmed':
        return Colors.green;
      case 'paid':
        return Colors.blue;
      case 'completed':
        return Colors.purple;
      case 'declined':
        return Colors.red;
      case 'expired':
        return Colors.grey;
      case 'cancelled':
        return Colors.grey;
      default:
        return Colors.grey;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'reserved':
        return 'pending'.tr();
      case 'confirmed':
        return 'confirmed'.tr();
      case 'paid':
        return 'paid'.tr();
      case 'completed':
        return 'completed'.tr();
      case 'declined':
        return 'declined'.tr();
      case 'expired':
        return 'expired'.tr();
      case 'cancelled':
        return 'cancelled'.tr();
      default:
        return status;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: mainColor.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: mainColor.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 6),
            spreadRadius: -2,
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onCardTap,
            splashColor: mainColor.withValues(alpha: 0.08),
            highlightColor: mainColor.withValues(alpha: 0.04),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 🖼️ IMAGE SECTION (50%)
                Expanded(
                  flex: 5,
                  child: Stack(
                    children: [
                      // Main Image
                      Positioned.fill(
                        child: Hero(
                          tag: 'dish-image-${dish.id}',
                          child: Image.network(dish.mainImageUrl, cacheWidth: 600,
                            fit: BoxFit.cover,
                            errorBuilder: (context, error, stackTrace) {
                              return Container(
                                color: secondaryBackgroundColor,
                                child: Icon(Iconsax.gallery,
                                    size: 32, color: Colors.grey.shade400),
                              );
                            },
                            loadingBuilder: (context, child, loadingProgress) {
                              if (loadingProgress == null) return child;
                              return Container(
                                color: secondaryBackgroundColor,
                                child: Center(
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: mainColor,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),

                      // Gradient Overlay
                      Positioned.fill(
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Colors.black.withValues(alpha: 0.04),
                                Colors.transparent,
                                Colors.transparent,
                                Colors.black.withValues(alpha: 0.12),
                              ],
                            ),
                          ),
                        ),
                      ),

                      // NEW Badge (Top Right) - Website Saffron styling
                      if (dish.isShareMeal &&
                          DateTime.now()
                                  .difference(dish.createdAt.toDate())
                                  .inHours <
                              12)
                        Positioned(
                          top: 10,
                          right: 10,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 9, vertical: 4),
                            decoration: BoxDecoration(
                              color: accentColor,
                              borderRadius: BorderRadius.circular(99),
                              boxShadow: [
                                BoxShadow(
                                  color: mainColor.withValues(alpha: 0.25),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Text(
                              'badge_new'.tr(),
                              style: TextStyle(
                                  fontSize: 10,
                                  color: mainColor,
                                  fontWeight: FontWeight.w900,
                                  letterSpacing: 0.6),
                            ),
                          ),
                        ),

                      // Status Badges (Top Left)
                      if (!dish.isAvailable ||
                          (showOrderInfo && orderInfo != null))
                        Positioned(
                          top: 12,
                          left: 12,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (!dish.isAvailable)
                                Container(
                                  margin: const EdgeInsets.only(bottom: 4),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEF4444),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color:
                                            Colors.black.withValues(alpha: 0.2),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text('sold_out'.tr(),
                                      style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700)),
                                ),
                              if (showOrderInfo && orderInfo != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10, vertical: 5),
                                  decoration: BoxDecoration(
                                    color:
                                        _getStatusColor(orderInfo!.orderStatus),
                                    borderRadius: BorderRadius.circular(12),
                                    boxShadow: [
                                      BoxShadow(
                                        color: _getStatusColor(
                                                orderInfo!.orderStatus)
                                            .withValues(alpha: 0.4),
                                        blurRadius: 8,
                                        offset: const Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  child: Text(
                                      _getStatusText(orderInfo!.orderStatus),
                                      style: const TextStyle(
                                          fontSize: 10,
                                          color: Colors.white,
                                          fontWeight: FontWeight.w700)),
                                ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                // 📝 CONTENT SECTION (50%)
                Expanded(
                  flex: 5,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        // Dish Name & Chef Info
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              dish.name,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                color: textPrimary,
                                height: 1.2,
                                letterSpacing: -0.3,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            GestureDetector(
                              onTap: onChefNameTap,
                              child: Row(
                                children: [
                                  Icon(Iconsax.user,
                                      size: 13, color: textSecondary),
                                  const SizedBox(width: 4),
                                  Expanded(
                                    child: Text(
                                      dish.chefName,
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: textSecondary,
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),

                        // Location Row
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            if (!dish.hideAddressTitle &&
                                _getAddressText().isNotEmpty)
                              Expanded(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.location_on_outlined,
                                        size: 13, color: textTertiary),
                                    const SizedBox(width: 2),
                                    Expanded(
                                      child: Text(
                                        _getAddressText(),
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: textTertiary,
                                          fontWeight: FontWeight.w500,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            if (!dish.hideAddressTitle &&
                                _getAddressText().isNotEmpty &&
                                dish.hasDistance &&
                                dish.distance >= 0)
                              const SizedBox(width: 6),
                            if (dish.hasDistance && dish.distance >= 0)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3.5),
                                decoration: BoxDecoration(
                                  color: creamColor,
                                  borderRadius: BorderRadius.circular(99),
                                  border: Border.all(
                                      color:
                                          mainColor.withValues(alpha: 0.12)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Iconsax.location,
                                        size: 12, color: mainColor),
                                    const SizedBox(width: 3),
                                    Text(
                                      _getDistanceRange(dish.distance),
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: mainColor,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
