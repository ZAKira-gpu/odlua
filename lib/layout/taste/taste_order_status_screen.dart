// ─────────────────────────────────────────
// Screen: Order status (customer). Live timeline, pickup card, pickup code.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_review_screen.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:url_launcher/url_launcher.dart';

void openTasteChat(BuildContext context, {required String otherId, required String name, String image = ''}) {
  final me = FirebaseAuth.instance.currentUser?.uid ?? '';
  if (me.isEmpty || me == otherId) return;
  Navigator.push(
    context,
    MaterialPageRoute(
      builder: (_) => ChatConversationScreen(
        chatId: ChatRepository().generateChatId(me, otherId),
        recipientId: otherId,
        recipientName: name,
        recipientImage: image,
      ),
    ),
  );
}

class TasteOrderStatusScreen extends StatefulWidget {
  final String orderId;
  const TasteOrderStatusScreen({super.key, required this.orderId});

  @override
  State<TasteOrderStatusScreen> createState() => _TasteOrderStatusScreenState();
}

class _TasteOrderStatusScreenState extends State<TasteOrderStatusScreen> {
  late final Stream<TasteOrder?> _order = TasteService.instance.watchOrder(widget.orderId);

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<TasteOrder?>(
      stream: _order,
      builder: (context, s) {
        final o = s.data;
        return Scaffold(
          backgroundColor: BoColors.bg,
          body: SafeArea(
            child: o == null
                ? Center(
                    child: s.connectionState == ConnectionState.waiting
                        ? const CircularProgressIndicator(color: BoColors.green)
                        : Text('ts_order_not_found'.tr()),
                  )
                : _body(o),
          ),
        );
      },
    );
  }

  Widget _body(TasteOrder o) {
    final cancelled = o.status == TasteOrderStatus.cancelled || o.isExpired;
    final (String title, String sub, String emoji) = switch (o.status) {
      _ when o.isExpired => ('ts_st_expired'.tr(args: [o.kitchenName]), bizKey('ts_st_expired_sub', o.isDiscover).tr(), '⌛'),
      TasteOrderStatus.pending => (
          'ts_st_pending'.tr(args: [o.kitchenName]),
          o.isDiscover ? 'ts_st_pending_sub_biz'.tr() : 'ts_st_pending_sub'.tr(args: [hhmm(o.acceptDeadline)]),
          '🧾'
        ),
      TasteOrderStatus.accepted => (
          'ts_st_accepted'.tr(args: [o.kitchenName]),
          o.readyAt != null ? 'ts_ready_at'.tr(args: [hhmm(o.readyAt)]) : '',
          '👍'
        ),
      TasteOrderStatus.preparing => (
          'ts_st_preparing'.tr(args: [o.kitchenName]),
          o.readyAt != null ? 'ts_ready_at'.tr(args: [hhmm(o.readyAt)]) : '',
          '🍲'
        ),
      TasteOrderStatus.ready => (
          o.isDelivery ? 'ts_st_ready_delivery'.tr() : 'ts_st_ready'.tr(),
          o.isDelivery ? '' : 'ts_show_code'.tr(),
          '🛍️'
        ),
      TasteOrderStatus.completed => ('ts_st_completed'.tr(), 'ts_st_completed_sub'.tr(), '✅'),
      TasteOrderStatus.notPickedUp => ('ts_st_not_picked'.tr(), bizKey('ts_st_not_picked_sub', o.isDiscover).tr(), '⚠️'),
      _ => (
          'ts_st_cancelled'.tr(),
          o.cancelledBy == 'chef' ? 'ts_st_declined_sub'.tr(args: [o.kitchenName]) : '',
          '✖️'
        ),
    };

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        Row(
          children: [
            BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.maybePop(context)),
            const Spacer(),
            TsOutlineButton(
              label: 'ts_chat_with'.tr(args: [o.kitchenName]),
              icon: Icons.chat_bubble_outline_rounded,
              onTap: () => openTasteChat(context, otherId: o.chefId, name: o.kitchenName, image: o.kitchenImage),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Center(
          child: Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: BoColors.tasteTint,
              border: Border.all(color: cancelled ? BoColors.border : BoColors.terracotta, width: 4),
            ),
            alignment: Alignment.center,
            child: Text(emoji, style: const TextStyle(fontSize: 44)),
          ),
        ),
        const SizedBox(height: 16),
        Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: BoColors.text)),
        if (sub.isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(sub,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.terracotta)),
        ],
        const SizedBox(height: 20),
        if (!cancelled) BoCard(child: _timeline(o)),
        // The customer closes the order once the food is in their hands.
        if (o.status == TasteOrderStatus.ready) ...[
          const SizedBox(height: 14),
          BoPrimaryButton(
            label: o.isDelivery ? 'ts_confirm_delivered'.tr() : 'ts_confirm_picked'.tr(),
            onPressed: () async {
              final ok = await tsConfirm(context,
                  title: o.isDelivery ? 'ts_confirm_delivered'.tr() : 'ts_confirm_picked'.tr(),
                  message: 'ts_confirm_receipt_msg'.tr(),
                  confirm: 'ts_confirm'.tr());
              if (!ok) return;
              try {
                await TasteService.instance.markPickedUp(o, by: 'customer');
              } catch (_) {
                if (mounted) boSnack(context, 'ts_action_failed'.tr());
              }
            },
          ),
        ],
        if (o.status == TasteOrderStatus.completed && !o.reviewed) ...[
          const SizedBox(height: 14),
          BoPrimaryButton(
            label: 'ts_rate_order'.tr(),
            color: BoColors.terracotta,
            onPressed: () =>
                Navigator.push(context, MaterialPageRoute(builder: (_) => TasteReviewScreen(order: o))),
          ),
        ],
        const SizedBox(height: 14),
        if (!o.isDelivery)
          BoCard(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ts_pickup_at'.tr(args: [o.kitchenName]),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                      Text(o.kitchenAddress, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                    ],
                  ),
                ),
                if (o.kitchenLat != null && o.kitchenLng != null)
                  TsSmallButton(
                    label: 'ts_directions'.tr(),
                    onTap: () => launchUrl(
                      Uri.parse(
                          'https://www.google.com/maps/dir/?api=1&destination=${o.kitchenLat},${o.kitchenLng}'),
                      mode: LaunchMode.externalApplication,
                    ),
                  ),
              ],
            ),
          )
        else
          BoCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('ts_delivery_to'.tr(),
                    style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                Text(o.deliveryAddress, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
              ],
            ),
          ),
        if (!cancelled && !o.isDelivery && o.pickupCode.isNotEmpty) ...[
          const SizedBox(height: 14),
          TsDashedBox(
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('ts_pickup_code'.tr(),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w800, color: BoColors.text)),
                      Text('ts_pickup_code_sub'.tr(), style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                    ],
                  ),
                ),
                Text(o.pickupCode.split('').join(' '),
                    style: const TextStyle(
                        fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: 2, color: BoColors.text)),
              ],
            ),
          ),
        ],
        const SizedBox(height: 16),
        Text(
          '${o.itemNames} · ${eur(context, o.total)} · ${'ts_pay_at'.tr(args: [o.kitchenName])}',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: BoColors.muted),
        ),
        if (o.status == TasteOrderStatus.pending && !o.isExpired) ...[
          const SizedBox(height: 10),
          Center(
            child: TextButton(
              onPressed: () async {
                final ok = await tsConfirm(context,
                    title: 'ts_cancel_order'.tr(), message: bizKey('ts_cancel_order_msg', o.isDiscover).tr(), confirm: 'ts_cancel_order'.tr());
                if (ok) await TasteService.instance.declineOrder(o, by: 'customer');
              },
              child: Text('ts_cancel_order'.tr(), style: const TextStyle(color: TsColors.red)),
            ),
          ),
        ],
      ],
    );
  }

  Widget _timeline(TasteOrder o) {
    const order = [
      TasteOrderStatus.pending,
      TasteOrderStatus.accepted,
      TasteOrderStatus.preparing,
      TasteOrderStatus.ready,
      TasteOrderStatus.completed,
    ];
    final idx = o.status == TasteOrderStatus.notPickedUp ? 3 : order.indexOf(o.status);
    final steps = <(String, String)>[
      ('ts_tl_sent'.tr(), hhmm(o.createdAt)),
      ('ts_tl_accepted'.tr(args: [o.kitchenName]), o.acceptedAt != null ? hhmm(o.acceptedAt) : ''),
      (
        'ts_tl_preparing'.tr(),
        o.preparingAt != null
            ? hhmm(o.preparingAt)
            : (o.readyAt != null ? 'ts_tl_ready_approx'.tr(args: [hhmm(o.readyAt)]) : '')
      ),
      (o.isDelivery ? 'ts_tl_on_way'.tr() : 'ts_tl_ready'.tr(), o.readyMarkedAt != null ? hhmm(o.readyMarkedAt) : ''),
      (o.isDelivery ? 'ts_tl_delivered'.tr() : 'ts_tl_picked'.tr(), o.completedAt != null ? hhmm(o.completedAt) : ''),
    ];
    // Steps map 1:1 to statuses: sent, accepted, preparing, ready/on the way, picked up/delivered.
    bool done(int i) => i == 0 || idx >= i;
    bool current(int i) => done(i) && (i == steps.length - 1 || !done(i + 1));
    return Column(
      children: [
        for (var i = 0; i < steps.length; i++)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 24,
                  child: Column(
                    children: [
                      Container(
                        width: 18,
                        height: 18,
                        margin: const EdgeInsets.only(top: 2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: done(i) ? (current(i) ? BoColors.terracotta : BoColors.green) : BoColors.card,
                          border: Border.all(color: done(i) ? Colors.transparent : BoColors.border, width: 2),
                        ),
                        child: done(i) && !current(i)
                            ? const Icon(Icons.check_rounded, size: 12, color: Colors.white)
                            : null,
                      ),
                      if (i < steps.length - 1)
                        Expanded(
                          child: Container(width: 2, color: done(i + 1) ? BoColors.green : BoColors.border),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(steps[i].$1,
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: current(i) ? FontWeight.w800 : FontWeight.w600,
                                color: done(i) ? BoColors.text : BoColors.muted,
                              )),
                        ),
                        Text(steps[i].$2, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
