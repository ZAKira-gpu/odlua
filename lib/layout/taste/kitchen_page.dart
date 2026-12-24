// ─────────────────────────────────────────
// KitchenPage — kept as an entry point for existing callers; it now opens
// the unified SellerPage. Also re-exports the menu section helpers.
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/seller_page/seller_page.dart';

export 'package:odlua/layout/taste/taste_models.dart'
    show kRestaurantSections, kBakerySections, kShopSections, sectionLabel;

class KitchenPage extends StatelessWidget {
  final String kitchenId;
  const KitchenPage({super.key, required this.kitchenId});

  @override
  Widget build(BuildContext context) => SellerPage(sellerId: kitchenId);
}
