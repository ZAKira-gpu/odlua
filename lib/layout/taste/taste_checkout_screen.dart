// ─────────────────────────────────────────
// Screen: Checkout — pickup / delivery, when, payment, send order.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_order_status_screen.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/location/location_services.dart';

class TasteCheckoutScreen extends StatefulWidget {
  const TasteCheckoutScreen({super.key});

  @override
  State<TasteCheckoutScreen> createState() => _TasteCheckoutScreenState();
}

class _TasteCheckoutScreenState extends State<TasteCheckoutScreen> {
  final _cart = TasteCart.instance;
  final _address = TextEditingController();
  String _mode = 'pickup';
  String _pay = 'cash';
  DateTime? _later;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    final k = _cart.kitchen;
    if (k != null && !k.offersPickup && k.offersDelivery) _mode = 'delivery';
    if (k != null && k.payments.isNotEmpty && !k.payments.contains('cash')) {
      _pay = k.payments.first;
    }
    _prefillAddress();
  }

  Future<void> _prefillAddress() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return;
    try {
      final d = await FirebaseFirestore.instance.collection('users').doc(uid).get();
      final a = d.data()?['defaultAddress'] ?? d.data()?['exactLocation'];
      if (a is Map && mounted && _address.text.isEmpty) {
        final street = [a['streetName'], a['buildingNumber']].where((e) => e != null && '$e'.isNotEmpty).join(' ');
        final city = [a['postalCode'], a['city']].where((e) => e != null && '$e'.isNotEmpty).join(' ');
        final line = [street, city].where((e) => e.isNotEmpty).join(', ');
        _address.text = line.isNotEmpty ? line : (a['formattedAddress'] ?? '').toString();
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    _address.dispose();
    super.dispose();
  }

  double get _fee => _mode == 'delivery' ? (_cart.kitchen?.deliveryFee ?? 0) : 0;
  double get _total => _cart.total + _fee;

  Future<void> _pickLater(TasteKitchen k) async {
    final earliest = DateTime.now().add(Duration(minutes: k.currentPrepMinutes + 10));
    final t = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_later ?? earliest),
    );
    if (t == null || !mounted) return;
    final now = DateTime.now();
    final at = DateTime(now.year, now.month, now.day, t.hour, t.minute);
    if (at.isBefore(earliest)) {
      boSnack(context, 'ts_later_too_soon'.tr(args: [hhmm(earliest)]));
      return;
    }
    if (k.followHours && !k.withinHours(at)) {
      boSnack(context, 'ts_later_outside_hours'.tr());
      return;
    }
    setState(() => _later = at);
  }

  Future<void> _send(TasteKitchen k) async {
    if (FirebaseAuth.instance.currentUser == null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      return;
    }
    if (FirebaseAuth.instance.currentUser!.uid == k.id) {
      boSnack(context, bizKey('ts_own_kitchen', k.isDiscover).tr());
      return;
    }
    if (!k.isOpenNow) {
      boSnack(context, bizKey('ts_kitchen_closed_order', k.isDiscover).tr());
      return;
    }
    if (_mode == 'delivery') {
      if (_address.text.trim().length < 5) {
        boSnack(context, 'ts_enter_address'.tr());
        return;
      }
      if (k.minOrder > 0 && _cart.total < k.minOrder) {
        boSnack(context, 'ts_min_order'.tr(args: [eur(context, k.minOrder)]));
        return;
      }
    }
    setState(() => _sending = true);
    try {
      final id = await TasteService.instance.placeOrder(
        kitchen: k,
        lines: List.of(_cart.lines),
        note: _cart.note,
        fulfillment: _mode,
        deliveryAddress: _address.text.trim(),
        scheduledFor: _later,
        paymentMethod: _pay,
      );
      _cart.clear();
      if (!mounted) return;
      // Close checkout + cart, then show the live order status.
      var popped = 0;
      final nav = Navigator.of(context);
      nav.popUntil((r) => r.isFirst || popped++ >= 2);
      nav.push(MaterialPageRoute(builder: (_) => TasteOrderStatusScreen(orderId: id)));
    } catch (e) {
      if (mounted) boSnack(context, 'ts_order_failed'.tr());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final k = _cart.kitchen;
    if (k == null || _cart.isEmpty) {
      return Scaffold(
        backgroundColor: BoColors.bg,
        body: Column(children: [
          TsTopBar(title: 'ts_checkout'.tr(), centerTitle: true),
          Expanded(child: Center(child: Text('ts_cart_empty'.tr()))),
        ]),
      );
    }
    final p = LocationService().currentPosition;
    final dist = k.distanceFrom((p?['latitude'] as num?)?.toDouble(), (p?['longitude'] as num?)?.toDouble());
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: Column(
        children: [
          TsTopBar(title: 'ts_checkout'.tr(), centerTitle: true),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              children: [
                _segmented(k),
                if (!k.offersDelivery) ...[
                  const SizedBox(height: 6),
                  Text('ts_no_delivery'.tr(args: [k.name]),
                      style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                ],
                const SizedBox(height: 14),
                if (_mode == 'pickup')
                  BoCard(
                    padding: EdgeInsets.zero,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const TsMapPreview(height: 110),
                        Padding(
                          padding: const EdgeInsets.all(14),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(k.name,
                                        style: const TextStyle(
                                            fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                                    Text(k.addressLine,
                                        style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                                  ],
                                ),
                              ),
                              if (dist != null)
                                Text(kmLabel(dist),
                                    style: const TextStyle(fontWeight: FontWeight.w700, color: BoColors.muted)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else ...[
                  Text('ts_delivery_address'.tr(), style: _h),
                  const SizedBox(height: 8),
                  TextField(controller: _address, maxLines: 2, decoration: tsInputDecoration('ts_delivery_address_hint'.tr())),
                  const SizedBox(height: 6),
                  Text(
                    'ts_delivery_info'.tr(args: [
                      k.deliveryRadiusKm.toStringAsFixed(0),
                      eur(context, k.deliveryFee),
                      eur(context, k.minOrder),
                    ]),
                    style: const TextStyle(fontSize: 12.5, color: BoColors.muted),
                  ),
                ],
                const SizedBox(height: 20),
                Text('ts_when'.tr(), style: _h),
                const SizedBox(height: 8),
                TsOptionCard(
                  selected: _later == null,
                  onTap: () => setState(() => _later = null),
                  child: _optRow(_later == null, 'ts_asap'.tr(), 'ts_ready_in'.tr(args: ['${k.currentPrepMinutes}'])),
                ),
                const SizedBox(height: 8),
                TsOptionCard(
                  selected: _later != null,
                  onTap: () => _pickLater(k),
                  child: _optRow(
                    _later != null,
                    'ts_schedule_later'.tr(),
                    _later != null ? 'ts_ready_at'.tr(args: [hhmm(_later)]) : null,
                  ),
                ),
                const SizedBox(height: 20),
                Text('ts_payment'.tr(), style: _h),
                const SizedBox(height: 8),
                _payOption(k, 'cash', Icons.payments_outlined),
                const SizedBox(height: 8),
                _payOption(k, 'card', Icons.credit_card_rounded),
                const SizedBox(height: 20),
                BoCard(
                  child: Column(
                    children: [
                      _sumRow('ts_items'.tr(), eur(context, _cart.total)),
                      const SizedBox(height: 6),
                      _sumRow(_mode == 'delivery' ? 'ts_delivery'.tr() : 'ts_pickup'.tr(),
                          _fee > 0 ? eur(context, _fee) : 'ts_free'.tr()),
                      const Divider(height: 20, color: BoColors.border),
                      Row(
                        children: [
                          Expanded(child: Text('ts_total'.tr(), style: _h)),
                          Text(eur(context, _total), style: _h),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Container(
            color: BoColors.card,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: SafeArea(
              top: false,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  BoPrimaryButton(
                    label: 'ts_send_order'.tr(args: [eur(context, _total)]),
                    loading: _sending,
                    onPressed: () => _send(k),
                  ),
                  if (!k.isDiscover) ...[
                    const SizedBox(height: 6),
                    Text('ts_confirms_within'.tr(args: [k.name, '$kAcceptWindowMinutes']),
                        style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _h = TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text);

  Widget _payOption(TasteKitchen k, String method, IconData icon) {
    final accepted = k.payments.isEmpty || k.payments.contains(method);
    final sel = _pay == method;
    final when = _mode == 'delivery' ? 'ts_pay_on_delivery'.tr() : 'ts_pay_on_pickup'.tr();
    return Opacity(
      opacity: accepted ? 1 : 0.5,
      child: TsOptionCard(
        selected: sel && accepted,
        onTap: accepted ? () => setState(() => _pay = method) : null,
        child: Row(
          children: [
            tsRadioDot(sel && accepted),
            const SizedBox(width: 12),
            Icon(icon, color: BoColors.text, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('bo_pay_$method'.tr(),
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                  Text(accepted ? when : 'ts_pay_not_accepted'.tr(args: [k.name]),
                      style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _segmented(TasteKitchen k) {
    Widget seg(String mode, String label) {
      final sel = _mode == mode;
      final enabled = mode == 'delivery' ? k.offersDelivery : k.offersPickup;
      return Expanded(
        child: GestureDetector(
          onTap: enabled ? () => setState(() => _mode = mode) : null,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            padding: const EdgeInsets.symmetric(vertical: 11),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: sel ? BoColors.green : Colors.transparent,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: sel ? Colors.white : (enabled ? BoColors.text : BoColors.muted.withValues(alpha: 0.5)))),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: BoColors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: BoColors.border),
      ),
      child: Row(children: [
        seg('pickup', 'ts_pickup'.tr()),
        seg('delivery', 'ts_delivery'.tr()),
      ]),
    );
  }

  Widget _optRow(bool sel, String title, String? sub) => Row(
        children: [
          tsRadioDot(sel),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                if (sub != null && sub.isNotEmpty)
                  Text(sub, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
              ],
            ),
          ),
        ],
      );

  Widget _sumRow(String a, String b) => Row(
        children: [
          Expanded(child: Text(a, style: const TextStyle(fontSize: 14.5, color: BoColors.muted))),
          Text(b, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: BoColors.text)),
        ],
      );
}
