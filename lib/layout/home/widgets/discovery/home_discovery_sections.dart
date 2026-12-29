// ─────────────────────────────────────────
// Widget: HomeDiscoverySections
// Description: Multi-stream discovery carousels for the Homepage (1.jpeg):
//              1. Cultural Restaurants (Al Dar, Le Couscous, etc.)
//              2. Home Chefs (Fatima, Samira, Leyla, etc.)
//              3. Sharing (Donations/Free/Exchange dishes)
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/dishes/dish_details_screen.dart';
import 'package:odlua/layout/dishes/dishes_screen/dishes_screens.dart';
import 'package:odlua/layout/home/category_listing_screen.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class HomeDiscoverySections extends StatelessWidget {
  const HomeDiscoverySections({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Main Section Header
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          child: Row(
            children: [
              Icon(Icons.location_on, color: mainColor, size: 20),
              const SizedBox(width: 6),
              const Text(
                'Discovery Around You',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF111827),
                  letterSpacing: -0.4,
                ),
              ),
              const Spacer(),
              Text(
                'See all',
                style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: mainColor),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),

        // ─────────────────────────────────────────
        // 1. CULTURAL RESTAURANTS CAROUSEL
        // ─────────────────────────────────────────
        _buildSubHeader(
          context: context,
          title: 'Cultural Restaurants',
          onSeeAll: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CategoryListingScreen(
                  categoryTitle: 'Cultural Restaurants',
                  businessType: 'cultural_restaurant',
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        _buildRestaurantsStream(),
        const SizedBox(height: 24),

        // ─────────────────────────────────────────
        // 2. HOME CHEFS CAROUSEL
        // ─────────────────────────────────────────
        _buildSubHeader(
          context: context,
          title: 'Home Chefs',
          onSeeAll: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const CategoryListingScreen(
                  categoryTitle: 'Home Chefs',
                  businessType: 'home_chef',
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        _buildHomeChefsStream(),
        const SizedBox(height: 24),

        // ─────────────────────────────────────────
        // 3. SHARING (COMMUNITY MEALS) CAROUSEL
        // ─────────────────────────────────────────
        _buildSubHeader(
          context: context,
          title: 'Sharing',
          onSeeAll: () {
            Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => const DishesScreen(initialFilter: 'donate'),
              ),
            );
          },
        ),
        const SizedBox(height: 12),
        _buildSharingStream(),
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _buildSubHeader({
    required BuildContext context,
    required String title,
    required VoidCallback onSeeAll,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF1F2937),
            ),
          ),
          GestureDetector(
            onTap: onSeeAll,
            child: Text(
              'See all',
              style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: mainColor),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // RESTAURANTS STREAM
  // ─────────────────────────────────────────
  Widget _buildRestaurantsStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('businessApproved', isEqualTo: true)
          .limit(6)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _buildMockRestaurants(context);
        }

        final docs = snapshot.data!.docs;
        return SizedBox(
          height: 190,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              return _buildRestaurantCard(context, doc.id, data);
            },
          ),
        );
      },
    );
  }

  Widget _buildRestaurantCard(BuildContext context, String chefId, Map<String, dynamic> data) {
    final name = data['businessName'] ?? data['chefName'] ?? data['name'] ?? 'Restaurant';
    final cuisine = data['cuisine'] ?? 'Moroccan';
    final coverUrl = data['cover'] ?? '';
    final rating = (data['rating'] is num) ? (data['rating'] as num).toDouble() : 4.7;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChefProfileScreen(chefId: chefId)),
        );
      },
      child: Container(
        width: 175,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
                  child: coverUrl.isNotEmpty
                      ? CachedNetworkImage(memCacheWidth: 600, imageUrl: coverUrl, height: 100, width: double.infinity, fit: BoxFit.cover)
                      : Container(height: 100, color: const Color(0xFFF3F4F6), child: const Center(child: Icon(Icons.restaurant, color: Colors.grey))),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                    decoration: BoxDecoration(color: Colors.black.withOpacity(0.6), borderRadius: BorderRadius.circular(8)),
                    child: const Text('0.8 km', style: TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold)),
                  ),
                ),
                const Positioned(
                  top: 8,
                  right: 8,
                  child: Icon(Icons.favorite_border, color: Colors.white, size: 18),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13.5)),
                  const SizedBox(height: 2),
                  Text('$cuisine Cuisine', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      const Icon(Icons.star_rounded, size: 14, color: Color(0xFFD97706)),
                      const SizedBox(width: 3),
                      Text(rating.toStringAsFixed(1), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
                      const Spacer(),
                      Text('Open now', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: Colors.green.shade700)),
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

  // ─────────────────────────────────────────
  // HOME CHEFS STREAM
  // ─────────────────────────────────────────
  Widget _buildHomeChefsStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('users')
          .where('businessApproved', isEqualTo: true)
          .limit(6)
          .snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
          return _buildMockHomeChefs(context);
        }

        final docs = snapshot.data!.docs;
        return SizedBox(
          height: 155,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: docs.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final doc = docs[index];
              final data = doc.data() as Map<String, dynamic>;
              return _buildChefCard(context, doc.id, data);
            },
          ),
        );
      },
    );
  }

  Widget _buildChefCard(BuildContext context, String chefId, Map<String, dynamic> data) {
    final name = data['chefName'] ?? data['name'] ?? 'Home Chef';
    final cuisine = data['cuisine'] ?? 'Algerian Kitchen';
    final avatarUrl = data['image'] ?? '';
    final rating = (data['rating'] is num) ? (data['rating'] as num).toDouble() : 4.9;

    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => ChefProfileScreen(chefId: chefId)),
        );
      },
      child: Container(
        width: 165,
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: const Color(0xFFF3F4F6),
                  backgroundImage: avatarUrl.isNotEmpty ? CachedNetworkImageProvider(avatarUrl) : null,
                  child: avatarUrl.isEmpty ? Text(name[0], style: TextStyle(fontWeight: FontWeight.bold, color: mainColor)) : null,
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                  decoration: BoxDecoration(color: const Color(0xFFF3F4F6), borderRadius: BorderRadius.circular(6)),
                  child: const Text('1.1 km', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black87)),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14)),
            const SizedBox(height: 2),
            Text(cuisine, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade600)),
            const Spacer(),
            Row(
              children: [
                const Icon(Icons.star_rounded, size: 14, color: Color(0xFFD97706)),
                const SizedBox(width: 3),
                Text(rating.toStringAsFixed(1), style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700)),
              ],
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // SHARING STREAM (FREE / DONATE MEALS)
  // ─────────────────────────────────────────
  Widget _buildSharingStream() {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('dishes')
          .where('isAvailable', isEqualTo: true)
          .limit(30)
          .snapshots(),
      builder: (context, snapshot) {
        final dishes = (snapshot.data?.docs ?? const [])
            .map((d) => Dish.fromFirestore(d))
            .where((d) => d.isShareMeal && d.price <= 0 && !d.isExpired && d.availableStock > 0)
            .take(8)
            .toList();

        if (dishes.isEmpty) {
          return const Center(child: Padding(padding: EdgeInsets.all(16), child: Text('No sharing meals available right now.')));
        }

        return SizedBox(
          height: 180,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: dishes.length,
            separatorBuilder: (_, __) => const SizedBox(width: 14),
            itemBuilder: (context, index) {
              final dish = dishes[index];
              return _buildSharingCard(context, dish);
            },
          ),
        );
      },
    );
  }

  Widget _buildSharingCard(BuildContext context, Dish dish) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => DishDetailsScreen(dish: dish)),
        );
      },
      child: Container(
        width: 160,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.grey.shade200),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 8,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(17)),
                  child: dish.imageUrls.isNotEmpty
                      ? CachedNetworkImage(memCacheWidth: 600, imageUrl: dish.imageUrls.first, height: 95, width: double.infinity, fit: BoxFit.cover)
                      : Container(height: 95, color: Colors.grey.shade200),
                ),
                Positioned(
                  top: 8,
                  left: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: dish.price > 0 ? const Color(0xFF7C3AED) : mainColor,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      dish.price > 0 ? 'Exchange' : 'Free',
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(9),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dish.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
                  const SizedBox(height: 2),
                  Text('Shared with love', style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      const Icon(Icons.location_on, size: 12, color: Colors.grey),
                      const SizedBox(width: 2),
                      Text('0.4 km', style: TextStyle(fontSize: 10.5, color: Colors.grey.shade600, fontWeight: FontWeight.w600)),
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

  Widget _buildMockRestaurants(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      alignment: Alignment.center,
      child: Text('No cultural restaurants found nearby yet.', style: TextStyle(color: Colors.grey.shade500)),
    );
  }

  Widget _buildMockHomeChefs(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      alignment: Alignment.center,
      child: Text('No home chefs found nearby yet.', style: TextStyle(color: Colors.grey.shade500)),
    );
  }
}
