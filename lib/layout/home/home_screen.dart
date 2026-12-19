// ─────────────────────────────────────────
// Screen: HomeScreen
// Description: Main landing screen:
//              - Custom header with official SVG logo, dynamic 2-line greeting, location pill & chat
//              - Global search bar navigating to Explore
//              - Promotional community banner
//              - 3 Main Hub Cards (Share, Taste, Discover) in fixed single row
//              - Seller-only stories within 50 km (hidden if none)
//              - 3 Content Rows (Shared nearby, Taste near you, Discover local)
//              - Clean unified empty state if 0 items nearby
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:odlua/layout/home/widgets/banner/home_banner_widget.dart';
import 'package:odlua/layout/home/widgets/categories_row/categories_hub_widget.dart';
import 'package:odlua/layout/home/widgets/header/home_header_widget.dart';
import 'package:odlua/layout/home/widgets/header/search_bar_widget.dart';
import 'package:odlua/layout/home/widgets/home_content_sections.dart';
import 'package:odlua/layout/home/widgets/stories/home_stories_widget.dart';
import 'package:odlua/layout/home/widgets/stories/seller_stories_bar.dart';
import 'package:odlua/utils/helpers/scroll_visibility.dart';
import 'package:odlua/utils/services/order_sync_service.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  @override
  void initState() {
    super.initState();
    OrderSyncService.reconcileCookCompletedShares();
  }

  Future<void> _refreshHome() async {
    await OrderSyncService.reconcileCookCompletedShares(force: true);
    setState(() {});
    await Future.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: backgroundColor,
      body: SafeArea(
        child: Column(
          children: [
            // Top bar (header + search) hides on scroll down, returns on scroll up.
            const HideOnScroll(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(height: AppSpacing.s4),
                  HomeHeaderWidget(),
                  SizedBox(height: AppSpacing.s6),
                  HomeSearchBarWidget(),
                  SizedBox(height: AppSpacing.s4),
                ],
              ),
            ),
            Expanded(
              child: NotificationListener<ScrollUpdateNotification>(
                onNotification: handleNavScroll,
                child: RefreshIndicator(
          onRefresh: _refreshHome,
          color: mainColor,
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(height: AppSpacing.s4),

                // 1. Promotional Impact Banner (panels)
                const HomeBannerWidget(),
                const SizedBox(height: AppSpacing.s6),

                // 2. odlua showcase stories (Mimo · Tara · Fenn)
                const HomeStoriesWidget(),

                // 3. The 3 Main Category Hub Cards (Share, Taste, Discover)
                const CategoriesHubWidget(),
                const SizedBox(height: AppSpacing.s6),

                // 4. Seller stories (approved Taste / Discover / Share businesses)
                const SellerStoriesBar(),

                // 4. The 3 Content Rows (Shared nearby, Taste near you, Discover local)
                const HomeContentSections(),
                const SizedBox(height: AppSpacing.s6),
              ],
            ),
          ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

