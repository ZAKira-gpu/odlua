// ─────────────────────────────────────────
// Screen: SellerProfileScreen (Chef & Restaurant Profile)
// Description: Modern, boutique public profile for Home Chefs & Cultural Restaurants.
//              Matches 3.jpeg (Restaurant) and 4.jpeg (Home Chef).
// Features: Cover hero, verified badge, rating pill, operating schedule, 
//           24h kitchen story, today's dishes carousel, reviews, and sticky Order/Reserve bar.
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/dishes/add_dishes/add_dishes_screen.dart';
import 'package:odlua/layout/dishes/dish_details_screen.dart';
import 'package:odlua/layout/dishes/dishes_screen/widgets/compact_dish_card.dart';
import 'package:odlua/layout/home/models/mock_hub_data.dart';
import 'package:odlua/layout/stories/story_viewer_screen.dart';
import 'package:odlua/layout/taste/kitchen_page.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:share_plus/share_plus.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/models/chef_story_model.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:odlua/utils/services/moderation_service.dart';
import 'package:odlua/utils/services/thanks_service.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/widgets/report_user_sheet.dart';

class ChefProfileScreen extends StatefulWidget {
  final String chefId;
  final bool? isShareCook;

  const ChefProfileScreen({super.key, required this.chefId, this.isShareCook});

  @override
  State<ChefProfileScreen> createState() => _ChefProfileScreenState();
}

class _ChefProfileScreenState extends State<ChefProfileScreen> with SingleTickerProviderStateMixin {
  Map<String, dynamic>? _chefData;
  List<Dish> _dishes = [];
  List<ChefStory> _stories = [];
  bool _loading = true;
  bool _dishesLoading = true;
  bool _isOwnProfile = false;
  bool _isBioExpanded = false;
  Dish? _selectedDish;
  String? _error;
  List<_SellerReview> _reviews = [];
  double _avgRating = 0;

  late TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 5, vsync: this);
    _checkOwnProfile();
    _loadChefData();
    _loadChefDishes();
    _loadChefStories();
    _loadReviews();
  }

  /// Real reviews for this seller (newest first, max 30).
  Future<void> _loadReviews() async {
    final id = widget.chefId.trim();
    if (id.isEmpty || id.startsWith('example_') || MockHubData.findById(id) != null) return;
    try {
      final snap = await FirebaseFirestore.instance
          .collection('reviews')
          .where('chefId', isEqualTo: id)
          .limit(60)
          .get();
      final list = <_SellerReview>[];
      final needNames = <String>{};
      for (final d in snap.docs) {
        final m = d.data();
        final r = (m['rating'] as num?)?.toDouble() ?? 0;
        if (r <= 0) continue;
        final ts = m['createdAt'];
        final uid = (m['userID'] ?? m['customerId'] ?? '').toString();
        final name = (m['reviewerName'] ?? m['customerName'] ?? '').toString();
        if (name.isEmpty && uid.isNotEmpty) needNames.add(uid);
        list.add(_SellerReview(
          uid: uid,
          name: name,
          rating: r,
          comment: (m['comment'] ?? '').toString().trim(),
          at: ts is Timestamp ? ts.toDate() : null,
        ));
      }
      list.sort((a, b) => (b.at ?? DateTime(2000)).compareTo(a.at ?? DateTime(2000)));
      final names = <String, String>{};
      for (final uid in needNames.take(15)) {
        try {
          final u = await FirebaseFirestore.instance.collection('users').doc(uid).get();
          final n = (u.data()?['name'] ?? u.data()?['firstName'] ?? '').toString().trim();
          if (n.isNotEmpty) names[uid] = n;
        } catch (_) {}
      }
      for (final r in list) {
        if (r.name.isEmpty) r.name = names[r.uid] ?? '';
        final parts = r.name.trim().split(RegExp(r'\s+'));
        if (parts.length > 1 && parts.last.isNotEmpty) {
          r.name = '${parts.first} ${parts.last[0].toUpperCase()}.';
        }
      }
      final avg = list.isEmpty ? 0.0 : list.map((r) => r.rating).reduce((a, b) => a + b) / list.length;
      if (mounted) {
        setState(() {
          _reviews = list;
          _avgRating = avg;
        });
      }
    } catch (e) {
      DebugHelper.log('Error loading reviews: $e');
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _checkOwnProfile() {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    _isOwnProfile = uid != null && uid == widget.chefId;
  }

  Future<void> _loadChefData() async {
    final mockSeller = MockHubData.findById(widget.chefId);
    if (mockSeller != null) {
      setState(() {
        _chefData = mockSeller.toMap();
        _loading = false;
      });
      return;
    }

    if (widget.chefId.startsWith('example_')) {
      final isRestaurant = widget.chefId == 'example_restaurant';
      setState(() {
        _chefData = {
          'businessName': isRestaurant ? 'Al Dar Moroccan Restaurant' : 'Chef Fatima',
          'businessType': isRestaurant ? 'cultural_restaurant' : 'home_chef',
          'cuisine': isRestaurant ? 'Moroccan' : 'Algerian',
          'bio': isRestaurant
              ? 'Authentic tagines, couscous, and traditional Moroccan mint tea.'
              : 'Traditional dishes cooked at home with love and authentic spices.',
          'rating': isRestaurant ? 4.9 : 4.8,
          'reviewsCount': isRestaurant ? 42 : 28,
          'pickupMinutes': '15-20 min',
          'nextAvailable': 'Today, 18:00',
          'operatingSchedule': 'Tue, Wed, Thu, Fri, Sat',
        };
        _loading = false;
      });
      return;
    }

    if (widget.chefId.trim().isEmpty) {
      if (mounted) {
        setState(() {
          _error = 'seller_profile.load_error'.tr();
          _loading = false;
        });
      }
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.chefId)
          .get()
          .timeout(const Duration(seconds: 8));
      if (mounted) {
        setState(() {
          _chefData = doc.exists ? doc.data() : {};
          _loading = false;
        });
      }
    } catch (e) {
      DebugHelper.log('Error loading chef data: $e');
      if (mounted) {
        setState(() {
          _error = 'seller_profile.load_error'.tr();
          _loading = false;
        });
      }
    }
  }

  Future<void> _loadChefDishes() async {
    final mockSeller = MockHubData.findById(widget.chefId);
    if (mockSeller != null) {
      setState(() {
        _dishes = mockSeller.dishes;
        _selectedDish = mockSeller.dishes.isNotEmpty ? mockSeller.dishes.first : null;
        _dishesLoading = false;
      });
      return;
    }

    if (widget.chefId.startsWith('example_')) {
      final isRestaurant = widget.chefId == 'example_restaurant';
      final exampleDish = Dish(
        id: 'example_dish_1',
        name: isRestaurant ? 'Royal Lamb Tagine with Prunes' : 'Traditional Couscous with Chicken',
        description: isRestaurant
            ? 'Slow-cooked tender lamb with caramelized prunes, toasted almonds, and fragrant sesame.'
            : 'Steamed semolina served with tender chicken, seven fresh vegetables, and rich aromatic broth.',
        price: isRestaurant ? 16.50 : 9.50,
        stock: 6,
        availableStock: 6,
        imageUrls: const [],
        chefName: isRestaurant ? 'Al Dar Restaurant' : 'Chef Fatima',
        chefId: widget.chefId,
        rating: 4.9,
        ratingsCount: 18,
        category: 'Meals',
        availabilityType: 'order',
        tags: const ['Tagine', 'Traditional'],
        ingredients: const ['Lamb', 'Prunes', 'Almonds'],
        location: const {},
        deliveryAvailable: true,
        pickupAvailable: true,
        preparationTimeMins: 30,
        isAvailable: true,
        isFeatured: true,
        isRecommended: true,
        createdAt: Timestamp.now(),
        updatedAt: Timestamp.now(),
        cuisine: isRestaurant ? 'Moroccan' : 'Algerian',
      );

      setState(() {
        _dishes = [exampleDish];
        _selectedDish = exampleDish;
        _dishesLoading = false;
      });
      return;
    }

    if (widget.chefId.trim().isEmpty) {
      if (mounted) setState(() => _dishesLoading = false);
      return;
    }

    try {
      final results = await Future.wait([
        FirebaseFirestore.instance
            .collection('dishes')
            .where('chefID', isEqualTo: widget.chefId)
            .get()
            .timeout(const Duration(seconds: 10)),
        FirebaseFirestore.instance
            .collection('dishes')
            .where('chefId', isEqualTo: widget.chefId)
            .get()
            .timeout(const Duration(seconds: 10)),
        FirebaseFirestore.instance
            .collection('dishes')
            .where('userId', isEqualTo: widget.chefId)
            .get()
            .timeout(const Duration(seconds: 10)),
      ]);

      final byId = <String, Dish>{};
      for (final snap in results) {
        for (final doc in snap.docs) {
          byId.putIfAbsent(doc.id, () => Dish.fromFirestore(doc));
        }
      }

      if (mounted) {
        final list = byId.values
            .where((d) => !d.isManuallyPaused)
            .toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        setState(() {
          _dishes = list;
          if (list.isNotEmpty && _selectedDish == null) {
            _selectedDish = list.first;
          }
          _dishesLoading = false;
        });
      }
    } catch (e) {
      DebugHelper.log('Error loading chef dishes: $e');
      if (mounted) setState(() => _dishesLoading = false);
    }
  }

  Future<void> _loadChefStories() async {
    final mockSeller = MockHubData.findById(widget.chefId);
    if (widget.chefId.startsWith('example_') || mockSeller != null) {
      final name = mockSeller?.businessName ??
          (widget.chefId == 'example_restaurant' ? 'Al Dar Restaurant' : 'Chef Fatima');
      final cuisine = mockSeller?.cuisine ?? 'Moroccan';
      setState(() {
        _stories = [
          ChefStory(
            id: 'mock_story_${widget.chefId}',
            chefId: widget.chefId,
            chefName: name,
            chefAvatar: '',
            mediaUrl: '',
            caption: 'Freshly prepared signature specials available today at $name! 🍲✨',
            cuisine: cuisine,
            createdAt: Timestamp.now(),
            expiresAt: Timestamp.fromDate(DateTime.now().add(const Duration(hours: 24))),
          ),
        ];
      });
      return;
    }

    if (widget.chefId.trim().isEmpty) {
      return;
    }

    try {
      final snapshot = await FirebaseFirestore.instance
          .collection('chef_stories')
          .where('chefId', isEqualTo: widget.chefId)
          .limit(5)
          .get();

      if (mounted && snapshot.docs.isNotEmpty) {
        setState(() {
          _stories = snapshot.docs
              .map((d) => ChefStory.fromFirestore(d))
              .where((s) => !s.isExpired)
              .toList();
        });
      }
    } catch (e) {
      DebugHelper.log('Error loading chef stories: $e');
    }
  }

  // ─────────────────────────────────────────
  // ORDER / RESERVE BOTTOM SHEET MODAL
  // ─────────────────────────────────────────
  void _showOrderReservationSheet(Dish dish) {
    int quantity = 1;
    final maxAvailable = dish.availableStock > 0 ? dish.availableStock : dish.stock;
    final user = FirebaseAuth.instance.currentUser;

    if (user == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please log in to place a reservation')),
      );
      return;
    }

    if (user.uid == widget.chefId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('You cannot order from your own profile')),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final total = dish.price * quantity;
          return Container(
            padding: const EdgeInsets.all(24),
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 44,
                    height: 5,
                    decoration: BoxDecoration(
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Dish summary row
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: dish.imageUrls.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: dish.imageUrls.first,
                              width: 64,
                              height: 64,
                              fit: BoxFit.cover,
                            )
                          : Container(width: 64, height: 64, color: Colors.grey.shade200),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            dish.name,
                            style: const TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF111827),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '€${dish.price.toStringAsFixed(2)} / ${dish.soldAs}',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: mainColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 20),
                const Divider(),
                const SizedBox(height: 16),

                // Quantity selector
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Quantity / Portions',
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                    ),
                    Row(
                      children: [
                        IconButton(
                          onPressed: quantity > 1
                              ? () => setModalState(() => quantity--)
                              : null,
                          icon: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.grey.shade300),
                            ),
                            child: const Icon(Icons.remove, size: 16),
                          ),
                        ),
                        Text(
                          '$quantity',
                          style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                        ),
                        IconButton(
                          onPressed: quantity < maxAvailable
                              ? () => setModalState(() => quantity++)
                              : null,
                          icon: Container(
                            padding: const EdgeInsets.all(6),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: mainColor.withValues(alpha: 0.12),
                            ),
                            child: Icon(Icons.add, size: 16, color: mainColor),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Pickup details
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF9FAFB),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.grey.shade200),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(Iconsax.clock, size: 18, color: Colors.grey.shade700),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _sheetPickupText(),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(Iconsax.card_pos, size: 18, color: Colors.grey.shade700),
                          const SizedBox(width: 10),
                          Flexible(
                            child: Text(
                              _sheetPaymentText(),
                              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 24),

                // Total + Confirm Button
                Row(
                  children: [
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('sp_total'.tr(), style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
                          Text(
                            '€${total.toStringAsFixed(2)}',
                            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 20),
                    Expanded(
                      child: SizedBox(
                        height: 52,
                        child: ElevatedButton(
                          onPressed: () async {
                            Navigator.pop(ctx);
                            await _processOrderReservation(dish, quantity, total);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: mainColor,
                            elevation: 0,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          ),
                          child: const Text(
                            'Confirm Reservation',
                            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _processOrderReservation(Dish dish, int quantity, double total) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    if (widget.chefId.trim().isEmpty) {
      return;
    }

    try {
      final orderRef = FirebaseFirestore.instance.collection('orders').doc();
      final orderId = orderRef.id;

      final chefName = _chefData?['businessName'] ?? _chefData?['chefName'] ?? _chefData?['name'] ?? 'Chef';

      final orderData = {
        'orderId': orderId,
        'dishId': dish.id,
        'dishName': dish.name,
        'dishImage': dish.imageUrls.isNotEmpty ? dish.imageUrls.first : '',
        'chefId': widget.chefId,
        'chefName': chefName,
        'customerId': user.uid,
        'customerName': user.displayName ?? 'Customer',
        'customerEmail': user.email ?? '',
        'quantity': quantity,
        'totalPrice': total,
        'currency': dish.currency,
        'status': 'pending',
        'pickupTime': (_chefData?['nextAvailable'] ??
                TasteKitchen.fromMap(widget.chefId, _chefData ?? const {}).nextOpenLabel() ??
                '')
            .toString(),
        'paymentMethod': 'cash',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      };

      await orderRef.set(orderData);

      // Decrement dish stock
      await FirebaseFirestore.instance.collection('dishes').doc(dish.id).update({
        'stock': FieldValue.increment(-quantity),
        'availableStock': FieldValue.increment(-quantity),
      });

      // Reload dishes to update UI
      _loadChefDishes();

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Reservation confirmed! ${dish.name} reserved.'),
            backgroundColor: mainColor,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        );
      }
    } catch (e) {
      DebugHelper.log('Error creating reservation: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to place reservation: $e'), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // The layout (business vs. simple neighbour profile) depends on the
    // chef's dishes. Wait for them when the decision isn't already known,
    // otherwise the business layout flashes before switching.
    final waitForDishes = _dishesLoading &&
        widget.isShareCook != true &&
        _isCommercialType(_chefData);
    if (_loading || waitForDishes) {
      return const Scaffold(
        backgroundColor: Colors.white,
        body: Center(child: CircularProgressIndicator()),
      );
    }

    if (_error != null && (_chefData == null || _chefData!.isEmpty)) {
      return Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(backgroundColor: Colors.transparent, elevation: 0),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.error_outline, size: 48, color: Colors.grey),
              const SizedBox(height: 12),
              Text(_error!, style: const TextStyle(fontSize: 15, color: Colors.black87)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: () {
                  setState(() {
                    _loading = true;
                    _error = null;
                  });
                  _loadChefData();
                  _loadChefDishes();
                  _loadChefStories();
                },
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final chefName = (_chefData?['businessName'] ?? _chefData?['chefName'] ?? _chefData?['name'] ?? '').toString();
    final businessType = (_chefData?['businessType'] ?? '').toString().toLowerCase();
    final isCommercialBusiness = _isCommercialType(_chefData);

    // Approved restaurants / bakeries have a live Taste kitchen page.
    if (_chefData != null &&
        _chefData!['businessApproved'] == true &&
        isTasteBusiness(_chefData!)) {
      return KitchenPage(kitchenId: widget.chefId);
    }

    final hasOnlyShareDishes = _dishes.isNotEmpty &&
        _dishes.every((d) => d.isSharing || d.category.toLowerCase() == 'share' || d.price == 0);

    // Item 5 & Item 15: Regular/Share cooks see the clean simple profile without business elements
    final isRegularUser = widget.isShareCook == true || !isCommercialBusiness || hasOnlyShareDishes;

    final rawName = _chefData?['displayName'] ?? _chefData?['name'] ?? _chefData?['businessName'] ?? 'Neighbor';
    final firstName = rawName.toString().split(' ').first;
    final heartsCount = (_chefData?['heartsCount'] as num?)?.toInt() ??
        (_chefData?['thanksCount'] as num?)?.toInt() ??
        (_chefData?['likesCount'] as num?)?.toInt() ??
        0;

    String memberSince = '2026';
    if (_chefData?['createdAt'] != null) {
      DateTime? dt;
      if (_chefData!['createdAt'] is Timestamp) {
        dt = (_chefData!['createdAt'] as Timestamp).toDate();
      } else if (_chefData!['createdAt'] is String) {
        dt = DateTime.tryParse(_chefData!['createdAt']);
      }
      if (dt != null) {
        memberSince = DateFormat('MMMM yyyy').format(dt);
      }
    }

    double? parseCoord(dynamic v) {
      if (v is num) return v.toDouble();
      if (v is String) return double.tryParse(v);
      return null;
    }

    bool isValidCoordPair(double? lat, double? lng) {
      return lat != null &&
          lng != null &&
          lat.isFinite &&
          lng.isFinite &&
          (lat != 0.0 || lng != 0.0);
    }

    double? sellerLat;
    double? sellerLng;
    String? sellerPostal;
    String? sellerCity;
    String sellerCountryCode = '';
    if (_chefData != null) {
      if (_chefData!['exactLocation'] is Map) {
        final el = _chefData!['exactLocation'] as Map;
        final coords = el['coordinates'];
        double? elLat;
        double? elLng;
        if (coords is GeoPoint) {
          elLat = coords.latitude;
          elLng = coords.longitude;
        } else if (coords is Map) {
          elLat = parseCoord(coords['latitude'] ?? coords['lat']);
          elLng = parseCoord(coords['longitude'] ?? coords['lng']);
        }
        if (isValidCoordPair(elLat, elLng)) {
          sellerLat = elLat;
          sellerLng = elLng;
        }
        sellerPostal = el['postalCode']?.toString();
        sellerCity = el['city']?.toString();
        sellerCountryCode = LocationService.normalizeCountryCode(
          (el['countryCode'] ?? el['country'])?.toString(),
        );
      }
      if (!isValidCoordPair(sellerLat, sellerLng)) {
        final cLat = parseCoord(_chefData!['latitude'] ?? _chefData!['lat']);
        final cLng = parseCoord(_chefData!['longitude'] ?? _chefData!['lng']);
        if (isValidCoordPair(cLat, cLng)) {
          sellerLat = cLat;
          sellerLng = cLng;
        }
      }
      sellerPostal ??= _chefData!['postalCode']?.toString();
      sellerCity ??= _chefData!['city']?.toString();
      if (sellerCountryCode.isEmpty) {
        sellerCountryCode = LocationService.normalizeCountryCode(
          (_chefData!['countryCode'] ?? _chefData!['country'])?.toString(),
        );
      }
    }

    // Fallback to the seller's active dish coordinates / postal if user doc lacks coordinates
    for (final d in _dishes) {
      if (!isValidCoordPair(sellerLat, sellerLng) && d.hasCoordinates) {
        sellerLat = d.latitude;
        sellerLng = d.longitude;
      }
      if (sellerPostal == null || sellerPostal.trim().isEmpty) {
        sellerPostal = d.postalCode;
      }
      if (sellerCity == null || sellerCity.trim().isEmpty) {
        sellerCity = d.city;
      }
      if (sellerCountryCode.isEmpty) {
        sellerCountryCode = d.effectiveCountryCode;
      }
    }

    final double dist = LocationService().getDistanceToTarget(
      lat: sellerLat,
      lng: sellerLng,
      postalCode: sellerPostal,
      city: sellerCity,
      countryCode: sellerCountryCode,
    );
    final String fallbackCity = [
      if (sellerPostal != null && sellerPostal.trim().isNotEmpty) sellerPostal.trim(),
      if (sellerCity != null && sellerCity.trim().isNotEmpty) sellerCity.trim(),
    ].join(' ');
    final String distanceStr = dist >= 0
        ? '~${LocationService().formatDistance(dist)}'
        : (fallbackCity.isNotEmpty ? fallbackCity : '');

    if (isRegularUser) {
      return _buildSimpleRegularUserProfile(
        context: context,
        firstName: firstName,
        avatarUrl: _chefData?['profileImage'] ?? _chefData?['image'] ?? _chefData?['photoURL'] ?? '',
        memberSince: memberSince,
        heartsCount: heartsCount,
        distanceStr: distanceStr,
        dishes: _dishes,
      );
    }

    final kitchen = TasteKitchen.fromMap(widget.chefId, _chefData ?? const {});
    final cuisine = kitchen.cuisines.map((c) => c.tr()).join(', ');
    final avatarUrl = (_chefData?['image'] ?? _chefData?['profileImage'] ?? '').toString();
    final coverUrl = (_chefData?['cover'] ?? (_dishes.isNotEmpty ? _dishes.first.mainImageUrl : '')).toString();
    final bio = (_chefData?['bio'] ?? '').toString().trim();
    final storedRating = (_chefData?['rating'] is num) ? (_chefData?['rating'] as num).toDouble() : 0.0;
    final storedCount = (_chefData?['reviewsCount'] ?? _chefData?['reviewCount']) is num
        ? ((_chefData?['reviewsCount'] ?? _chefData?['reviewCount']) as num).toInt()
        : 0;
    final reviewsCount = _reviews.isNotEmpty ? _reviews.length : storedCount;
    final rating = _reviews.isNotEmpty ? _avgRating : storedRating;
    final ordersCount = ((_chefData?['completedOrders'] ?? _chefData?['totalOrders']) as num?)?.toInt() ?? 0;
    final isVerified = _chefData?['isVerified'] == true || _chefData?['businessApproved'] == true;
    String joinedYear = '';
    final joinedRaw = _chefData?['businessApprovedAt'] ?? _chefData?['chefSince'] ?? _chefData?['createdAt'];
    if (joinedRaw is Timestamp) {
      joinedYear = joinedRaw.toDate().year.toString();
    } else if (joinedRaw is String) {
      joinedYear = DateTime.tryParse(joinedRaw)?.year.toString() ?? '';
    }
    final hoursText = kitchen.hasHours
        ? '${kitchen.openDays.map((d) => 'bo_day_${d.toLowerCase()}'.tr()).join(', ')} · ${kitchen.openFrom}–${kitchen.openTo}'
        : (_chefData?['operatingSchedule'] ?? '').toString();
    final nextOpen = kitchen.nextOpenLabel();
    final String? availabilityTitle = kitchen.hasHours
        ? (kitchen.isOpenNow
            ? 'sp_open_now'.tr()
            : (nextOpen != null ? 'sp_next_open'.tr(args: [nextOpen]) : 'sp_closed'.tr()))
        : null;
    final payments = kitchen.payments.map((p) => 'bo_pay_$p'.tr()).join(', ');
    final languages = ((_chefData?['spokenLanguages'] as List?) ?? const [])
        .map((e) => e.toString())
        .where((e) => e.isNotEmpty)
        .join(', ');
    final locationText = distanceStr.isNotEmpty
        ? (dist >= 0 ? 'sp_away'.tr(args: [distanceStr]) : distanceStr)
        : kitchen.addressLine;
    final pickupText = kitchen.offersPickup ? 'sp_minutes'.tr(args: ['${kitchen.prepMinutes}']) : '';
    final typeKey = const {
      'cultural_restaurant': 'bo_type_restaurant',
      'bakery': 'bo_type_bakery',
      'home_chef': 'bo_type_home_chef',
      'farm': 'bo_type_farm',
      'beekeeper': 'bo_type_beekeeper',
      'producer': 'bo_type_producer',
      'shop': 'bo_type_shop',
    }[businessType];
    final typeLabel = typeKey?.tr() ?? '';
    final infoTiles = <Widget>[
      if (pickupText.isNotEmpty) _buildInfoItem(Iconsax.bag_2, 'sp_pickup'.tr(), pickupText),
      if (payments.isNotEmpty) _buildInfoItem(Iconsax.card_pos, 'sp_payment'.tr(), payments),
      if (locationText.isNotEmpty) _buildInfoItem(Iconsax.location, 'sp_location'.tr(), locationText),
      if (languages.isNotEmpty) _buildInfoItem(Iconsax.global, 'sp_languages'.tr(), languages),
    ];

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              // ─────────────────────────────────────────
              // 1. HERO SLIVER APP BAR (COVER PHOTO)
              // ─────────────────────────────────────────
              SliverAppBar(
                expandedHeight: 220,
                pinned: true,
                elevation: 0,
                backgroundColor: mainColor,
                leading: Container(
                  margin: const EdgeInsets.all(8),
                  decoration: const BoxDecoration(
                    color: Colors.white70,
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: const Icon(Icons.arrow_back_ios_new, color: Colors.black87, size: 18),
                    onPressed: () => Navigator.pop(context),
                  ),
                ),
                actions: [
                  if (!_isOwnProfile)
                    StreamBuilder<bool>(
                      stream: TasteService.instance.watchFavorite(widget.chefId),
                      builder: (context, fs) {
                        final fav = fs.data ?? false;
                        return Container(
                          margin: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                          decoration: const BoxDecoration(color: Colors.white70, shape: BoxShape.circle),
                          child: IconButton(
                            icon: Icon(fav ? Icons.favorite : Icons.favorite_border,
                                color: fav ? Colors.red : Colors.black87, size: 20),
                            onPressed: () => TasteService.instance.toggleFavorite(widget.chefId, fav),
                          ),
                        );
                      },
                    ),
                  Container(
                    margin: const EdgeInsets.only(right: 8, top: 8, bottom: 8),
                    decoration: const BoxDecoration(color: Colors.white70, shape: BoxShape.circle),
                    child: IconButton(
                      icon: const Icon(Icons.share_outlined, color: Colors.black87, size: 20),
                      onPressed: () => Share.share('$chefName · Odlua\nhttps://odlua.com/?chef=${widget.chefId}'),
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.only(right: 14, top: 8, bottom: 8),
                    decoration: const BoxDecoration(color: Colors.white70, shape: BoxShape.circle),
                    child: IconButton(
                      icon: const Icon(Icons.more_horiz, color: Colors.black87, size: 22),
                      onPressed: () => _showMoreOptions(),
                    ),
                  ),
                ],
                flexibleSpace: FlexibleSpaceBar(
                  background: Stack(
                    fit: StackFit.expand,
                    children: [
                      coverUrl.isNotEmpty
                          ? CachedNetworkImage(
                              imageUrl: coverUrl,
                              fit: BoxFit.cover,
                            )
                          : Container(
                              decoration: BoxDecoration(
                                gradient: LinearGradient(
                                  colors: [mainColor, const Color(0xFF0F4D20)],
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                ),
                              ),
                            ),
                      Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            colors: [Colors.black.withValues(alpha: 0.3), Colors.transparent],
                            begin: Alignment.topCenter,
                            end: Alignment.center,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // ─────────────────────────────────────────
              // 2. PROFILE HEADER & METADATA
              // ─────────────────────────────────────────
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Avatar row overlapping cover
                      Transform.translate(
                        offset: const Offset(0, -32),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Container(
                              padding: const EdgeInsets.all(3.5),
                              decoration: const BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 3)),
                                ],
                              ),
                              child: CircleAvatar(
                                radius: 42,
                                backgroundColor: const Color(0xFFF3F4F6),
                                backgroundImage: avatarUrl.isNotEmpty
                                    ? CachedNetworkImageProvider(avatarUrl)
                                    : null,
                                child: avatarUrl.isEmpty
                                    ? Text(
                                        chefName.isNotEmpty ? chefName[0].toUpperCase() : 'C',
                                        style: TextStyle(fontSize: 28, fontWeight: FontWeight.bold, color: mainColor),
                                      )
                                    : null,
                              ),
                            ),
                            const Spacer(),
                            // Rating pill (only with real reviews)
                            if (reviewsCount > 0 && rating > 0)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFEF3C7),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.star_rounded, color: Color(0xFFD97706), size: 18),
                                  const SizedBox(width: 4),
                                  Text(
                                    rating.toStringAsFixed(1),
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 13,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                  Text(
                                    ' ($reviewsCount)',
                                    style: TextStyle(
                                      fontWeight: FontWeight.w600,
                                      fontSize: 11.5,
                                      color: Colors.amber.shade900.withValues(alpha: 0.8),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Name & Verified Checkmark
                      Transform.translate(
                        offset: const Offset(0, -20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    chefName,
                                    style: const TextStyle(
                                      fontSize: 23,
                                      fontWeight: FontWeight.w800,
                                      color: Color(0xFF111827),
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                if (isVerified) const Icon(Icons.verified, color: Color(0xFF10B981), size: 20),
                              ],
                            ),
                            const SizedBox(height: 6),

                            // Subtitle: Business Type & Cuisine
                            Row(
                              children: [
                                if (typeLabel.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    typeLabel,
                                    style: TextStyle(fontSize: 13.5, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (typeLabel.isNotEmpty && cuisine.isNotEmpty) ...[
                                const SizedBox(width: 6),
                                Container(width: 4, height: 4, decoration: BoxDecoration(color: Colors.grey.shade400, shape: BoxShape.circle)),
                                const SizedBox(width: 6),
                                ],
                                if (cuisine.isNotEmpty)
                                Flexible(
                                  child: Text(
                                    cuisine,
                                    style: TextStyle(fontSize: 13.5, color: mainColor, fontWeight: FontWeight.w700),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Distance, orders, joined (real values only)
                            Wrap(
                              spacing: 12,
                              runSpacing: 4,
                              children: [
                                if (locationText.isNotEmpty)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Iconsax.location, size: 16, color: Colors.grey),
                                    const SizedBox(width: 4),
                                    Text(locationText, style: const TextStyle(fontSize: 12.5, color: Colors.black87)),
                                  ],
                                ),
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Iconsax.bag_2, size: 16, color: Colors.grey),
                                    const SizedBox(width: 4),
                                    Text(
                                      ordersCount > 0 ? 'sp_orders'.tr(args: ['$ordersCount']) : 'sp_new_seller'.tr(),
                                      style: const TextStyle(fontSize: 12.5, color: Colors.black87),
                                    ),
                                  ],
                                ),
                                if (joinedYear.isNotEmpty)
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Iconsax.calendar, size: 16, color: Colors.grey),
                                    const SizedBox(width: 4),
                                    Text('sp_joined'.tr(args: [joinedYear]),
                                        style: const TextStyle(fontSize: 12.5, color: Colors.black87)),
                                  ],
                                ),
                              ],
                            ),
                            const SizedBox(height: 16),

                            // Opening hours card (from the seller's real hours)
                            if (availabilityTitle != null || hoursText.isNotEmpty) ...[
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFFBEB),
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: const Color(0xFFFDE68A)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Iconsax.clock, color: Color(0xFFD97706), size: 20),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        if (availabilityTitle != null)
                                        Text(
                                          availabilityTitle,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF92400E),
                                          ),
                                        ),
                                        if (hoursText.isNotEmpty) ...[
                                        const SizedBox(height: 2),
                                        Text(
                                          hoursText,
                                          style: TextStyle(fontSize: 12, color: Colors.amber.shade900),
                                        ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 14),
                            ],

                            // Bio / Description
                            if (bio.isNotEmpty)
                            GestureDetector(
                              onTap: () => setState(() => _isBioExpanded = !_isBioExpanded),
                              child: Text(
                                bio,
                                maxLines: _isBioExpanded ? null : 2,
                                overflow: _isBioExpanded ? TextOverflow.visible : TextOverflow.ellipsis,
                                style: TextStyle(fontSize: 13.5, color: Colors.grey.shade700, height: 1.4),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // ─────────────────────────────────────────
                      // 3. TODAY'S STORY CARD
                      // ─────────────────────────────────────────
                      if (_stories.isNotEmpty) ...[
                        const SizedBox(height: 10),
                        _buildTodayStoryCard(_stories.first),
                        const SizedBox(height: 16),
                      ],

                      // ─────────────────────────────────────────
                      // 4. MENU TABS
                      // ─────────────────────────────────────────
                      // (Menu tabs removed: they were not connected to any content.)
                      const SizedBox(height: 8),

                      // ─────────────────────────────────────────
                      // 5. TODAY'S DISHES (HORIZONTAL CAROUSEL)
                      // ─────────────────────────────────────────
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(6),
                                decoration: BoxDecoration(
                                  color: mainColor.withValues(alpha: 0.12),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Icon(Iconsax.cake, color: mainColor, size: 18),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'sp_todays_dishes'.tr(),
                                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                              ),
                            ],
                          ),
                          Text(
                            'sp_available'.tr(args: ['${_dishes.length}']),
                            style: TextStyle(fontSize: 13, color: Colors.grey.shade500, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),

                      _dishesLoading
                          ? const Center(child: Padding(padding: EdgeInsets.all(20), child: CircularProgressIndicator()))
                          : _dishes.isEmpty
                              ? Container(
                                  padding: const EdgeInsets.all(24),
                                  alignment: Alignment.center,
                                  child: Text('sp_no_dishes'.tr(), style: TextStyle(color: Colors.grey.shade500)),
                                )
                              : SizedBox(
                                  height: 240,
                                  child: ListView.separated(
                                    scrollDirection: Axis.horizontal,
                                    itemCount: _dishes.length,
                                    separatorBuilder: (_, __) => const SizedBox(width: 14),
                                    itemBuilder: (context, index) {
                                      final dish = _dishes[index];
                                      final isSelected = _selectedDish?.id == dish.id;
                                      return _buildDishCard(dish, isSelected);
                                    },
                                  ),
                                ),
                      const SizedBox(height: 24),

                      // ─────────────────────────────────────────
                      // 6. OPERATIONAL INFO TILES (GRID)
                      // ─────────────────────────────────────────
                      if (infoTiles.isNotEmpty) ...[
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF9FAFB),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Column(
                          children: [
                            for (var i = 0; i < infoTiles.length; i += 2) ...[
                              if (i > 0) const Divider(height: 24),
                              Row(
                                children: [
                                  Expanded(child: infoTiles[i]),
                                  if (i + 1 < infoTiles.length) ...[
                                    Container(width: 1, height: 36, color: Colors.grey.shade300),
                                    const SizedBox(width: 10),
                                    Expanded(child: infoTiles[i + 1]),
                                  ] else
                                    const Spacer(),
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),
                      ],

                      // Real community reviews
                      if (_reviews.isNotEmpty) ...[
                      Text(
                        'sp_reviews'.tr(),
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                      ),
                      const SizedBox(height: 12),

                      SizedBox(
                        height: 130,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: _reviews.length,
                          separatorBuilder: (_, __) => const SizedBox(width: 12),
                          itemBuilder: (context, i) {
                            final r = _reviews[i];
                            return _buildReviewCard(
                              name: r.name.isNotEmpty ? r.name : 'sp_customer'.tr(),
                              time: r.at != null
                                  ? DateFormat.yMMMd(context.locale.toString()).format(r.at!)
                                  : '',
                              comment: r.comment,
                              stars: r.rating.round().clamp(1, 5),
                            );
                          },
                        ),
                      ),
                      ],

                      // Bottom spacing for sticky action bar
                      const SizedBox(height: 110),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // ─────────────────────────────────────────
          // 8. STICKY BOTTOM ACTION BAR (ORDER / RESERVE)
          // ─────────────────────────────────────────
          if (_selectedDish != null)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, -4)),
                  ],
                ),
                child: SafeArea(
                  top: false,
                  child: Row(
                    children: [
                      // Selected dish preview — fixed width so button always has room
                      SizedBox(
                        width: 100,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              '€${_selectedDish!.price.toStringAsFixed(2)}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: Color(0xFF111827)),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              _selectedDish!.name,
                              style: TextStyle(fontSize: 12, color: Colors.grey.shade600, fontWeight: FontWeight.w500),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Big Order / Reserve Button — Expanded so it fills remaining space
                      Expanded(
                        child: SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: _isOwnProfile
                                ? () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => const AddDishesScreen(),
                                      ),
                                    )
                                : () => _showOrderReservationSheet(_selectedDish!),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: mainColor,
                              elevation: 0,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            ),
                            child: Text(
                              _isOwnProfile ? 'sp_add_food'.tr() : 'sp_order_reserve'.tr(),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: Colors.white),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                      if (!_isOwnProfile) ...[
                        const SizedBox(width: 10),
                        // Stock badge
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                          decoration: BoxDecoration(
                            color: mainColor.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${_selectedDish!.availableStock > 0 ? _selectedDish!.availableStock : _selectedDish!.stock}\nleft',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontSize: 11, color: mainColor, fontWeight: FontWeight.w800, height: 1.2),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Direct Chat Button
                        SizedBox(
                          height: 48,
                          width: 48,
                          child: Container(
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F6),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: IconButton(
                              icon: Icon(Iconsax.message, color: mainColor, size: 22),
                              onPressed: () {
                                final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
                                if (currentUserId.isEmpty) {
                                  Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                                  return;
                                }
                                final chatId = ChatRepository().generateChatId(currentUserId, widget.chefId);
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChatConversationScreen(
                                      chatId: chatId,
                                      recipientId: widget.chefId,
                                      recipientName: chefName,
                                      recipientImage: avatarUrl,
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildSimpleRegularUserProfile({
    required BuildContext context,
    required String firstName,
    required String avatarUrl,
    required String memberSince,
    required int heartsCount,
    required String distanceStr,
    required List<Dish> dishes,
  }) {
    final activeDishes = dishes
        .where((d) =>
            !d.isManuallyPaused &&
            !d.isExpired &&
            (d.availableStock > 0 || d.stock > 0))
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final previousSharedDishes = dishes
        .where((d) => d.isShareMeal && d.isAlreadyShared)
        .toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    return Scaffold(
      backgroundColor: backgroundColor,
      appBar: AppBar(
        backgroundColor: surfaceColor,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 20),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(
          firstName,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 18,
            color: textPrimary,
          ),
        ),
        centerTitle: true,
      ),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Column(
          children: [
            // 1. Photo and First Name (Item 15)
            Center(
              child: CircleAvatar(
                radius: 46,
                backgroundColor: creamColor,
                backgroundImage: avatarUrl.isNotEmpty && !avatarUrl.contains('assets')
                    ? CachedNetworkImageProvider(avatarUrl)
                    : null,
                child: avatarUrl.isEmpty || avatarUrl.contains('assets')
                    ? Icon(Icons.person_rounded, size: 48, color: mainColor)
                    : null,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              firstName,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: textPrimary,
                letterSpacing: -0.3,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '${'member_since'.tr()} $memberSince',
              style: TextStyle(
                fontSize: 13,
                color: textSecondary,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 16),

            // 2. Hearts & Distance Row (Item 15)
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                // Hearts count pill (live combined via ThanksService)
                StreamBuilder<int>(
                  stream: ThanksService.watchThanksCount(widget.chefId),
                  builder: (context, thanksSnap) {
                    final liveCount = thanksSnap.data ?? heartsCount;
                    final displayCount =
                        liveCount > heartsCount ? liveCount : heartsCount;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFEE2E2),
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: const Color(0xFFFCA5A5)),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.favorite_rounded,
                              color: Color(0xFFEF4444), size: 16),
                          const SizedBox(width: 6),
                          Text(
                            '$displayCount ${'thanks_hearts'.tr()}',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF991B1B),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),

                if (distanceStr.isNotEmpty)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                    decoration: BoxDecoration(
                      color: creamColor,
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: mainColor.withValues(alpha: 0.15)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.location_on_rounded, color: mainColor, size: 16),
                        const SizedBox(width: 4),
                        Text(
                          distanceStr,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 20),

            // 3. Working Chat Button (Item 15)
            if (!_isOwnProfile)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
                    if (currentUserId.isEmpty) {
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
                      return;
                    }
                    final chatId = ChatRepository().generateChatId(currentUserId, widget.chefId);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ChatConversationScreen(
                          chatId: chatId,
                          recipientId: widget.chefId,
                          recipientName: firstName,
                          recipientImage: avatarUrl,
                        ),
                      ),
                    );
                  },
                  icon: const Icon(Iconsax.message, size: 18),
                  label: Text(
                    '${'chat_with'.tr()} $firstName',
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: mainColor,
                    foregroundColor: creamColor,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    elevation: 0,
                  ),
                ),
              ),
            const SizedBox(height: 32),

            // 4. Current dishes (Share or Exchange)
            Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'current_dishes'.tr(),
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: textPrimary,
                  letterSpacing: -0.3,
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (activeDishes.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: surfaceColor,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: mainColor.withValues(alpha: 0.08)),
                ),
                child: Column(
                  children: [
                    Icon(Icons.soup_kitchen_outlined, size: 36, color: mainColor.withValues(alpha: 0.5)),
                    const SizedBox(height: 8),
                    Text(
                      'no_active_dishes_cook'.tr(),
                      style: TextStyle(fontSize: 13, color: textSecondary, fontWeight: FontWeight.w500),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: activeDishes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) => CompactDishCard(
                  dish: activeDishes[index],
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => DishDetailsScreen(dish: activeDishes[index])),
                    );
                  },
                ),
              ),

            // 5. Previously shared meals ("Shared already")
            if (previousSharedDishes.isNotEmpty) ...[
              const SizedBox(height: 28),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'recently_shared'.tr(),
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w900,
                    color: textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
              ),
              const SizedBox(height: 12),
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: previousSharedDishes.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, index) => CompactDishCard(
                  dish: previousSharedDishes[index],
                  onTap: () {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) =>
                            DishDetailsScreen(dish: previousSharedDishes[index]),
                      ),
                    );
                  },
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // HELPER WIDGETS
  // ─────────────────────────────────────────
  Widget _buildTodayStoryCard(ChefStory story) {
    return GestureDetector(
      onTap: () {
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => StoryViewerScreen(stories: _stories),
          ),
        );
      },
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Colors.grey.shade200),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: mainColor.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          'sp_today_story'.tr(),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: mainColor),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(story.timeAgo, style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500)),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    story.caption,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 13, color: Color(0xFF374151), height: 1.3),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Stack(
              alignment: Alignment.center,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(14),
                  child: story.mediaUrl.isNotEmpty
                      ? CachedNetworkImage(
                          imageUrl: story.mediaUrl,
                          width: 80,
                          height: 70,
                          fit: BoxFit.cover,
                        )
                      : Container(width: 80, height: 70, color: Colors.grey.shade300),
                ),
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: const BoxDecoration(color: Colors.black45, shape: BoxShape.circle),
                  child: const Icon(Icons.play_arrow_rounded, color: Colors.white, size: 20),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDishCard(Dish dish, bool isSelected) {
    return GestureDetector(
      onTap: () {
        setState(() => _selectedDish = dish);
      },
      child: Container(
        width: 175,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: isSelected ? mainColor : Colors.grey.shade200,
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected ? mainColor.withValues(alpha: 0.1) : Colors.black.withValues(alpha: 0.04),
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
                  child: Opacity(
                    opacity: dish.isAlreadyShared ? 0.65 : 1.0,
                    child: dish.imageUrls.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: dish.imageUrls.first,
                            height: 110,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          )
                        : Container(height: 110, color: Colors.grey.shade200),
                  ),
                ),
                if (dish.isAlreadyShared)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFF173B2F).withValues(alpha: 0.90),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${'already_shared'.tr()} ♥',
                        style: const TextStyle(
                          color: Color(0xFFFBF8F0),
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                if (isSelected)
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: mainColor,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Text('Selected', style: TextStyle(color: Colors.white, fontSize: 10.5, fontWeight: FontWeight.w700)),
                    ),
                  ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    dish.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    dish.description,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: Colors.grey.shade500),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        dish.isAlreadyShared
                            ? 'already_shared'.tr()
                            : (dish.isShareMeal
                                ? (dish.availabilityType == 'exchange'
                                    ? 'exchange'.tr()
                                    : 'hub_share'.tr())
                                : '€${dish.price.toStringAsFixed(2)}'),
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: dish.isAlreadyShared ? 12 : 14,
                          color: dish.isAlreadyShared
                              ? Colors.grey.shade700
                              : mainColor,
                        ),
                      ),
                      if (!dish.isAlreadyShared)
                        Text(
                          '${dish.availableStock > 0 ? dish.availableStock : dish.stock} left',
                          style: TextStyle(
                            fontSize: 11,
                            color: Colors.grey.shade600,
                            fontWeight: FontWeight.w600,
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

  Widget _buildInfoItem(IconData icon, String title, String subtitle) {
    return Row(
      children: [
        Icon(icon, size: 20, color: mainColor),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: TextStyle(fontSize: 11, color: Colors.grey.shade500, fontWeight: FontWeight.w500)),
              Text(
                subtitle,
                style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF1F2937)),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildReviewCard({required String name, required String time, required String comment, int stars = 5}) {
    return Container(
      width: 240,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 14,
                backgroundColor: mainColor.withValues(alpha: 0.15),
                child: Text(name.isNotEmpty ? name[0] : '?', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: mainColor)),
              ),
              const SizedBox(width: 8),
              Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13)),
              const Spacer(),
              Text(time, style: TextStyle(fontSize: 11, color: Colors.grey.shade400)),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: List.generate(
                5,
                (i) => Icon(Icons.star_rounded,
                    size: 14, color: i < stars ? const Color(0xFF10B981) : Colors.grey.shade300)),
          ),
          if (comment.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            comment,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontSize: 12, color: Colors.grey.shade700, height: 1.3),
          ),
          ],
        ],
      ),
    );
  }

  void _showMoreOptions() {
    final targetName = (_chefData?['chefName'] ??
            _chefData?['name'] ??
            _chefData?['displayName'] ??
            _chefData?['firstName'] ??
            'Chef')
        .toString()
        .trim();
    final safeName = targetName.isNotEmpty ? targetName : 'Chef';

    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Iconsax.flag),
              title: Text('report_user'.tr()),
              onTap: () async {
                Navigator.pop(ctx);
                await _showReportUserDialog(safeName);
              },
            ),
            ListTile(
              leading: const Icon(Iconsax.user_minus, color: Colors.red),
              title: Text('block_user'.tr(),
                  style: const TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(ctx);
                showDialog(
                  context: context,
                  builder: (dialogCtx) => AlertDialog(
                    backgroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                    title: Text('block_user'.tr()),
                    content:
                        Text('block_user_confirmation'.tr(args: [safeName])),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(dialogCtx),
                        child: Text('cancel'.tr()),
                      ),
                      ElevatedButton(
                        onPressed: () async {
                          Navigator.pop(dialogCtx);
                          await ModerationService.instance.blockUser(
                            widget.chefId,
                            targetUserName: safeName,
                          );
                          if (!mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('user_blocked'.tr())),
                          );
                          Navigator.pop(context);
                        },
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.red,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: Text('block'.tr()),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  String _sheetPickupText() {
    final next = _chefData?['nextAvailable']?.toString() ??
        TasteKitchen.fromMap(widget.chefId, _chefData ?? const {}).nextOpenLabel();
    return next == null || next.isEmpty ? 'sp_pickup_arrange'.tr() : 'sp_pickup_time'.tr(args: [next]);
  }

  String _sheetPaymentText() {
    final p = TasteKitchen.fromMap(widget.chefId, _chefData ?? const {}).payments;
    final list = (p.isEmpty ? const ['cash'] : p).map((e) => 'bo_pay_$e'.tr()).join(', ');
    return 'sp_payment_line'.tr(args: [list]);
  }

  static bool _isCommercialType(Map<String, dynamic>? data) {
    final businessType = (data?['businessType'] ?? '').toString().toLowerCase();
    return const {
      'cultural_restaurant',
      'bakery',
      'farm',
      'beekeeper',
      'producer',
      'shop',
      'taste',
      'discover',
    }.contains(businessType);
  }

  Future<void> _showReportUserDialog(String targetName) async {
    final result = await showReportUserSheet(
      context,
      userId: widget.chefId,
      userName: targetName,
      source: 'seller_profile',
      onBlock: () async {
        try {
          await ModerationService.instance
              .blockUser(widget.chefId, targetUserName: targetName);
          return true;
        } catch (_) {
          return false;
        }
      },
    );
    if (!mounted || result == null || !result.reported) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          result.blocked
              ? 'report_flow.sent_and_blocked'.tr()
              : 'report_flow.sent'.tr(),
        ),
      ),
    );
  }
}

class _SellerReview {
  final String uid;
  String name;
  final double rating;
  final String comment;
  final DateTime? at;
  _SellerReview({required this.uid, required this.name, required this.rating, required this.comment, required this.at});
}
