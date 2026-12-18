// ─────────────────────────────────────────
// KitchenPage — kept as an entry point for existing callers; it now opens
// the unified SellerPage. Also exports the menu section constants.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/seller_page/seller_page.dart';

const kRestaurantSections = ['starters', 'mains', 'desserts', 'soft_drinks'];
const kBakerySections = ['bread', 'pastries', 'cakes_sweets', 'savoury'];

String sectionLabel(String key) => 'menu_sec_$key'.tr();

class KitchenPage extends StatelessWidget {
  final String kitchenId;
  const KitchenPage({super.key, required this.kitchenId});

  @override
  Widget build(BuildContext context) => SellerPage(sellerId: kitchenId);
}
