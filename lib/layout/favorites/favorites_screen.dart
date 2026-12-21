// ─────────────────────────────────────────
// Screen: FavoritesScreen ("Saved")
// Description: The user's saved dishes and sellers, odlua brand style
//              (cream background, paper cards, pill tabs). Real-time Firestore.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/services/chat_service.dart';
import '../../utils/models/dish_model.dart';
import '../dishes/dish_details_screen.dart';

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});

  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final Map<String, dynamic> _chefDataCache = {};

  @override
  void initState() {
    _tabController = TabController(length: 2, vsync: this);
    super.initState();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _removeFavorite(String sub, String id) async {
    final user = _auth.currentUser;
    if (user == null) return;
    try {
      await _firestore
          .collection('users')
          .doc(user.uid)
          .collection(sub)
          .doc(id)
          .delete();
    } catch (e) {
      DebugHelper.log('Error removing favorite: $e');
    }
  }

  Future<Map<String, dynamic>?> _getChefData(String chefId) async {
    if (chefId.isEmpty) return null;
    if (_chefDataCache.containsKey(chefId)) return _chefDataCache[chefId];
    try {
      final chefDoc = await _firestore.collection('users').doc(chefId).get();
      if (chefDoc.exists) {
        final data = chefDoc.data() as Map<String, dynamic>;
        _chefDataCache[chefId] = data;
        return data;
      }
    } catch (e) {
      DebugHelper.log('Error loading chef data: $e');
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final user = _auth.currentUser;

    return Scaffold(
      backgroundColor: SpColors.cream,
      appBar: AppBar(
        title: Text(
          'saved'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            color: SpColors.green,
          ),
        ),
        centerTitle: true,
        backgroundColor: SpColors.cream,
        foregroundColor: SpColors.green,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: user == null
          ? _buildEmptyState('sign_in_for_favorites'.tr(), Icons.lock_outline_rounded)
          : Column(
              children: [
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: SpColors.paper,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: SpColors.line),
                  ),
                  child: TabBar(
                    controller: _tabController,
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.tab,
                    indicator: BoxDecoration(
                      color: SpColors.green,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    labelColor: Colors.white,
                    unselectedLabelColor: SpColors.text2,
                    labelStyle: const TextStyle(
                        fontWeight: FontWeight.w800, fontSize: 14),
                    unselectedLabelStyle: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 14),
                    splashBorderRadius: BorderRadius.circular(20),
                    tabs: [
                      SizedBox(
                        height: 40,
                        child: Center(child: Text('favorites_dishes_tab'.tr())),
                      ),
                      SizedBox(
                        height: 40,
                        child: Center(child: Text('following_tab'.tr())),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: TabBarView(
                    controller: _tabController,
                    children: [
                      _buildFavoriteDishesTab(user.uid),
                      _buildFavoriteChefsTab(user.uid),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _loader() => const Center(
        child: CircularProgressIndicator(color: SpColors.green, strokeWidth: 2.5),
      );

  Widget _buildEmptyState(String message, [IconData icon = Icons.bookmark_border_rounded]) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: SpColors.shareBg,
                shape: BoxShape.circle,
                border: Border.all(color: SpColors.line),
              ),
              child: Icon(icon, size: 38, color: SpColors.green),
            ),
            const SizedBox(height: 16),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: SpColors.text2,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFavoriteDishesTab(String userId) {
    return StreamBuilder<QuerySnapshot>(
      stream: _firestore
          .collection('users')
          .doc(userId)
          .collection('favoriteDishes')
          .snapshots(),
      builder: (context, favoriteSnapshot) {
        if (favoriteSnapshot.hasError) {
          return _buildEmptyState('error_loading_favorites'.tr(), Icons.error_outline_rounded);
        }
        if (favoriteSnapshot.connectionState == ConnectionState.waiting) {
          return _loader();
        }
        final ids =
            favoriteSnapshot.data?.docs.map((doc) => doc.id).toList() ?? [];
        if (ids.isEmpty) return _buildEmptyState('no_favorite_dishes'.tr());

        return StreamBuilder<QuerySnapshot>(
          stream: _firestore
              .collection('dishes')
              .where(FieldPath.documentId, whereIn: ids.take(30).toList())
              .snapshots(),
          builder: (context, dishesSnapshot) {
            if (dishesSnapshot.hasError) {
              return _buildEmptyState('error_loading_dishes'.tr(), Icons.error_outline_rounded);
            }
            if (dishesSnapshot.connectionState == ConnectionState.waiting) {
              return _loader();
            }
            final dishes = dishesSnapshot.data?.docs
                    .map((doc) => Dish.fromFirestore(doc))
                    .toList() ??
                [];
            if (dishes.isEmpty) return _buildEmptyState('no_favorite_dishes'.tr());

            return ListView.builder(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: dishes.length,
              itemBuilder: (context, i) => _buildFavoriteDishCard(dishes[i]),
            );
          },
        );
      },
    );
  }

  late final Stream<List<String>> _following = SellerService.instance.watchFollowing();

  Widget _buildFavoriteChefsTab(String userId) {
    return StreamBuilder<List<String>>(
      stream: _following,
      builder: (context, favoriteSnapshot) {
        if (favoriteSnapshot.hasError) {
          return _buildEmptyState('error_loading_favorites'.tr(), Icons.error_outline_rounded);
        }
        if (favoriteSnapshot.connectionState == ConnectionState.waiting && !favoriteSnapshot.hasData) {
          return _loader();
        }
        final ids = favoriteSnapshot.data ?? const <String>[];
        if (ids.isEmpty) return _buildEmptyState('no_following'.tr(), Icons.person_add_alt_1_rounded);

        return StreamBuilder<QuerySnapshot>(
          // Saved sellers can be home cooks or approved businesses.
          stream: _firestore
              .collection('users')
              .where(FieldPath.documentId, whereIn: ids.take(30).toList())
              .snapshots(),
          builder: (context, chefsSnapshot) {
            if (chefsSnapshot.hasError) {
              return _buildEmptyState('error_loading_chefs'.tr(), Icons.error_outline_rounded);
            }
            if (chefsSnapshot.connectionState == ConnectionState.waiting) {
              return _loader();
            }
            String str(dynamic v) => (v ?? '').toString().trim();
            final order = {for (var i = 0; i < ids.length; i++) ids[i]: i};
            final chefs = (chefsSnapshot.data?.docs.toList() ?? [])
                ..sort((a, b) => (order[a.id] ?? 0).compareTo(order[b.id] ?? 0));
            final cards = chefs.map((doc) {
                  final d = doc.data() as Map<String, dynamic>;
                  final name = [d['businessName'], d['displayName'], d['name']]
                      .map(str)
                      .firstWhere((s) => s.isNotEmpty, orElse: () => 'Neighbour');
                  final image = [d['image'], d['photoURL'], d['profileImage']]
                      .map(str)
                      .firstWhere((s) => s.isNotEmpty, orElse: () => '');
                  return {
                    'id': doc.id,
                    'name': name,
                    'image': image,
                    'pillar': str(d['businessPillar']),
                    'verified': d['isVerified'] == true || d['verified'] == true,
                    'categories': (d['specialties'] ?? d['cuisines'] ?? []) as List,
                  };
                }).toList();
            if (cards.isEmpty) return _buildEmptyState('no_following'.tr(), Icons.person_add_alt_1_rounded);

            return ListView.builder(
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              itemCount: cards.length,
              itemBuilder: (context, i) => _buildFavoriteChefCard(cards[i]),
            );
          },
        );
      },
    );
  }

  BoxDecoration get _cardDeco => BoxDecoration(
        color: SpColors.paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SpColors.line),
      );

  Widget _heartButton(VoidCallback onTap) => SizedBox(
        width: 44,
        height: 44,
        child: Material(
          color: SpColors.shareBg,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: const Icon(Icons.favorite_rounded, color: SpColors.danger, size: 20),
          ),
        ),
      );

  Widget _unfollowButton(String sellerId) => SizedBox(
        height: 36,
        child: OutlinedButton.icon(
          onPressed: () => SellerService.instance.setFollow(sellerId, false),
          icon: const Icon(Icons.check_rounded, size: 16),
          label: Text('slr_following'.tr()),
          style: OutlinedButton.styleFrom(
            foregroundColor: SpColors.green,
            side: const BorderSide(color: SpColors.line, width: 1.4),
            backgroundColor: SpColors.cream,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            minimumSize: const Size(44, 36),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
            textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12.5),
          ),
        ),
      );

  Widget _buildFavoriteDishCard(Dish dish) {
    final tint = SpTint.of(dish.category);
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: _cardDeco,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => DishDetailsScreen(dish: dish)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: 72,
                    height: 72,
                    child: dish.imageUrls.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: dish.imageUrls.first,
                            memCacheWidth: 300,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(color: tint.bg),
                            errorWidget: (_, __, ___) => Container(
                              color: tint.bg,
                              child: const Icon(Icons.restaurant_rounded, color: SpColors.green),
                            ),
                          )
                        : Container(
                            color: tint.bg,
                            child: const Icon(Icons.restaurant_rounded, color: SpColors.green),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dish.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                          color: SpColors.green,
                        ),
                      ),
                      const SizedBox(height: 4),
                      FutureBuilder<Map<String, dynamic>?>(
                        future: _getChefData(dish.chefId),
                        builder: (context, snapshot) {
                          final d = snapshot.data;
                          final raw = (d?['businessName'] ?? d?['displayName'] ?? d?['name'] ?? dish.chefName)
                              .toString();
                          return Row(
                            children: [
                              Container(
                                width: 6,
                                height: 6,
                                margin: const EdgeInsetsDirectional.only(end: 6),
                                decoration: BoxDecoration(color: tint.dot, shape: BoxShape.circle),
                              ),
                              Expanded(
                                child: Text(
                                  raw.trim().isNotEmpty ? raw : 'Neighbour',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, color: SpColors.text2, fontWeight: FontWeight.w600),
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                _heartButton(() => _removeFavorite('favoriteDishes', dish.id)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildFavoriteChefCard(Map<String, dynamic> chef) {
    final tint = SpTint.of((chef['pillar'] as String).isEmpty ? 'share' : chef['pillar'] as String);
    final image = chef['image'] as String;
    final categories = (chef['categories'] as List).take(4).toList();
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: _cardDeco,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(2),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: tint.dot, width: 2),
                ),
                child: CircleAvatar(
                  radius: 24,
                  backgroundColor: tint.bg,
                  backgroundImage: image.isNotEmpty
                      ? CachedNetworkImageProvider(image, maxWidth: 200)
                      : null,
                  child: image.isEmpty
                      ? Text(
                          (chef['name'] as String).characters.first.toUpperCase(),
                          style: const TextStyle(fontWeight: FontWeight.w900, color: SpColors.green, fontSize: 18),
                        )
                      : null,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Row(
                  children: [
                    Flexible(
                      child: Text(
                        chef['name'] as String,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: SpColors.green,
                        ),
                      ),
                    ),
                    if (chef['verified'] == true) ...[
                      const SizedBox(width: 4),
                      const Icon(Icons.verified_rounded, color: SpColors.verified, size: 17),
                    ],
                  ],
                ),
              ),
              _unfollowButton(chef['id'] as String),
            ],
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: categories
                  .map((c) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: tint.chip,
                          borderRadius: BorderRadius.circular(24),
                        ),
                        child: Text(
                          c.toString().replaceFirst('region_', '').replaceAll('_', ' '),
                          style: const TextStyle(color: SpColors.green, fontSize: 12, fontWeight: FontWeight.w700),
                        ),
                      ))
                  .toList(),
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: OutlinedButton(
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChefProfileScreen(chefId: chef['id'] as String),
                      ),
                    ),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: SpColors.green,
                      side: const BorderSide(color: SpColors.green, width: 1.4),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    child: Text('view_profile'.tr()),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    onPressed: () => ChatService.navigateToChat(
                      context: context,
                      recipientId: chef['id'] as String,
                      recipientName: chef['name'] as String,
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: SpColors.green,
                      foregroundColor: Colors.white,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      textStyle: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    child: Text('message'.tr()),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
