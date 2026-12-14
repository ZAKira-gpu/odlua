// ─────────────────────────────────────────
// Widget: SearchBarWidget
// Description: Home-screen search bar that navigates to SearchResultsScreen.
// Contains: Search input, navigation trigger
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/layout/dishes/dishes_screen/dishes_screens.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'package:iconsax/iconsax.dart';

class HomeSearchBarWidget extends StatelessWidget {
  const HomeSearchBarWidget({super.key});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => _navigateToExplore(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.screenMarginLarge),
        child: Container(
          height: 52,
          decoration: BoxDecoration(
            color: surfaceColor,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: mainColor.withValues(alpha: 0.12),
              width: 1.5,
            ),
            boxShadow: [
              BoxShadow(
                color: mainColor.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.s16),
          child: Row(
            children: [
              Icon(Iconsax.search_normal_1, color: mainColor, size: 20),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Text(
                  'search_food_products_hint'.tr(),
                  style: TextStyle(
                    color: textTertiary,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _navigateToExplore(BuildContext context) {
    try {
      OdluaCubit.get(context).changeBottomNavBar(1);
    } catch (_) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => const DishesScreen()),
      );
    }
  }
}
