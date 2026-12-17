// ─────────────────────────────────────────
// Screen: KitchenPage — one restaurant / bakery with its menu.
// Cover, logo, rating, open state, pickup / delivery chips, Ask (chat),
// menu tabs (Popular + sections) and a floating "View order" bar.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/dish_sheet.dart';
import 'package:odlua/layout/taste/taste_cart_screen.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:share_plus/share_plus.dart';

const kRestaurantSections = ['starters', 'mains', 'desserts', 'soft_drinks'];
const kBakerySections = ['bread', 'pastries', 'cakes_sweets', 'savoury'];

String sectionLabel(String key) => 'menu_sec_$key'.tr();

class KitchenPage extends StatefulWidget {
  final String kitchenId;
  const KitchenPage({super.key, required this.kitchenId});

  @override
  State<KitchenPage> createState() => _KitchenPageState();
}

class _KitchenPageState extends State<KitchenPage> {
  late final Stream<TasteKitchen?> _kitchen = TasteService.instance.watchKitchen(widget.kitchenId);
  late final Stream<List<TasteDish>> _menu = TasteService.instance.watchMenu(widget.kitchenId);
  late final Stream<bool> _fav = TasteService.instance.watchFavorite(widget.kitchenId);
  final _cart = TasteCart.instance;
  String _tab = 'popular';

  @override
  void initState() {
    super.initState();
    _cart.addListener(_onCart);
  }

  @override
  void dispose() {
    _cart.removeListener(_onCart);
    super.dispose();
  }

  void _onCart() {
    if (mounted) setState(() {});
  }

  double? _distance(TasteKitchen k) {
    final p = LocationService().currentPosition;
    return k.distanceFrom((p?['latitude'] as num?)?.toDouble(), (p?['longitude'] as num?)?.toDouble());
  }

  void _openChat(TasteKitchen k) {
    final me = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (me.isEmpty) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      return;
    }
    if (me == k.id) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatConversationScreen(
          chatId: ChatRepository().generateChatId(me, k.id),
          recipientId: k.id,
          recipientName: k.name,
          recipientImage: k.image,
        ),
      ),
    );
  }

  Future<void> _openDish(TasteKitchen k, TasteDish d) async {
    if (!d.orderable) {
      boSnack(context, 'ts_sold_out_today'.tr());
      return;
    }
    if (!k.isOpenNow) {
      boSnack(context, 'ts_kitchen_closed_order'.tr());
      return;
    }
    if (_cart.isFromOtherKitchen(k)) {
      final ok = await tsConfirm(
        context,
        title: 'ts_new_order_title'.tr(),
        message: 'ts_new_order_msg'.tr(args: [_cart.kitchen!.name, k.name]),
        confirm: 'ts_start_new_order'.tr(),
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    await showDishSheet(context, kitchen: k, dish: d);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TasteKitchen?>(
      stream: _kitchen,
      builder: (context, ks) {
        final k = ks.data;
        if (k == null) {
          return Scaffold(
            backgroundColor: BoColors.bg,
            body: Center(
              child: ks.connectionState == ConnectionState.waiting
                  ? const CircularProgressIndicator(color: BoColors.green)
                  : Text('ts_kitchen_not_found'.tr()),
            ),
          );
        }
        _cart.refreshKitchen(k);
        return StreamBuilder<List<TasteDish>>(
          stream: _menu,
          builder: (context, ms) {
            final dishes = ms.data ?? const <TasteDish>[];
            return Scaffold(
              backgroundColor: BoColors.card,
              body: Stack(
                children: [
                  CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(child: _hero(k)),
                      SliverToBoxAdapter(child: _info(k)),
                      SliverPersistentHeader(
                        pinned: true,
                        delegate: _TabsDelegate(child: _tabs(k, dishes)),
                      ),
                      ..._menuSlivers(k, dishes, ms.connectionState == ConnectionState.waiting && !ms.hasData),
                      const SliverToBoxAdapter(child: SizedBox(height: 110)),
                    ],
                  ),
                  if (!_cart.isEmpty && _cart.kitchen?.id == k.id)
                    PositionedDirectional(start: 16, end: 16, bottom: 16, child: SafeArea(child: _cartBar())),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Widget _hero(TasteKitchen k) {
    return SizedBox(
      height: 230,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(child: TsImage(url: k.cover.isNotEmpty ? k.cover : k.image)),
          Positioned(
            left: 0,
            right: 0,
            bottom: -1,
            child: Container(
              height: 30,
              decoration: const BoxDecoration(
                color: BoColors.card,
                borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Row(
                children: [
                  BoCircleButton(icon: Icons.arrow_back_rounded, onTap: () => Navigator.maybePop(context)),
                  const Spacer(),
                  StreamBuilder<bool>(
                    stream: _fav,
                    builder: (_, s) {
                      final fav = s.data == true;
                      return BoCircleButton(
                        icon: fav ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                        onTap: () => TasteService.instance.toggleFavorite(k.id, fav),
                      );
                    },
                  ),
                  const SizedBox(width: 10),
                  BoCircleButton(
                    icon: Icons.ios_share_rounded,
                    onTap: () => Share.share('${k.name} · Odlua\nhttps://odlua.com/?chef=${k.id}'),
                  ),
                ],
              ),
            ),
          ),
          PositionedDirectional(
            start: 16,
            bottom: -36,
            child: TsAvatar(image: k.image, initial: k.initial, size: 88),
          ),
        ],
      ),
    );
  }

  Widget _info(TasteKitchen k) {
    final d = _distance(k);
    final open = k.isOpenNow;
    final meta = <String>[
      if (k.cuisines.isNotEmpty) k.cuisines.first.tr(),
      if (d != null) kmLabel(d),
      if (k.rating > 0) '★ ${k.rating.toStringAsFixed(1)} (${k.reviewCount})',
    ].join(' · ');
    String openText;
    if (k.storeStatus == StoreStatus.paused) {
      openText = 'ts_paused_now'.tr();
    } else if (open) {
      openText = k.hasHours ? 'ts_open_until'.tr(args: [k.openTo]) : 'ts_open_now'.tr();
    } else {
      final n = k.nextOpenLabel();
      openText = n != null ? 'ts_opens_at'.tr(args: [n]) : 'ts_closed'.tr();
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 44, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(children: [
                    TextSpan(text: k.name),
                    if (k.verified) const TextSpan(text: ' ✓'),
                  ]),
                  style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: BoColors.text),
                ),
              ),
              TsOutlineButton(label: 'ts_info'.tr(), icon: Icons.info_outline_rounded, onTap: () => _showInfo(k)),
            ],
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(meta, style: const TextStyle(fontSize: 13.5, color: BoColors.muted)),
          ],
          const SizedBox(height: 4),
          Text('● $openText',
              style: TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w700, color: open ? TsColors.openGreen : BoColors.terracotta)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (k.offersPickup)
                TsOutlineButton(
                  label: 'ts_pickup_min'.tr(args: ['${k.currentPrepMinutes}']),
                  icon: Icons.shopping_bag_outlined,
                  bg: const Color(0xFFF8E9DE),
                  border: BoColors.tasteBorder,
                ),
              if (k.offersDelivery)
                TsOutlineButton(
                  label: 'ts_delivers_km'.tr(args: [
                    k.deliveryRadiusKm.toStringAsFixed(0),
                    eur(context, k.deliveryFee),
                  ]),
                  icon: Icons.delivery_dining_outlined,
                ),
              TsOutlineButton(label: 'ts_ask'.tr(), icon: Icons.chat_bubble_outline_rounded, onTap: () => _openChat(k)),
            ],
          ),
          const SizedBox(height: 6),
        ],
      ),
    );
  }

  List<String> _sectionsFor(TasteKitchen k, List<TasteDish> dishes) {
    final base = k.isBakery ? kBakerySections : kRestaurantSections;
    final present = dishes.map((d) => d.section).toSet();
    final ordered = [
      ...base.where(present.contains),
      ...present.where((s) => !base.contains(s)),
    ];
    return ordered;
  }

  List<TasteDish> _popular(List<TasteDish> dishes) {
    final flagged = dishes.where((d) => d.popular).toList();
    if (flagged.isNotEmpty) return flagged;
    return dishes.take(6).toList();
  }

  Widget _tabs(TasteKitchen k, List<TasteDish> dishes) {
    final tabs = ['popular', ..._sectionsFor(k, dishes)];
    if (!tabs.contains(_tab)) _tab = 'popular';
    return Container(
      color: BoColors.card,
      child: Column(
        children: [
          SizedBox(
            height: 50,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              children: tabs.map((t) {
                final sel = t == _tab;
                return InkWell(
                  onTap: () => setState(() => _tab = t),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(color: sel ? BoColors.terracotta : Colors.transparent, width: 3),
                      ),
                    ),
                    child: Text(
                      t == 'popular' ? 'ts_popular'.tr() : sectionLabel(t),
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: sel ? BoColors.text : BoColors.muted,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
          const Divider(height: 1, color: BoColors.border),
        ],
      ),
    );
  }

  List<Widget> _menuSlivers(TasteKitchen k, List<TasteDish> dishes, bool loading) {
    if (loading) {
      return const [
        SliverToBoxAdapter(
          child: Padding(
            padding: EdgeInsets.all(40),
            child: Center(child: CircularProgressIndicator(color: BoColors.green)),
          ),
        ),
      ];
    }
    final list = _tab == 'popular' ? _popular(dishes) : dishes.where((d) => d.section == _tab).toList();
    if (list.isEmpty) {
      return [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Text('ts_menu_empty'.tr(),
                textAlign: TextAlign.center, style: const TextStyle(color: BoColors.muted)),
          ),
        ),
      ];
    }
    return [
      SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16),
        sliver: SliverList.separated(
          itemCount: list.length,
          separatorBuilder: (_, __) => const Divider(height: 1, color: BoColors.border),
          itemBuilder: (_, i) => _DishRow(dish: list[i], onTap: () => _openDish(k, list[i])),
        ),
      ),
    ];
  }

  Widget _cartBar() {
    return Material(
      color: BoColors.green,
      borderRadius: BorderRadius.circular(18),
      elevation: 6,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TasteCartScreen())),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(color: BoColors.terracotta, borderRadius: BorderRadius.circular(8)),
                child: Text('${_cart.count}',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('ts_view_order'.tr(),
                    style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
              ),
              Text(eur(context, _cart.total),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: Colors.white)),
            ],
          ),
        ),
      ),
    );
  }

  void _showInfo(TasteKitchen k) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: BoColors.card,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        Widget row(String emoji, String title, String value) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 18)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
                        Text(value, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                      ],
                    ),
                  ),
                ],
              ),
            );
        final days = k.openDays.map((d) => 'bo_day_${d.toLowerCase()}'.tr()).join(', ');
        final pays = k.payments.map((p) => 'bo_pay_$p'.tr()).join(', ');
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(k.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 14),
                if (k.bio.isNotEmpty) ...[
                  Text(k.bio, style: const TextStyle(fontSize: 13.5, color: BoColors.muted, height: 1.4)),
                  const SizedBox(height: 16),
                ],
                if (k.addressLine.isNotEmpty) row('📍', 'ts_address'.tr(), k.addressLine),
                if (k.hasHours) row('🕒', 'ts_opening_hours'.tr(), '$days\n${k.openFrom}–${k.openTo}'),
                if (pays.isNotEmpty) row('💳', 'ts_payment'.tr(), pays),
                if (k.offersDelivery)
                  row('🛵', 'ts_delivery'.tr(),
                      'ts_delivery_info'.tr(args: [k.deliveryRadiusKm.toStringAsFixed(0), eur(context, k.deliveryFee), eur(context, k.minOrder)])),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _DishRow extends StatelessWidget {
  final TasteDish dish;
  final VoidCallback onTap;
  const _DishRow({required this.dish, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final soldOut = !dish.orderable;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(dish.name,
                      style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: soldOut ? BoColors.muted : BoColors.text)),
                  if (dish.description.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(dish.description,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, color: BoColors.muted, height: 1.35)),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    soldOut ? 'ts_sold_out_today'.tr() : eur(context, dish.price),
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: soldOut ? TsColors.red : BoColors.text),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            SizedBox(
              width: 100,
              height: 100,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: TsImage(url: dish.image, radius: BorderRadius.circular(16), grey: soldOut),
                  ),
                  if (!soldOut)
                    PositionedDirectional(
                      end: -4,
                      bottom: -4,
                      child: Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: BoColors.green,
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                        ),
                        child: const Icon(Icons.add_rounded, color: Colors.white, size: 20),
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
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  _TabsDelegate({required this.child});

  @override
  double get minExtent => 51;
  @override
  double get maxExtent => 51;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;

  @override
  bool shouldRebuild(covariant _TabsDelegate oldDelegate) => true;
}
