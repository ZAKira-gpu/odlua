// ─────────────────────────────────────────
// Screen: SellerStatsScreen
// Description: Live analytics & statistics for an approved seller
//              (revenue, orders, completion rate, 7-day chart,
//              pickup vs delivery, cash vs card, top items,
//              rating, followers, and QR scans).
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';

class SellerStatsScreen extends StatefulWidget {
  final TasteKitchen kitchen;
  const SellerStatsScreen({super.key, required this.kitchen});

  @override
  State<SellerStatsScreen> createState() => _SellerStatsScreenState();
}

enum _Period { today, week, month, all }

class _SellerStatsScreenState extends State<SellerStatsScreen> {
  _Period _period = _Period.week;
  late final Stream<List<TasteOrder>> _ordersStream =
      TasteService.instance.watchKitchenOrders(widget.kitchen.id);
  late final Future<int> _followersFuture = FirebaseFirestore.instance
      .collection('follows')
      .where('sellerId', isEqualTo: widget.kitchen.id)
      .count()
      .get()
      .then((s) => s.count ?? 0)
      .catchError((_) => 0);
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _qrStatsStream =
      FirebaseFirestore.instance.collection('qr_stats').doc(widget.kitchen.id).snapshots();
  late final Future<({double avg, int count})> _reviewsFuture = FirebaseFirestore.instance
      .collection('reviews')
      .where('chefId', isEqualTo: widget.kitchen.id)
      .get()
      .then((s) {
        var sum = 0.0;
        var count = 0;
        for (final d in s.docs) {
          final r = (d.data()['rating'] as num?)?.toDouble() ?? 0;
          if (r > 0) {
            sum += r;
            count++;
          }
        }
        return (avg: count > 0 ? sum / count : 0.0, count: count);
      })
      .catchError((_) => (avg: 0.0, count: 0));

  bool _inPeriod(DateTime? dt) {
    if (_period == _Period.all) return true;
    if (dt == null) return false;
    final now = DateTime.now();
    switch (_period) {
      case _Period.today:
        return dt.year == now.year && dt.month == now.month && dt.day == now.day;
      case _Period.week:
        return dt.isAfter(now.subtract(const Duration(days: 7)));
      case _Period.month:
        return dt.isAfter(now.subtract(const Duration(days: 30)));
      case _Period.all:
        return true;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            TsTopBar(
              title: 'st_title'.tr(),
              subtitle: widget.kitchen.name,
              centerTitle: true,
            ),
            Expanded(
              child: StreamBuilder<List<TasteOrder>>(
                stream: _ordersStream,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                    return const Center(child: CircularProgressIndicator(color: BoColors.green));
                  }
                  final allOrders = snap.data ?? const <TasteOrder>[];
                  final orders = allOrders.where((o) => _inPeriod(o.createdAt)).toList();
                  return _body(context, allOrders, orders);
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _body(BuildContext context, List<TasteOrder> allOrders, List<TasteOrder> orders) {
    final completed = orders.where((o) => o.status == TasteOrderStatus.completed).toList();
    final cancelled = orders
        .where((o) => o.status == TasteOrderStatus.cancelled || o.status == TasteOrderStatus.notPickedUp)
        .toList();
    final pending = orders.where((o) => o.isActive && !o.isExpired).toList();

    final revenue = completed.fold<double>(0, (s, o) => s + o.total);
    final avgOrder = completed.isNotEmpty ? revenue / completed.length : 0.0;
    final decided = completed.length + cancelled.length;
    final completionRate = decided > 0 ? ((completed.length / decided) * 100).round() : 0;

    final pickupCount = completed.where((o) => !o.isDelivery).length;
    final deliveryCount = completed.where((o) => o.isDelivery).length;
    final cashCount = completed.where((o) => o.paymentMethod != 'card').length;
    final cardCount = completed.where((o) => o.paymentMethod == 'card').length;

    // Top items by quantity sold
    final itemMap = <String, ({String name, int qty, double rev})>{};
    for (final o in completed) {
      for (final it in o.items) {
        final key = it.name.trim().isEmpty ? 'Dish'.tr() : it.name.trim();
        final prev = itemMap[key];
        itemMap[key] = (
          name: key,
          qty: (prev?.qty ?? 0) + it.qty,
          rev: (prev?.rev ?? 0) + (it.unitPrice * it.qty),
        );
      }
    }
    final topItems = itemMap.values.toList()..sort((a, b) => b.qty.compareTo(a.qty));

    // Last 7 days daily revenue + order count
    final now = DateTime.now();
    final days = List.generate(7, (i) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: 6 - i));
      final dayOrders = allOrders.where((o) {
        final c = o.createdAt;
        return o.status == TasteOrderStatus.completed &&
            c != null &&
            c.year == d.year &&
            c.month == d.month &&
            c.day == d.day;
      });
      final rev = dayOrders.fold<double>(0, (s, o) => s + o.total);
      final label = DateFormat.E(context.locale.languageCode).format(d);
      return (label: label, rev: rev, count: dayOrders.length);
    });
    final maxRev = days.fold<double>(0, (m, d) => d.rev > m ? d.rev : m);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
      children: [
        // Period filter
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final p in _Period.values)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 8),
                  child: BoChip(
                    label: 'st_period_${p.name}'.tr(),
                    selected: _period == p,
                    onTap: () => setState(() => _period = p),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        // KPI grid (2×2)
        Row(children: [
          Expanded(
            child: _kpiCard(
              icon: Icons.payments_outlined,
              label: 'st_revenue'.tr(),
              value: eur(context, revenue),
              accent: BoColors.green,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _kpiCard(
              icon: Icons.receipt_long_outlined,
              label: 'st_orders'.tr(),
              value: '${completed.length}',
              sub: pending.isNotEmpty ? '${pending.length} ${'ts_active'.tr().toLowerCase()}' : null,
              accent: BoColors.terracotta,
            ),
          ),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: _kpiCard(
              icon: Icons.shopping_bag_outlined,
              label: 'st_avg_order'.tr(),
              value: eur(context, avgOrder),
              accent: BoColors.sage,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _kpiCard(
              icon: Icons.check_circle_outline_rounded,
              label: 'st_completion'.tr(),
              value: decided > 0 ? '$completionRate%' : '—',
              sub: cancelled.isNotEmpty ? '${cancelled.length} ${'st_cancelled'.tr().toLowerCase()}' : null,
              accent: TsColors.openGreen,
            ),
          ),
        ]),
        const SizedBox(height: 12),

        // 7-day chart
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_last_7_days'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 14),
              SizedBox(
                height: 140,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    for (final d in days)
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              if (d.rev > 0)
                                Text(
                                  d.rev >= 100 ? d.rev.toStringAsFixed(0) : d.rev.toStringAsFixed(0),
                                  style: const TextStyle(
                                      fontSize: 10, fontWeight: FontWeight.w700, color: BoColors.muted),
                                ),
                              const SizedBox(height: 4),
                              Container(
                                height: maxRev > 0 ? (84 * (d.rev / maxRev)).clamp(6, 84) : 6,
                                decoration: BoxDecoration(
                                  color: maxRev > 0 && d.rev == maxRev
                                      ? TsColors.amber
                                      : (d.rev > 0 ? BoColors.green : BoColors.border),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                d.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    fontSize: 11, fontWeight: FontWeight.w700, color: BoColors.muted),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Breakdown: fulfillment & payment
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_breakdown'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 12),
              _splitBar(
                leftLabel: 'ts_pickup'.tr(),
                leftCount: pickupCount,
                rightLabel: 'ts_delivery'.tr(),
                rightCount: deliveryCount,
              ),
              const SizedBox(height: 14),
              _splitBar(
                leftLabel: 'bo_pay_cash'.tr(),
                leftCount: cashCount,
                rightLabel: 'bo_pay_card'.tr(),
                rightCount: cardCount,
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Top items
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_top_items'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 10),
              if (topItems.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text('st_no_data'.tr(), style: const TextStyle(fontSize: 13.5, color: BoColors.muted)),
                )
              else
                for (var i = 0; i < topItems.take(5).length; i++) ...[
                  if (i > 0) const Divider(height: 16, color: BoColors.border),
                  Row(children: [
                    Container(
                      width: 26,
                      height: 26,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: i == 0 ? TsColors.amber : BoColors.bg,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${i + 1}',
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w900, color: BoColors.green),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        topItems[i].name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text),
                      ),
                    ),
                    Text(
                      '${topItems[i].qty}×',
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: BoColors.muted),
                    ),
                    const SizedBox(width: 10),
                    Text(
                      eur(context, topItems[i].rev),
                      style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: BoColors.green),
                    ),
                  ]),
                ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Community & QR growth
        BoCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('st_growth'.tr(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(
                  child: FutureBuilder<({double avg, int count})>(
                    future: _reviewsFuture,
                    builder: (_, s) {
                      final avg = s.data?.avg ?? 0;
                      final cnt = s.data?.count ?? 0;
                      return _miniStat(
                        icon: Icons.star_rounded,
                        iconColor: TsColors.amber,
                        value: cnt > 0 ? avg.toStringAsFixed(1) : '—',
                        label: '${'st_reviews'.tr()} ($cnt)',
                      );
                    },
                  ),
                ),
                Expanded(
                  child: FutureBuilder<int>(
                    future: _followersFuture,
                    builder: (_, s) => _miniStat(
                      icon: Icons.people_outline_rounded,
                      iconColor: BoColors.green,
                      value: '${s.data ?? 0}',
                      label: 'st_followers'.tr(),
                    ),
                  ),
                ),
                Expanded(
                  child: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: _qrStatsStream,
                    builder: (_, s) {
                      final d = s.data?.data() ?? {};
                      final visits = d['visits'] is Map ? (d['visits']['total'] as num?)?.toInt() ?? 0 : 0;
                      final qOrders = d['orders'] is Map ? (d['orders']['total'] as num?)?.toInt() ?? 0 : 0;
                      return _miniStat(
                        icon: Icons.qr_code_2_rounded,
                        iconColor: BoColors.terracotta,
                        value: '$visits',
                        label: '${'qr_visits'.tr()} ($qOrders ${'qr_orders'.tr().toLowerCase()})',
                      );
                    },
                  ),
                ),
              ]),
            ],
          ),
        ),
      ],
    );
  }

  Widget _kpiCard({
    required IconData icon,
    required String label,
    required String value,
    String? sub,
    required Color accent,
  }) {
    return BoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: accent),
          ),
          const SizedBox(height: 10),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: BoColors.text),
          ),
          const SizedBox(height: 2),
          Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: BoColors.muted)),
          if (sub != null) ...[
            const SizedBox(height: 2),
            Text(sub, style: const TextStyle(fontSize: 11, color: BoColors.muted)),
          ],
        ],
      ),
    );
  }

  Widget _splitBar({
    required String leftLabel,
    required int leftCount,
    required String rightLabel,
    required int rightCount,
  }) {
    final total = leftCount + rightCount;
    final leftFlex = total > 0 ? leftCount : 1;
    final rightFlex = total > 0 ? rightCount : 1;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('$leftLabel: $leftCount',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.text)),
            Text('$rightLabel: $rightCount',
                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.muted)),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: SizedBox(
            height: 10,
            child: Row(
              children: [
                if (leftFlex > 0)
                  Expanded(
                    flex: leftFlex,
                    child: Container(color: total > 0 ? BoColors.green : BoColors.border),
                  ),
                if (rightFlex > 0)
                  Expanded(
                    flex: rightFlex,
                    child: Container(color: total > 0 ? TsColors.amber : BoColors.border.withValues(alpha: 0.5)),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _miniStat({
    required IconData icon,
    required Color iconColor,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Icon(icon, color: iconColor, size: 22),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: BoColors.text)),
        const SizedBox(height: 2),
        Text(label,
            maxLines: 2,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 11, color: BoColors.muted)),
      ],
    );
  }
}
