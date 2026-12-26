// ─────────────────────────────────────────
// Dish sheet: photo, description, allergens (with a warning when they match
// the customer's allergy list), size options, kitchen note and quantity.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/chat/widgets/full_screen_image_viewer.dart';
import 'package:share_plus/share_plus.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/helpers/qr_link_service.dart';

const kAllergenKeys = [
  'gluten', 'dairy', 'eggs', 'peanuts', 'tree_nuts', 'soy', 'fish', //
  'shellfish', 'molluscs', 'sesame', 'mustard', 'celery', 'sulfites', 'lupin',
];

String allergenLabel(String key) => 'allergen_$key'.tr();

/// Shares a menu item with a link to the seller's page.
Future<void> shareTasteDish(TasteKitchen k, TasteDish d) {
  final url = QrLinkService.profileLinkFor(k.id, slug: (k.raw['qrSlug'] ?? '').toString());
  return Share.share(
    '${'ts_share_dish_text'.tr(args: [d.name, k.name])}\n$url',
    subject: d.name,
  );
}

Future<void> showDishSheet(BuildContext context, {required TasteKitchen kitchen, required TasteDish dish}) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: BoColors.card,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    clipBehavior: Clip.antiAlias,
    builder: (_) => _DishSheet(kitchen: kitchen, dish: dish),
  );
}

class _DishSheet extends StatefulWidget {
  final TasteKitchen kitchen;
  final TasteDish dish;
  const _DishSheet({required this.kitchen, required this.dish});

  @override
  State<_DishSheet> createState() => _DishSheetState();
}

class _DishSheetState extends State<_DishSheet> {
  final _note = TextEditingController();
  int _qty = 1;
  int _size = 0; // 0 = regular
  List<String> _mine = const [];

  @override
  void initState() {
    super.initState();
    TasteService.instance.myAllergies().then((a) {
      if (mounted) setState(() => _mine = a);
    });
  }

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  DishOption? get _option => _size == 0 ? null : widget.dish.sizes[_size - 1];
  double get _unit => widget.dish.price + (_option?.extra ?? 0);

  @override
  Widget build(BuildContext context) {
    final d = widget.dish;
    final matches = d.allergens.where(_mine.contains).toList();
    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: EdgeInsets.zero,
            children: [
              Stack(
                children: [
                  GestureDetector(
                    onTap: d.images.isEmpty ? null : () => openImageViewer(context, d.images),
                    child: TsImage(url: d.image, height: 260, width: double.infinity),
                  ),
                  if (d.images.isNotEmpty)
                    PositionedDirectional(
                      bottom: 12,
                      end: 14,
                      child: BoCircleButton(
                          icon: Icons.zoom_out_map_rounded, onTap: () => openImageViewer(context, d.images)),
                    ),
                  PositionedDirectional(
                    top: 14,
                    end: 14,
                    child: BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
                  ),
                  PositionedDirectional(
                    top: 14,
                    start: 14,
                    child: BoCircleButton(
                      icon: Icons.ios_share_rounded,
                      onTap: () => shareTasteDish(widget.kitchen, d),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(d.name,
                        style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: BoColors.text)),
                    const SizedBox(height: 4),
                    Text(eur(context, d.price),
                        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
                    if (d.description.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(d.description,
                          style: const TextStyle(fontSize: 14.5, color: BoColors.muted, height: 1.4)),
                    ],
                    if (d.portionInfo.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(d.portionInfo, style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                    ],
                    const SizedBox(height: 16),
                    _allergenBox(d, matches),
                    if (d.sizes.isNotEmpty) ...[
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          Expanded(
                            child: Text('ts_size'.tr(),
                                style: const TextStyle(
                                    fontSize: 17, fontWeight: FontWeight.w800, color: BoColors.text)),
                          ),
                          TsPill(label: 'ts_required'.tr(), bg: BoColors.bg, fg: BoColors.muted),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _sizeRow(0, 'ts_regular'.tr(), null),
                      for (var i = 0; i < d.sizes.length; i++)
                        _sizeRow(i + 1, d.sizes[i].label, d.sizes[i].extra),
                    ],
                    const SizedBox(height: 18),
                    Text(bizKey('ts_note_kitchen', widget.kitchen.isDiscover).tr(),
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _note,
                      maxLength: 140,
                      decoration: InputDecoration(
                        hintText: 'ts_note_kitchen_hint'.tr(),
                        counterText: '',
                        filled: true,
                        fillColor: BoColors.card,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: BoColors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(color: BoColors.border),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Container(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + MediaQuery.of(context).viewInsets.bottom),
          decoration: const BoxDecoration(
            color: BoColors.card,
            border: Border(top: BorderSide(color: BoColors.border)),
          ),
          child: SafeArea(
            top: false,
            child: Row(
              children: [
                TsStepper(value: _qty, min: 1, large: true, onChanged: (v) => setState(() => _qty = v)),
                const SizedBox(width: 12),
                Expanded(
                  child: BoPrimaryButton(
                    label: 'ts_add_to_order'.tr(args: [eur(context, _unit * _qty)]),
                    onPressed: () {
                      TasteCart.instance.add(widget.kitchen, d, size: _option, qty: _qty, note: _note.text);
                      Navigator.pop(context);
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _allergenBox(TasteDish d, List<String> matches) {
    final text = d.allergens.isEmpty
        ? 'contains_none_14_allergens'.tr()
        : '${'ts_allergens'.tr()}: ${d.allergens.map(allergenLabel).join(', ')}';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: BoColors.bg,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: BoColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(text, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: BoColors.text)),
          if (matches.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              '⚠ ${'ts_allergen_on_list'.tr(args: [matches.map(allergenLabel).join(', ')])}',
              style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: TsColors.red),
            ),
          ],
        ],
      ),
    );
  }

  Widget _sizeRow(int idx, String label, double? extra) {
    final sel = _size == idx;
    return InkWell(
      onTap: () => setState(() => _size = idx),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        child: Row(
          children: [
            tsRadioDot(sel),
            const SizedBox(width: 12),
            Expanded(
              child: Text(label,
                  style: TextStyle(
                      fontSize: 15, fontWeight: sel ? FontWeight.w700 : FontWeight.w500, color: BoColors.text)),
            ),
            if (extra != null && extra > 0)
              Text('+${eur(context, extra)}', style: const TextStyle(fontSize: 14, color: BoColors.muted)),
          ],
        ),
      ),
    );
  }
}
