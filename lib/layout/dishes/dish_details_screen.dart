// ─────────────────────────────────────────
// Screen: DishDetailsScreen
// Description: Full dish page — image gallery, price, description,
//              chef info, rating, allergy tags, and order button.
// Contains: Image carousel, chef card, rating bar, add-to-order CTA
// ─────────────────────────────────────────

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:odlua/utils/helpers/user_photo.dart';
import 'package:carousel_slider/carousel_slider.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:iconsax/iconsax.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:odlua/layout/chat/widgets/full_screen_image_viewer.dart';
import 'package:odlua/layout/dishes/confirm_order_screen.dart';
import 'package:odlua/layout/dishes/share_portion_review_screen.dart';
import 'package:odlua/layout/dishes/widgets/share_portion_request_sheet.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/helpers/qr_link_service.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/services/moderation_service.dart';
import 'package:odlua/utils/services/thanks_service.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class DishDetailsScreen extends StatefulWidget {
  final Dish dish;

  const DishDetailsScreen({super.key, required this.dish});

  @override
  State<DishDetailsScreen> createState() => _DishDetailsScreenState();
}

class _DishDetailsScreenState extends State<DishDetailsScreen> {
  int _currentImageIndex = 0;
  int _quantity = 1;
  bool _isOwner = false;
  Map<String, dynamic>? _chefData;
  bool _chefLoading = true;
  List<String> _userAllergies = [];
  StreamSubscription<DocumentSnapshot>? _chefSubscription;
  StreamSubscription<QuerySnapshot>? _chefDishesSubscription;
  StreamSubscription<int>? _thanksCountSubscription;
  StreamSubscription<DocumentSnapshot>? _savedSubscription;
  int _chefDishesCount = 0;
  int _combinedThanksCount = 0;
  bool _hasThanked = false;
  bool _isSaved = false;

  int get _thanksCount {
    final docCount = (_chefData?['heartsCount'] as num?)?.toInt() ??
        (_chefData?['thanksCount'] as num?)?.toInt() ??
        0;
    return _combinedThanksCount > docCount ? _combinedThanksCount : docCount;
  }

  int get _mealsSharedCount {
    final storedShares = (_chefData?['sharesCount'] as num?)?.toInt() ??
        (_chefData?['mealsShared'] as num?)?.toInt() ??
        0;
    return storedShares > _chefDishesCount ? storedShares : _chefDishesCount;
  }

  @override
  void initState() {
    super.initState();
    _checkOwnership();
    _listenToChefData();
    _listenToSavedState();
    _loadUserAllergies();
  }

  @override
  void dispose() {
    _chefSubscription?.cancel();
    _chefDishesSubscription?.cancel();
    _thanksCountSubscription?.cancel();
    _savedSubscription?.cancel();
    super.dispose();
  }

  void _listenToSavedState() {
    final user = FirebaseAuth.instance.currentUser;
    final dishId = widget.dish.id.trim();
    if (user == null || dishId.isEmpty) return;

    _savedSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('favoriteDishes')
        .doc(dishId)
        .snapshots()
        .listen((doc) {
      if (!mounted) return;
      final exists = doc.exists;
      if (_isSaved != exists) {
        setState(() => _isSaved = exists);
      }
    });
  }

  Future<void> _toggleSaveDish() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('sign_in_for_favorites'.tr())),
      );
      return;
    }

    final dishId = widget.dish.id.trim();
    if (dishId.isEmpty) return;

    final wasSaved = _isSaved;
    setState(() => _isSaved = !wasSaved);

    final ref = FirebaseFirestore.instance
        .collection('users')
        .doc(user.uid)
        .collection('favoriteDishes')
        .doc(dishId);

    try {
      if (wasSaved) {
        await ref.delete();
      } else {
        await ref.set({
          'dishId': dishId,
          'addedAt': FieldValue.serverTimestamp(),
        });
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            wasSaved
                ? 'dish_details.removed_from_favorites'.tr()
                : 'dish_details.added_to_favorites'.tr(),
          ),
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      DebugHelper.log('Error toggling save dish: $e');
      if (mounted) {
        setState(() => _isSaved = wasSaved);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('dish_details.error_toggling_favorite'.tr())),
        );
      }
    }
  }

  Future<void> _loadUserAllergies() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (doc.exists && mounted) {
        final allergies = (doc.data()?['allergies'] as List<dynamic>?)?.whereType<String>().toList() ?? [];
        setState(() => _userAllergies = allergies);
      }
    } catch (_) {}
  }

  void _checkOwnership() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    _isOwner = uid != null && uid == widget.dish.chefId;
  }

  void _listenToChefData() {
    final chefId = widget.dish.chefId;
    if (chefId.isEmpty) {
      setState(() => _chefLoading = false);
      return;
    }

    // 1. Real-time stream of cook profile
    _chefSubscription = FirebaseFirestore.instance
        .collection('users')
        .doc(chefId)
        .snapshots()
        .listen(
      (doc) {
        if (!mounted) return;
        final currentUserId = FirebaseAuth.instance.currentUser?.uid;
        final data = doc.data();
        final heartSenders = (data?['heartSenders'] as List<dynamic>?)
                ?.map((e) => e.toString())
                .toList() ??
            [];
        setState(() {
          _chefData = data;
          _hasThanked = _hasThanked ||
              (currentUserId != null && heartSenders.contains(currentUserId));
          _chefLoading = false;
        });
      },
      onError: (e) {
        DebugHelper.log('Error listening to chef data: $e');
        if (mounted) setState(() => _chefLoading = false);
      },
    );

    // 2. Real-time stream of cook dishes to track total meals shared accurately
    _chefDishesSubscription = FirebaseFirestore.instance
        .collection('dishes')
        .where('chefID', isEqualTo: chefId)
        .snapshots()
        .listen(
      (snap) {
        if (!mounted) return;
        setState(() {
          _chefDishesCount = snap.docs.length;
        });
      },
      onError: (e) {
        DebugHelper.log('Error listening to chef dishes: $e');
      },
    );

    // 3. Real-time combined thanks stream (handles both user doc & review hearts)
    _thanksCountSubscription = ThanksService.watchThanksCount(chefId).listen(
      (count) {
        if (mounted) setState(() => _combinedThanksCount = count);
      },
      onError: (_) {},
    );

    final currentUid = FirebaseAuth.instance.currentUser?.uid;
    if (currentUid != null) {
      ThanksService.hasThankedChef(chefId, currentUid).then((thanked) {
        if (mounted && thanked) setState(() => _hasThanked = true);
      });
    }
  }

  Future<void> _toggleThankChef() async {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('sign_in_to_chat'.tr()),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_isOwner) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('dish_details.own_dish'.tr()),
          backgroundColor: Colors.orange,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    HapticFeedback.mediumImpact();

    try {
      final newState = await ThanksService.toggleProfileThanks(
        chefId: widget.dish.chefId,
        currentUserId: currentUser.uid,
      );
      if (!mounted) return;
      setState(() => _hasThanked = newState);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: newState
              ? Row(
                  children: [
                    const Icon(Icons.favorite, color: Colors.white, size: 18),
                    const SizedBox(width: 8),
                    Text('thanks_sent_to'.tr(args: [widget.dish.chefName])),
                  ],
                )
              : Text('thanks_removed'.tr()),
          backgroundColor: newState ? const Color(0xFF173B2F) : null,
          duration: const Duration(seconds: 2),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      DebugHelper.log('Error toggling thank chef: $e');
    }
  }

  void _shareDish() {
    final dish = widget.dish;
    final text =
        '${dish.name} by ${dish.chefName} — ${dish.price > 0 ? '€${dish.price.toStringAsFixed(2)}' : 'dish_details.free'.tr()}';
    final url = QrLinkService.profileLinkFor(dish.chefId);
    Share.share('$text\n$url', subject: dish.name);
  }

  void _showReportSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ReportDishSheet(
        dishId: widget.dish.id,
        dishName: widget.dish.name,
        chefId: widget.dish.chefId,
        chefName: widget.dish.chefName,
        onSuccess: (msg) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(msg)));
          }
        },
        onError: (msg) {
          if (mounted) {
            ScaffoldMessenger.of(context)
                .showSnackBar(SnackBar(content: Text(msg)));
          }
        },
      ),
    );
  }

  void _openChefProfile() {
    final dish = widget.dish;
    if (dish.chefId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Profile unavailable for this cook')),
      );
      return;
    }
    final isShare = dish.category.toLowerCase() == 'share' ||
        dish.availabilityType.toLowerCase() == 'donate' ||
        dish.availabilityType.toLowerCase() == 'exchange' ||
        dish.isSharing ||
        dish.price == 0;

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChefProfileScreen(
          chefId: widget.dish.chefId,
          isShareCook: isShare,
        ),
      ),
    );
  }

  Future<void> _openMaps() async {
    final dish = widget.dish;
    if (dish.latitude == null || dish.longitude == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('dish_details.location_not_available'.tr())),
      );
      return;
    }
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=${dish.latitude},${dish.longitude}',
    );
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri, mode: LaunchMode.externalApplication);
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('dish_details.cannot_open_maps'.tr())),
          );
        }
      }
    } catch (e) {
      DebugHelper.log('Error opening maps: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('dish_details.error_opening_maps'.tr())),
        );
      }
    }
  }

  void _onOrder([Dish? currentDish]) {
    final dish = currentDish ?? widget.dish;
    final isShare = dish.category.toLowerCase() == 'share' ||
        dish.isSharing ||
        dish.price == 0 ||
        dish.availabilityType.toLowerCase() == 'donate' ||
        dish.availabilityType.toLowerCase() == 'exchange';

    if (isShare) {
      SharePortionRequestSheet.show(context, dish);
      return;
    }

    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ConfirmOrderScreen(
          dish: dish,
          quantity: _quantity,
        ),
      ),
    );
  }

  // ───────────────────────────── BUILD ─────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (widget.dish.id.isEmpty) {
      return _buildScaffold(widget.dish);
    }

    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance
          .collection('dishes')
          .doc(widget.dish.id)
          .snapshots(),
      builder: (context, snapshot) {
        Dish dish = widget.dish;
        if (snapshot.hasData && snapshot.data!.exists) {
          try {
            dish = Dish.fromFirestore(snapshot.data!)
                .copyWith(distance: widget.dish.distance);
          } catch (_) {
            dish = widget.dish;
          }
        }
        return _buildScaffold(dish);
      },
    );
  }

  Widget _buildScaffold(Dish dish) {
    final isShare = dish.category.toLowerCase() == 'share' ||
        dish.isSharing ||
        dish.price == 0 ||
        dish.availabilityType.toLowerCase() == 'donate' ||
        dish.availabilityType.toLowerCase() == 'exchange';

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F0),
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _buildImageCarousel(dish)),
              SliverToBoxAdapter(child: _buildInfoSection(dish)),
              SliverToBoxAdapter(child: _buildChefSection()),
              if (isShare) ...[
                SliverToBoxAdapter(child: _buildShareSpecificCards(dish)),
              ] else ...[
                SliverToBoxAdapter(child: _buildDescriptionSection(dish)),
                if (dish.ingredients.isNotEmpty)
                  SliverToBoxAdapter(child: _buildIngredientsSection(dish)),
                if (dish.dietaryOptions != null &&
                    dish.dietaryOptions!.isNotEmpty)
                  SliverToBoxAdapter(child: _buildDietarySection(dish)),
                SliverToBoxAdapter(child: _buildAllergenSection(dish)),
                SliverToBoxAdapter(child: _buildDeliverySection(dish)),
                if (dish.hasCoordinates)
                  SliverToBoxAdapter(child: _buildLocationSection(dish)),
              ],
              // Spacing for bottom CTA
              const SliverToBoxAdapter(child: SizedBox(height: 120)),
            ],
          ),

          // ── Back / Actions Overlay (Page 5 #1: Back on left, Bookmark & Share on right) ──
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  _circleButton(
                    icon: Icons.arrow_back_ios_new_rounded,
                    onTap: () => Navigator.pop(context),
                  ),
                  Row(
                    children: [
                      _circleButton(
                        icon: _isSaved
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        iconColor: _isSaved ? mainColor : Colors.black87,
                        onTap: _toggleSaveDish,
                      ),
                      const SizedBox(width: 8),
                      _circleButton(
                        icon: Icons.share_outlined,
                        onTap: _shareDish,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // ── Bottom CTA ──
          if (!_isOwner)
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: _buildBottomBar(dish),
            ),
        ],
      ),
    );
  }

  // ───────────────────── Image carousel ─────────────────────

  Widget _buildImageCarousel(Dish dish) {
    if (dish.imageUrls.isEmpty) {
      return _buildBowlPlaceholder();
    }

    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        CarouselSlider.builder(
          itemCount: dish.imageUrls.length,
          options: CarouselOptions(
            height: 320,
            viewportFraction: 1,
            enableInfiniteScroll: dish.imageUrls.length > 1,
            onPageChanged: (i, _) => setState(() => _currentImageIndex = i),
          ),
          itemBuilder: (_, index, __) => GestureDetector(
            onTap: () => openImageViewer(context, dish.imageUrls, index),
            child: CachedNetworkImage(memCacheWidth: 1080,
              imageUrl: dish.imageUrls[index],
              width: double.infinity,
              height: 320,
              fit: BoxFit.cover,
              placeholder: (_, __) => _buildBowlPlaceholder(),
              errorWidget: (_, __, ___) => _buildBowlPlaceholder(),
            ),
          ),
        ),
        // Dots indicator
        if (dish.imageUrls.length > 1)
          Positioned(
            bottom: 14,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(
                dish.imageUrls.length,
                (i) => AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _currentImageIndex ? 20 : 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: i == _currentImageIndex
                        ? mainColor
                        : Colors.white.withValues(alpha: 0.7),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
            ),
          ),
        // 1/3 pill indicator
        Positioned(
          bottom: 12,
          right: 14,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              '${_currentImageIndex + 1}/${dish.imageUrls.isNotEmpty ? dish.imageUrls.length : 1}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ───────────────────── Info (name, price, badges) ─────────────────────

  Widget _buildInfoSection(Dish dish) {
    final isShare = dish.category.toLowerCase() == 'share' ||
        dish.isSharing ||
        dish.price == 0 ||
        dish.availabilityType.toLowerCase() == 'donate' ||
        dish.availabilityType.toLowerCase() == 'exchange';

    final priceText = isShare
        ? (dish.availabilityType == 'exchange' ? 'exchange'.tr() : 'dish_details.free'.tr())
        : '€${dish.price.toStringAsFixed(2)}';

    final isNew = dish.isNew && isShare; // NEW only on Share
    final isAlreadyShared = dish.isAlreadyShared;

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Badges row: Category + NEW (Feedback Item 4)
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isShare
                      ? const Color(0xFFFBEFD6)
                      : (dish.category.toLowerCase() == 'taste' ? const Color(0xFFF7E6D8) : const Color(0xFFE7EDDD)),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: isShare
                        ? const Color(0xFFF6D99E)
                        : (dish.category.toLowerCase() == 'taste' ? const Color(0xFFEFCBB2) : const Color(0xFFCCDBBE)),
                  ),
                ),
                child: Text(
                  isShare
                      ? (dish.availabilityType == 'exchange' ? 'exchange'.tr() : 'hub_share'.tr())
                      : (dish.category.toLowerCase() == 'taste' ? 'tab_taste'.tr() : 'tab_discover'.tr()),
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
              ),
              if (isAlreadyShared) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFF173B2F),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${'already_shared'.tr()} ♥',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFFFBF8F0),
                    ),
                  ),
                ),
              ] else if (isNew) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF4B14C).withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFF4B14C)),
                  ),
                  child: const Text(
                    'NEW',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: Color(0xFF854F0B),
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),

          // Name
          Text(
            dish.name,
            style: const TextStyle(
              fontSize: 24,
              fontWeight: FontWeight.w900,
              height: 1.2,
              letterSpacing: -0.4,
            ),
          ),
          const SizedBox(height: 10),

          // Summary Chips for Share OR Price/Rating for Seller
          if (isShare) ...[
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: creamColor,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: mainColor.withValues(alpha: 0.12)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${'portions_left'.tr()}: ',
                        style: TextStyle(fontSize: 12.5, color: textSecondary, fontWeight: FontWeight.w500),
                      ),
                      Text(
                        '${dish.availableStock}',
                        style: TextStyle(fontSize: 12.5, color: textPrimary, fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ] else ...[
            // Price
            Text(
              priceText,
              style: const TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: Color(0xFF3B6D11),
              ),
            ),
            const SizedBox(height: 12),

            // Rating + prep time
            Row(
              children: [
                Icon(Iconsax.star1, size: 18, color: Colors.amber.shade700),
                const SizedBox(width: 4),
                Text(
                  dish.rating.toStringAsFixed(1),
                  style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                ),
                Text(
                  ' (${dish.ratingsCount})',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade500),
                ),
                const SizedBox(width: 16),
                Icon(Iconsax.clock, size: 18, color: Colors.grey.shade500),
                const SizedBox(width: 4),
                Text(
                  '${dish.preparationTimeMins} min',
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
                if (dish.category.isNotEmpty) ...[
                  const SizedBox(width: 16),
                  Icon(Iconsax.category, size: 18, color: Colors.grey.shade500),
                  const SizedBox(width: 4),
                  Text(
                    dish.category,
                    style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                  ),
                ],
              ],
            ),
          ],
          const Divider(height: 28),
        ],
      ),
    );
  }

  // ───────────────────── Chef section ─────────────────────

  /// Thank-you hearts belong to Share (free / exchange) dishes only,
  /// not to Taste & Discover sales.
  bool get _isShareDish {
    final d = widget.dish;
    return d.category.toLowerCase() == 'share' ||
        d.availabilityType.toLowerCase() == 'donate' ||
        d.availabilityType.toLowerCase() == 'exchange' ||
        d.isSharing ||
        d.price == 0;
  }

  Widget _buildChefSection() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: _chefLoading
          ? const Center(child: CircularProgressIndicator())
          : Material(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                onTap: _openChefProfile,
                borderRadius: BorderRadius.circular(16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Row(
                    children: [
                      // Chef avatar + info
                      Expanded(
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: Colors.grey.shade200,
                              backgroundImage: UserPhoto.pick(_chefData).isNotEmpty
                                  ? CachedNetworkImageProvider(
                                      UserPhoto.pick(_chefData), maxWidth: 200)
                                  : null,
                              child: UserPhoto.pick(_chefData).isEmpty
                                  ? Icon(Iconsax.personalcard,
                                      color: Colors.grey.shade500)
                                  : null,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    widget.dish.chefName,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 5),
                                  // Live stateful Thanks & Meals Shared badges
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: [
                                      // 1. Stateful Thanks button / badge (Share only)
                                      if (_isShareDish)
                                      InkWell(
                                        onTap: _toggleThankChef,
                                        borderRadius: BorderRadius.circular(8),
                                        child: AnimatedContainer(
                                          duration: const Duration(milliseconds: 200),
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                          decoration: BoxDecoration(
                                            color: _hasThanked
                                                ? const Color(0xFFFEE2E2)
                                                : const Color(0xFFFBEFD6),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: _hasThanked
                                                  ? const Color(0xFFEF4444)
                                                  : const Color(0xFFF4B14C),
                                              width: 1,
                                            ),
                                          ),
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                _hasThanked ? Icons.favorite : Icons.favorite_border_rounded,
                                                size: 13,
                                                color: _hasThanked ? const Color(0xFFDC2626) : const Color(0xFFD97706),
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'thanks_count'.tr(args: [_thanksCount.toString()]),
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w700,
                                                  color: _hasThanked ? const Color(0xFFDC2626) : const Color(0xFF173B2F),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      // 2. Stateful Meals Shared badge (taps to view chef's listings)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFEAF3DE),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(
                                            color: const Color(0xFF276A3C).withValues(alpha: 0.3),
                                            width: 1,
                                          ),
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            const Icon(
                                              Icons.restaurant_rounded,
                                              size: 12,
                                              color: Color(0xFF276A3C),
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              'meals_shared_count'.tr(args: [_mealsSharedCount.toString()]),
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: Color(0xFF276A3C),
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
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(6.0),
                        child: Icon(Iconsax.arrow_right_3,
                            size: 20, color: Colors.grey.shade500),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }

  // ───────────────────── Description ─────────────────────

  Widget _buildDescriptionSection(Dish dish) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'dish_details.description'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(
            dish.description.isNotEmpty
                ? dish.description
                : 'dish_details.no_description_available'.tr(),
            style: TextStyle(
              fontSize: 14,
              color: Colors.grey.shade700,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────── Ingredients ─────────────────────

  Widget _buildIngredientsSection(Dish dish) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'dish_details.ingredients'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: dish.ingredients
                .map((ing) => Chip(
                      label: Text(ing, style: const TextStyle(fontSize: 13)),
                      backgroundColor: Colors.grey.shade100,
                      side: BorderSide.none,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                    ))
                .toList(),
          ),
        ],
      ),
    );
  }

  // ───────────────────── Dietary options ─────────────────────

  Widget _buildDietarySection(Dish dish) {
    final options = dish.dietaryOptions!;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'dish_details.dietary_options'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: options.entries
                .where((e) => e.value == true)
                .map(
                  (e) => Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: mainColor.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      _dietaryLabel(e.key),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: mainColor,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  String _dietaryLabel(String key) {
    switch (key.toLowerCase()) {
      case 'halal':
        return 'dish_details.halal'.tr();
      case 'vegan':
        return 'dish_details.vegan'.tr();
      case 'vegetarian':
        return 'dish_details.vegetarian'.tr();
      case 'glutenfree':
      case 'gluten_free':
        return 'dish_details.gluten_free'.tr();
      default:
        return key;
    }
  }

  // ───────────────────── Allergens ─────────────────────

  Widget _buildAllergenSection(Dish dish) {
    final euAllergens = [
      {'id': 'gluten', 'label': 'allergy_gluten'},
      {'id': 'crustaceans', 'label': 'allergy_crustaceans'},
      {'id': 'eggs', 'label': 'allergy_eggs'},
      {'id': 'fish', 'label': 'allergy_fish'},
      {'id': 'peanuts', 'label': 'allergy_peanuts'},
      {'id': 'soy', 'label': 'allergy_soy'},
      {'id': 'milk', 'label': 'allergy_milk'},
      {'id': 'nuts', 'label': 'allergy_nuts'},
      {'id': 'celery', 'label': 'allergy_celery'},
      {'id': 'mustard', 'label': 'allergy_mustard'},
      {'id': 'sesame', 'label': 'allergy_sesame'},
      {'id': 'sulphites', 'label': 'allergy_sulphites'},
      {'id': 'lupin', 'label': 'allergy_lupin'},
      {'id': 'molluscs', 'label': 'allergy_molluscs'},
    ];

    final activeAllergies = dish.allergies?.entries
            .where((e) => e.value == true)
            .map((e) => e.key.toLowerCase())
            .toList() ??
        [];

    final matchingUserAllergies = activeAllergies
        .where((a) => _userAllergies.contains(a))
        .toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'dish_details.allergy_information'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),

          // User allergy warning banner
          if (matchingUserAllergies.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFFEE2E2),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFA32D2D).withValues(alpha: 0.5)),
              ),
              child: Row(
                children: [
                  const Icon(Icons.warning_amber_rounded, color: Color(0xFFA32D2D), size: 22),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'allergy_warning_match'.tr(),
                      style: const TextStyle(
                        color: Color(0xFFA32D2D),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          if (dish.allergies == null || dish.allergies!.isEmpty || activeAllergies.isEmpty)
            Row(
              children: [
                Icon(Iconsax.shield_tick, size: 20, color: mainColor),
                const SizedBox(width: 8),
                Text(
                  'contains_none_14_allergens'.tr(),
                  style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: mainColor),
                ),
              ],
            )
          else ...[
            Text(
              'dish_details.contains'.tr(),
              style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Colors.orange.shade700),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: euAllergens
                  .where((item) => activeAllergies.contains(item['id']))
                  .map((item) {
                final isUserAllergic = _userAllergies.contains(item['id']);
                return Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: isUserAllergic ? const Color(0xFFFEE2E2) : Colors.orange.shade50,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: isUserAllergic ? const Color(0xFFA32D2D) : Colors.orange.shade200,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (isUserAllergic) ...[
                        const Icon(Icons.warning_rounded, size: 13, color: Color(0xFFA32D2D)),
                        const SizedBox(width: 4),
                      ],
                      Text(
                        item['label']!.tr(),
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: isUserAllergic ? const Color(0xFFA32D2D) : Colors.orange.shade800,
                        ),
                      ),
                    ],
                  ),
                );
              }).toList(),
            ),
          ],
        ],
      ),
    );
  }

  // ───────────────────── Delivery options ─────────────────────

  Widget _buildDeliverySection(Dish dish) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'dish_details.delivery_options'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              _deliveryChip(
                icon: Iconsax.truck,
                label: 'dish_details.delivery'.tr(),
                active: dish.deliveryAvailable,
              ),
              const SizedBox(width: 12),
              _deliveryChip(
                icon: Iconsax.shop,
                label: 'dish_details.pickup'.tr(),
                active: dish.pickupAvailable,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _deliveryChip({
    required IconData icon,
    required String label,
    required bool active,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color:
            active ? mainColor.withValues(alpha: 0.08) : Colors.grey.shade100,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color:
              active ? mainColor.withValues(alpha: 0.3) : Colors.grey.shade300,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon,
              size: 18, color: active ? mainColor : Colors.grey.shade400),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: active ? mainColor : Colors.grey.shade500,
            ),
          ),
        ],
      ),
    );
  }

  // ───────────────────── Location ─────────────────────

  Widget _buildLocationSection(Dish dish) {
    final isShare = dish.category.toLowerCase() == 'share' ||
        dish.isSharing ||
        dish.price == 0 ||
        dish.availabilityType.toLowerCase() == 'donate' ||
        dish.availabilityType.toLowerCase() == 'exchange';

    final locationParts = [
      if (dish.postalCode != null && dish.postalCode!.trim().isNotEmpty)
        dish.postalCode!.trim(),
      if (dish.city != null && dish.city!.trim().isNotEmpty)
        dish.city!.trim(),
    ];
    final locationLabel =
        locationParts.isNotEmpty ? locationParts.join(' ') : '60385 Frankfurt';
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
    final distanceText = resolvedDist >= 0
        ? ' · ~${LocationService().formatDistance(resolvedDist, approximate: dish.isApproximateLocation)}'
        : '';

    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'pickup_location'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.grey.shade50,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Row(
              children: [
                Icon(Iconsax.location, size: 22, color: mainColor),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '$locationLabel$distanceText',
                        style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(Icons.shield_outlined, size: 14, color: textSecondary),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              isShare
                                  ? 'exact_place_in_chat'.tr()
                                  : (dish.approximateAddress ?? 'exact_place_in_chat'.tr()),
                              style: TextStyle(fontSize: 12, color: textSecondary),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (!isShare && dish.approximateAddress != null)
                  InkWell(
                    onTap: _openMaps,
                    child: Text(
                      'dish_details.open_in_maps'.tr(),
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: mainColor,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBowlPlaceholder() {
    return Container(
      height: 320,
      color: const Color(0xFFFBEFD6),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '///',
              style: TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w900,
                color: Color(0xFF173B2F),
                letterSpacing: 4,
              ),
            ),
            const SizedBox(height: 6),
            Container(
              width: 72,
              height: 32,
              decoration: const BoxDecoration(
                color: Color(0xFF173B2F),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildShareSpecificCards(Dish dish) {
    final isExchange = dish.availabilityType == 'exchange' || dish.tags.contains('exchange');
    final typeLabel = isExchange ? 'Exchange' : 'Share';
    final double dist = LocationService().getDistanceToTarget(
      lat: dish.latitude,
      lng: dish.longitude,
      postalCode: dish.postalCode,
      city: dish.city,
      countryCode: dish.effectiveCountryCode,
    );
    final double resolvedDist = dist >= 0 ? dist : (dish.hasDistance ? dish.distance : -1.0);
    final String distText = resolvedDist >= 0
        ? ' · ~${LocationService().formatDistance(resolvedDist, approximate: dish.isApproximateLocation)}'
        : '';
    final locationParts = [
      if (dish.postalCode != null && dish.postalCode!.trim().isNotEmpty)
        dish.postalCode!.trim(),
      if (dish.city != null && dish.city!.trim().isNotEmpty)
        dish.city!.trim(),
    ];
    final locationPrefix =
        locationParts.isNotEmpty ? locationParts.join(' ') : 'Frankfurt';
    final locationText = '$locationPrefix$distText';

    // Allergens text
    final activeAllergies = <String>[];
    if (dish.allergies != null) {
      dish.allergies!.forEach((k, v) {
        if (v == true) activeAllergies.add(k);
      });
    }

    final allergensText = activeAllergies.isNotEmpty
        ? 'Contains: ${activeAllergies.join(', ')}'
        : 'Contains none of the 14 allergens';

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Two Side-by-Side Cards: Type & Portions left (Page 5 #3) ──
          Row(
            children: [
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Type',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF56685F),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        typeLabel,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF173B2F),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Portions left',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF56685F),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${dish.availableStock}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF173B2F),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // ── Pickup Area Card (Page 5 #4) ──
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Pickup area',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF56685F),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  locationText,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF173B2F),
                  ),
                ),
                const SizedBox(height: 2),
                const Text(
                  'The exact place is agreed in the chat',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF56685F),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          // ── Allergens Card (Page 5 #5) ──
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'dish_details.allergy_information'.tr(),
                  style: const TextStyle(
                    fontSize: 12,
                    color: Color(0xFF56685F),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  allergensText,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF173B2F),
                  ),
                ),
              ],
            ),
          ),

          // ── Share Required Info: Ingredients, Date made & Storage ──
          if (dish.ingredients.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'dish_details.ingredients'.tr(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF56685F),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    dish.ingredients.join(', '),
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF173B2F),
                    ),
                  ),
                ],
              ),
            ),
          ],

          if ((dish.cookedDate != null && dish.cookedDate!.isNotEmpty) ||
              (dish.storage != null && dish.storage!.isNotEmpty)) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                if (dish.cookedDate != null && dish.cookedDate!.isNotEmpty)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'share_field_date_made'
                                .tr()
                                .replaceAll(' *', ''),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF56685F),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dish.cookedDate == 'yesterday'
                                ? 'cooked_yesterday'.tr()
                                : 'cooked_today'.tr(),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF173B2F),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (dish.cookedDate != null &&
                    dish.cookedDate!.isNotEmpty &&
                    dish.storage != null &&
                    dish.storage!.isNotEmpty)
                  const SizedBox(width: 12),
                if (dish.storage != null && dish.storage!.isNotEmpty)
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'share_field_storage'.tr().replaceAll(' *', ''),
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF56685F),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            dish.storage!,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF173B2F),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 18),

          // ── About Section (Page 5 #6) ──
          Text(
            'dish_details.description'.tr(),
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: Color(0xFF173B2F),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            dish.description.isNotEmpty
                ? dish.description
                : 'dish_details.no_description_available'.tr(),
            style: const TextStyle(
              fontSize: 14,
              color: Color(0xFF173B2F),
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),

          // Dietary / Regional Tags
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (dish.cuisine.isNotEmpty) _buildAboutChip(dish.cuisine),
              if (dish.tags.contains('vegan') || dish.dietaryOptions?['vegan'] == true)
                _buildAboutChip('Vegan'),
              if (dish.tags.contains('halal') || dish.dietaryOptions?['halal'] == true)
                _buildAboutChip('Halal'),
              if (dish.tags.contains('vegetarian') || dish.dietaryOptions?['vegetarian'] == true)
                _buildAboutChip('Vegetarian'),
            ],
          ),
          const SizedBox(height: 10),

          // Translation Notice
          Row(
            children: [
              const Text(
                'Translated automatically · ',
                style: TextStyle(fontSize: 12, color: Color(0xFF56685F)),
              ),
              GestureDetector(
                onTap: () {},
                child: const Text(
                  'Show original',
                  style: TextStyle(
                    fontSize: 12,
                    color: Color(0xFF173B2F),
                    decoration: TextDecoration.underline,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAboutChip(String label) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF7F2E2),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0xFF173B2F).withValues(alpha: 0.1)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: Color(0xFF173B2F),
        ),
      ),
    );
  }

  // ───────────────────── Bottom bar ─────────────────────

  Widget _buildBottomBar(Dish dish) {
    final isShare = dish.category.toLowerCase() == 'share' ||
        dish.isSharing ||
        dish.price == 0 ||
        dish.availabilityType.toLowerCase() == 'donate' ||
        dish.availabilityType.toLowerCase() == 'exchange';

    final maxQty = dish.availableStock;
    final screenWidth = MediaQuery.sizeOf(context).width;
    final horizontalPad = screenWidth < 360 ? 14.0 : 20.0;
    final bottomPad = MediaQuery.viewPaddingOf(context).bottom + 12.0;
    final canRequestShare =
        dish.isAvailable && !dish.isExpired && dish.availableStock > 0 && !_isOwner;

    return Container(
      padding: EdgeInsets.only(
        left: horizontalPad,
        right: horizontalPad,
        top: 12,
        bottom: bottomPad,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.08),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: isShare
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isOwner && (dish.isAvailable || dish.isManuallyPaused)
                          ? () => _toggleOwnShare(dish)
                          : canRequestShare
                          ? () => Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) =>
                                      SharePortionReviewScreen(dish: dish),
                                ),
                              )
                          : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF173B2F),
                        foregroundColor: const Color(0xFFFBF8F0),
                        disabledBackgroundColor: Colors.grey.shade300,
                        elevation: 0,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 13),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          _isOwner
                              ? (dish.isManuallyPaused
                                  ? 'resume_listing'.tr()
                                  : (dish.isAvailable && !dish.isExpired
                                      ? 'stop_sharing'.tr()
                                      : 'dish_details.own_dish'.tr()))
                              : (dish.isAlreadyShared
                                  ? 'already_shared'.tr()
                                  : (dish.availableStock <= 0 || dish.isExpired
                                      ? 'completed_or_expired'.tr()
                                      : 'request_a_portion'.tr())),
                          style: const TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800),
                          maxLines: 1,
                        ),
                      ),
                    ),
                  ),
                ),
                if (!_isOwner) ...[
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: _showReportSheet,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Text(
                        'report_this_listing'.tr(),
                        style: TextStyle(
                          fontSize: 12,
                          color: textSecondary,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            )
          : Row(
              children: [
                // Quantity selector
                Container(
                  decoration: BoxDecoration(
                    color: Colors.grey.shade100,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      _qtyButton(Iconsax.minus, () {
                        if (_quantity > 1) setState(() => _quantity--);
                      }),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Text(
                          '$_quantity',
                          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                        ),
                      ),
                      _qtyButton(Iconsax.add, () {
                        if (_quantity < maxQty) {
                          setState(() => _quantity++);
                        } else {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('dish_details.maximum_quantity_reached'.tr())),
                          );
                        }
                      }),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                // Add to cart button
                Expanded(
                  child: ElevatedButton(
                    onPressed: dish.isAvailable && !_isOwner
                        ? () => _onOrder(dish)
                        : null,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: mainColor,
                      foregroundColor: Colors.white,
                      disabledBackgroundColor: Colors.grey.shade300,
                      elevation: 0,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 15),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _isOwner
                            ? 'dish_details.own_dish'.tr()
                            : '${'dish_details.add_to_cart'.tr()} · €${(dish.price * _quantity).toStringAsFixed(2)}',
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                        maxLines: 1,
                      ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }

  /// Owner stops (pauses) or resumes their own Share listing.
  Future<void> _toggleOwnShare(Dish dish) async {
    final resume = dish.isManuallyPaused;
    try {
      await FirebaseFirestore.instance.collection('dishes').doc(dish.id).update({
        'isAvailable': resume,
        'isHidden': !resume,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((resume ? 'share_resumed' : 'share_stopped').tr())),
      );
      Navigator.of(context).maybePop();
    } catch (e) {
      DebugHelper.log('toggle own share failed: $e');
    }
  }

  Widget _qtyButton(IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Icon(icon, size: 18),
      ),
    );
  }

  Widget _circleButton({
    required IconData icon,
    required VoidCallback onTap,
    Color color = Colors.white,
    Color iconColor = Colors.black87,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.9),
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Icon(icon, size: 20, color: iconColor),
      ),
    );
  }
}

class _ReportDishSheet extends StatefulWidget {
  final String dishId;
  final String dishName;
  final String chefId;
  final String chefName;
  final void Function(String) onSuccess;
  final void Function(String) onError;

  const _ReportDishSheet({
    required this.dishId,
    required this.dishName,
    required this.chefId,
    required this.chefName,
    required this.onSuccess,
    required this.onError,
  });

  @override
  State<_ReportDishSheet> createState() => _ReportDishSheetState();
}

class _ReportDishSheetState extends State<_ReportDishSheet> {
  bool _loading = false;
  bool _chefBlocked = false;

  Future<void> _report(String reason) async {
    setState(() => _loading = true);
    try {
      final ok = await ModerationService.instance.reportDish(
        dishId: widget.dishId,
        dishName: widget.dishName,
        chefId: widget.chefId,
        chefName: widget.chefName,
        reason: reason.tr(),
        reasonCode: reason.split('.').last,
      );
      if (!mounted) return;
      Navigator.pop(context);
      if (ok) {
        widget.onSuccess('dish_details.dish_reported'.tr());
      } else {
        widget.onError('moderation.report_failed'.tr());
      }
    } catch (_) {
      if (!mounted) return;
      Navigator.pop(context);
      widget.onError('moderation.report_failed'.tr());
    }
  }

  Future<void> _block() async {
    setState(() => _loading = true);
    try {
      await ModerationService.instance.blockUser(widget.chefId);
      setState(() => _chefBlocked = true);
      if (!mounted) return;
      Navigator.pop(context);
      widget.onSuccess('user_blocked'.tr());
    } catch (_) {
      if (!mounted) return;
      Navigator.pop(context);
      widget.onError('failed_to_block_user'.tr());
    }
  }

  @override
  Widget build(BuildContext context) {
    final reasons = [
      ('moderation.reason_inappropriate', Iconsax.warning_2),
      ('moderation.reason_spam', Iconsax.message_remove),
      ('moderation.reason_wrong_info', Iconsax.info_circle),
      ('moderation.reason_offensive', Iconsax.dislike),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.only(
        top: 16,
        left: 20,
        right: 20,
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
      ),
      child: _loading
          ? const Padding(
              padding: EdgeInsets.all(40),
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'dish_details.report_dish'.tr(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'dish_details.report_dish_description'.tr(),
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(height: 16),
                ...reasons.map((r) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Icon(r.$2, color: mainColor, size: 22),
                      title:
                          Text(r.$1.tr(), style: const TextStyle(fontSize: 15)),
                      onTap: () => _report(r.$1),
                    )),
                const Divider(height: 24),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Iconsax.user_remove,
                      color: Colors.red, size: 22),
                  title: Text(
                    'block_user'.tr(),
                    style: const TextStyle(
                      color: Colors.red,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  onTap: _chefBlocked ? null : _block,
                ),
                ],
              ),
            ),
    );
  }
}
