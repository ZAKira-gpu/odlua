// ─────────────────────────────────────────
// Widget: HomeContentSections
// Description: The 3 horizontal content rows on Home screen:
//              1. Shared nearby (category: share)
//              2. Taste near you (category: taste)
//              3. Discover local (category: discover)
//              - Sorted by 'Cooked today' first, then nearest distance (max 50 km).
//              - 'See all' opens Explore with that category selected.
//              - Shows clean unified empty state if 0 items nearby.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/dishes/add_dishes/add_dishes_screen.dart';
import 'package:odlua/layout/dishes/dish_details_screen.dart';
import 'package:odlua/layout/dishes/dishes_screen/dishes_screens.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/constants/image_strings.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class HomeContentSections extends StatefulWidget {
  const HomeContentSections({super.key});

  @override
  State<HomeContentSections> createState() => _HomeContentSectionsState();
}

class _HomeContentSectionsState extends State<HomeContentSections> {
  final DishService _dishService = DishService();
  final LocationService _locationService = LocationService();

  @override
  void initState() {
    super.initState();
    _locationService.addListener(_onLocationChanged);
  }

  @override
  void dispose() {
    _locationService.removeListener(_onLocationChanged);
    super.dispose();
  }

  void _onLocationChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  int _compareLatestFirst(Dish a, Dish b) {
    final timeCmp = b.createdAt.compareTo(a.createdAt);
    if (timeCmp != 0) return timeCmp;
    if (a.hasDistance && b.hasDistance && a.distance >= 0 && b.distance >= 0) {
      return a.distance.compareTo(b.distance);
    }
    return 0;
  }

  List<Dish> _filterAndSortDishes(List<Dish> allDishes, String category) {
    final matching = allDishes.where((dish) {
      if (!dish.matchesCountry(_locationService.countryCode)) return false;
      if (dish.isManuallyPaused) return false;

      final isShareMeal = dish.isShareMeal;
      final allowOldShare = category == 'share' && isShareMeal && dish.isAlreadyShared;

      if (!allowOldShare) {
        if (dish.isExpired) return false;
        if (!dish.isAvailable) return false; // Item 22: Paused plates must not show
        if (isShareMeal && (dish.availableStock <= 0 || dish.stock <= 0)) {
          return false;
        }
      }

      if (category == 'all') return true;

      final cat = dish.category.toLowerCase();
      final avail = dish.availabilityType.toLowerCase();

      bool matchesCategory = false;
      if (category == 'share') {
        matchesCategory = cat == 'share' ||
            avail == 'donate' ||
            avail == 'exchange' ||
            dish.isSharing ||
            cat == 'other' ||
            cat == 'dish' ||
            cat.isEmpty;
      } else if (category == 'taste') {
        matchesCategory = cat == 'taste' ||
            dish.businessType == 'cultural_restaurant' ||
            dish.businessType == 'bakery';
      } else if (category == 'discover') {
        matchesCategory = cat == 'discover' ||
            dish.businessType == 'artisanal' ||
            dish.businessType == 'farm' ||
            dish.businessType == 'beekeeper' ||
            dish.businessType == 'producer' ||
            dish.businessType == 'shop' ||
            dish.businessType == 'specialty_shop';
      }

      return matchesCategory;
    }).map((dish) {
      final dist = _locationService.getDistanceToTarget(
        lat: dish.latitude,
        lng: dish.longitude,
        postalCode: dish.postalCode,
        city: dish.city,
        countryCode: dish.effectiveCountryCode,
      );
      if (dist >= 0) {
        return dish.copyWith(distance: dist);
      }
      return dish;
    }).toList();

    // Distance-first for "Near you" rows, newest as tie-breaker.
    final active = matching.where((d) => !d.isAlreadyShared).toList()
      ..sort((a, b) {
        final ad = (a.hasDistance && a.distance >= 0) ? a.distance : 999999.0;
        final bd = (b.hasDistance && b.distance >= 0) ? b.distance : 999999.0;
        final cmp = ad.compareTo(bd);
        return cmp != 0 ? cmp : _compareLatestFirst(a, b);
      });
    final nearbyActive = active.where((d) => !d.hasDistance || d.distance < 0 || d.distance <= 50.0).toList();
    final oldShared = matching
        .where((d) => d.isAlreadyShared && (!d.hasDistance || d.distance < 0 || d.distance <= 50.0))
        .toList()
      ..sort(_compareLatestFirst);

    return [
      ...(nearbyActive.isNotEmpty ? nearbyActive : active),
      if (category == 'share') ...oldShared.take(6),
    ];
  }

  void _openCategoryExplore(String category) {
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
    return StreamBuilder<List<Dish>>(
      stream: _dishService.getAllDishes(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(
            child: Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            ),
          );
        }

        final allDishes = (snapshot.data ?? [])
            .where((dish) => dish.matchesCountry(_locationService.countryCode))
            .toList();

        // Attach distances to all dishes
        final allWithDistance = allDishes.map((dish) {
          final dist = _locationService.getDistanceToTarget(
            lat: dish.latitude,
            lng: dish.longitude,
            postalCode: dish.postalCode,
            city: dish.city,
            countryCode: dish.effectiveCountryCode,
          );
          if (dist >= 0) {
            return dish.copyWith(distance: dist);
          }
          return dish;
        }).toList();

        // Sort: active first, then latest shared/created meals first
        allWithDistance.sort((a, b) {
          if (a.isAlreadyShared != b.isAlreadyShared) {
            return a.isAlreadyShared ? 1 : -1;
          }
          return _compareLatestFirst(a, b);
        });

        final shareDishes = _filterAndSortDishes(allWithDistance, 'share');
        final tasteDishes = _filterAndSortDishes(allWithDistance, 'taste');
        final discoverDishes = _filterAndSortDishes(allWithDistance, 'discover');

        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Row 1: Shared nearby
            _buildSectionHeader(
              title: 'shared_nearby'.tr(),
              category: 'share',
            ),
            const SizedBox(height: AppSpacing.s8),
            if (shareDishes.isNotEmpty)
              _buildDishesRow(shareDishes, isShare: true)
            else
              _buildCategoryEncouragementCard(
                category: 'share',
                imageAsset: NImages.emptyNoMealsNearbyPng,
                title: 'no_meals_nearby_yet'.tr(),
                subtitle: 'be_first_to_share_description'.tr(),
                buttonLabel: 'share_a_meal'.tr(),
                buttonIcon: Icons.volunteer_activism_rounded,
                onTap: () {
                  Navigator.push(
                    context,
                    MaterialPageRoute(builder: (_) => const AddDishesScreen()),
                  );
                },
              ),
            const SizedBox(height: AppSpacing.s12),

            // Row 2: Taste nearby
            _buildSectionHeader(
              title: 'taste_nearby'.tr(),
              category: 'taste',
            ),
            const SizedBox(height: AppSpacing.s8),
            if (tasteDishes.isNotEmpty)
              _buildDishesRow(tasteDishes, isShare: false)
            else
              _buildCategoryEncouragementCard(
                category: 'taste',
                imageAsset: NImages.emptyComingSoonPng,
                badgeLabel: 'coming_soon_badge'.tr(),
                title: 'tab_taste'.tr(),
                subtitle: 'taste_coming_soon_desc'.tr(),
                buttonLabel: 'explore_share'.tr(),
                buttonIcon: Icons.volunteer_activism_rounded,
                onTap: () => _openCategoryExplore('share'),
                secondaryPromptLabel: 'taste_provider_link'.tr(),
                secondaryButtonLabel: 'join_seller_waitlist'.tr(),
                secondaryButtonIcon: Icons.storefront_outlined,
                onSecondaryButtonTap: () => LegalLinksHelper.openInAppUrl(
                  LegalLinksHelper.waitlistUrl,
                  context: context,
                ),
              ),
            const SizedBox(height: AppSpacing.s12),

            // Row 3: Discover nearby
            _buildSectionHeader(
              title: 'discover_nearby'.tr(),
              category: 'discover',
            ),
            const SizedBox(height: AppSpacing.s8),
            if (discoverDishes.isNotEmpty)
              _buildDishesRow(discoverDishes, isShare: false)
            else
              _buildCategoryEncouragementCard(
                category: 'discover',
                imageAsset: NImages.emptyComingSoonPng,
                badgeLabel: 'coming_soon_badge'.tr(),
                title: 'tab_discover'.tr(),
                subtitle: 'discover_coming_soon_desc'.tr(),
                buttonLabel: 'explore_share'.tr(),
                buttonIcon: Icons.volunteer_activism_rounded,
                onTap: () => _openCategoryExplore('share'),
                secondaryPromptLabel: 'discover_provider_link'.tr(),
                secondaryButtonLabel: 'join_seller_waitlist'.tr(),
                secondaryButtonIcon: Icons.storefront_outlined,
                onSecondaryButtonTap: () => LegalLinksHelper.openInAppUrl(
                  LegalLinksHelper.waitlistUrl,
                  context: context,
                ),
              ),
            const SizedBox(height: AppSpacing.s12),
          ],
        );
      },
    );
  }

  Widget _buildCategoryEncouragementCard({
    required String category,
    required String imageAsset,
    required String title,
    required String subtitle,
    required String buttonLabel,
    required IconData buttonIcon,
    required VoidCallback onTap,
    String? badgeLabel,
    String? secondaryPromptLabel,
    String? secondaryButtonLabel,
    IconData? secondaryButtonIcon,
    VoidCallback? onSecondaryButtonTap,
  }) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMarginLarge),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: mainColor.withValues(alpha: 0.08)),
        boxShadow: [
          BoxShadow(
            color: mainColor.withValues(alpha: 0.03),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Image.asset(
            imageAsset,
            width: 54,
            height: 54,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (badgeLabel != null && badgeLabel.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFBEFD6),
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          badgeLabel,
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF173B2F),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(
                    fontSize: 12,
                    color: textSecondary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ElevatedButton.icon(
                      onPressed: onTap,
                      icon: Icon(buttonIcon, size: 14, color: creamColor),
                      label: Text(
                        buttonLabel,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: creamColor,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: mainColor,
                        foregroundColor: creamColor,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 7),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                        elevation: 0,
                      ),
                    ),
                    if (secondaryButtonLabel != null &&
                        onSecondaryButtonTap != null) ...[
                      const SizedBox(height: 8),
                      if (secondaryPromptLabel != null &&
                          secondaryPromptLabel.isNotEmpty) ...[
                        Text(
                          secondaryPromptLabel,
                          style: TextStyle(
                            fontSize: 11,
                            color: textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      OutlinedButton.icon(
                        onPressed: onSecondaryButtonTap,
                        icon: Icon(
                          secondaryButtonIcon ?? Icons.storefront_outlined,
                          size: 14,
                          color: mainColor,
                        ),
                        label: Text(
                          secondaryButtonLabel,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: mainColor,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: mainColor,
                          side: BorderSide(
                            color: mainColor.withValues(alpha: 0.35),
                          ),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 7),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader({required String title, required String category}) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMarginLarge),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            title,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: textPrimary,
              letterSpacing: -0.3,
            ),
          ),
          InkWell(
            onTap: () => _openCategoryExplore(category),
            borderRadius: BorderRadius.circular(8),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                children: [
                  Text(
                    'see_all'.tr(),
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: mainColor,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.arrow_forward_ios_rounded, size: 11, color: mainColor),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDishesRow(List<Dish> dishes, {bool isShare = false}) {
    return SizedBox(
      height: 168,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMarginLarge),
        itemCount: dishes.length,
        separatorBuilder: (_, __) => const SizedBox(width: AppSpacing.s12),
        itemBuilder: (context, index) {
          final dish = dishes[index];
          return _buildDishCard(dish, isShare: isShare);
        },
      ),
    );
  }

  Widget _buildDishCard(Dish dish, {bool isShare = false}) {
    final isNew = dish.isNew && dish.isShareMeal; // NEW only on Share
    final isAlreadyShared = dish.isAlreadyShared;
    final distanceText = dish.hasDistance && dish.distance >= 0
        ? ' · ~${_locationService.formatDistance(dish.distance, approximate: dish.isApproximateLocation)}'
        : '';

    final isShareDish = isShare || dish.isSharing || dish.price == 0 || dish.category.toLowerCase() == 'share';
    final isExchange = dish.availabilityType == 'exchange' || dish.tags.contains('exchange');
    final typeLabel = isAlreadyShared
        ? 'already_shared'.tr()
        : (isShareDish
            ? (isExchange ? 'exchange'.tr() : 'hub_share'.tr())
            : '€${dish.price.toStringAsFixed(2)}');

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DishDetailsScreen(dish: dish)),
        );
      },
      child: Container(
        width: 150,
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: mainColor.withValues(alpha: 0.08)),
          boxShadow: [
            BoxShadow(
              color: mainColor.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image with Badges
            ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
              child: Stack(
                children: [
                  SizedBox(
                    height: 96,
                    width: double.infinity,
                    child: Opacity(
                      opacity: isAlreadyShared ? 0.65 : 1.0,
                      child: dish.mainImageUrl.isNotEmpty &&
                              !dish.mainImageUrl.contains('assets')
                          ? CachedNetworkImage(memCacheWidth: 600, 
                              imageUrl: dish.mainImageUrl,
                              fit: BoxFit.cover,
                              placeholder: (_, __) => _buildWarmBowlPlaceholder(),
                              errorWidget: (_, __, ___) =>
                                  _buildWarmBowlPlaceholder(),
                            )
                          : _buildWarmBowlPlaceholder(),
                    ),
                  ),

                  // Shared already stamp on old/claimed share meals, or NEW badge (<12h)
                  if (isAlreadyShared)
                    Positioned.fill(
                      child: Container(
                        color: Colors.black.withValues(alpha: 0.16),
                        alignment: Alignment.center,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3.5),
                          decoration: BoxDecoration(
                            color: const Color(0xFF173B2F)
                                .withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(7),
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
                                fontSize: 9.5,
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
                      top: 8,
                      left: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4B14C),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text(
                          'NEW',
                          style: TextStyle(
                            color: Color(0xFF173B2F),
                            fontSize: 10,
                            fontWeight: FontWeight.w900,
                            letterSpacing: 0.2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),

            // Text Info (Page 2 #8: Name, Cook · Dist, Type)
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 7, 9, 7),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dish.name,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: textPrimary,
                      height: 1.18,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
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
                    child: Text(
                      '${dish.chefName}$distanceText',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    typeLabel,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildWarmBowlPlaceholder() {
    return Container(
      color: const Color(0xFFFBEFD6),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '///',
              style: TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w900,
                color: const Color(0xFF173B2F).withValues(alpha: 0.7),
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 38,
              height: 18,
              decoration: const BoxDecoration(
                color: Color(0xFF173B2F),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(16)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
