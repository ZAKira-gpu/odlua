// ─────────────────────────────────────────
// Screen: Order details (seller). Customer, items, note, total, ready time
// adjustments and the next action (Accept / Mark ready / Picked up).
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/seller/new_order_alert_screen.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_order_status_screen.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';

(String, Color, Color) tasteStatusPill(TasteOrder o) {
  if (o.isExpired) return ('ts_st_pill_expired'.tr(), BoColors.border, BoColors.muted);
  return switch (o.status) {
    TasteOrderStatus.pending => ('ts_st_pill_new'.tr(), TsColors.amber, BoColors.green),
    TasteOrderStatus.accepted => ('ts_st_pill_accepted'.tr(), BoColors.green, Colors.white),
    TasteOrderStatus.preparing => ('ts_st_pill_preparing'.tr(), BoColors.terracotta, Colors.white),
    TasteOrderStatus.ready => ('ts_st_pill_ready'.tr(), TsColors.openGreen, Colors.white),
    TasteOrderStatus.completed => ('ts_st_pill_done'.tr(), BoColors.green, Colors.white),
    TasteOrderStatus.notPickedUp => ('ts_st_pill_not_picked'.tr(), TsColors.red, Colors.white),
    _ => ('ts_st_pill_cancelled'.tr(), BoColors.border, BoColors.muted),
  };
}

class SellerOrderDetailsScreen extends StatefulWidget {
  final String orderId;
  final int defaultMinutes;
  const SellerOrderDetailsScreen({super.key, required this.orderId, this.defaultMinutes = 20});

  @override
  State<SellerOrderDetailsScreen> createState() => _SellerOrderDetailsScreenState();
}

class _SellerOrderDetailsScreenState extends State<SellerOrderDetailsScreen> {
  late final Stream<TasteOrder?> _order = TasteService.instance.watchOrder(widget.orderId);
  bool _busy = false;

  Future<void> _run(Future<void> Function() f) async {
    setState(() => _busy = true);
    try {
      await f();
    } catch (_) {
      if (mounted) boSnack(context, 'ts_action_failed'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TasteOrder?>(
      stream: _order,
      builder: (context, s) {
        final o = s.data;
        return Scaffold(
          backgroundColor: BoColors.bg,
          body: Column(
            children: [
              TsTopBar(
                title: o == null ? '' : 'ts_order_n'.tr(args: [o.numberLabel]),
                centerTitle: true,
                trailing: o == null
                    ? null
                    : TsOutlineButton(
                        label: 'ts_chat'.tr(),
                        icon: Icons.chat_bubble_outline_rounded,
                        onTap: () => openTasteChat(context, otherId: o.customerId, name: o.customerName),
                      ),
              ),
              Expanded(
                child: o == null
                    ? Center(
                        child: s.connectionState == ConnectionState.waiting
                            ? const CircularProgressIndicator(color: BoColors.green)
                            : Text('ts_order_not_found'.tr()))
                    : _body(o),
              ),
              if (o != null) _actions(o),
            ],
          ),
        );
      },
    );
  }

  Widget _body(TasteOrder o) {
    final pill = tasteStatusPill(o);
    final when = o.scheduledFor != null ? 'ts_scheduled_for'.tr(args: [hhmm(o.scheduledFor)]) : '';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
      children: [
        BoCard(
          child: Row(
            children: [
              TsAvatar(image: '', initial: o.customerName.isEmpty ? '?' : o.customerName.substring(0, 1).toUpperCase(), size: 46),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(o.customerName,
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
                    Text(
                      [
                        o.isDelivery ? 'ts_delivery'.tr() : 'ts_pickup'.tr(),
                        'bo_pay_${o.paymentMethod}'.tr(),
                        'ts_ordered_at'.tr(args: [hhmm(o.createdAt)]),
                        if (when.isNotEmpty) when,
                      ].join(' · '),
                      style: const TextStyle(fontSize: 13, color: BoColors.muted),
                    ),
                  ],
                ),
              ),
              TsPill(label: pill.$1, bg: pill.$2, fg: pill.$3),
            ],
          ),
        ),
        if (o.isDelivery && o.deliveryAddress.isNotEmpty) ...[
          const SizedBox(height: 10),
          BoCard(
            child: Row(children: [
              const Icon(Icons.location_on_outlined, color: BoColors.terracotta),
              const SizedBox(width: 10),
              Expanded(child: Text(o.deliveryAddress, style: const TextStyle(color: BoColors.text))),
            ]),
          ),
        ],
        const SizedBox(height: 12),
        BoCard(
          child: Column(
            children: [
              for (final i in o.items) ...[
                Row(
                  children: [
                    TsImage(url: i.image, width: 52, height: 52, radius: BorderRadius.circular(10)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('${i.qty}× ${i.name}',
                              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                          if (i.size.isNotEmpty || i.note.isNotEmpty)
                            Text([i.size, if (i.note.isNotEmpty) '“${i.note}”'].where((e) => e.isNotEmpty).join(' · '),
                                style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                        ],
                      ),
                    ),
                    Text(eur(context, i.total), style: const TextStyle(color: BoColors.text)),
                  ],
                ),
                const SizedBox(height: 10),
              ],
              if (o.note.isNotEmpty) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: TsColors.noteBg, borderRadius: BorderRadius.circular(10)),
                  child: Text('📝 ${o.note}', style: const TextStyle(fontSize: 13.5, color: TsColors.warnText)),
                ),
                const SizedBox(height: 10),
              ],
              const Divider(height: 1, color: BoColors.border),
              const SizedBox(height: 10),
              if (o.deliveryFee > 0)
                Row(children: [
                  Expanded(child: Text('ts_delivery'.tr(), style: const TextStyle(color: BoColors.muted))),
                  Text(eur(context, o.deliveryFee)),
                ]),
              Row(
                children: [
                  Expanded(
                    child: Text('ts_total'.tr(),
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                  ),
                  Text(eur(context, o.total),
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                ],
              ),
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text('ts_payment_at_shop'.tr(), style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
              ),
            ],
          ),
        ),
        if (!o.isDiscover &&
            o.readyAt != null &&
            (o.status == TasteOrderStatus.accepted || o.status == TasteOrderStatus.preparing)) ...[
          const SizedBox(height: 12),
          BoCard(
            child: Row(
              children: [
                Expanded(
                  child: Text('ts_ready_at_notified'.tr(args: [hhmm(o.readyAt)]),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text)),
                ),
                TsOutlineButton(
                    label: '+5 min', onTap: _busy ? null : () => _run(() => TasteService.instance.addMinutes(o, 5))),
                const SizedBox(width: 6),
                TsOutlineButton(
                    label: '+10 min', onTap: _busy ? null : () => _run(() => TasteService.instance.addMinutes(o, 10))),
              ],
            ),
          ),
        ],
        if (!o.isDelivery && o.pickupCode.isNotEmpty && o.isActive) ...[
          const SizedBox(height: 12),
          Text('ts_code_hint'.tr(args: [o.pickupCode]),
              textAlign: TextAlign.center, style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
        ],
      ],
    );
  }

  Widget _actions(TasteOrder o) {
    Widget wrap(Widget child, [String? footer]) => Container(
          color: BoColors.card,
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: SafeArea(
            top: false,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              child,
              if (footer != null) ...[
                const SizedBox(height: 6),
                Text(footer, style: const TextStyle(fontSize: 12, color: BoColors.muted)),
              ],
            ]),
          ),
        );

    if (o.status == TasteOrderStatus.pending && !o.isExpired) {
      return wrap(BoPrimaryButton(
        label: 'ts_open_to_accept'.tr(),
        color: BoColors.terracotta,
        onPressed: () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => NewOrderAlertScreen(order: o, defaultMinutes: widget.defaultMinutes)),
        ),
      ));
    }
    if (o.status == TasteOrderStatus.accepted) {
      return wrap(
        BoPrimaryButton(
          label: 'ts_start_preparing'.tr(),
          color: BoColors.terracotta,
          loading: _busy,
          onPressed: () => _run(() => TasteService.instance.startPreparing(o)),
        ),
      );
    }
    if (o.status == TasteOrderStatus.preparing) {
      return wrap(
        BoPrimaryButton(
          label: o.isDelivery ? 'ts_mark_on_way'.tr() : 'ts_mark_ready'.tr(),
          color: BoColors.terracotta,
          loading: _busy,
          onPressed: () => _run(() => TasteService.instance.markReady(o)),
        ),
        'ts_then_customer_confirms'.tr(),
      );
    }
    if (o.status == TasteOrderStatus.ready) {
      return wrap(Row(
        children: [
          Expanded(
            child: SizedBox(
              height: 54,
              child: OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        final ok = await tsConfirm(context,
                            title: 'ts_not_picked'.tr(), message: 'ts_not_picked_msg'.tr(), confirm: 'ts_not_picked'.tr());
                        if (ok) _run(() => TasteService.instance.markNotPickedUp(o));
                      },
                style: OutlinedButton.styleFrom(
                  side: const BorderSide(color: BoColors.border),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                ),
                child: Text(o.isDelivery ? 'ts_not_delivered'.tr() : 'ts_not_picked'.tr(),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: BoColors.text)),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              height: 54,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: BoColors.bg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Text('ts_waiting_customer_confirm'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: BoColors.muted)),
            ),
          ),
        ],
      ));
    }
    return const SizedBox.shrink();
  }
}
