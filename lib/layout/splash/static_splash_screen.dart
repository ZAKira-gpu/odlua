// ─────────────────────────────────────────
// Screen: StaticSplashScreen
// Description: Branded splash with logo + fade animation. Calls
//              onComplete after a 2–3 s delay to trigger app init.
// Contains: Logo image, fade animation, status-bar styling
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Simple static splash screen showing the branded logo
class StaticSplashScreen extends StatefulWidget {
  final VoidCallback onComplete;

  const StaticSplashScreen({super.key, required this.onComplete});

  @override
  State<StaticSplashScreen> createState() => _StaticSplashScreenState();
}

class _StaticSplashScreenState extends State<StaticSplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _animationController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;

  // Heritage brand emerald matching the new logo
  static const Color _brandColor = Color(0xFF173B2F);

  @override
  void initState() {
    super.initState();
    // Hide status bar for immersive splash
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);

    // Setup animations
    _animationController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _fadeAnimation = const AlwaysStoppedAnimation<double>(1.0);

    _scaleAnimation = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 0.85, end: 1.04)
            .chain(CurveTween(curve: Curves.easeOutBack)),
        weight: 60,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.04, end: 1.0)
            .chain(CurveTween(curve: Curves.easeInOut)),
        weight: 40,
      ),
    ]).animate(_animationController);

    _animationController.forward();

    // Complete after animation + display time
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted) {
        // Restore system UI before transitioning
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        widget.onComplete();
      }
    });
  }

  @override
  void dispose() {
    // Restore system UI
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _animationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _brandColor,
      body: AnimatedBuilder(
        animation: _animationController,
        builder: (context, child) {
          return Opacity(
            opacity: _fadeAnimation.value,
            child: Transform.scale(
              scale: _scaleAnimation.value,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: SvgPicture.asset(
                    'assets/logos/logo-primary-on-dark.svg',
                    width: MediaQuery.of(context).size.width * 0.75,
                    fit: BoxFit.contain,
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
