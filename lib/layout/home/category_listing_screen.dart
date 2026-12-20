// ─────────────────────────────────────────
// Screen: CategoryListingScreen
// Description: Explore listing page for Taste (Cultural Restaurants & Pro Chefs)
//              and Discover (Artisanal Shops, Farms & Heritage Producers).
//              Matches 2.jpeg design with cuisine flag filters, hero banner,
//              and rich multi-thumbnail cards.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/home/models/mock_hub_data.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class CategoryListingScreen extends StatefulWidget {
  final String categoryTitle; // 'Cultural Kitchens' or 'Farms & Producers'
  final String businessType; // 'cultural_restaurant', 'artisanal', 'home_chef', 'taste', 'discover'

  const CategoryListingScreen({
    super.key,
    required this.categoryTitle,
    required this.businessType,
  });

  @override
  State<CategoryListingScreen> createState() => _CategoryListingScreenState();
}

class _CategoryListingScreenState extends State<CategoryListingScreen> {
  // Created once per screen instead of on every build.
  late final Stream<QuerySnapshot> _chefsStream = FirebaseFirestore.instance
      .collection('users')
      .where('businessApproved', isEqualTo: true)
      .snapshots();
  String _selectedCuisine = 'All';

  final List<Map<String, String>> _cuisineFilters = [
    {'name': 'All', 'flag': ''},
    {'name': 'Moroccan', 'flag': '🇲🇦'},
    {'name': 'Italian', 'flag': '🇮🇹'},
    {'name': 'Turkish', 'flag': '🇹🇷'},
    {'name': 'Lebanese', 'flag': '🇱🇧'},
    {'name': 'French', 'flag': '🇫🇷'},
    {'name': 'Algerian', 'flag': '🇩🇿'},
    {'name': 'Mediterranean', 'flag': '🫒'},
    {'name': 'Indian', 'flag': '🇮🇳'},
    {'name': 'Tunisian', 'flag': '🇹🇳'},
    {'name': 'Egyptian', 'flag': '🇪🇬'},
  ];

  bool get _isTaste =>
      widget.businessType == 'cultural_restaurant' ||
      widget.businessType == 'taste' ||
      widget.categoryTitle.toLowerCase().contains('taste') ||
      widget.categoryTitle.toLowerCase().contains('kitchen') ||
      widget.categoryTitle.toLowerCase().contains('restaurant');

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: surfaceColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new, color: textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          widget.categoryTitle,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 18,
            color: textPrimary,
            letterSpacing: -0.3,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            icon: Icon(Iconsax.search_normal, color: textPrimary, size: 20),
            onPressed: () {},
          ),
          IconButton(
            icon: Icon(Iconsax.setting_4, color: textPrimary, size: 20),
            onPressed: () {},
          ),
        ],
      ),
      body: Column(
        children: [
          // ─────────────────────────────────────────
          // 1. HORIZONTAL CUISINE FILTER CHIPS WITH FLAGS
          // ─────────────────────────────────────────
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              itemCount: _cuisineFilters.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (context, index) {
                final item = _cuisineFilters[index];
                final isSelected = _selectedCuisine == item['name'];
                return GestureDetector(
                  onTap: () => setState(() => _selectedCuisine = item['name']!),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: isSelected ? mainColor : creamColor,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(
                        color: isSelected
                            ? mainColor
                            : mainColor.withValues(alpha: 0.12),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item['flag']!.isNotEmpty) ...[
                          Text(item['flag']!, style: const TextStyle(fontSize: 14)),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          item['name']!,
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                            color: isSelected ? creamColor : textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          const SizedBox(height: 8),

          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              physics: const BouncingScrollPhysics(),
              children: [
                // ─────────────────────────────────────────
                // 2. HERO PROMO BANNER
                // ─────────────────────────────────────────
                Container(
                  height: 160,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(22),
                    gradient: LinearGradient(
                      colors: [mainColor, mainColorLight],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: mainColor.withValues(alpha: 0.25),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: Stack(
                    children: [
                      Padding(
                        padding: const EdgeInsets.all(18),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              _isTaste
                                  ? 'Cultural Restaurants & Master Chefs'
                                  : 'Artisanal Producers & Local Farms',
                              style: TextStyle(
                                color: accentColor,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.2,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _isTaste
                                  ? 'discover_world_on_plate'.tr()
                                  : 'Handcrafted with passion,\nstraight from the maker.',
                              style: TextStyle(
                                color: creamColor,
                                fontSize: 18,
                                fontWeight: FontWeight.w900,
                                height: 1.2,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                              decoration: BoxDecoration(
                                color: accentColor,
                                borderRadius: BorderRadius.circular(99),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    _isTaste ? 'Explore Kitchens' : 'Explore Artisans',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(Icons.arrow_forward_rounded, size: 14, color: textPrimary),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: -10,
                        bottom: -10,
                        child: Opacity(
                          opacity: 0.85,
                          child: Image.asset(
                            _isTaste
                                ? 'assets/illustrations/category_row/hub_restaurants.png'
                                : 'assets/illustrations/category_row/hub_home_chefs.png',
                            width: 130,
                            height: 130,
                            fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Icon(
                              _isTaste ? Icons.restaurant : Icons.storefront,
                              color: Colors.white24,
                              size: 100,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // ─────────────────────────────────────────
                // 3. RESULTS SUMMARY & SORT BAR
                // ─────────────────────────────────────────
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        _isTaste
                            ? 'Cultural Restaurants & Chefs'
                            : 'Artisanal Shops & Producers',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w900,
                          color: textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: creamColor,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: mainColor.withValues(alpha: 0.1)),
                      ),
                      child: Row(
                        children: [
                          Text(
                            'sort_nearest'.tr(),
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                          const SizedBox(width: 4),
                          Icon(Icons.keyboard_arrow_down, size: 16, color: textPrimary),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),

                // ─────────────────────────────────────────
                // 4. RESTAURANTS / ARTISANALS STREAM & MOCK FALLBACK
                // ─────────────────────────────────────────
                StreamBuilder<QuerySnapshot>(
                  stream: _chefsStream,
                  builder: (context, snapshot) {
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(
                        child: Padding(
                          padding: EdgeInsets.all(40),
                          child: CircularProgressIndicator(),
                        ),
                      );
                    }

                    var rawDocs = snapshot.data?.docs ?? [];

                    // Filter Firestore docs to match businessType
                    var matchingDocs = rawDocs.where((doc) {
                      final data = doc.data() as Map<String, dynamic>;
                      final bType = (data['businessType'] ?? '').toString().toLowerCase();
                      if (_isTaste) {
                        return bType == 'cultural_restaurant' ||
                            bType == 'restaurant' ||
                            bType == 'professional_chef';
                      } else {
                        return bType == 'artisanal' ||
                            bType == 'artisan' ||
                            bType == 'farm' ||
                            bType == 'producer';
                      }
                    }).toList();

                    // Filter by cuisine if selected
                    if (_selectedCuisine != 'All') {
                      matchingDocs = matchingDocs.where((doc) {
                        final data = doc.data() as Map<String, dynamic>;
                        return data['cuisine']?.toString().toLowerCase() ==
                            _selectedCuisine.toLowerCase();
                      }).toList();
                    }

                    // If Firestore has no matching items, show rich mock sellers
                    if (matchingDocs.isEmpty) {
                      final allMock = _isTaste
                          ? MockHubData.getTasteSellers()
                          : MockHubData.getDiscoverSellers();

                      // Filter mock items by cuisine if selected
                      final displayedMock = _selectedCuisine == 'All'
                          ? allMock
                          : allMock.where((m) =>
                              m.cuisine.toLowerCase().contains(_selectedCuisine.toLowerCase()) ||
                              _selectedCuisine.toLowerCase().contains(m.cuisine.toLowerCase())).toList();

                      final finalItems = displayedMock.isNotEmpty ? displayedMock : allMock;

                      return ListView.separated(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: finalItems.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 16),
                        itemBuilder: (context, index) {
                          final seller = finalItems[index];
                          return _buildSellerListingCard(
                            seller.id,
                            seller.toMap(),
                            icon: seller.icon,
                            tintColor: seller.tintColor,
                          );
                        },
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: matchingDocs.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 16),
                      itemBuilder: (context, index) {
                        final chefDoc = matchingDocs[index];
                        final chefData = chefDoc.data() as Map<String, dynamic>;
                        return _buildSellerListingCard(chefDoc.id, chefData);
                      },
                    );
                  },
                ),
                const SizedBox(height: 32),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSellerListingCard(
    String chefId,
    Map<String, dynamic> data, {
    IconData? icon,
    Color? tintColor,
  }) {
    final name = data['businessName'] ?? data['chefName'] ?? data['name'] ?? 'Chef';
    final cuisine = data['cuisine'] ?? 'Authentic';
    final bio = data['bio'] ?? 'Traditional creations crafted with authentic ingredients.';
    final rating = (data['rating'] is num) ? (data['rating'] as num).toDouble() : 4.8;
    final reviewsCount = (data['reviewsCount'] is num) ? (data['reviewsCount'] as num).toInt() : 52;
    final coverUrl = data['cover'] ?? '';
    final avatarUrl = data['image'] ?? '';
    final price = data['price'] ?? '\$\$';
    final distance = data['distance'] ?? '0.8 km';
    final tag = data['tag'] as String?;
    final specialties = data['specialties'] as List<dynamic>?;
    final cardTint = tintColor ?? (_isTaste ? tasteTint : discTint);
    final cardIcon = icon ?? (_isTaste ? Icons.restaurant : Icons.storefront);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ChefProfileScreen(chefId: chefId),
          ),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          color: surfaceColor,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(color: mainColor.withValues(alpha: 0.08)),
          boxShadow: [
            BoxShadow(
              color: mainColor.withValues(alpha: 0.06),
              blurRadius: 14,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Cover Image with badges
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(21)),
                  child: coverUrl.isNotEmpty
                      ? CachedNetworkImage(memCacheWidth: 600, 
                          imageUrl: coverUrl,
                          height: 140,
                          width: double.infinity,
                          fit: BoxFit.cover,
                        )
                      : Container(
                          height: 135,
                          decoration: BoxDecoration(
                            color: cardTint,
                            gradient: LinearGradient(
                              colors: [
                                cardTint,
                                cardTint.withValues(alpha: 0.75),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: Stack(
                            children: [
                              Positioned(
                                right: -15,
                                bottom: -20,
                                child: Opacity(
                                  opacity: 0.12,
                                  child: Icon(
                                    cardIcon,
                                    size: 130,
                                    color: mainColor,
                                  ),
                                ),
                              ),
                              Center(
                                child: Container(
                                  width: 54,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    color: surfaceColor,
                                    shape: BoxShape.circle,
                                    boxShadow: [
                                      BoxShadow(
                                        color: mainColor.withValues(alpha: 0.08),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ],
                                  ),
                                  child: Icon(
                                    cardIcon,
                                    size: 26,
                                    color: mainColor,
                                  ),
                                ),
                              ),
                              if (tag != null && tag.isNotEmpty)
                                Positioned(
                                  bottom: 10,
                                  left: 10,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: surfaceColor.withValues(alpha: 0.95),
                                      borderRadius: BorderRadius.circular(8),
                                      boxShadow: [
                                        BoxShadow(
                                          color: mainColor.withValues(alpha: 0.05),
                                          blurRadius: 4,
                                        ),
                                      ],
                                    ),
                                    child: Text(
                                      tag,
                                      style: TextStyle(
                                        color: mainColor,
                                        fontSize: 10.5,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                ),
                // Distance badge
                Positioned(
                  top: 10,
                  left: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: mainColor.withValues(alpha: 0.8),
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on, color: Colors.white, size: 12),
                        const SizedBox(width: 3),
                        Text(
                          distance,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                // Favorite heart
                Positioned(
                  top: 10,
                  right: 10,
                  child: Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: surfaceColor,
                      shape: BoxShape.circle,
                      boxShadow: [
                        BoxShadow(
                          color: mainColor.withValues(alpha: 0.08),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                    child: Icon(Icons.favorite_border, size: 18, color: textPrimary),
                  ),
                ),
              ],
            ),

            // Card Body
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              name,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w900,
                                color: textPrimary,
                                letterSpacing: -0.2,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '$cuisine • $price',
                              style: TextStyle(
                                fontSize: 12.5,
                                color: textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Avatar / Monogram
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: cardTint,
                        backgroundImage: avatarUrl.isNotEmpty
                            ? CachedNetworkImageProvider(avatarUrl)
                            : null,
                        child: avatarUrl.isEmpty
                            ? Text(
                                name.isNotEmpty ? name[0].toUpperCase() : 'O',
                                style: TextStyle(
                                  fontWeight: FontWeight.w900,
                                  color: mainColor,
                                  fontSize: 16,
                                ),
                              )
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    bio,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      color: textSecondary,
                      height: 1.35,
                    ),
                  ),

                  // Specialties tag chips if available
                  if (specialties != null && specialties.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: specialties.map((s) {
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: creamColor,
                            borderRadius: BorderRadius.circular(6),
                            border: Border.all(color: mainColor.withValues(alpha: 0.08)),
                          ),
                          child: Text(
                            s.toString(),
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: textPrimary,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ],

                  const SizedBox(height: 10),
                  // Badges: Open now, rating
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: discTint,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'Open now',
                          style: TextStyle(
                            color: mainColor,
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Icon(Icons.star_rounded, size: 16, color: accentColor),
                      const SizedBox(width: 2),
                      Text(
                        '$rating ($reviewsCount)',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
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
}
