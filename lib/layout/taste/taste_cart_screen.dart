// ─────────────────────────────────────────
// Screen: Your order (cart). One order = one kitchen.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/taste/taste_models.dart' show bizKey;
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_checkout_screen.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/location/location_services.dart';

class TasteCartScreen extends StatefulWidget {
  const TasteCartScreen({super.key});

  @override
  State<TasteCartScreen> createState() => _TasteCartScreenState();
}

class _TasteCartScreenState extends State<TasteCartScreen> {
  final _cart = TasteCart.instance;
  late final _note = TextEditingController(text: _cart.note);

  @override
  void initState() {
    super.initState();
    _cart.addListener(_onCart);
  }

  @override
  void dispose() {
    _cart.removeListener(_onCart);
    _note.dispose();
    super.dispose();
  }

  void _onCart() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final k = _cart.kitchen;
    String sub = k?.name ?? '';
    if (k != null) {
      final p = LocationService().currentPosition;
      final d = k.distanceFrom((p?['latitude'] as num?)?.toDouble(), (p?['longitude'] as num?)?.toDouble());
      if (d != null) sub = '$sub · ${kmLabel(d)}';
    }
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: Column(
        children: [
          TsTopBar(title: 'ts_your_order'.tr(), subtitle: sub, centerTitle: true),
          Expanded(
            child: _cart.isEmpty || k == null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text('ts_cart_empty'.tr(),
                          textAlign: TextAlign.center, style: const TextStyle(color: BoColors.muted, fontSize: 15)),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                    children: [
                      for (final l in List.of(_cart.lines)) ...[
                        BoCard(
                          child: Row(
                            children: [
                              TsImage(url: l.dish.image, width: 64, height: 64, radius: BorderRadius.circular(12)),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(l.dish.name,
                                        style: const TextStyle(
                                            fontSize: 16, fontWeight: FontWeight.w800, color: BoColors.text)),
                                    if (l.size != null || l.note.isNotEmpty)
                                      Text(
                                        [if (l.size != null) l.size!.label, if (l.note.isNotEmpty) '“${l.note}”']
                                            .join(' · '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 12.5, color: BoColors.muted),
                                      ),
                                    const SizedBox(height: 4),
                                    Text(eur(context, l.total),
                                        style: const TextStyle(
                                            fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                                  ],
                                ),
                              ),
                              TsStepper(value: l.qty, onChanged: (v) => _cart.setQty(l, v)),
                            ],
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: TextButton.icon(
                          onPressed: () => Navigator.pop(context),
                          icon: const Icon(Icons.add_rounded, color: BoColors.terracotta),
                          label: Text('ts_add_more_from'.tr(args: [k.name]),
                              style: const TextStyle(color: BoColors.terracotta, fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text('ts_note_for'.tr(args: [k.name]),
                          style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                      const SizedBox(height: 8),
                      TextField(
                        controller: _note,
                        maxLength: 200,
                        maxLines: 2,
                        onChanged: (v) => _cart.note = v,
                        decoration: tsInputDecoration(bizKey('ts_note_order_hint', k.isDiscover).tr()),
                      ),
                      const SizedBox(height: 12),
                      BoCard(
                        child: Column(
                          children: [
                            _sumRow('ts_items'.tr(), eur(context, _cart.total)),
                            const SizedBox(height: 8),
                            _sumRow('ts_pickup'.tr(), 'ts_free'.tr()),
                          ],
                        ),
                      ),
                      const SizedBox(height: 14),
                      Text(bizKey('ts_one_kitchen_hint', k.isDiscover).tr(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 12.5, color: BoColors.muted, height: 1.35)),
                    ],
                  ),
          ),
          if (!_cart.isEmpty && k != null)
            Container(
              color: BoColors.card,
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: SafeArea(
                top: false,
                child: BoPrimaryButton(
                  label: 'ts_go_checkout'.tr(args: [eur(context, _cart.total)]),
                  onPressed: () {
                    _cart.note = _note.text;
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const TasteCheckoutScreen()));
                  },
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _sumRow(String a, String b) => Row(
        children: [
          Expanded(child: Text(a, style: const TextStyle(fontSize: 14.5, color: BoColors.muted))),
          Text(b, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w700, color: BoColors.text)),
        ],
      );
}

