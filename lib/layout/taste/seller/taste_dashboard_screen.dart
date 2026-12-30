// ─────────────────────────────────────────
// Screen: Taste seller dashboard. Header with live store status,
// tabs Orders / Menu / Offers & promotion. Opens the new-order alert
// automatically when a new order arrives while the dashboard is visible.
// ─────────────────────────────────────────

import 'dart:async';
import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';

import 'package:easy_localization/easy_localization.dart';
import 'package:file_picker/file_picker.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/dishes/add_dishes/add_dishes_screen.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/seller/business_onboarding/business_profile_edit_screen.dart';
import 'package:odlua/layout/follow/follow_list_screen.dart';
import 'package:odlua/layout/taste/dish_sheet.dart' show shareTasteDish;
import 'package:odlua/layout/taste/seller/menu_editor_screen.dart';
import 'package:odlua/layout/taste/seller/my_qr_screen.dart';
import 'package:odlua/layout/taste/seller/new_order_alert_screen.dart';
import 'package:odlua/layout/taste/seller/seller_order_details_screen.dart';
import 'package:odlua/layout/taste/seller/seller_shares_screen.dart';
import 'package:odlua/layout/taste/seller/seller_stats_screen.dart';
import 'package:odlua/layout/taste/seller/taste_add_dish_screen.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/helpers/qr_link_service.dart';
import 'package:odlua/utils/notifications/notificaions_services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

class TasteDashboardScreen extends StatefulWidget {
  const TasteDashboardScreen({super.key});

  @override
  State<TasteDashboardScreen> createState() => _TasteDashboardScreenState();
}

class _TasteDashboardScreenState extends State<TasteDashboardScreen> {
  final String _uid = FirebaseAuth.instance.currentUser?.uid ?? '';
  late final Stream<TasteKitchen?> _kitchen = TasteService.instance.watchKitchen(_uid);
  late final Stream<List<TasteOrder>> _orders = TasteService.instance.watchKitchenOrders(_uid);
  late final Stream<List<TasteDish>> _menu = TasteService.instance.watchMenu(_uid);
  StreamSubscription<List<TasteOrder>>? _alertSub;
  final _seen = <String>{};
  bool _firstSnapshot = true;
  bool _alertOpen = false;
  int _tab = 0;
  bool _showDone = false;
  TasteKitchen? _k;

  @override
  void initState() {
    super.initState();
    _alertSub = TasteService.instance.watchKitchenOrders(_uid).listen(_onOrders);
  }

  @override
  void dispose() {
    _alertSub?.cancel();
    super.dispose();
  }

  void _onOrders(List<TasteOrder> list) {
    final fresh = list.where((o) => o.status == TasteOrderStatus.pending && !o.isExpired && !_seen.contains(o.id));
    final newOnes = fresh.toList();
    _seen.addAll(list.map((o) => o.id));
    if (_firstSnapshot) {
      _firstSnapshot = false;
      // Orders still waiting when the dashboard opens: show the most recent one.
      if (newOnes.isEmpty) return;
    }
    if (newOnes.isEmpty || _alertOpen || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    _alertOpen = true;
    NotificationService.instance.playOrderAlert(
      newOnes.first.id,
      title: 'ts_new_order'.tr(),
      body: '${newOnes.first.customerName} · ${eur(context, newOnes.first.total)}',
    );
    Navigator.push(
      context,
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => NewOrderAlertScreen(order: newOnes.first, defaultMinutes: _k?.prepMinutes ?? 20),
      ),
    ).whenComplete(() => _alertOpen = false);
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TasteKitchen?>(
      stream: _kitchen,
      builder: (context, ks) {
        final k = ks.data;
        _k = k;
        if (k == null) {
          return const Scaffold(
            backgroundColor: BoColors.bg,
            body: Center(child: CircularProgressIndicator(color: BoColors.green)),
          );
        }
        return StreamBuilder<List<TasteOrder>>(
          stream: _orders,
          builder: (context, os) {
            final orders = os.data ?? const <TasteOrder>[];
            final active = orders.where((o) => o.isActive && !o.isExpired).toList();
            final today = todayKey();
            final doneToday = orders
                .where((o) => !o.isActive || o.isExpired)
                .where((o) => o.createdAt != null && todayKey(o.createdAt) == today)
                .toList();
            return Scaffold(
              backgroundColor: BoColors.bg,
              body: SafeArea(
                bottom: false,
                child: Column(
                  children: [
                    _header(k),
                    _tabs(active.length, k),
                    Expanded(
                      child: switch (_tab) {
                        0 => _ordersTab(k, active, doneToday),
                        1 => _MenuTab(kitchen: k, menu: _menu),
                        _ => _OffersTab(kitchen: k),
                      },
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _header(TasteKitchen k) {
    final (String label, Color dot) = switch (k.storeStatus) {
      StoreStatus.busy => ('ts_status_busy'.tr(), TsColors.amber),
      StoreStatus.paused => ('ts_status_paused'.tr(), TsColors.red),
      _ => k.isOpenNow ? ('ts_status_open'.tr(), TsColors.openGreen) : ('ts_closed'.tr(), BoColors.muted),
    };
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Dashboard'.tr(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, color: BoColors.text)),
                    Text(k.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13.5, color: BoColors.muted)),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: BoColors.card,
                shape: const StadiumBorder(side: BorderSide(color: BoColors.border)),
                child: InkWell(
                  customBorder: const StadiumBorder(),
                  onTap: () => showStoreStatusSheet(context, k),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.circle, size: 10, color: dot),
                      const SizedBox(width: 6),
                      Text(label, style: const TextStyle(fontWeight: FontWeight.w800, color: BoColors.text)),
                      const Icon(Icons.keyboard_arrow_down_rounded, color: BoColors.text),
                    ]),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              TsOutlineButton(
                label: 'st_title'.tr(),
                icon: Icons.bar_chart_rounded,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => SellerStatsScreen(kitchen: k)),
                ),
              ),
              const SizedBox(width: 8),
              TsOutlineButton(
                label: 'st_followers'.tr(),
                icon: Icons.people_outline_rounded,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const FollowListScreen(mode: FollowListMode.followers)),
                ),
              ),
              const SizedBox(width: 8),
              TsOutlineButton(
                label: 'edit'.tr(),
                icon: Icons.edit_outlined,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(builder: (_) => const BusinessProfileEditScreen()),
                ),
              ),
            ]),
          ),
        ],
      ),
    );
  }

  Widget _tabs(int activeCount, TasteKitchen k) {
    final labels = [
      activeCount > 0 ? '${'ts_tab_orders'.tr()} ($activeCount)' : 'ts_tab_orders'.tr(),
      k.menuTitle,
      'ts_tab_offers'.tr(),
    ];
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: BoColors.border))),
      child: Row(
        children: [
          for (var i = 0; i < labels.length; i++)
            Expanded(
              child: InkWell(
                onTap: () => setState(() => _tab = i),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: _tab == i ? BoColors.terracotta : Colors.transparent, width: 3),
                    ),
                  ),
                  child: Text(labels[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                          color: _tab == i ? BoColors.text : BoColors.muted)),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _ordersTab(TasteKitchen k, List<TasteOrder> active, List<TasteOrder> done) {
    final list = _showDone ? done : active;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      children: [
        Row(children: [
          BoChip(
            label: '${'ts_active'.tr()} (${active.length})',
            selected: !_showDone,
            onTap: () => setState(() => _showDone = false),
          ),
          const SizedBox(width: 8),
          BoChip(
            label: '${'ts_done_today'.tr()} (${done.length})',
            selected: _showDone,
            onTap: () => setState(() => _showDone = true),
          ),
        ]),
        const SizedBox(height: 14),
        if (list.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 50),
            child: Column(children: [
              const Text('🍽️', style: TextStyle(fontSize: 40)),
              const SizedBox(height: 8),
              Text(_showDone ? 'ts_no_done'.tr() : 'ts_no_active'.tr(),
                  textAlign: TextAlign.center, style: const TextStyle(color: BoColors.muted)),
            ]),
          ),
        for (final o in list) ...[
          _OrderCard(order: o, kitchen: k),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _OrderCard extends StatelessWidget {
  final TasteOrder order;
  final TasteKitchen kitchen;
  const _OrderCard({required this.order, required this.kitchen});

  @override
  Widget build(BuildContext context) {
    final o = order;
    final pill = tasteStatusPill(o);
    final isNew = o.status == TasteOrderStatus.pending && !o.isExpired;
    String line2;
    if (isNew) {
      if (o.isDiscover || kitchen.isDiscover) {
        line2 = 'ts_waiting_confirm'.tr();
      } else {
        final left = o.acceptDeadline?.difference(DateTime.now()).inMinutes ?? kAcceptWindowMinutes;
        line2 = 'ts_accept_within'.tr(args: ['${left.clamp(0, kAcceptWindowMinutes)}']);
      }
    } else if (o.status == TasteOrderStatus.accepted || o.status == TasteOrderStatus.preparing) {
      line2 = o.readyAt != null
          ? 'ts_ready_at'.tr(args: [hhmm(o.readyAt)])
          : (o.status == TasteOrderStatus.accepted ? 'ts_st_pill_accepted'.tr() : 'ts_st_pill_preparing'.tr());
    } else if (o.status == TasteOrderStatus.ready) {
      line2 = 'ts_waiting_customer_confirm'.tr();
    } else {
      line2 = hhmm(o.completedAt ?? o.cancelledAt ?? o.createdAt);
    }
    void open() => Navigator.push(
          context,
          MaterialPageRoute(
              builder: (_) => SellerOrderDetailsScreen(orderId: o.id, defaultMinutes: kitchen.prepMinutes)),
        );

    Widget? action;
    if (isNew) {
      action = TsSmallButton(
        label: 'ts_open'.tr(),
        color: TsColors.amber,
        fg: BoColors.green,
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
              fullscreenDialog: true,
              builder: (_) => NewOrderAlertScreen(
                    order: o,
                    defaultMinutes: kitchen.prepMinutes,
                    isDiscover: o.isDiscover || kitchen.isDiscover,
                  )),
        ),
      );
    } else if (o.status == TasteOrderStatus.accepted) {
      action = TsSmallButton(label: 'ts_start_preparing'.tr(), onTap: () => TasteService.instance.startPreparing(o));
    } else if (o.status == TasteOrderStatus.preparing) {
      action = TsSmallButton(
        label: o.isDelivery ? 'ts_mark_on_way_short'.tr() : 'ts_mark_ready_short'.tr(),
        onTap: () => TasteService.instance.markReady(o),
      );
    }

    return BoCard(
      onTap: open,
      borderColor: isNew ? TsColors.amber : BoColors.border,
      borderWidth: isNew ? 2 : 1,
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Flexible(
                    child: Text('${o.numberLabel} · ${o.customerName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                  ),
                  const SizedBox(width: 8),
                  TsPill(label: pill.$1, bg: pill.$2, fg: pill.$3),
                ]),
                const SizedBox(height: 4),
                Text(
                  '${o.items.map((i) => '${i.qty}× ${i.name}').join(', ')} · ${eur(context, o.total)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 13, color: BoColors.muted),
                ),
                const SizedBox(height: 4),
                Text(line2,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isNew ? TsColors.warnText : BoColors.text)),
              ],
            ),
          ),
          if (action != null) ...[const SizedBox(width: 10), action],
        ],
      ),
    );
  }
}

// ── Status sheet ───────────────────────────────────────────
Future<void> showStoreStatusSheet(BuildContext context, TasteKitchen k) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: BoColors.bg,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (ctx) {
      var status = k.storeStatus;
      var follow = k.followHours;
      Future<void> save() => TasteService.instance.updateMyKitchen({
            'storeStatus': status,
            'followHours': follow,
            'acceptingOrders': status != StoreStatus.paused,
          });
      return StatefulBuilder(
        builder: (ctx, setS) {
          Widget opt(String value, String title, String sub, Color dot) => Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TsOptionCard(
                  selected: status == value,
                  onTap: () {
                    setS(() => status = value);
                    save();
                  },
                  child: Row(children: [
                    Icon(Icons.circle, size: 12, color: dot),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(title,
                            style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: BoColors.text)),
                        Text(sub, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                      ]),
                    ),
                    tsRadioDot(status == value),
                  ]),
                ),
              );
          return SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('ts_your_status'.tr(),
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: BoColors.text)),
                  const SizedBox(height: 14),
                  opt(StoreStatus.open, 'ts_status_open'.tr(), 'ts_status_open_sub'.tr(), TsColors.openGreen),
                  opt(StoreStatus.busy, 'ts_status_busy'.tr(), 'ts_status_busy_sub'.tr(args: ['$kBusyExtraMinutes']),
                      TsColors.amber),
                  opt(StoreStatus.paused, 'ts_status_paused'.tr(), 'ts_status_paused_sub'.tr(), TsColors.red),
                  const SizedBox(height: 6),
                  BoCard(
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('ts_follow_hours'.tr(),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                          Text('ts_follow_hours_sub'.tr(), style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                        ]),
                      ),
                      Switch.adaptive(
                        value: follow,
                        activeTrackColor: BoColors.green,
                        onChanged: (v) {
                          setS(() => follow = v);
                          save();
                        },
                      ),
                    ]),
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

// ── Menu tab ───────────────────────────────────────────────
class _MenuTab extends StatelessWidget {
  final TasteKitchen kitchen;
  final Stream<List<TasteDish>> menu;
  const _MenuTab({required this.kitchen, required this.menu});

  @override
  Widget build(BuildContext context) {
    final shop = kitchen.isDiscover;
    return StreamBuilder<List<TasteDish>>(
      stream: menu,
      builder: (context, s) {
        final dishes = s.data ?? const <TasteDish>[];
        final counts = <String, int>{};
        for (final d in dishes) {
          counts[d.section] = (counts[d.section] ?? 0) + 1;
        }
        final sections = kitchen.sectionsFor(counts.keys);
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          children: [
            Row(children: [
              Expanded(
                child: BoPrimaryButton(
                  label: '+ ${(shop ? 'ts_add_a_product' : 'ts_add_a_dish').tr()}',
                  onPressed: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => TasteAddDishScreen(kitchen: kitchen))),
                ),
              ),
              const SizedBox(width: 8),
              Tooltip(
                message: 'ts_edit_menu'.tr(),
                child: BoCircleButton(
                  icon: Icons.tune_rounded,
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        fullscreenDialog: true,
                        builder: (_) => MenuEditorScreen(kitchen: kitchen, counts: counts)),
                  ),
                ),
              ),
            ]),
            if (s.connectionState == ConnectionState.waiting && !s.hasData)
              const Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator(color: BoColors.green)),
              )
            else if (dishes.isEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 40),
                child: Text((shop ? 'ts_products_empty_seller' : 'ts_menu_empty_seller').tr(),
                    textAlign: TextAlign.center, style: const TextStyle(color: BoColors.muted)),
              ),
            for (final sec in sections) ...[
              const SizedBox(height: 20),
              Row(children: [
                Expanded(
                  child: Text(kitchen.sectionName(sec),
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BoColors.text)),
                ),
                Text((shop ? 'ts_n_items' : 'ts_n_dishes').tr(args: ['${counts[sec] ?? 0}']),
                    style: const TextStyle(fontSize: 13, color: BoColors.muted)),
              ]),
              const SizedBox(height: 8),
              for (final d in dishes.where((d) => d.section == sec)) ...[
                _MenuRow(kitchen: kitchen, dish: d),
                const SizedBox(height: 8),
              ],
            ],
          ],
        );
      },
    );
  }
}

class _MenuRow extends StatelessWidget {
  final TasteKitchen kitchen;
  final TasteDish dish;
  const _MenuRow({required this.kitchen, required this.dish});

  @override
  Widget build(BuildContext context) {
    final available = dish.orderable;
    return BoCard(
      padding: const EdgeInsets.all(10),
      child: Row(
        children: [
          TsImage(url: dish.image, width: 58, height: 58, radius: BorderRadius.circular(12), grey: !available),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(dish.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                        color: available ? BoColors.text : BoColors.muted)),
                Text(eur(context, dish.price), style: const TextStyle(fontSize: 13.5, color: BoColors.text)),
                Text(available ? 'ts_available'.tr() : 'ts_sold_out_today'.tr(),
                    style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: available ? TsColors.openGreen : TsColors.red)),
              ],
            ),
          ),
          Switch.adaptive(
            value: available,
            activeTrackColor: BoColors.green,
            onChanged: (v) => TasteService.instance.setDishAvailable(dish, v),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_horiz_rounded, color: BoColors.text),
            color: BoColors.card,
            onSelected: (v) async {
              if (v == 'edit') {
                Navigator.push(
                    context, MaterialPageRoute(builder: (_) => TasteAddDishScreen(kitchen: kitchen, dish: dish)));
              } else if (v == 'share') {
                await shareTasteDish(kitchen, dish);
              } else if (v == 'delete') {
                final ok = await tsConfirm(context,
                    title: 'delete'.tr(), message: 'ts_delete_dish_msg'.tr(args: [dish.name]), confirm: 'delete'.tr());
                if (ok) await TasteService.instance.deleteDish(dish.id);
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'edit', child: Text('edit'.tr())),
              PopupMenuItem(value: 'share', child: Text('slr_share'.tr())),
              PopupMenuItem(value: 'delete', child: Text('delete'.tr(), style: const TextStyle(color: TsColors.red))),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Shared items button (opens SellerSharesScreen) ──────────
class _MySharesList extends StatelessWidget {
  final String uid;
  const _MySharesList({required this.uid});

  @override
  Widget build(BuildContext context) {
    if (uid.isEmpty) return const SizedBox.shrink();
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: FirebaseFirestore.instance.collection('dishes').where('chefID', isEqualTo: uid).snapshots(),
      builder: (context, snap) {
        final count = (snap.data?.docs ?? const []).where((d) => isSellerShareDoc(d.data())).length;
        if (count == 0) return const SizedBox.shrink();
        final rtl = Directionality.of(context) == ui.TextDirection.rtl;
        return Padding(
          padding: const EdgeInsets.only(top: 14),
          child: Material(
            color: BoColors.card,
            borderRadius: BorderRadius.circular(16),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => SellerSharesScreen(uid: uid)),
              ),
              child: Container(
                constraints: const BoxConstraints(minHeight: 52),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: BoColors.border),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.volunteer_activism_outlined, color: BoColors.green, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'ts_my_shares'.tr(),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                      decoration: BoxDecoration(
                        color: BoColors.shareTint,
                        borderRadius: BorderRadius.circular(99),
                      ),
                      child: Text(
                        '$count',
                        style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800, color: BoColors.green),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Icon(
                      rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
                      color: BoColors.green,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

// ── Offers & promotion tab ─────────────────────────────────
class _OffersTab extends StatelessWidget {
  final TasteKitchen kitchen;
  const _OffersTab({required this.kitchen});

  String get _link => QrLinkService.profileLinkFor(kitchen.id, slug: (kitchen.raw['qrSlug'] ?? '').toString());

  @override
  Widget build(BuildContext context) {
    final box = kitchen.raw['endOfDayBox'] is Map
        ? Map<String, dynamic>.from(kitchen.raw['endOfDayBox'])
        : <String, dynamic>{};
    final enabled = box['enabled'] == true;
    final from = (box['from'] ?? '21:30').toString();
    final to = (box['to'] ?? '22:00').toString();
    final boxes = (box['boxes'] as num?)?.toInt() ?? 3;
    final originalPrice = (box['originalPrice'] as num?)?.toDouble() ?? 0;
    final price = (box['price'] as num?)?.toDouble() ?? 0;
    final discountPct = originalPrice > 0
        ? (((1 - (price / originalPrice)) * 100).round()).clamp(0, 100)
        : (price <= 0 ? 100 : (box['discountPercent'] as num?)?.toInt() ?? 0);
    final savings = originalPrice > price ? originalPrice - price : 0.0;
    final skippedToday = box['skipDate'] == todayKey();
    final isLive = enabled && !skippedToday;
    final boxImg = (box['imageUrl'] ?? '').toString().trim();
    final boxDishNames = box['includedDishNames'] is List
        ? (box['includedDishNames'] as List).map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : (box['includedDishes'] is List
            ? (box['includedDishes'] as List)
                .whereType<Map>()
                .map((m) => (m['name'] ?? '').toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : <String>[]);
    final boxPreviewImg = boxImg.startsWith('http')
        ? boxImg
        : (box['includedDishes'] is List
            ? (box['includedDishes'] as List)
                .whereType<Map>()
                .map((m) => (m['image'] ?? '').toString().trim())
                .firstWhere((e) => e.startsWith('http'), orElse: () => '')
            : '');

    Future<void> syncBox(Map<String, dynamic> next, {bool showMsg = false}) async {
      final names = next['includedDishNames'] is List
          ? (next['includedDishNames'] as List).map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
          : <String>[];
      final baseDesc = 'ts_eod_listing_desc'.tr(args: [
        (next['from'] ?? from).toString(),
        (next['to'] ?? to).toString(),
        '${next['discountPercent'] ?? discountPct}',
      ]);
      final fullDesc = names.isNotEmpty ? '$baseDesc ${'ts_eod_contains'.tr(args: [names.join(', ')])}' : baseDesc;
      await TasteService.instance.saveAndPublishEndOfDayBox(
        kitchen: kitchen,
        box: next,
        title: 'ts_eod_box'.tr(),
        description: fullDesc,
      );
      if (showMsg && context.mounted) {
        final live = next['enabled'] == true && next['skipDate'] != todayKey();
        boSnack(context, (live ? 'ts_eod_published_msg' : 'ts_eod_hidden_msg').tr(), error: false);
      }
    }

    final boxBg = kitchen.isDiscover ? BoColors.discTint : BoColors.tasteTint;
    final boxBorder = kitchen.isDiscover ? BoColors.sage : BoColors.terracotta;
    final boxAccent = kitchen.isDiscover ? const Color(0xFF4E7A3D) : const Color(0xFF9A4A26);
    final boxInnerBg = isLive
        ? (kitchen.isDiscover ? const Color(0xFFCCDBBE) : const Color(0xFFEFCBB2)).withValues(alpha: 0.45)
        : BoColors.card;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        BoCard(
          color: boxBg,
          borderColor: boxBorder.withValues(alpha: 0.75),
          borderWidth: 1.5,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                const Text('🥡', style: TextStyle(fontSize: 22)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ts_eod_box'.tr(),
                          style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: boxAccent)),
                      const SizedBox(height: 2),
                      Row(children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: isLive
                                ? TsColors.openGreen
                                : (skippedToday ? TsColors.amber : BoColors.muted),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          isLive
                              ? 'ts_eod_published'.tr()
                              : (skippedToday && enabled ? 'ts_eod_paused'.tr() : 'ts_eod_off'.tr()),
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: isLive ? TsColors.openGreen : BoColors.muted,
                          ),
                        ),
                      ]),
                    ],
                  ),
                ),
                Switch.adaptive(
                  value: enabled,
                  activeTrackColor: BoColors.green,
                  onChanged: (v) => syncBox({
                    ...box,
                    'enabled': v,
                    'from': from,
                    'to': to,
                    'boxes': boxes,
                    'originalPrice': originalPrice,
                    'price': price,
                    'discountPercent': discountPct,
                  }, showMsg: true),
                ),
              ]),
              const SizedBox(height: 10),
              // Pricing & discount % badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: boxInnerBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: boxBorder.withValues(alpha: isLive ? 0.65 : 0.3)),
                ),
                child: Row(
                  children: [
                    if (boxPreviewImg.isNotEmpty) ...[
                      TsImage(
                        url: boxPreviewImg,
                        width: 52,
                        height: 52,
                        radius: BorderRadius.circular(12),
                      ),
                      const SizedBox(width: 10),
                    ],
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: price <= 0 ? TsColors.amber : boxAccent,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  price <= 0 ? 'ts_eod_free'.tr() : '-$discountPct%',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w900,
                                    color: price <= 0 ? BoColors.green : BoColors.bg,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (originalPrice > 0 && originalPrice > price) ...[
                                Text(
                                  eur(context, originalPrice),
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: BoColors.muted,
                                    decoration: TextDecoration.lineThrough,
                                  ),
                                ),
                                const SizedBox(width: 5),
                              ],
                              Text(
                                price > 0 ? eur(context, price) : 'ts_eod_free'.tr(),
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w900,
                                  color: BoColors.text,
                                ),
                              ),
                              if (savings > 0) ...[
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    'ts_eod_save_amount'.tr(args: [eur(context, savings)]),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: TsColors.openGreen,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            skippedToday
                                ? 'ts_eod_skipped'.tr()
                                : 'ts_eod_pickup_window'.tr(args: [from, to, '$boxes']),
                            style: const TextStyle(fontSize: 12, color: BoColors.muted),
                          ),
                          if (boxDishNames.isNotEmpty) ...[
                            const SizedBox(height: 3),
                            Text(
                              'ts_eod_contains'.tr(args: [boxDishNames.join(', ')]),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: BoColors.text,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                TsOutlineButton(
                  label: 'edit'.tr(),
                  icon: Icons.edit_outlined,
                  onTap: () => _editBox(context, kitchen, box, from, to, boxes, originalPrice, price, discountPct),
                ),
                const SizedBox(width: 8),
                if (enabled)
                  TsOutlineButton(
                    label: skippedToday ? 'ts_eod_resume'.tr() : 'ts_eod_none_today'.tr(),
                    onTap: () => syncBox({
                      ...box,
                      'enabled': true,
                      'skipDate': skippedToday ? '' : todayKey(),
                      'from': from,
                      'to': to,
                      'boxes': boxes,
                      'originalPrice': originalPrice,
                      'price': price,
                      'discountPercent': discountPct,
                    }, showMsg: true),
                  ),
              ]),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BoCard(
          color: BoColors.shareTint,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ts_share_surplus'.tr(),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 4),
              Text('ts_share_surplus_sub'.tr(), style: const TextStyle(fontSize: 13, color: BoColors.muted)),
              const SizedBox(height: 12),
              TsSmallButton(
                label: 'ts_share_now'.tr(),
                color: TsColors.amber,
                fg: BoColors.green,
                onTap: () => _chooseShareSource(context),
              ),
              _MySharesList(uid: FirebaseAuth.instance.currentUser?.uid ?? ''),
            ],
          ),
        ),
        const SizedBox(height: 12),
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ts_promote'.tr(),
                  style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 10),
              Material(
                color: BoColors.green,
                borderRadius: BorderRadius.circular(16),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const MyQrScreen())),
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Row(children: [
                      const Icon(Icons.qr_code_2_rounded, color: TsColors.amber, size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('qr_open'.tr(),
                              style: const TextStyle(
                                  fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.bg)),
                          const SizedBox(height: 2),
                          Text('qr_open_sub'.tr(), style: const TextStyle(fontSize: 13, color: BoColors.bg)),
                        ]),
                      ),
                      const Icon(Icons.chevron_right_rounded, color: BoColors.bg),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(children: [
                Container(
                  padding: const EdgeInsets.all(6),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: BoColors.border),
                  ),
                  child: QrImageView(
                    data: _link,
                    size: 64,
                    padding: EdgeInsets.zero,
                    eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: BoColors.green),
                    dataModuleStyle:
                        const QrDataModuleStyle(dataModuleShape: QrDataModuleShape.square, color: BoColors.green),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text('ts_qr_poster_desc'.tr(),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text)),
                ),
              ]),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                TsSmallButton(label: 'ts_download_pdf'.tr(), onTap: () => _sharePoster(context)),
                TsOutlineButton(
                  label: 'bo_share_link'.tr(),
                  icon: Icons.link_rounded,
                  onTap: () => Share.share('${'bo_share_text'.tr(args: [kitchen.name])}\n$_link'),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  /// Share surplus: start from a menu dish or from an empty Share form.
  Future<void> _chooseShareSource(BuildContext context) async {
    Widget option(BuildContext ctx, String value, IconData icon, String title, String sub) => Material(
          color: BoColors.card,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => Navigator.pop(ctx, value),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: BoColors.border),
              ),
              child: Row(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: BoColors.shareTint, borderRadius: BorderRadius.circular(12)),
                  child: Icon(icon, color: BoColors.green),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: BoColors.text)),
                    const SizedBox(height: 2),
                    Text(sub, style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                  ]),
                ),
                const Icon(Icons.chevron_right_rounded, color: BoColors.muted),
              ]),
            ),
          ),
        );

    final pick = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: BoColors.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('ts_share_how'.tr(),
                  style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 14),
              option(ctx, 'menu', Icons.restaurant_menu_rounded, 'ts_share_from_menu'.tr(),
                  'ts_share_from_menu_sub'.tr()),
              const SizedBox(height: 10),
              option(ctx, 'new', Icons.add_rounded, 'ts_share_add_new'.tr(), 'ts_share_add_new_sub'.tr()),
            ],
          ),
        ),
      ),
    );
    if (pick == null || !context.mounted) return;
    if (pick == 'new') {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const AddDishesScreen()));
      return;
    }

    final dish = await showModalBottomSheet<TasteDish>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BoColors.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.75),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 12),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ts_share_pick_dish'.tr(),
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 12),
                Flexible(
                  child: StreamBuilder<List<TasteDish>>(
                    stream: TasteService.instance.watchMenu(kitchen.id),
                    builder: (ctx, s) {
                      if (!s.hasData) {
                        return const Padding(
                          padding: EdgeInsets.all(24),
                          child: Center(child: CircularProgressIndicator(color: BoColors.green)),
                        );
                      }
                      final menu = s.data!;
                      if (menu.isEmpty) {
                        return Padding(
                          padding: const EdgeInsets.all(24),
                          child: Center(
                              child: Text('ts_menu_empty'.tr(), style: const TextStyle(color: BoColors.muted))),
                        );
                      }
                      return ListView.separated(
                        shrinkWrap: true,
                        itemCount: menu.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (ctx, i) {
                          final d = menu[i];
                          return Material(
                            color: BoColors.card,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () => Navigator.pop(ctx, d),
                              child: Padding(
                                padding: const EdgeInsets.all(10),
                                child: Row(children: [
                                  TsImage(url: d.image, width: 52, height: 52, radius: BorderRadius.circular(10)),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Text(d.name,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                                  ),
                                  const Icon(Icons.chevron_right_rounded, color: BoColors.muted),
                                ]),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (dish == null || !context.mounted) return;
    Navigator.push(context, MaterialPageRoute(builder: (_) => AddDishesScreen(fromMenu: dish)));
  }

  Future<void> _editBox(
    BuildContext context,
    TasteKitchen kitchen,
    Map<String, dynamic> box,
    String from,
    String to,
    int boxes,
    double originalPrice,
    double price,
    int discountPct,
  ) async {
    var f = from, t = to, n = boxes;
    var pct = discountPct;
    final origCtl = TextEditingController(text: originalPrice > 0 ? originalPrice.toStringAsFixed(2) : '');
    final priceCtl = TextEditingController(text: price > 0 ? price.toStringAsFixed(2) : '');

    // Preload previously selected dish IDs + custom photo.
    final selectedMap = <String, Map<String, dynamic>>{};
    if (box['includedDishes'] is List) {
      for (final raw in (box['includedDishes'] as List).whereType<Map>()) {
        final m = Map<String, dynamic>.from(raw);
        final id = (m['id'] ?? '').toString();
        if (id.isNotEmpty) selectedMap[id] = m;
      }
    }
    var customImageUrl = (box['imageUrl'] ?? '').toString().trim();
    var uploadingPhoto = false;

    double parseMoney(String s) => (double.tryParse(s.replaceAll(',', '.').trim()) ?? 0).clamp(0, 9999);
    TimeOfDay parse(String s) {
      final p = s.split(':');
      return TimeOfDay(hour: int.tryParse(p[0]) ?? 21, minute: int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
    }

    String fmt(TimeOfDay d) => '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

    // Formula: price = original * (1 - pct / 100)
    void applyDiscount(int d, StateSetter setS) {
      final orig = parseMoney(origCtl.text);
      setS(() {
        pct = d.clamp(0, 100);
        if (d == 100) {
          priceCtl.text = '';
        } else if (orig > 0) {
          final next = (orig * (1 - pct / 100)).clamp(0, orig);
          priceCtl.text = next > 0 ? next.toStringAsFixed(2) : '';
        }
      });
    }

    // Reverse formula: pct = round((1 - price / original) * 100)
    void syncPctFromPrices(StateSetter setS) {
      final orig = parseMoney(origCtl.text);
      final pr = parseMoney(priceCtl.text);
      setS(() {
        if (pr <= 0) {
          pct = 100;
        } else if (orig > 0) {
          pct = (((1 - (pr / orig)) * 100).round()).clamp(0, 100);
        } else {
          pct = 0;
        }
      });
    }

    Future<void> pickFromPhone(BuildContext ctx, StateSetter setS) async {
      final x = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        imageQuality: 85,
      );
      if (x == null) return;
      setS(() => uploadingPhoto = true);
      try {
        final bytes = await x.readAsBytes();
        final ref = FirebaseStorage.instance
            .ref()
            .child('business_media')
            .child(kitchen.id)
            .child('eod_box_${DateTime.now().millisecondsSinceEpoch}.jpg');
        await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
        final url = await ref.getDownloadURL();
        setS(() => customImageUrl = url);
      } catch (_) {
        if (ctx.mounted) boSnack(ctx, 'bo_err_upload'.tr());
      } finally {
        setS(() => uploadingPhoto = false);
      }
    }

    Future<void> pickFromDishes(BuildContext ctx, List<TasteDish> menu, StateSetter setS) async {
      final withImg = menu.where((d) => d.image.startsWith('http')).toList();
      if (withImg.isEmpty) {
        boSnack(ctx, 'ts_eod_no_dish_photos'.tr());
        return;
      }
      final picked = await showModalBottomSheet<String>(
        context: ctx,
        backgroundColor: BoColors.bg,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (pCtx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ts_eod_pick_photo_title'.tr(),
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: BoColors.text)),
                const SizedBox(height: 12),
                Flexible(
                  child: GridView.builder(
                    shrinkWrap: true,
                    gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: 3,
                      crossAxisSpacing: 8,
                      mainAxisSpacing: 8,
                    ),
                    itemCount: withImg.length,
                    itemBuilder: (_, i) {
                      final d = withImg[i];
                      final selected = customImageUrl == d.image;
                      return GestureDetector(
                        onTap: () => Navigator.pop(pCtx, d.image),
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: selected ? BoColors.green : Colors.transparent,
                              width: 3,
                            ),
                          ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(11),
                            child: Stack(
                              fit: StackFit.expand,
                              children: [
                                TsImage(url: d.image),
                                Positioned(
                                  left: 0,
                                  right: 0,
                                  bottom: 0,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                                    color: Colors.black54,
                                    child: Text(
                                      d.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                          fontSize: 10.5, fontWeight: FontWeight.w700, color: Colors.white),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      if (picked != null) setS(() => customImageUrl = picked);
    }

    final menuStream = TasteService.instance.watchMenu(kitchen.id);

    var origText = origCtl.text;
    var priceText = priceCtl.text;

    final ok = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: BoColors.bg,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheetCtx) => _DisposableSheetHost(
        onDispose: () {
          origCtl.dispose();
          priceCtl.dispose();
        },
        child: StatefulBuilder(
          builder: (ctx, setS) {
            final orig = parseMoney(origCtl.text);
            final pr = parseMoney(priceCtl.text);
            final savings = orig > pr ? orig - pr : 0.0;
            final selectedNames = selectedMap.values
                .map((m) => (m['name'] ?? '').toString().trim())
                .where((s) => s.isNotEmpty)
                .toList();
            final selectedSum = selectedMap.values
                .fold<double>(0, (acc, m) => acc + ((m['price'] as num?)?.toDouble() ?? 0));
            final firstDishImg = selectedMap.values
                .map((m) => (m['image'] ?? '').toString().trim())
                .firstWhere((s) => s.startsWith('http'), orElse: () => '');
            final previewImg = customImageUrl.startsWith('http') ? customImageUrl : firstDishImg;

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.88,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder: (scrollCtx, scrollCtl) => SafeArea(
                child: StreamBuilder<List<TasteDish>>(
                  stream: menuStream,
                  builder: (menuCtx, menuSnap) {
                    final menu = menuSnap.data ?? const <TasteDish>[];
                    return ListView(
                      controller: scrollCtl,
                      padding: EdgeInsets.fromLTRB(16, 20, 16, 16 + MediaQuery.viewInsetsOf(menuCtx).bottom),
                      children: [
                      Text('ts_eod_box'.tr(),
                          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BoColors.text)),
                      Text('ts_eod_box_sub'.tr(), style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                      const SizedBox(height: 16),

                      // Box photo: from dishes or from phone
                      Text('ts_eod_photo'.tr(),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
                      const SizedBox(height: 8),
                      Container(
                        height: 132,
                        width: double.infinity,
                        decoration: BoxDecoration(
                          color: BoColors.card,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: BoColors.border),
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(15),
                          child: uploadingPhoto
                              ? const Center(child: CircularProgressIndicator(color: BoColors.green))
                              : previewImg.isNotEmpty
                                  ? Stack(
                                      fit: StackFit.expand,
                                      children: [
                                        TsImage(url: previewImg, fit: BoxFit.cover),
                                        if (customImageUrl.isNotEmpty)
                                          PositionedDirectional(
                                            top: 8,
                                            end: 8,
                                            child: Material(
                                              color: Colors.black54,
                                              shape: const CircleBorder(),
                                              child: InkWell(
                                                customBorder: const CircleBorder(),
                                                onTap: () => setS(() => customImageUrl = ''),
                                                child: const Padding(
                                                  padding: EdgeInsets.all(6),
                                                  child: Icon(Icons.close_rounded, color: Colors.white, size: 18),
                                                ),
                                              ),
                                            ),
                                          ),
                                      ],
                                    )
                                  : const Center(
                                      child: Icon(Icons.add_photo_alternate_outlined,
                                          size: 36, color: BoColors.muted),
                                    ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(children: [
                        Expanded(
                          child: TsOutlineButton(
                            label: 'ts_eod_pick_from_dishes'.tr(),
                            icon: Icons.restaurant_menu_rounded,
                            onTap: uploadingPhoto ? null : () => pickFromDishes(ctx, menu, setS),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TsOutlineButton(
                            label: 'ts_eod_pick_from_phone'.tr(),
                            icon: Icons.photo_library_outlined,
                            onTap: uploadingPhoto ? null : () => pickFromPhone(ctx, setS),
                          ),
                        ),
                      ]),
                      const SizedBox(height: 16),

                      // What's in the box (pick from menu dishes)
                      Row(children: [
                        Expanded(
                          child: Text('ts_eod_contents'.tr(),
                              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
                        ),
                        if (selectedSum > 0)
                          TextButton(
                            onPressed: () {
                              origCtl.text = selectedSum.toStringAsFixed(2);
                              if (pct > 0 && pct < 100) {
                                setS(() => priceCtl.text = (selectedSum * (1 - pct / 100)).toStringAsFixed(2));
                              } else {
                                syncPctFromPrices(setS);
                              }
                            },
                            child: Text(
                              'ts_eod_use_dishes_total'.tr(args: [eur(ctx, selectedSum)]),
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w800, color: BoColors.green),
                            ),
                          ),
                      ]),
                      Text('ts_eod_contents_hint'.tr(),
                          style: const TextStyle(fontSize: 12, color: BoColors.muted)),
                      const SizedBox(height: 8),
                      if (menu.isEmpty)
                        Text('ts_eod_no_dishes'.tr(),
                            style: const TextStyle(fontSize: 12.5, color: BoColors.muted))
                      else
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final d in menu)
                              FilterChip(
                                selected: selectedMap.containsKey(d.id),
                                showCheckmark: true,
                                checkmarkColor: BoColors.bg,
                                selectedColor: BoColors.green,
                                backgroundColor: BoColors.card,
                                side: BorderSide(
                                    color: selectedMap.containsKey(d.id) ? BoColors.green : BoColors.border),
                                avatar: d.image.startsWith('http')
                                    ? ClipOval(
                                        child: TsImage(url: d.image, width: 22, height: 22),
                                      )
                                    : null,
                                label: Text(
                                  d.name,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: selectedMap.containsKey(d.id) ? BoColors.bg : BoColors.text,
                                  ),
                                ),
                                onSelected: (v) => setS(() {
                                  if (v) {
                                    selectedMap[d.id] = {
                                      'id': d.id,
                                      'name': d.name,
                                      'image': d.image,
                                      'price': d.price,
                                    };
                                  } else {
                                    selectedMap.remove(d.id);
                                  }
                                }),
                              ),
                          ],
                        ),
                      const SizedBox(height: 16),

                      Row(children: [
                        Expanded(
                          child: TsOutlineButton(
                            label: '${'ts_from'.tr()} $f',
                            icon: Icons.schedule_rounded,
                            onTap: () async {
                              final r = await showTimePicker(context: ctx, initialTime: parse(f));
                              if (r != null) setS(() => f = fmt(r));
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TsOutlineButton(
                            label: '${'ts_to'.tr()} $t',
                            icon: Icons.schedule_rounded,
                            onTap: () async {
                              final r = await showTimePicker(context: ctx, initialTime: parse(t));
                              if (r != null) setS(() => t = fmt(r));
                            },
                          ),
                        ),
                      ]),
                      const SizedBox(height: 14),
                      Row(children: [
                        Expanded(
                          child: Text('ts_eod_boxes'.tr(),
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                        ),
                        TsStepper(value: n, min: 1, onChanged: (v) => setS(() => n = v)),
                      ]),
                      const SizedBox(height: 14),
                      Text('ts_eod_original_price'.tr(),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: origCtl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) {
                          final o = parseMoney(origCtl.text);
                          if (pct > 0 && pct < 100 && o > 0) {
                            setS(() => priceCtl.text = (o * (1 - pct / 100)).toStringAsFixed(2));
                          } else {
                            syncPctFromPrices(setS);
                          }
                        },
                        decoration: tsInputDecoration('12.00').copyWith(prefixText: '€ '),
                      ),
                      const SizedBox(height: 14),
                      Text('ts_eod_discount'.tr(),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
                      const SizedBox(height: 8),
                      Wrap(spacing: 8, runSpacing: 8, children: [
                        for (final d in const [30, 50, 60, 70, 100])
                          BoChip(
                            label: d == 100 ? 'ts_eod_free'.tr() : '-$d%',
                            selected: pct == d,
                            onTap: () => applyDiscount(d, setS),
                          ),
                      ]),
                      const SizedBox(height: 14),
                      Text('ts_eod_box_price'.tr(),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
                      const SizedBox(height: 6),
                      TextField(
                        controller: priceCtl,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        onChanged: (_) => syncPctFromPrices(setS),
                        decoration: tsInputDecoration('ts_eod_price_hint'.tr()).copyWith(prefixText: '€ '),
                      ),
                      const SizedBox(height: 14),
                      // Live preview card
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: kitchen.isDiscover ? BoColors.discTint : BoColors.tasteTint,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: (kitchen.isDiscover ? BoColors.sage : BoColors.terracotta)
                                .withValues(alpha: 0.7),
                            width: 1.5,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('ts_eod_preview'.tr(),
                                style: const TextStyle(
                                    fontSize: 11.5, fontWeight: FontWeight.w700, color: BoColors.muted)),
                            const SizedBox(height: 8),
                            Row(children: [
                              if (previewImg.isNotEmpty) ...[
                                TsImage(
                                  url: previewImg,
                                  width: 48,
                                  height: 48,
                                  radius: BorderRadius.circular(10),
                                ),
                                const SizedBox(width: 10),
                              ],
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                        decoration: BoxDecoration(
                                          color: pr <= 0
                                              ? TsColors.amber
                                              : (kitchen.isDiscover
                                                  ? const Color(0xFF4E7A3D)
                                                  : const Color(0xFF9A4A26)),
                                          borderRadius: BorderRadius.circular(99),
                                        ),
                                        child: Text(
                                          pr <= 0 ? 'ts_eod_free'.tr() : '-$pct%',
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w900,
                                            color: pr <= 0 ? BoColors.green : BoColors.bg,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      if (orig > 0 && orig > pr) ...[
                                        Text(
                                          eur(ctx, orig),
                                          style: const TextStyle(
                                            fontSize: 13,
                                            color: BoColors.muted,
                                            decoration: TextDecoration.lineThrough,
                                          ),
                                        ),
                                        const SizedBox(width: 6),
                                      ],
                                      Text(
                                        pr > 0 ? eur(ctx, pr) : 'ts_eod_free'.tr(),
                                        style: const TextStyle(
                                            fontSize: 16, fontWeight: FontWeight.w900, color: BoColors.text),
                                      ),
                                      if (savings > 0) ...[
                                        const Spacer(),
                                        Flexible(
                                          child: Text(
                                            'ts_eod_save_amount'.tr(args: [eur(ctx, savings)]),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              fontWeight: FontWeight.w800,
                                              color: TsColors.openGreen,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ]),
                                    const SizedBox(height: 4),
                                    Text(
                                      'ts_eod_pickup_window'.tr(args: [f, t, '$n']),
                                      style: const TextStyle(fontSize: 12, color: BoColors.muted),
                                    ),
                                    if (selectedNames.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        'ts_eod_contains'.tr(args: [selectedNames.join(', ')]),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                            fontSize: 12, fontWeight: FontWeight.w600, color: BoColors.text),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ]),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      BoPrimaryButton(
                        label: 'ts_eod_save_publish'.tr(),
                        onPressed: uploadingPhoto
                            ? null
                            : () {
                                origText = origCtl.text;
                                priceText = priceCtl.text;
                                Navigator.pop(sheetCtx, true);
                              },
                      ),
                    ],
                  );
                },
              ),
            ),
          );
        },
        ),
      ),
    );
    if (ok == true) {
      final orig = parseMoney(origText);
      final rawPrice = parseMoney(priceText);
      final p = orig > 0 && rawPrice > orig ? orig : rawPrice;
      final finalPct = orig > 0
          ? (((1 - (p / orig)) * 100).round()).clamp(0, 100)
          : (p <= 0 ? 100 : pct);
      final includedDishes = selectedMap.values.toList();
      final includedNames = includedDishes
          .map((m) => (m['name'] ?? '').toString().trim())
          .where((s) => s.isNotEmpty)
          .toList();
      final baseDesc = 'ts_eod_listing_desc'.tr(args: [f, t, '$finalPct']);
      final fullDesc =
          includedNames.isNotEmpty ? '$baseDesc ${'ts_eod_contains'.tr(args: [includedNames.join(', ')])}' : baseDesc;
      await TasteService.instance.saveAndPublishEndOfDayBox(
        kitchen: kitchen,
        box: {
          ...box,
          'enabled': true,
          'skipDate': '',
          'from': f,
          'to': t,
          'boxes': n,
          'originalPrice': orig,
          'price': p,
          'discountPercent': finalPct,
          'imageUrl': customImageUrl,
          'includedDishes': includedDishes,
          'includedDishNames': includedNames,
        },
        title: 'ts_eod_box'.tr(),
        description: fullDesc,
      );
      if (context.mounted) boSnack(context, 'ts_eod_published_msg'.tr(), error: false);
    }
    // origCtl and priceCtl are disposed by _DisposableSheetHost when the route finishes unmounting.
  }

  Future<void> _sharePoster(BuildContext context) async {
    // Poppins has no Arabic glyphs: print the poster text in English for Arabic.
    final ar = context.locale.languageCode == 'ar';
    final line = ar ? 'Order online · pick up here' : 'ts_poster_line'.tr();
    final scan = ar ? 'Scan to see our menu' : 'ts_poster_scan'.tr();
    try {
      final bold = pw.Font.ttf(await rootBundle.load('assets/fonts/Poppins-Bold.ttf'));
      final regular = pw.Font.ttf(await rootBundle.load('assets/fonts/Poppins-Regular.ttf'));
      const green = PdfColor.fromInt(0xFF173B2F);
      const terracotta = PdfColor.fromInt(0xFFD9845B);
      final doc = pw.Document();
      doc.addPage(pw.Page(
        pageFormat: PdfPageFormat.a4,
        build: (_) => pw.Container(
          color: const PdfColor.fromInt(0xFFF7F2E2),
          padding: const pw.EdgeInsets.all(48),
          child: pw.Column(
            mainAxisAlignment: pw.MainAxisAlignment.center,
            children: [
              pw.Text('Odlua', style: pw.TextStyle(font: bold, fontSize: 22, color: terracotta)),
              pw.SizedBox(height: 18),
              pw.Text(kitchen.name,
                  textAlign: pw.TextAlign.center, style: pw.TextStyle(font: bold, fontSize: 40, color: green)),
              pw.SizedBox(height: 10),
              pw.Text(line,
                  textAlign: pw.TextAlign.center, style: pw.TextStyle(font: regular, fontSize: 18, color: green)),
              pw.SizedBox(height: 36),
              pw.Container(
                padding: const pw.EdgeInsets.all(20),
                decoration: pw.BoxDecoration(
                  color: PdfColors.white,
                  borderRadius: pw.BorderRadius.circular(20),
                ),
                child: pw.BarcodeWidget(
                  barcode: pw.Barcode.qrCode(),
                  data: _link,
                  width: 280,
                  height: 280,
                  color: green,
                ),
              ),
              pw.SizedBox(height: 28),
              pw.Text(scan,
                  textAlign: pw.TextAlign.center, style: pw.TextStyle(font: bold, fontSize: 20, color: green)),
              pw.SizedBox(height: 8),
              pw.Text(_link, style: pw.TextStyle(font: regular, fontSize: 12, color: green)),
            ],
          ),
        ),
      ));
      final bytes = await doc.save();
      final slug = (kitchen.raw['qrSlug'] ?? '').toString().trim();
      final fileName = 'odlua-${slug.isNotEmpty ? slug : 'qr'}-poster.pdf';
      final savedPath = await FilePicker.saveFile(
        dialogTitle: fileName,
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['pdf'],
        bytes: bytes,
      );
      if (savedPath != null && context.mounted) {
        boSnack(context, 'qr_downloaded'.tr(), error: false);
      }
    } catch (e) {
      debugPrint('QR poster save failed: $e');
      if (context.mounted) boSnack(context, 'ts_action_failed'.tr());
    }
  }
}

/// Disposes modal-sheet controllers only when Flutter actually unmounts the route,
/// avoiding `_dependents.isEmpty` assertions during the pop animation.
class _DisposableSheetHost extends StatefulWidget {
  final Widget child;
  final VoidCallback onDispose;
  const _DisposableSheetHost({required this.child, required this.onDispose});

  @override
  State<_DisposableSheetHost> createState() => _DisposableSheetHostState();
}

class _DisposableSheetHostState extends State<_DisposableSheetHost> {
  @override
  void dispose() {
    widget.onDispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
