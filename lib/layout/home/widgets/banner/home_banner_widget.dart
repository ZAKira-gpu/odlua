// ─────────────────────────────────────────
// Widget: HomeBannerWidget
// Description: Auto-scrolling localized promotional banner panel carousel
//              on the home screen. Displays language-specific asset panels
//              (en, ar, de, fr) matching 1992x772 (2.58:1) aspect ratio.
// ─────────────────────────────────────────

import 'dart:async';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/dishes/dishes_screen/dishes_screens.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class HomeBannerWidget extends StatefulWidget {
  const HomeBannerWidget({super.key});

  @override
  State<HomeBannerWidget> createState() => _HomeBannerWidgetState();
}

const List<({Map<String, String> assets, String? category})> _kLocalizedPanels =
    [
  (
    assets: {
      'en': 'assets/panels/odlua-panel-01-share-en.webp',
      'ar': 'assets/panels/odlua-panel-01-share-ar.webp',
      'de': 'assets/panels/odlua-panel-01-share-de.webp',
      'fr': 'assets/panels/odlua-panel-01-share-fr.webp',
    },
    category: 'share',
  ),
  (
    assets: {
      'en': 'assets/panels/odlua-panel-02-taste-en.webp',
      'ar': 'assets/panels/odlua-panel-02-taste-ar.webp',
      'de': 'assets/panels/odlua-panel-02-taste-de.webp',
      'fr': 'assets/panels/odlua-panel-02-taste-fr.webp',
    },
    category: 'taste',
  ),
  (
    assets: {
      'en': 'assets/panels/odlua-panel-03-discover-en.webp',
      'ar': 'assets/panels/odlua-panel-03-discover-ar.webp',
      'de': 'assets/panels/odlua-panel-03-discover-de.webp',
      'fr': 'assets/panels/odlua-panel-03-discover-fr.webp',
    },
    category: 'discover',
  ),
  (
    assets: {
      'en': 'assets/panels/odlua-panel-05-sellers-en.webp',
      'ar': 'assets/panels/odlua-panel-05-sellers-ar.webp',
      'de': 'assets/panels/odlua-panel-05-sellers-de.webp',
      'fr': 'assets/panels/odlua-panel-05-sellers-fr.webp',
    },
    category: null,
  ),
];

class _HomeBannerWidgetState extends State<HomeBannerWidget> {
  late final PageController _pageController;
  int _currentPage = 0;
  Timer? _autoScrollTimer;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _startAutoScroll();
  }

  @override
  void dispose() {
    _autoScrollTimer?.cancel();
    _pageController.dispose();
    super.dispose();
  }

  void _startAutoScroll() {
    _autoScrollTimer?.cancel();
    if (_kLocalizedPanels.length <= 1) return;
    _autoScrollTimer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!mounted || !_pageController.hasClients) return;
      final next = (_currentPage + 1) % _kLocalizedPanels.length;
      _pageController.animateToPage(
        next,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
      );
    });
  }

  void _handleTap(String? category) {
    if (category == null || category.isEmpty) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DishesScreen(
          initialFilter: category,
          lockedCategory: category,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lang = context.locale.languageCode;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final bannerHeight = (constraints.maxWidth / 2.58).clamp(124.0, 185.0);

          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox(
                height: bannerHeight,
                child: PageView.builder(
                  controller: _pageController,
                  itemCount: _kLocalizedPanels.length,
                  physics: const BouncingScrollPhysics(),
                  onPageChanged: (i) => setState(() => _currentPage = i),
                  itemBuilder: (_, index) {
                    final panel = _kLocalizedPanels[index];
                    final assetPath =
                        panel.assets[lang] ?? panel.assets['en']!;
                    return GestureDetector(
                      onTap: () => _handleTap(panel.category),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Image.asset(
                          assetPath,
                          fit: BoxFit.cover,
                          width: double.infinity,
                          height: double.infinity,
                        ),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: List.generate(_kLocalizedPanels.length, (i) {
                  final active = _currentPage == i;
                  return AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    curve: Curves.easeOut,
                    width: active ? 22 : 6,
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      color: active ? mainColor : Colors.grey.shade300,
                    ),
                  );
                }),
              ),
            ],
          );
        },
      ),
    );
  }
}
