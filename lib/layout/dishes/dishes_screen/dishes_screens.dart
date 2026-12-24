// ─────────────────────────────────────────
// Screen: DishesScreen (Explore & Search)
// Description: Central culinary explore marketplace featuring:
//              - Official location selector pill in AppBar
//              - Search bar with compact bottom sheet filter
//              - 4 Category pillars: All, Share, Taste, Discover
//              - Dynamic secondary filter row (7 regions for Share, subcategories for Taste/Discover)
//              - Compact horizontal dish cards (Square thumbnail on side, 3 text lines)
// ─────────────────────────────────────────

import 'dart:async';
import 'package:odlua/utils/helpers/scroll_visibility.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/dishes/add_dishes/add_dishes_screen.dart';
import 'package:odlua/layout/dishes/dish_details_screen.dart';
import 'package:odlua/layout/dishes/dishes_screen/widgets/compact_dish_card.dart';
import 'package:odlua/layout/dishes/dishes_screen/widgets/compact_filter_sheet.dart';
import 'package:odlua/layout/home/widgets/header/location_selection_modal.dart';
import 'package:odlua/layout/home/widgets/stories/seller_stories_bar.dart';
import 'package:odlua/utils/components/odlua_empty_state.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'widgets/dish_search_bar.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';

class DishesScreen extends StatefulWidget {
  final String initialFilter;
  final String? lockedCategory;

  const DishesScreen({
    super.key,
    this.initialFilter = 'all',
    this.lockedCategory,
  });

  @override
  State<DishesScreen> createState() => _DishesScreenState();
}

class _DishesScreenState extends State<DishesScreen> {
  final LocationService _locationService = LocationService();
  final DishService _dishService = DishService();

  double _maxPrice = double.infinity;
  double _maxDistance = 50.0;
  bool _distanceFilterActive = false;
  List<String> _userAllergies = [];
  String _searchQuery = '';
  late String _selectedFilter; // 'all', 'share', 'taste', 'discover'
  String _selectedSubFilter = 'sub_all';
  bool _streamTimedOut = false;

  final List<Map<String, dynamic>> _pillarFilters = [
    {
      'id': 'all',
      'label': 'tab_all',
      'color': mainColor,
      'bg': creamColor,
      'icon': Icons.explore_rounded,
    },
    {
      'id': 'share',
      'label': 'hub_share',
      'color': const Color(0xFFF4B14C),
      'bg': const Color(0xFFFBEFD6),
      'icon': Icons.volunteer_activism_rounded,
    },
    {
      'id': 'taste',
      'label': 'tab_taste',
      'color': const Color(0xFFD9845B),
      'bg': const Color(0xFFF7E6D8),
      'icon': Icons.restaurant_rounded,
    },
    {
      'id': 'discover',
      'label': 'tab_discover',
      'color': const Color(0xFF6E9A5A),
      'bg': const Color(0xFFE7EDDD),
      'icon': Icons.storefront_rounded,
    },
  ];

  List<String> get _currentSubFilters {
    if (_selectedFilter == 'share') {
      return const [
        'sub_share_free',
        'sub_exchange',
      ];
    } else if (_selectedFilter == 'taste') {
      return const [
        'sub_all',
        'sub_restaurants',
        'sub_bakeries',
      ];
    } else if (_selectedFilter == 'discover') {
      return const [
        'sub_all',
        'sub_farms',
        'sub_beekeepers',
        'sub_producers',
        'sub_shops',
      ];
    }
    return const [];
  }

  @override
  void initState() {
    super.initState();
    _selectedFilter = widget.lockedCategory ??
        (widget.initialFilter == 'donate' ? 'share' : widget.initialFilter);
    _loadUserAllergies();
    _setupLocationService();
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted && !_streamTimedOut) {
        setState(() => _streamTimedOut = true);
      }
    });
  }

  void _setupLocationService() {
    try {
      _locationService.addListener(_onLocationChanged);
      _locationService.init(requestPermission: true);
    } catch (e) {
      DebugHelper.log('DishesScreen location service error: $e');
    }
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

  Future<void> _loadUserAllergies() async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 3),
              onTimeout: () => throw TimeoutException('User allergies load timeout'));
      if (doc.exists) {
        final data = doc.data();
        final allergies = data?['allergies'] as List<dynamic>? ?? [];
        if (mounted) {
          setState(() {
            _userAllergies = allergies.whereType<String>().toList();
          });
        }
      }
    } catch (e) {
      DebugHelper.log("DishesScreen load allergies error: $e");
    }
  }

  void _resetFilters() {
    setState(() {
      _searchQuery = '';
      _selectedFilter = 'all';
      _selectedSubFilter = 'sub_all';
      _maxPrice = double.infinity;
      _maxDistance = 50.0;
      _distanceFilterActive = false;
    });
  }

  bool get _hasActiveFilters {
    return _searchQuery.isNotEmpty ||
        _maxPrice.isFinite ||
        _distanceFilterActive;
  }

  // Explore tab shares the global nav visibility (also hides bottom nav);
  // pushed category pages use their own so the tab bar underneath is untouched.
  late final ValueNotifier<bool> _barsVisible =
      widget.lockedCategory == null ? navBarsVisible : ValueNotifier<bool>(true);
  late final bool Function(ScrollUpdateNotification) _onFeedScroll =
      navScrollHandler(_barsVisible);

  @override
  Widget build(BuildContext context) {
    final appBar = AppBar(
        primary: false,
        leading: widget.lockedCategory != null
            ? IconButton(
                icon: Icon(Icons.arrow_back_ios_new_rounded, color: textPrimary, size: 20),
                onPressed: () => Navigator.pop(context),
              )
            : null,
        title: widget.lockedCategory != null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.lockedCategory == 'share'
                        ? 'hub_share'.tr()
                        : (widget.lockedCategory == 'taste' ? 'tab_taste'.tr() : 'tab_discover'.tr()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                      color: textPrimary,
                      letterSpacing: -0.3,
                    ),
                  ),
                  Text(
                    widget.lockedCategory == 'share'
                        ? 'hub_share_desc'.tr()
                        : (widget.lockedCategory == 'taste' ? 'hub_taste_desc'.tr() : 'hub_discover_desc'.tr()),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: textSecondary,
                    ),
                  ),
                ],
              )
            : Text(
                'Explore'.tr(),
                style: TextStyle(
                  fontWeight: FontWeight.w900,
                  fontSize: 20,
                  color: textPrimary,
                  letterSpacing: -0.4,
                ),
              ),
        centerTitle: false,
        elevation: 0,
        backgroundColor: surfaceColor,
        foregroundColor: textPrimary,
        actions: [
          // Location indicator pill
          GestureDetector(
            onTap: () => LocationSelectionModal.show(context),
            child: Container(
              margin: const EdgeInsets.only(right: 16),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: creamColor,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(color: mainColor.withValues(alpha: 0.1)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.location_on, size: 13, color: mainColor),
                  const SizedBox(width: 4),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (MediaQuery.sizeOf(context).width * 0.34).clamp(96.0, 140.0),
                    ),
                    child: Text(
                      _locationService.displayLocation,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Icon(Icons.keyboard_arrow_down, size: 15, color: textSecondary),
                ],
              ),
            ),
          ),
        ],
      );
    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        bottom: false,
        child: RefreshIndicator(
        onRefresh: () async {
          _locationService.refreshLocation();
          await Future.delayed(const Duration(milliseconds: 500));
        },
        color: mainColor,
        child: Column(
          children: [
            // YouTube-style: everything above the feed hides on scroll down.
            HideOnScroll(
              notifier: _barsVisible,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
            appBar,
            // ── 1. SEARCH & COMPACT FILTER BAR ──
            _buildSearchSection(),

            // ── 2. CORE CATEGORY TABS (All, Share, Taste, Discover) ──
            if (widget.lockedCategory == null)
              _buildCategoryTabs(),

            // ── 3. DYNAMIC SUB-FILTERS STRIP ──
            _buildDynamicSubFiltersStrip(),

            // ── Share Page Banner (PDF Page 2: "Cooked too much?") ──
            if (widget.lockedCategory == 'share' && _searchQuery.isEmpty)
              _buildShareCategoryBanner(),

            // ── Kitchens near you (Page 3 #4) — hide on locked category pages ──
            if (widget.lockedCategory == null)
              _buildKitchensNearYouRow(),

            // ── 4. ACTIVE FILTERS PILL ──
            if (_hasActiveFilters) _buildActiveFiltersIndicator(),
                ],
              ),
            ),

            // ── 5. MAIN CONTENT (Compact Horizontal Cards Stream) ──
            Expanded(
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: _onFeedScroll,
                child: _buildDishesStream(),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // SEARCH & COMPACT FILTER TRIGGER
  // ─────────────────────────────────────────
  Widget _buildSearchSection() {
    return Container(
      color: surfaceColor,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: DishesScreenSearchBar(
              hintText: widget.lockedCategory == 'share' ? 'search_in_share'.tr() : null,
              onChanged: (value) => setState(() => _searchQuery = value.toLowerCase()),
              onSubmitted: (value) => setState(() => _searchQuery = value.toLowerCase()),
            ),
          ),
          const SizedBox(width: 10),
          Container(
            decoration: BoxDecoration(
              color: _hasActiveFilters ? shareTint : creamColor,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _hasActiveFilters ? accentColor : mainColor.withValues(alpha: 0.12),
              ),
              boxShadow: [
                BoxShadow(
                  color: mainColor.withValues(alpha: 0.06),
                  blurRadius: 4,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: IconButton(
              icon: Icon(
                Icons.tune_rounded,
                color: _hasActiveFilters ? mainColor : textSecondary,
                size: 20,
              ),
              onPressed: () async {
                final result = await CompactFilterSheet.show(
                  context,
                  currentDistance: _maxDistance,
                  currentCategory: _selectedFilter,
                  lockedCategory: widget.lockedCategory,
                  isDistanceFilterActive: _distanceFilterActive,
                );
                if (result != null && mounted) {
                  setState(() {
                    _maxDistance = (result['distance'] as num?)?.toDouble() ?? 50.0;
                    _distanceFilterActive = result['distanceApplied'] == true;
                    _selectedFilter = result['category'] ?? _selectedFilter;
                  });
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // CORE CATEGORY TABS (All, Share, Taste, Discover)
  // ─────────────────────────────────────────
  Widget _buildCategoryTabs() {
    return Container(
      height: 48,
      color: surfaceColor,
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _pillarFilters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final item = _pillarFilters[index];
          final String id = item['id'];
          final String labelKey = item['label'];
          final Color dotColor = item['color'];
          final Color bgColor = item['bg'];
          final IconData iconData = item['icon'] ?? Icons.circle;
          final bool isSelected = _selectedFilter == id;

          return GestureDetector(
            onTap: () {
              setState(() {
                _selectedFilter = id;
                _selectedSubFilter = 'sub_all';
              });
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: isSelected ? mainColor : bgColor,
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: isSelected ? mainColor : dotColor.withValues(alpha: 0.3),
                  width: 1.2,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: mainColor.withValues(alpha: 0.2),
                          blurRadius: 6,
                          offset: const Offset(0, 2),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    iconData,
                    size: 14,
                    color: isSelected ? creamColor : dotColor,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    labelKey.tr(),
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                      color: isSelected ? creamColor : textPrimary,
                    ),
                  ),
                  if (id == 'taste' || id == 'discover') ...[
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? creamColor.withValues(alpha: 0.25)
                            : dotColor.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        'soon'.tr(),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w800,
                          color: isSelected ? creamColor : dotColor,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────
  // DYNAMIC SUB-FILTERS STRIP (Under Share: Share & Exchange only)
  // ─────────────────────────────────────────
  Widget _buildDynamicSubFiltersStrip() {
    if (_selectedFilter == 'all') {
      return const SizedBox.shrink();
    }
    final subFilters = _currentSubFilters;
    if (subFilters.isEmpty) return const SizedBox.shrink();

    // Dedicated 3-pill layout for Share (Feedback Item 2: All · Share · Exchange)
    if (_selectedFilter == 'share') {
      return Container(
        height: 44,
        color: surfaceColor,
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            children: [
              // 1. All pill (Default: shows Share & Exchange together)
              _buildShareSubPill(
                label: 'tab_all'.tr(),
                isSelected: _selectedSubFilter == 'sub_all',
                onTap: () {
                  setState(() => _selectedSubFilter = 'sub_all');
                },
              ),
              const SizedBox(width: 8),

              // 2. Share pill (shows only Share dishes)
              _buildShareSubPill(
                label: 'category_donate'.tr(),
                isSelected: _selectedSubFilter == 'sub_share_free',
                onTap: () {
                  setState(() => _selectedSubFilter = 'sub_share_free');
                },
              ),
              const SizedBox(width: 8),

              // 3. Exchange pill (shows only Exchange dishes)
              _buildShareSubPill(
                label: 'exchange'.tr(),
                isSelected: _selectedSubFilter == 'sub_exchange',
                onTap: () {
                  setState(() => _selectedSubFilter = 'sub_exchange');
                },
              ),
            ],
          ),
        ),
      );
    }

    return Container(
      height: 40,
      color: surfaceColor,
      padding: const EdgeInsets.only(bottom: 6),
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: subFilters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          final filterKey = subFilters[index];
          final bool isSelected = _selectedSubFilter == filterKey;
          final label = filterKey == 'sub_all' ? 'all_items'.tr() : filterKey.tr();

          return GestureDetector(
            onTap: () => setState(() => _selectedSubFilter = filterKey),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 150),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
              decoration: BoxDecoration(
                color: isSelected ? mainColor : creamColor.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(99),
                border: Border.all(
                  color: isSelected ? mainColor : mainColor.withValues(alpha: 0.1),
                ),
              ),
              child: Center(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                    color: isSelected ? creamColor : textSecondary,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildShareSubPill({
    required String label,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFFBEFD6) : surfaceColor,
          borderRadius: BorderRadius.circular(99),
          border: Border.all(
            color: isSelected ? const Color(0xFFF4B14C) : Colors.grey.shade300,
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: const Color(0xFFF4B14C).withValues(alpha: 0.2),
                    blurRadius: 6,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isSelected) ...[
              const Icon(
                Icons.check_rounded,
                size: 14,
                color: Color(0xFF173B2F),
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                color: isSelected ? const Color(0xFF173B2F) : textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // ACTIVE FILTERS PILL
  // ─────────────────────────────────────────
  Widget _buildActiveFiltersIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      decoration: BoxDecoration(
        color: shareTint,
        border: Border(
          bottom: BorderSide(color: accentColor.withValues(alpha: 0.3)),
        ),
      ),
      child: Row(
        children: [
          Icon(Icons.filter_alt_rounded, size: 15, color: mainColor),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              'filters_active'.tr(),
              style: TextStyle(
                color: textPrimary,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          GestureDetector(
            onTap: _resetFilters,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: accentColor,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                'clear_all'.tr(),
                style: TextStyle(
                  color: mainColor,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // SHARE CATEGORY BANNER (PDF Page 2: "Cooked too much?")
  // ─────────────────────────────────────────
  Widget _buildShareCategoryBanner() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFBEFD6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF6D99E), width: 1.2),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'share_banner_title'.tr(),
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                    letterSpacing: -0.2,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'share_banner_subtitle'.tr(),
                  style: TextStyle(
                    fontSize: 11.5,
                    color: textSecondary,
                    height: 1.3,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          GestureDetector(
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const AddDishesScreen()),
            ),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: mainColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'share_a_meal'.tr(),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: creamColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────
  // STORIES IN EXPLORE – horizontal avatar strip (shares live/video stories)
  // ─────────────────────────────────────────
  Widget _buildKitchensNearYouRow() {
    // Only show for 'all' or 'share' filter, and only when not searching
    if (_searchQuery.isNotEmpty) return const SizedBox.shrink();

    // Same bar as home: one combined odlua tutorials bubble first, then
    // seller stories.
    return Container(
      color: surfaceColor,
      padding: const EdgeInsets.only(top: 12),
      child: const SellerStoriesBar(),
    );
  }

  // ─────────────────────────────────────────
  // DISHES STREAM BUILDER
  // ─────────────────────────────────────────
  Widget _buildDishesStream() {
    return StreamBuilder<List<Dish>>(
      stream: _dishService.getAllDishes(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !_streamTimedOut) {
          return _buildLoadingState();
        }

        List<Dish> firestoreDishes = snapshot.data ?? [];
        List<Dish> dishesWithDistance = _calculateDishDistances(firestoreDishes);

        bool matchesCommonFilters(Dish dish) {
          if (!dish.matchesCountry(_locationService.countryCode)) return false;
          if (dish.isManuallyPaused) return false;
          if (!_isDishSafeForUser(dish)) return false;
          if (!_matchesCategory(dish)) return false;
          if (!_matchesSubFilter(dish)) return false;

          if (_searchQuery.isNotEmpty) {
            final query = _searchQuery.toLowerCase();
            final nameMatch = dish.name.toLowerCase().contains(query);
            final descMatch = dish.description.toLowerCase().contains(query);
            final chefMatch = dish.chefName.toLowerCase().contains(query);
            final cuisineMatch = dish.cuisine.toLowerCase().contains(query);
            if (!nameMatch && !descMatch && !chefMatch && !cuisineMatch) {
              return false;
            }
          }

          if (dish.price > _maxPrice) return false;

          // Only apply distance cutoff when the user explicitly sets a distance filter;
          // by default all meals are shown to every user regardless of location.
          if (_distanceFilterActive &&
              dish.hasDistance &&
              dish.distance >= 0 &&
              dish.distance > _maxDistance) {
            return false;
          }

          return true;
        }

        // Active meals stay visible for 3 days (72h) while portions remain.
        final List<Dish> activeDishes = dishesWithDistance.where((dish) {
          if (!matchesCommonFilters(dish)) return false;
          if (dish.isExpired) return false;
          if (!dish.isAvailable) return false; // Item 22: Paused plates must not show
          if (dish.isShareMeal &&
              (dish.availableStock <= 0 || dish.stock <= 0)) {
            return false;
          }
          return true;
        }).toList()
          ..sort(_compareLatestFirst);

        // Old or claimed share meals (0 portions or past 3-day timeline) shown below active ones, labeled "Shared already".
        final bool includeOldShare =
            _selectedFilter == 'share' || _selectedFilter == 'all';
        final List<Dish> oldSharedDishes = includeOldShare
            ? (dishesWithDistance.where((dish) {
                if (!matchesCommonFilters(dish)) return false;
                return dish.isAlreadyShared;
              }).toList()
                ..sort(_compareLatestFirst))
            : const <Dish>[];

        if (activeDishes.isEmpty) {
          return _buildEmptyState(dishesWithDistance);
        }

        final List<Dish> displayDishes = [
          ...activeDishes,
          ...oldSharedDishes.take(10),
        ];

        return _buildDishesList(displayDishes);
      },
    );
  }

  int _compareLatestFirst(Dish a, Dish b) {
    final timeCmp = b.createdAt.compareTo(a.createdAt);
    if (timeCmp != 0) return timeCmp;
    if (a.hasDistance && b.hasDistance && a.distance >= 0 && b.distance >= 0) {
      return a.distance.compareTo(b.distance);
    }
    return 0;
  }

  bool _matchesCategory(Dish dish) {
    if (_selectedFilter == 'all') return true;

    final cat = dish.category.toLowerCase();
    final avail = dish.availabilityType.toLowerCase();
    final bType = dish.businessType.toLowerCase();

    if (_selectedFilter == 'share') {
      // Item 19: Taste and Discover dishes must never appear in Share, and Share never has price
      final isTasteDish = bType == 'cultural_restaurant' || bType == 'bakery' || cat == 'taste';
      final isDiscoverDish = bType == 'artisanal' || bType == 'farm' || bType == 'producer' || bType == 'shop' || bType == 'beekeeper' || cat == 'discover';
      if (isTasteDish || isDiscoverDish) return false;
      if (dish.price > 0) return false;
      return cat == 'share' || avail == 'donate' || avail == 'exchange' || dish.isSharing || cat == 'other' || cat == 'dish' || cat.isEmpty;
    } else if (_selectedFilter == 'taste') {
      return cat == 'taste' || bType == 'cultural_restaurant' || bType == 'bakery';
    } else if (_selectedFilter == 'discover') {
      return cat == 'discover' || bType == 'artisanal' || bType == 'farm' || bType == 'producer' || bType == 'shop';
    }
    return true;
  }

  bool _matchesSubFilter(Dish dish) {
    if (_selectedSubFilter == 'sub_all') return true;

    if (_selectedSubFilter == 'sub_share_free') {
      // Show ONLY free-share (non-exchange) dishes.
      // A dish is "Share" when it is NOT an exchange:
      //   – availabilityType is 'donate' or 'sharing' (or anything that is not 'exchange')
      //   – AND it passes the same share-category check (price == 0, isSharing, etc.)
      // Using the negative guard on 'exchange' is the most reliable approach because
      // old documents may have isSharing=true without availabilityType='donate'.
      final avail = dish.availabilityType.toLowerCase();
      if (avail == 'exchange') return false; // explicitly Exchange → hide in Share pill
      // Must still be a genuine share meal (not a priced taste/discover item)
      return avail == 'donate' ||
          avail == 'sharing' ||
          avail == 'share' ||
          dish.isSharing ||
          (dish.price == 0 && dish.category.toLowerCase() == 'share');
    }
    if (_selectedSubFilter == 'sub_exchange') {
      // Show ONLY exchange dishes (availabilityType == 'exchange').
      return dish.availabilityType.toLowerCase() == 'exchange';
    }
    if (_selectedSubFilter.startsWith('region_')) {
      return _matchesDishRegion(dish, _selectedSubFilter);
    }
    if (_selectedSubFilter == 'sub_restaurants') {
      return dish.businessType == 'cultural_restaurant' || dish.category == 'restaurant';
    }
    if (_selectedSubFilter == 'sub_bakeries') {
      return dish.businessType == 'bakery' || dish.category == 'bakery';
    }
    if (_selectedSubFilter == 'sub_farms') {
      return dish.businessType == 'farm';
    }
    if (_selectedSubFilter == 'sub_beekeepers') {
      return dish.businessType == 'beekeeper';
    }
    if (_selectedSubFilter == 'sub_producers') {
      return dish.businessType == 'producer' || dish.businessType == 'artisanal';
    }
    if (_selectedSubFilter == 'sub_shops') {
      return dish.businessType == 'shop' || dish.businessType == 'specialty_shop';
    }
    return true;
  }

  bool _matchesDishRegion(Dish dish, String regionKey) {
    final cuisine = dish.cuisine.toLowerCase();
    final tags = dish.tags.map((t) => t.toLowerCase()).toList();

    if (cuisine == regionKey.toLowerCase() || tags.contains(regionKey.toLowerCase())) {
      return true;
    }

    const regionMap = {
      'region_north_africa': ['algerian', 'moroccan', 'tunisian', 'egyptian', 'libyan', 'north africa', 'north_africa'],
      'region_middle_east': ['lebanese', 'syrian', 'palestinian', 'jordanian', 'iraqi', 'yemeni', 'saudi', 'emirati', 'middle east', 'middle_east'],
      'region_mediterranean': ['italian', 'greek', 'spanish', 'turkish', 'cypriot', 'mediterranean'],
      'region_asia': ['indian', 'pakistani', 'bengali', 'chinese', 'japanese', 'thai', 'vietnamese', 'indonesian', 'asia'],
      'region_africa': ['senegalese', 'nigerian', 'ethiopian', 'ghanaian', 'sudanese', 'african', 'africa'],
      'region_latin_america': ['mexican', 'colombian', 'brazilian', 'peruvian', 'latin america', 'latin_america'],
      'region_europe': ['german', 'french', 'polish', 'british', 'european', 'europe'],
    };

    final aliases = regionMap[regionKey] ?? [];
    return aliases.any((alias) => cuisine.contains(alias) || tags.any((t) => t.contains(alias)));
  }

  bool _isDishSafeForUser(Dish dish) {
    if (_userAllergies.isEmpty) return true;
    final dishAllergies = dish.allergies ?? {};
    for (String allergy in _userAllergies) {
      if (dishAllergies.containsKey(allergy) && dishAllergies[allergy] == true) {
        return false;
      }
    }
    return true;
  }

  List<Dish> _calculateDishDistances(List<Dish> dishes) {
    if (!_locationService.hasLocation) return dishes;

    return dishes.map((dish) {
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
  }

  Widget _buildDishesList(List<Dish> dishes) {
    // PDF Page 2: Show "Near you · X meals shared today" header when in locked Share category
    final showNearYouHeader = widget.lockedCategory == 'share';
    final activeCount = dishes.where((d) => !d.isAlreadyShared).length;
    return ListView.separated(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: showNearYouHeader ? 0 : 12,
        bottom: MediaQuery.viewPaddingOf(context).bottom + 16,
      ),
      physics: const BouncingScrollPhysics(),
      itemCount: dishes.length + (showNearYouHeader ? 1 : 0),
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        if (showNearYouHeader && index == 0) {
          return Padding(
            padding: const EdgeInsets.only(top: 10, bottom: 4),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  'near_you'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: textPrimary,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFBEFD6),
                      borderRadius: BorderRadius.circular(99),
                      border:
                          Border.all(color: const Color(0xFFF4B14C), width: 1),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$activeCount ${'meals_shared_motivational'.tr()}',
                        maxLines: 1,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        final dishIndex = showNearYouHeader ? index - 1 : index;
        return CompactDishCard(
          dish: dishes[dishIndex],
          onTap: () => _navigateToDishDetails(dishes[dishIndex]),
        );
      },
    );
  }

  Widget _buildLoadingState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(40),
        child: CircularProgressIndicator(color: mainColor),
      ),
    );
  }

  Widget _buildEmptyState(List<Dish> allDishes) {
    if (_selectedFilter == 'share') {
      // Show recent old/claimed share meals in this country sorted newest first, labeled "Shared already"
      final recentlyShared = (allDishes.where((dish) {
        if (!dish.matchesCountry(_locationService.countryCode)) return false;
        if (dish.isManuallyPaused) return false;
        if (!_isDishSafeForUser(dish)) return false;
        if (!_matchesSubFilter(dish)) return false;
        return dish.isShareMeal && dish.isAlreadyShared;
      }).toList()
        ..sort(_compareLatestFirst))
          .take(6)
          .toList();

      return SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Column(
          children: [
            OdluaEmptyState.noMealsNearby(
              actionLabel: 'share_a_meal'.tr(),
              actionIcon: Icons.volunteer_activism_rounded,
              onAction: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const AddDishesScreen()),
                );
              },
            ),
            if (recentlyShared.isNotEmpty) ...[
              const SizedBox(height: 20),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'recently_shared'.tr(),
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              ...recentlyShared.map((d) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: CompactDishCard(
                      dish: d,
                      onTap: () => _navigateToDishDetails(d),
                    ),
                  )),
            ],
          ],
        ),
      );
    }

    if (_selectedFilter == 'taste' || _selectedFilter == 'discover') {
      final isTaste = _selectedFilter == 'taste';
      return Center(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: OdluaEmptyState.comingSoonInYourArea(
            badgeLabel: 'coming_soon_badge'.tr(),
            title: isTaste ? 'tab_taste'.tr() : 'tab_discover'.tr(),
            description: isTaste
                ? 'taste_coming_soon_desc'.tr()
                : 'discover_coming_soon_desc'.tr(),
            actionLabel: 'explore_share'.tr(),
            actionIcon: Icons.volunteer_activism_rounded,
            onAction: () {
              setState(() {
                _selectedFilter = 'share';
                _selectedSubFilter = 'sub_all';
              });
            },
            secondaryActionPrompt: isTaste
                ? 'taste_provider_link'.tr()
                : 'discover_provider_link'.tr(),
            secondaryActionLabel: 'join_seller_waitlist'.tr(),
            secondaryActionIcon: Icons.storefront_outlined,
            onSecondaryAction: () => LegalLinksHelper.openInAppUrl(
              LegalLinksHelper.waitlistUrl,
              context: context,
            ),
          ),
        ),
      );
    }

    return Center(
      child: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        child: OdluaEmptyState.noMealsNearby(
          onAction: _resetFilters,
          actionLabel: 'reset_filters'.tr(),
        ),
      ),
    );
  }

  void _navigateToDishDetails(Dish dish) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => DishDetailsScreen(dish: dish)),
    );
  }
}
