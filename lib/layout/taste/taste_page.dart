// ─────────────────────────────────────────
// Screen: TastePage — "Taste · Order meals & baked goods"
// Filters (All / Restaurants / Bakeries), cuisine circles,
// "Popular near you" carousel and "All kitchens" list.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/home/widgets/header/location_selection_modal.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/kitchen_page.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_order_status_screen.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/location/location_services.dart';

const kCuisineRegions = [
  'region_north_africa',
  'region_middle_east',
  'region_mediterranean',
  'region_asia',
  'region_europe',
  'region_africa',
  'region_latin_america',
];

String? cuisineAsset(String region) {
  const m = {
    'region_north_africa': 'north_africa',
    'region_middle_east': 'middle_east',
    'region_mediterranean': 'mediterranean',
    'region_asia': 'asia',
    'region_europe': 'europe',
    'region_africa': 'africa',
  };
  final n = m[region];
  return n == null ? null : 'assets/illustrations/cuisines/$n.jpg';
}

class TastePage extends StatefulWidget {
  const TastePage({super.key});

  @override
  State<TastePage> createState() => _TastePageState();
}

class _TastePageState extends State<TastePage> {
  final _loc = LocationService();
  late final Stream<List<TasteKitchen>> _stream = TasteService.instance.watchKitchens();
  String _type = 'all'; // all | cultural_restaurant | bakery
  String? _cuisine;
  final Map<String, ({double avg, int count})> _liveRatings = {};
  final Set<String> _loadedRatingIds = {};

  Future<void> _ensureRatings(List<TasteKitchen> kitchens) async {
    final missing = kitchens.map((k) => k.id).where((id) => !_loadedRatingIds.contains(id)).toList();
    if (missing.isEmpty) return;
    _loadedRatingIds.addAll(missing);
    final res = await TasteService.instance.loadLiveRatings(missing);
    if (!mounted) return;
    setState(() => _liveRatings.addAll(res));
  }

  ({double avg, int count}) _ratingOf(TasteKitchen k) =>
      _liveRatings[k.id] ?? (avg: 0.0, count: 0);

  @override
  void initState() {
    super.initState();
    _loc.addListener(_onLoc);
    _loc.init();
  }

  @override
  void dispose() {
    _loc.removeListener(_onLoc);
    super.dispose();
  }

  void _onLoc() {
    if (mounted) setState(() {});
  }

  double? get _userLat => (_loc.currentPosition?['latitude'] as num?)?.toDouble();
  double? get _userLng => (_loc.currentPosition?['longitude'] as num?)?.toDouble();

  List<TasteKitchen> _filter(List<TasteKitchen> all) {
    return all.where((k) {
      if (_type != 'all' && k.businessType != _type) return false;
      if (_cuisine != null && !k.cuisines.contains(_cuisine)) return false;
      return true;
    }).toList();
  }

  void _open(TasteKitchen k) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => KitchenPage(kitchenId: k.id)));
  }

  late final Stream<List<TasteOrder>> _myOrders = TasteService.instance.watchMyOrders();

  /// Banner(s) for the customer's running Taste orders.
  Widget _activeOrders() {
    return StreamBuilder<List<TasteOrder>>(
      stream: _myOrders,
      builder: (context, s) {
        final active = (s.data ?? const <TasteOrder>[]).where((o) => o.isActive && !o.isExpired).toList();
        if (active.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Column(
            children: [
              for (final o in active.take(3))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: BoCard(
                    color: BoColors.green,
                    borderColor: BoColors.green,
                    onTap: () => Navigator.push(
                        context, MaterialPageRoute(builder: (_) => TasteOrderStatusScreen(orderId: o.id))),
                    child: Row(children: [
                      const Text('🍲', style: TextStyle(fontSize: 22)),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(o.kitchenName,
                              style: const TextStyle(fontWeight: FontWeight.w800, color: Colors.white)),
                          Text(
                            switch (o.status) {
                              TasteOrderStatus.pending => 'ts_st_pill_waiting'.tr(),
                              TasteOrderStatus.accepted => 'ts_st_pill_accepted'.tr(),
                              TasteOrderStatus.preparing => o.readyAt != null
                                  ? 'ts_ready_at'.tr(args: [hhmm(o.readyAt)])
                                  : 'ts_st_pill_preparing'.tr(),
                              _ => o.isDelivery ? 'ts_st_ready_delivery'.tr() : 'ts_st_ready'.tr(),
                            },
                            style: const TextStyle(fontSize: 13, color: Colors.white70),
                          ),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: Colors.white),
                    ]),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: StreamBuilder<List<TasteKitchen>>(
        stream: _stream,
        builder: (context, snap) {
          final all = snap.data ?? const <TasteKitchen>[];
          WidgetsBinding.instance.addPostFrameCallback((_) => _ensureRatings(all));
          final list = _filter(all);
          final dist = {for (final k in list) k.id: k.distanceFrom(_userLat, _userLng)};
          int byDist(TasteKitchen a, TasteKitchen b) =>
              (dist[a.id] ?? 9999).compareTo(dist[b.id] ?? 9999);
          final sorted = [...list]..sort((a, b) {
              if (a.isOpenNow != b.isOpenNow) return a.isOpenNow ? -1 : 1;
              return byDist(a, b);
            });
          final popular = [...list]
            ..sort((a, b) {
              final r = _ratingOf(b).avg.compareTo(_ratingOf(a).avg);
              return r != 0 ? r : byDist(a, b);
            });
          final popularTop = popular.where((k) => (dist[k.id] ?? 0) <= 15).take(8).toList();

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(child: _header()),
              SliverToBoxAdapter(child: _filters()),
              SliverToBoxAdapter(child: _activeOrders()),
              SliverToBoxAdapter(child: _cuisines()),
              if (snap.connectionState == ConnectionState.waiting && !snap.hasData)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(child: CircularProgressIndicator(color: BoColors.green)),
                )
              else if (list.isEmpty)
                SliverFillRemaining(hasScrollBody: false, child: _empty())
              else ...[
                if (popularTop.isNotEmpty) ...[
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 22, 16, 12),
                      child: TsSectionTitle('ts_popular_near_you'.tr()),
                    ),
                  ),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 228,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        scrollDirection: Axis.horizontal,
                        itemCount: popularTop.length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (_, i) => _PopularCard(
                          kitchen: popularTop[i],
                          distance: dist[popularTop[i].id],
                          ratingInfo: _ratingOf(popularTop[i]),
                          onTap: () => _open(popularTop[i]),
                        ),
                      ),
                    ),
                  ),
                ],
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 26, 16, 12),
                    child: TsSectionTitle('ts_all_kitchens'.tr()),
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                  sliver: SliverList.separated(
                    itemCount: sorted.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (_, i) => _KitchenRow(
                      kitchen: sorted[i],
                      distance: dist[sorted[i].id],
                      ratingInfo: _ratingOf(sorted[i]),
                      onTap: () => _open(sorted[i]),
                    ),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }

  Widget _header() {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF6E6D6), BoColors.bg],
        ),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  BoCircleButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.maybePop(context)),
                  const Spacer(),
                  Flexible(
                    child: Material(
                      color: BoColors.card,
                      shape: const StadiumBorder(side: BorderSide(color: BoColors.border)),
                      child: InkWell(
                        customBorder: const StadiumBorder(),
                        onTap: () async {
                          await LocationSelectionModal.show(context);
                          if (mounted) setState(() {});
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('📍', style: TextStyle(fontSize: 14)),
                              const SizedBox(width: 6),
                              Flexible(
                                child: Text(_loc.displayLocation,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text)),
                              ),
                              const Icon(Icons.keyboard_arrow_down_rounded, size: 18, color: BoColors.text),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Container(
                    width: 14,
                    height: 14,
                    decoration: const BoxDecoration(color: BoColors.terracotta, shape: BoxShape.circle),
                  ),
                  const SizedBox(width: 12),
                  Text('tab_taste'.tr(),
                      style: const TextStyle(
                          fontSize: 34, fontWeight: FontWeight.w800, color: BoColors.text, letterSpacing: -0.6)),
                ],
              ),
              const SizedBox(height: 2),
              Text('ts_subtitle'.tr(),
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600, color: BoColors.text)),
              const SizedBox(height: 14),
            ],
          ),
        ),
      ),
    );
  }

  Widget _filters() {
    Widget chip(String id, String label) {
      final sel = _type == id;
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: GestureDetector(
          onTap: () => setState(() => _type = id),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
            decoration: BoxDecoration(
              color: sel ? BoColors.green : BoColors.card,
              borderRadius: BorderRadius.circular(22),
              border: Border.all(color: sel ? BoColors.green : BoColors.border),
            ),
            child: Text(label,
                style: TextStyle(
                    fontSize: 14, fontWeight: FontWeight.w700, color: sel ? Colors.white : BoColors.text)),
          ),
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(children: [
        chip('all', 'ts_all'.tr()),
        chip('cultural_restaurant', 'ts_restaurants'.tr()),
        chip('bakery', 'ts_bakeries'.tr()),
      ]),
    );
  }

  Widget _cuisines() {
    return SizedBox(
      height: 112,
      child: ListView.separated(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
        scrollDirection: Axis.horizontal,
        itemCount: kCuisineRegions.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) {
          final r = kCuisineRegions[i];
          final sel = _cuisine == r;
          final asset = cuisineAsset(r);
          return GestureDetector(
            onTap: () => setState(() => _cuisine = sel ? null : r),
            child: SizedBox(
              width: 72,
              child: Column(
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    width: 64,
                    height: 64,
                    padding: const EdgeInsets.all(3),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: sel ? BoColors.terracotta : const Color(0xFFEFCBB2),
                    ),
                    child: ClipOval(
                      child: asset != null
                          ? Image.asset(asset, fit: BoxFit.cover)
                          : Container(
                              color: BoColors.tasteTint,
                              alignment: Alignment.center,
                              child: const Text('🌮', style: TextStyle(fontSize: 26)),
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(r.tr(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                          color: BoColors.text)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _empty() {
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('🍽️', style: TextStyle(fontSize: 44)),
          const SizedBox(height: 12),
          Text('ts_no_kitchens'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
          const SizedBox(height: 6),
          Text('ts_no_kitchens_sub'.tr(),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
          if (_cuisine != null || _type != 'all') ...[
            const SizedBox(height: 14),
            TsOutlineButton(
              label: 'ts_clear_filters'.tr(),
              onTap: () => setState(() {
                _cuisine = null;
                _type = 'all';
              }),
            ),
          ],
        ],
      ),
    );
  }
}

String kitchenStatusLabel(TasteKitchen k) {
  if (k.storeStatus == StoreStatus.paused) return 'ts_paused_now'.tr();
  if (k.isOpenNow) return 'ts_open_min'.tr(args: ['${k.currentPrepMinutes}']);
  final next = k.nextOpenLabel();
  return next != null ? 'ts_opens_at'.tr(args: [next]) : 'ts_closed'.tr();
}

String kitchenMeta(TasteKitchen k, double? distance) {
  final parts = <String>[
    if (k.cuisines.isNotEmpty) k.cuisines.first.tr(),
    k.isBakery ? 'ts_bakery'.tr() : 'ts_restaurant'.tr(),
    if (distance != null) kmLabel(distance),
  ];
  return parts.join(' · ');
}

class _PopularCard extends StatelessWidget {
  final TasteKitchen kitchen;
  final double? distance;
  final ({double avg, int count}) ratingInfo;
  final VoidCallback onTap;
  const _PopularCard({
    required this.kitchen,
    required this.distance,
    required this.ratingInfo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = kitchen;
    return SizedBox(
      width: 280,
      child: Material(
        color: BoColors.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: BoColors.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(
                height: 140,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Positioned.fill(child: TsImage(url: k.cover.isNotEmpty ? k.cover : k.image)),
                    PositionedDirectional(
                      top: 10,
                      start: 10,
                      child: Row(
                        children: [
                          _whiteTag(kitchenStatusLabel(k)),
                        ],
                      ),
                    ),
                    PositionedDirectional(
                      start: 12,
                      bottom: -22,
                      child: TsAvatar(image: k.image, initial: k.initial, size: 46),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 28, 12, 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(k.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
                        ),
                        _ratingBadge(ratingInfo),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(kitchenMeta(k, distance),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _whiteTag(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
        child: Text(text, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: BoColors.text)),
      );
}

Widget _ratingBadge(({double avg, int count}) info) {
  if (info.count <= 0 || info.avg <= 0) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: BoColors.tasteTint,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Text(
        'ts_new_badge'.tr(),
        style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w800, color: BoColors.green),
      ),
    );
  }
  return Text('★ ${info.avg.toStringAsFixed(1)}',
      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text));
}

class _KitchenRow extends StatelessWidget {
  final TasteKitchen kitchen;
  final double? distance;
  final ({double avg, int count}) ratingInfo;
  final VoidCallback onTap;
  const _KitchenRow({
    required this.kitchen,
    required this.distance,
    required this.ratingInfo,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final k = kitchen;
    final open = k.isOpenNow;
    return BoCard(
      onTap: onTap,
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          TsImage(
            url: k.cover.isNotEmpty ? k.cover : k.image,
            width: 72,
            height: 72,
            radius: BorderRadius.circular(14),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(k.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 2),
                Text(kitchenMeta(k, distance),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                const SizedBox(height: 2),
                Text(kitchenStatusLabel(k),
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: open ? TsColors.openGreen : BoColors.terracotta)),
              ],
            ),
          ),
          _ratingBadge(ratingInfo),
        ],
      ),
    );
  }
}
