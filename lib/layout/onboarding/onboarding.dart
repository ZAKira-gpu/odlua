// ─────────────────────────────────────────
// Screen: OnboardingScreen
// Description: Complete 4-screen onboarding experience according to
//              SPEZIFIKATION.md (Final v30 · 03.11.2026).
// ─────────────────────────────────────────

import 'dart:math' as math;
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/authentication/signup/signup.dart';
import 'package:odlua/layout/onboarding/onboarding_data.dart';
import 'package:odlua/layout/onboarding/onboarding_stages.dart';
import 'package:odlua/layout/onboarding/onboarding_symbol_painter.dart';
import 'package:odlua/layout/onboarding/onboarding_title_underline.dart';
import 'package:odlua/utils/helpers/onboarding_helper.dart';

class OnboardingScreen extends StatefulWidget {
  final Future<void> Function() onFinished;
  const OnboardingScreen({super.key, required this.onFinished});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  late final PageController _pageController;
  late final AnimationController _arcAnimController;
  late Animation<double> _arcAnimation;
  int _currentPage = 0;
  double _currentArc = 0.25;

  @override
  void initState() {
    super.initState();
    _pageController = PageController();
    _arcAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _arcAnimation = Tween<double>(begin: 0.25, end: 0.25).animate(
      CurvedAnimation(
        parent: _arcAnimController,
        curve: const Cubic(0.4, 0.0, 0.2, 1.0),
      ),
    );
  }

  @override
  void dispose() {
    _pageController.dispose();
    _arcAnimController.dispose();
    super.dispose();
  }

  void _onPageChanged(int page) {
    if (_currentPage == page) return;

    final targetArc = (page + 1) * 0.25;
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    if (reduceMotion) {
      _currentArc = targetArc;
      _arcAnimation = AlwaysStoppedAnimation(targetArc);
    } else {
      _arcAnimation = Tween<double>(
        begin: _currentArc,
        end: targetArc,
      ).animate(
        CurvedAnimation(
          parent: _arcAnimController,
          curve: const Cubic(0.4, 0.0, 0.2, 1.0),
        ),
      );
      _currentArc = targetArc;
      _arcAnimController.forward(from: 0.0);
    }

    setState(() {
      _currentPage = page;
    });
  }

  Future<void> _handleNext() async {
    if (_currentPage < 3) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeOutCubic,
      );
    } else {
      await _handleStart();
    }
  }

  Future<void> _handleSkip() async {
    _pageController.animateToPage(
      3,
      duration: const Duration(milliseconds: 400),
      curve: Curves.easeOutCubic,
    );
  }

  Future<void> _handleStart() async {
    await OnboardingHelper.markOnboardingComplete();
    await widget.onFinished();
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const SignupScreen()),
      );
    }
  }

  Future<void> _handleLogin() async {
    await OnboardingHelper.markOnboardingComplete();
    await widget.onFinished();
    if (!mounted) return;
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // 1. Language detection: DE, EN, FR, AR (fallback EN)
    final deviceLang = context.locale.languageCode.toLowerCase();
    final langCode = ['de', 'en', 'fr', 'ar'].contains(deviceLang)
        ? deviceLang
        : 'en';
    final content = OnboardingContent.forLanguage(langCode);
    final isArabic = (langCode == 'ar');

    return Directionality(
      textDirection: isArabic ? TextDirection.rtl : TextDirection.ltr,
      child: Scaffold(
        backgroundColor: const Color(0xFFF3F1EA),
        body: LayoutBuilder(
          builder: (context, constraints) {
            final screenWidth = constraints.maxWidth;
            final screenHeight = constraints.maxHeight;

            final logoSize = math.min(screenWidth - 18, 372.0);
            final stageHeight = screenHeight < 760 ? 260.0 : 300.0;

            return Stack(
              fit: StackFit.expand,
              children: [
                // 1. Warm radial glow behind the O (520x520 pt, center y 278)
                Positioned(
                  top: 40,
                  left: (screenWidth - 520) / 2,
                  child: ExcludeSemantics(
                    child: Container(
                      width: 520,
                      height: 520,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            const Color(0xFFF4B14C).withValues(alpha: 0.20),
                            const Color(0x00F4B14C),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),

                // 2. 5 Saffron background dots with halos
                const Positioned.fill(
                  child: ExcludeSemantics(
                    child: OnboardingBackgroundDots(),
                  ),
                ),

                // 3. Fixed Logo-O (unmirrored LTR coordinate system)
                Positioned(
                  top: screenHeight < 760 ? 60 : 78,
                  left: (screenWidth - logoSize) / 2,
                  child: ExcludeSemantics(
                    child: Directionality(
                      textDirection: TextDirection.ltr,
                      child: AnimatedBuilder(
                        animation: _arcAnimController,
                        builder: (context, _) {
                          return CustomPaint(
                            size: Size(logoSize, logoSize),
                            painter: OnboardingLogoPainter(
                              arcProgress: _arcAnimation.value,
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                ),

                // 4. Content Carousel & Navigation Controls
                SafeArea(
                  child: Column(
                    children: [
                      // Top Bar: 4 Progress bars + Skip button
                      _buildTopBar(content, isArabic),

                      // Carousel: Stages + Textblock
                      Expanded(
                        child: PageView.builder(
                          controller: _pageController,
                          itemCount: 4,
                          onPageChanged: _onPageChanged,
                          itemBuilder: (context, index) {
                            return _buildPageContent(
                              index,
                              content,
                              isArabic,
                              stageHeight,
                            );
                          },
                        ),
                      ),

                      // Bottom Controls: Action Button + Login Link
                      _buildBottomControls(content, isArabic),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildTopBar(OnboardingContent content, bool isArabic) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 14, 28, 6),
      child: SizedBox(
        height: 44,
        child: Row(
          children: [
            // 4 Progress Bars (fills from right to left in Arabic)
            Expanded(
              child: Row(
                children: List.generate(4, (i) {
                  final isActive = i <= _currentPage;
                  return Expanded(
                    child: Container(
                      margin: EdgeInsets.only(
                        right: isArabic ? 0 : (i < 3 ? 6 : 0),
                        left: isArabic ? (i < 3 ? 6 : 0) : 0,
                      ),
                      height: 4,
                      decoration: BoxDecoration(
                        color: isActive
                            ? const Color(0xFF173B2F)
                            : const Color(0xFF173B2F).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                  );
                }),
              ),
            ),

            const SizedBox(width: 16),

            // Skip Button (hidden on Screen 4)
            AnimatedOpacity(
              opacity: _currentPage == 3 ? 0.0 : 1.0,
              duration: const Duration(milliseconds: 200),
              child: IgnorePointer(
                ignoring: _currentPage == 3,
                child: TextButton(
                  onPressed: _handleSkip,
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: Text(
                    content.skip,
                    style: TextStyle(
                      color: const Color(0xFF3D5A4E),
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      fontFamily: isArabic ? 'Cairo' : 'Lato',
                      fontFamilyFallback: const ['Poppins', 'sans-serif'],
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

  Widget _buildPageContent(
    int index,
    OnboardingContent content,
    bool isArabic,
    double stageHeight,
  ) {
    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      child: Column(
        crossAxisAlignment:
            isArabic ? CrossAxisAlignment.end : CrossAxisAlignment.start,
        children: [
          // Visual Stage (inside the Logo-O)
          SizedBox(
            height: stageHeight,
            child: Center(
              child: ExcludeSemantics(
                child: _getStageForIndex(index, content, isArabic),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Text Block (Eyebrow -> Title -> Subtitle)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 28),
            child: _buildTextBlock(index, content, isArabic),
          ),
        ],
      ),
    );
  }

  Widget _getStageForIndex(int index, OnboardingContent content, bool isArabic) {
    switch (index) {
      case 0:
        return Screen1WelcomeStage(
          key: const ValueKey('stage_0'),
          content: content,
          isArabic: isArabic,
        );
      case 1:
        return Screen2ShareStage(
          key: const ValueKey('stage_1'),
          content: content,
          isArabic: isArabic,
        );
      case 2:
        return Screen3TasteStage(
          key: const ValueKey('stage_2'),
          content: content,
          isArabic: isArabic,
        );
      case 3:
      default:
        return Screen4DiscoverStage(
          key: const ValueKey('stage_3'),
          content: content,
          isArabic: isArabic,
        );
    }
  }

  Widget _buildTextBlock(int index, OnboardingContent content, bool isArabic) {
    late final String eyebrow;
    late final String titleBefore;
    late final String titleHighlight;
    late final String titleAfter;
    late final String subline;

    switch (index) {
      case 0:
        eyebrow = content.s1Eyebrow;
        titleBefore = content.s1TitleBefore;
        titleHighlight = content.s1TitleHighlight;
        titleAfter = content.s1TitleAfter;
        subline = content.s1Subline;
        break;
      case 1:
        eyebrow = content.s2Eyebrow;
        titleBefore = content.s2TitleBefore;
        titleHighlight = content.s2TitleHighlight;
        titleAfter = content.s2TitleAfter;
        subline = content.s2Subline;
        break;
      case 2:
        eyebrow = content.s3Eyebrow;
        titleBefore = content.s3TitleBefore;
        titleHighlight = content.s3TitleHighlight;
        titleAfter = content.s3TitleAfter;
        subline = content.s3Subline;
        break;
      case 3:
      default:
        eyebrow = content.s4Eyebrow;
        titleBefore = content.s4TitleBefore;
        titleHighlight = content.s4TitleHighlight;
        titleAfter = content.s4TitleAfter;
        subline = content.s4Subline;
        break;
    }

    return Column(
      crossAxisAlignment:
          isArabic ? CrossAxisAlignment.end : CrossAxisAlignment.start,
      children: [
        // Eyebrow: 12 pt / 700 / Uppercase / letterSpacing 18% (Cairo: 0)
        Text(
          eyebrow.toUpperCase(),
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: isArabic ? 0.0 : 2.16,
            color: const Color(0xFF173B2F),
            fontFamily: isArabic ? 'Cairo' : 'Lato',
            fontFamilyFallback: const ['Poppins', 'sans-serif'],
          ),
          textAlign: isArabic ? TextAlign.right : TextAlign.left,
        ),

        const SizedBox(height: 10),

        // Title with 4.5 pt Saffron brush underline
        OnboardingTitleWithUnderline(
          before: titleBefore,
          highlight: titleHighlight,
          after: titleAfter,
          isArabic: isArabic,
        ),

        const SizedBox(height: 10),

        // Subtitle: 15.5 pt / 400 / line height 1.5 / #3D5A4E
        Text(
          subline,
          style: TextStyle(
            fontSize: 15.5,
            fontWeight: FontWeight.w400,
            height: 1.5,
            color: const Color(0xFF3D5A4E),
            fontFamily: isArabic ? 'Cairo' : 'Lato',
            fontFamilyFallback: const ['Poppins', 'sans-serif'],
          ),
          textAlign: isArabic ? TextAlign.right : TextAlign.left,
        ),
      ],
    )
        .animate(key: ValueKey('text_$index'))
        .fadeIn(delay: 50.ms, duration: 550.ms, curve: const Cubic(0.2, 0.8, 0.2, 1.0))
        .slideY(begin: 0.10, end: 0, delay: 50.ms, duration: 550.ms, curve: const Cubic(0.2, 0.8, 0.2, 1.0));
  }

  Widget _buildBottomControls(OnboardingContent content, bool isArabic) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 4, 28, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Primary Action Button (Next / Let's go)
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: _handleNext,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF173B2F),
                foregroundColor: const Color(0xFFFFFDF8),
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(28),
                ),
              ),
              child: Text(
                _currentPage == 3 ? content.start : content.next,
                style: TextStyle(
                  color: const Color(0xFFFFFDF8),
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  fontFamily: isArabic ? 'Cairo' : 'Lato',
                  fontFamilyFallback: const ['Poppins', 'sans-serif'],
                ),
              ),
            ),
          ),

          // Screen 4 Additional Textlink: "I already have an account"
          AnimatedOpacity(
            opacity: _currentPage == 3 ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 200),
            child: IgnorePointer(
              ignoring: _currentPage != 3,
              child: SizedBox(
                height: 44,
                child: Center(
                  child: TextButton(
                    onPressed: _handleLogin,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(double.infinity, 44),
                    ),
                    child: Text(
                      content.login,
                      style: TextStyle(
                        color: const Color(0xFF173B2F),
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        fontFamily: isArabic ? 'Cairo' : 'Lato',
                        fontFamilyFallback: const ['Poppins', 'sans-serif'],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
