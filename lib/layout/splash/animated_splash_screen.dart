// ─────────────────────────────────────────
// Screen: AnimatedSplashScreen
// Description: Brand-spec Odlua splash screen matching prototype
//   (odlua-splash-package/prototype/odlua-splash-app.html)
//
// Performance optimizations:
//   • Single unified hardware-VSync AnimationController per variant (no async drift).
//   • Zero allocations in render loop (reusable paths, cached bounds, direct canvas).
//   • Conditional ClipPath (only active during exit aperture > 0.0).
//   • Isolated RepaintBoundary for logo layer.
//   • Clean final-frame hold if background initialization is still running.
// ─────────────────────────────────────────

import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:odlua/layout/splash/odlua_logo_paths.dart';
import 'package:odlua/utils/helpers/cache_helper.dart';

const String _kMapAsset = 'assets/splash/map-neighbourhood.webp';
const String _kPrefKey  = 'hasSeenFirstLaunchSplash';

const BoxDecoration _kGlowDecoration = BoxDecoration(
  shape: BoxShape.circle,
  gradient: RadialGradient(
    colors: [
      Color(0x8CF4B14C),
      Color(0x29F4B14C),
      Color(0x00F4B14C),
    ],
    stops: [0.0, 0.36, 0.68],
  ),
);

// ── Public entry point ───────────────────────────────────────────────────────
class AnimatedSplashScreen extends StatefulWidget {
  final VoidCallback onComplete;
  final Future<void>? isAppReady;
  final bool? isCreamTheme;
  final bool? forceFirstLaunch;

  const AnimatedSplashScreen({
    super.key,
    required this.onComplete,
    this.isAppReady,
    this.isCreamTheme,
    this.forceFirstLaunch,
  });

  @override
  State<AnimatedSplashScreen> createState() => _AnimatedSplashScreenState();
}

class _AnimatedSplashScreenState extends State<AnimatedSplashScreen> {
  late bool _isFirstLaunch;
  late bool _isCreamTheme;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void didUpdateWidget(AnimatedSplashScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isCreamTheme != oldWidget.isCreamTheme && widget.isCreamTheme != null) {
      setState(() {
        _isCreamTheme = widget.isCreamTheme!;
      });
    }
  }

  Future<void> _bootstrap() async {
    final seen = CacheHelper.getBoolean(key: _kPrefKey) ?? false;
    _isFirstLaunch = widget.forceFirstLaunch ?? (!seen);
    _isCreamTheme = widget.isCreamTheme ?? false; // green by default
    if (_isFirstLaunch) {
      if (mounted) {
        try {
          await precacheImage(const AssetImage(_kMapAsset), context);
        } catch (_) {}
      }
    }
    if (mounted) setState(() => _ready = true);
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.of(context).disableAnimations;

    // Immersive system UI until splash dismisses
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersive);

    if (!_ready) {
      return ColoredBox(color: _isCreamTheme ? kOdluaCream : kOdluaGreen);
    }

    if (reduceMotion) {
      return RepaintBoundary(
        child: _ReducedMotionSplash(
          onComplete: widget.onComplete,
          isAppReady: widget.isAppReady,
          isCreamTheme: _isCreamTheme,
        ),
      );
    }

    return RepaintBoundary(
      child: _isFirstLaunch
          ? _FirstLaunchSplash(
              onComplete: () {
                if (widget.forceFirstLaunch == null) {
                  CacheHelper.saveBoolean(key: _kPrefKey, value: true);
                }
                widget.onComplete();
              },
              isAppReady: widget.isAppReady,
              isCreamTheme: _isCreamTheme,
            )
          : _EveryLaunchSplash(
              onComplete: widget.onComplete,
              isAppReady: widget.isAppReady,
              isCreamTheme: _isCreamTheme,
            ),
    );
  }
}

// ── Reduce Motion fallback ───────────────────────────────────────────────────
class _ReducedMotionSplash extends StatefulWidget {
  final VoidCallback onComplete;
  final Future<void>? isAppReady;
  final bool isCreamTheme;

  const _ReducedMotionSplash({
    required this.onComplete,
    this.isAppReady,
    this.isCreamTheme = false,
  });

  @override
  State<_ReducedMotionSplash> createState() => _ReducedMotionSplashState();
}

class _ReducedMotionSplashState extends State<_ReducedMotionSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 300));
    _opacity = Tween<double>(begin: 1.0, end: 0.0).animate(_ctrl);
    _run();
  }

  Future<void> _run() async {
    await Future.delayed(const Duration(milliseconds: 400));
    if (!mounted) return;
    if (widget.isAppReady != null) {
      await widget.isAppReady;
    }
    if (!mounted) return;
    _ctrl.forward().then((_) {
      SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
      widget.onComplete();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const logoW = kLogoDefaultWidth;
    const logoH = kLogoDefaultHeight;
    final bgColor = widget.isCreamTheme ? kOdluaCream : kOdluaGreen;
    final logoColor = widget.isCreamTheme ? kOdluaGreen : kOdluaCream;

    return FadeTransition(
      opacity: _opacity,
      child: Scaffold(
        backgroundColor: bgColor,
        body: Center(
          child: SizedBox(
            width: logoW,
            height: logoH,
            child: CustomPaint(
              painter: OdluaLogoPainter(
                oProgress: 1.0,
                crescentProgress: 1.0,
                crescentVisible: true,
                letter0Progress: 1.0,
                letter1Progress: 1.0,
                letter2Progress: 1.0,
                letter3Progress: 1.0,
                isLetterVerticalRise: false,
                logoOpacity: 1.0,
                logoColor: logoColor,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// EVERY LAUNCH SPLASH (~2.4 s) – Single VSync Controller
// ═══════════════════════════════════════════════════════════════════════════
class _EveryLaunchSplash extends StatefulWidget {
  final VoidCallback onComplete;
  final Future<void>? isAppReady;
  final bool isCreamTheme;

  const _EveryLaunchSplash({
    required this.onComplete,
    this.isAppReady,
    this.isCreamTheme = false,
  });

  @override
  State<_EveryLaunchSplash> createState() => _EveryLaunchSplashState();
}

class _EveryLaunchSplashState extends State<_EveryLaunchSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _hapticBeatFired = false;
  bool _hapticExitFired = false;
  bool _waitingForApp = false;
  bool _disposed = false;

  // Single timeline: 2380 ms total
  static const double _kTotalMs = 2380.0;

  static const Cubic _kAppearEase = Cubic(.2, .8, .2, 1);
  static const Cubic _kBeatEase   = Cubic(.3, 0, .2, 1);
  static const Cubic _kScaleEase  = Cubic(.7, 0, .2, 1);
  static const Cubic _kLetterEase = Cubic(.2, .8, .2, 1);
  static const Cubic _kExitEase   = Cubic(.7, 0, .25, 1);
  static const Cubic _kRecedeEase = Cubic(.6, 0, .4, 1);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2380),
    );

    _ctrl.addListener(_onTick);
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_disposed) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        widget.onComplete();
      }
    });

    _ctrl.forward();
  }

  void _onTick() async {
    final ms = _ctrl.value * _kTotalMs;

    // Haptics at exact spec timings
    if (ms >= 560.0 && !_hapticBeatFired) {
      _hapticBeatFired = true;
      HapticFeedback.lightImpact();
    }
    if (ms >= 1580.0 && !_hapticExitFired) {
      _hapticExitFired = true;
      HapticFeedback.lightImpact();
    }

    // App ready hold gate right before exit aperture (1575 ms)
    if (ms >= 1575.0 && ms < 1580.0 && !_waitingForApp && widget.isAppReady != null) {
      _waitingForApp = true;
      _ctrl.stop();
      await widget.isAppReady;
      if (!_disposed && mounted) {
        _ctrl.forward();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final cx = size.width / 2;
    final cy = size.height / 2;

    const logoW = kLogoDefaultWidth;
    const logoH = kLogoDefaultHeight;
    final logoLeft = (size.width - logoW) / 2;
    final logoTop = (size.height - logoH) / 2;

    final localOC = Offset(
      kLogoOCenter.dx / kLogoVbWidth * logoW,
      kLogoOCenter.dy / kLogoVbHeight * logoH,
    );
    final ox = logoLeft + localOC.dx;
    final oy = logoTop + localOC.dy;
    final dx = cx - ox;
    final dy = cy - oy;

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;
        final ms = t * _kTotalMs;

        // 1. Appear (0–280 ms)
        double appearOpacity = 1.0;
        double appearScale = 1.0;
        if (ms < 280.0) {
          final frac = (ms / 280.0).clamp(0.0, 1.0);
          final val = _kAppearEase.transform(frac);
          appearOpacity = val;
          appearScale = 0.92 + 0.08 * val;
        }

        // 2. Beat (330–750 ms): 1.0 -> 0.965 (at 35%) -> 1.02 (at 72%) -> 1.0
        double beatScale = 1.0;
        if (ms >= 330.0 && ms <= 750.0) {
          final bFrac = (ms - 330.0) / 420.0;
          if (bFrac < 0.35) {
            final f = _kBeatEase.transform(bFrac / 0.35);
            beatScale = 1.0 + (0.965 - 1.0) * f;
          } else if (bFrac < 0.72) {
            final f = _kBeatEase.transform((bFrac - 0.35) / 0.37);
            beatScale = 0.965 + (1.02 - 0.965) * f;
          } else {
            final f = _kBeatEase.transform((bFrac - 0.72) / 0.28);
            beatScale = 1.02 + (1.0 - 1.02) * f;
          }
        }

        // 3. Transition big state -> resting lockup (750–1270 ms)
        double lockupProgress = 0.0;
        if (ms >= 1270.0) {
          lockupProgress = 1.0;
        } else if (ms > 750.0) {
          final frac = (ms - 750.0) / 520.0;
          lockupProgress = _kScaleEase.transform(frac.clamp(0.0, 1.0));
        }

        // 4. Letters (1090–1570 ms): 340ms each, 45ms step
        double letter0 = 0.0;
        double letter1 = 0.0;
        double letter2 = 0.0;
        double letter3 = 0.0;
        if (ms >= 1090.0) {
          letter0 = _kLetterEase.transform(((ms - 1090.0) / 340.0).clamp(0.0, 1.0));
        }
        if (ms >= 1135.0) {
          letter1 = _kLetterEase.transform(((ms - 1135.0) / 340.0).clamp(0.0, 1.0));
        }
        if (ms >= 1180.0) {
          letter2 = _kLetterEase.transform(((ms - 1180.0) / 340.0).clamp(0.0, 1.0));
        }
        if (ms >= 1225.0) {
          letter3 = _kLetterEase.transform(((ms - 1225.0) / 340.0).clamp(0.0, 1.0));
        }

        // 5. Exit aperture & logo fade (1580–2380 ms)
        double exitProgress = 0.0;
        double exitLogoScale = 1.0;
        double exitLogoFade = 1.0;
        if (ms >= 1580.0) {
          final frac = ((ms - 1580.0) / 800.0).clamp(0.0, 1.0);
          exitProgress = _kExitEase.transform(frac);
          final logoFrac = (frac / 0.75).clamp(0.0, 1.0); // 600ms of 800ms
          final logoEased = _kRecedeEase.transform(logoFrac);
          exitLogoScale = 1.0 + 0.15 * logoEased;
          exitLogoFade = 1.0 - logoEased;
        }

        // Compute logo affine matrix
        final invLockup = (1.0 - lockupProgress).clamp(0.0, 1.0);
        final shiftX = dx * invLockup;
        final shiftY = dy * invLockup;
        final totalScale = (1.0 + 1.6 * invLockup) * appearScale * beatScale * exitLogoScale;

        final logoMatrix = createAffine2DMatrix(
          originX: localOC.dx,
          originY: localOC.dy,
          shiftX: shiftX,
          shiftY: shiftY,
          scale: totalScale,
        );

        final totalOpacity = (appearOpacity * exitLogoFade).clamp(0.0, 1.0);
        final bgColor = widget.isCreamTheme ? kOdluaCream : kOdluaGreen;
        final logoColor = widget.isCreamTheme ? kOdluaGreen : kOdluaCream;
        final vignetteEdgeColor = widget.isCreamTheme ? const Color(0x1A785F28) : const Color(0x5905140E);
        final vignetteStop = widget.isCreamTheme ? 0.50 : 0.45;

        Widget body = Scaffold(
          backgroundColor: bgColor,
          body: Stack(
            children: [
              // ── VIGNETTE ────────────────────────────────────────────────
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 0.85,
                        colors: [
                          Colors.transparent,
                          vignetteEdgeColor,
                        ],
                        stops: [vignetteStop, 1.0],
                      ),
                    ),
                  ),
                ),
              ),

              // ── LOGO (RepaintBoundary isolates logo rasterization) ─────
              Positioned(
                left: logoLeft,
                top: logoTop,
                width: logoW,
                height: logoH,
                child: RepaintBoundary(
                  child: Transform(
                    transform: logoMatrix,
                    child: CustomPaint(
                      size: const Size(logoW, logoH),
                      painter: OdluaLogoPainter(
                        oProgress: 1.0,
                        crescentProgress: 1.0,
                        crescentVisible: true,
                        letter0Progress: letter0,
                        letter1Progress: letter1,
                        letter2Progress: letter2,
                        letter3Progress: letter3,
                        isLetterVerticalRise: false,
                        logoOpacity: totalOpacity,
                        logoColor: logoColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        // ClipPath ONLY applied when exit aperture is active (> 0)
        if (exitProgress > 0.0) {
          body = ClipPath(
            clipper: _InvertedCircleClipper(
              center: Offset(ox, oy),
              progress: exitProgress,
            ),
            child: body,
          );
        }

        return body;
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// FIRST LAUNCH SPLASH (~3.9 s) – Single VSync Controller
// ═══════════════════════════════════════════════════════════════════════════
class _FirstLaunchSplash extends StatefulWidget {
  final VoidCallback onComplete;
  final Future<void>? isAppReady;
  final bool isCreamTheme;

  const _FirstLaunchSplash({
    required this.onComplete,
    this.isAppReady,
    this.isCreamTheme = false,
  });

  @override
  State<_FirstLaunchSplash> createState() => _FirstLaunchSplashState();
}

class _FirstLaunchSplashState extends State<_FirstLaunchSplash>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  bool _hapticOFired = false;
  bool _hapticCrescentFired = false;
  bool _hapticExitFired = false;
  bool _waitingForApp = false;
  bool _disposed = false;

  // Single timeline: 3850 ms total
  static const double _kTotalMs = 3850.0;

  static const Cubic _kMapEase      = Cubic(.2, .7, .2, 1);
  static const Cubic _kOEase        = Cubic(.55, .05, .35, 1);
  static const Cubic _kRecedeEase   = Cubic(.6, 0, .4, 1);
  static const Cubic _kCrescentEase = Cubic(.3, .6, .2, 1);
  static const Cubic _kScaleEase    = Cubic(.7, 0, .2, 1);
  static const Cubic _kLetterEase   = Cubic(.2, .8, .2, 1);
  static const Cubic _kExitEase     = Cubic(.7, 0, .25, 1);

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3850),
    );

    _ctrl.addListener(_onTick);
    _ctrl.addStatusListener((status) {
      if (status == AnimationStatus.completed && !_disposed) {
        SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
        widget.onComplete();
      }
    });

    _ctrl.forward();
  }

  void _onTick() async {
    final ms = _ctrl.value * _kTotalMs;

    // Haptics at exact spec timings
    if (ms >= 1350.0 && !_hapticOFired) {
      _hapticOFired = true;
      HapticFeedback.lightImpact();
    }
    if (ms >= 1750.0 && !_hapticCrescentFired) {
      _hapticCrescentFired = true;
      HapticFeedback.mediumImpact();
    }
    if (ms >= 3050.0 && !_hapticExitFired) {
      _hapticExitFired = true;
      HapticFeedback.lightImpact();
    }

    // App ready hold gate right before exit aperture (3045 ms)
    if (ms >= 3045.0 && ms < 3050.0 && !_waitingForApp && widget.isAppReady != null) {
      _waitingForApp = true;
      _ctrl.stop();
      await widget.isAppReady;
      if (!_disposed && mounted) {
        _ctrl.forward();
      }
    }
  }

  @override
  void dispose() {
    _disposed = true;
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.of(context).size;
    final cx = size.width / 2;
    final cy = size.height / 2;

    const logoW = kLogoDefaultWidth;
    const logoH = kLogoDefaultHeight;
    final logoLeft = (size.width - logoW) / 2;
    final logoTop = (size.height - logoH) / 2;

    final localOC = Offset(
      kLogoOCenter.dx / kLogoVbWidth * logoW,
      kLogoOCenter.dy / kLogoVbHeight * logoH,
    );
    final ox = logoLeft + localOC.dx;
    final oy = logoTop + localOC.dy;
    final dx = cx - ox;
    final dy = cy - oy;

    final maxDiag = math.sqrt(size.width * size.width + size.height * size.height);

    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = _ctrl.value;
        final ms = t * _kTotalMs;

        // 1. Map appear (0–600 ms) & recede (1000–1620 ms)
        double mapOpacity = 0.0;
        double mapScale = 1.06;
        double mapMaskRadius = maxDiag;

        if (ms < 1620.0) {
          if (ms <= 600.0) {
            final f = _kMapEase.transform((ms / 600.0).clamp(0.0, 1.0));
            mapOpacity = f;
            mapScale = 1.06 - 0.06 * f;
          } else if (ms < 1000.0) {
            mapOpacity = 1.0;
            mapScale = 1.0;
          } else {
            // Recede
            mapScale = 1.0;
            final rFrac = ((ms - 1000.0) / 620.0).clamp(0.0, 1.0);
            final rEased = _kRecedeEase.transform(rFrac);
            mapMaskRadius = maxDiag * (1.0 - (1.0 - 0.033) * rEased);

            // Fade in last 60% of recede (1248–1620 ms)
            if (ms >= 1248.0) {
              mapOpacity = (1.0 - (ms - 1248.0) / 372.0).clamp(0.0, 1.0);
            } else {
              mapOpacity = 1.0;
            }
          }
        }

        // 2. O sweep (500–1350 ms)
        double oProgress = 0.0;
        if (ms >= 1350.0) {
          oProgress = 1.0;
        } else if (ms > 500.0) {
          final frac = (ms - 500.0) / 850.0;
          oProgress = _kOEase.transform(frac.clamp(0.0, 1.0));
        }

        // 3. Crescent sweep (1250–1850 ms)
        double crescentProgress = 0.0;
        bool crescentVisible = false;
        if (ms >= 1850.0) {
          crescentProgress = 1.0;
          crescentVisible = true;
        } else if (ms > 1250.0) {
          crescentVisible = true;
          final frac = (ms - 1250.0) / 600.0;
          crescentProgress = _kCrescentEase.transform(frac.clamp(0.0, 1.0));
        }

        // 4. Glow warmth (1500–2700 ms)
        double glowOpacity = 0.0;
        double glowScale = 0.45;
        if (ms >= 1500.0 && ms <= 2700.0) {
          final gFrac = (ms - 1500.0) / 1200.0;
          if (gFrac < 0.4) {
            final f = Curves.easeOut.transform(gFrac / 0.4);
            glowOpacity = 0.4 * f;
            glowScale = 0.45 + 0.55 * f;
          } else {
            final f = Curves.easeIn.transform((gFrac - 0.4) / 0.6);
            glowOpacity = 0.4 * (1.0 - f);
            glowScale = 1.0 + 0.45 * f;
          }
        }

        // 5. Scale down big state -> resting lockup (1900–2500 ms)
        double lockupProgress = 0.0;
        if (ms >= 2500.0) {
          lockupProgress = 1.0;
        } else if (ms > 1900.0) {
          final frac = (ms - 1900.0) / 600.0;
          lockupProgress = _kScaleEase.transform(frac.clamp(0.0, 1.0));
        }

        // 6. Letters (2230–2900 ms): 460ms each, 70ms step
        double letter0 = 0.0;
        double letter1 = 0.0;
        double letter2 = 0.0;
        double letter3 = 0.0;
        if (ms >= 2230.0) {
          letter0 = _kLetterEase.transform(((ms - 2230.0) / 460.0).clamp(0.0, 1.0));
        }
        if (ms >= 2300.0) {
          letter1 = _kLetterEase.transform(((ms - 2300.0) / 460.0).clamp(0.0, 1.0));
        }
        if (ms >= 2370.0) {
          letter2 = _kLetterEase.transform(((ms - 2370.0) / 460.0).clamp(0.0, 1.0));
        }
        if (ms >= 2440.0) {
          letter3 = _kLetterEase.transform(((ms - 2440.0) / 460.0).clamp(0.0, 1.0));
        }

        // 7. Exit aperture & logo fade (3050–3850 ms)
        double exitProgress = 0.0;
        double exitLogoScale = 1.0;
        double exitLogoFade = 1.0;
        if (ms >= 3050.0) {
          final frac = ((ms - 3050.0) / 800.0).clamp(0.0, 1.0);
          exitProgress = _kExitEase.transform(frac);
          final logoFrac = (frac / 0.75).clamp(0.0, 1.0); // 600ms of 800ms
          final logoEased = _kRecedeEase.transform(logoFrac);
          exitLogoScale = 1.0 + 0.15 * logoEased;
          exitLogoFade = 1.0 - logoEased;
        }

        // Compute logo affine matrix
        final invLockup = (1.0 - lockupProgress).clamp(0.0, 1.0);
        final shiftX = dx * invLockup;
        final shiftY = dy * invLockup;
        final totalScale = (1.0 + 1.6 * invLockup) * exitLogoScale;

        final logoMatrix = createAffine2DMatrix(
          originX: localOC.dx,
          originY: localOC.dy,
          shiftX: shiftX,
          shiftY: shiftY,
          scale: totalScale,
        );

        final bgColor = widget.isCreamTheme ? kOdluaCream : kOdluaGreen;
        final logoColor = widget.isCreamTheme ? kOdluaGreen : kOdluaCream;
        final vignetteEdgeColor = widget.isCreamTheme ? const Color(0x1A785F28) : const Color(0x5905140E);
        final vignetteStop = widget.isCreamTheme ? 0.50 : 0.45;

        Widget body = Scaffold(
          backgroundColor: bgColor,
          body: Stack(
            children: [
              // ── MAP LAYER (zero saveLayer overhead) ─────────────────
              if (mapOpacity > 0.001)
                Positioned.fill(
                  child: Transform.scale(
                    scale: mapScale,
                    child: mapMaskRadius < maxDiag - 1.0
                        ? ClipPath(
                            clipper: _CircleClipper(
                              center: Offset(cx, cy),
                              radius: mapMaskRadius,
                            ),
                            child: Image.asset(
                              _kMapAsset,
                              width: size.width,
                              height: size.height,
                              fit: BoxFit.cover,
                              color: widget.isCreamTheme ? kOdluaGreen : null,
                              colorBlendMode: widget.isCreamTheme ? BlendMode.srcATop : null,
                              opacity: AlwaysStoppedAnimation(mapOpacity),
                            ),
                          )
                        : Image.asset(
                            _kMapAsset,
                            width: size.width,
                            height: size.height,
                            fit: BoxFit.cover,
                            color: widget.isCreamTheme ? kOdluaGreen : null,
                            colorBlendMode: widget.isCreamTheme ? BlendMode.srcATop : null,
                            opacity: AlwaysStoppedAnimation(mapOpacity),
                          ),
                  ),
                ),

              // ── VIGNETTE ────────────────────────────────────────────
              Positioned.fill(
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: Alignment.center,
                        radius: 0.85,
                        colors: [
                          Colors.transparent,
                          vignetteEdgeColor,
                        ],
                        stops: [vignetteStop, 1.0],
                      ),
                    ),
                  ),
                ),
              ),

              // ── SAFFRON GLOW ────────────────────────────────────────
              if (glowOpacity > 0.001)
                Center(
                  child: Opacity(
                    opacity: (glowOpacity / 0.4).clamp(0.0, 1.0),
                    child: Transform.scale(
                      scale: glowScale,
                      child: const SizedBox(
                        width: 440,
                        height: 440,
                        child: DecoratedBox(
                          decoration: _kGlowDecoration,
                        ),
                      ),
                    ),
                  ),
                ),

              // ── LOGO (RepaintBoundary isolates logo rasterization) ─
              Positioned(
                left: logoLeft,
                top: logoTop,
                width: logoW,
                height: logoH,
                child: RepaintBoundary(
                  child: Transform(
                    transform: logoMatrix,
                    child: CustomPaint(
                      size: const Size(logoW, logoH),
                      painter: OdluaLogoPainter(
                        oProgress: oProgress,
                        crescentProgress: crescentProgress,
                        crescentVisible: crescentVisible,
                        letter0Progress: letter0,
                        letter1Progress: letter1,
                        letter2Progress: letter2,
                        letter3Progress: letter3,
                        isLetterVerticalRise: true,
                        logoOpacity: exitLogoFade,
                        logoColor: logoColor,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );

        // ClipPath ONLY applied when exit aperture is active (> 0)
        if (exitProgress > 0.0) {
          body = ClipPath(
            clipper: _InvertedCircleClipper(
              center: Offset(ox, oy),
              progress: exitProgress,
            ),
            child: body,
          );
        }

        return body;
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// CLIPPERS
// ═══════════════════════════════════════════════════════════════════════════

/// Inverted circular reveal: cuts an expanding circular hole through the
/// splash screen from [center] outward, revealing the underlying app screen.
class _InvertedCircleClipper extends CustomClipper<Path> {
  final Offset center;
  final double progress; // 0.0 (full splash) to 1.0 (fully revealed)

  static final Path _reusableClipperPath = Path();

  const _InvertedCircleClipper({
    required this.center,
    required this.progress,
  });

  @override
  Path getClip(Size size) {
    _reusableClipperPath.reset();
    if (progress <= 0.0) {
      _reusableClipperPath.addRect(Rect.fromLTWH(0, 0, size.width, size.height));
      return _reusableClipperPath;
    }
    if (progress >= 1.0) {
      return _reusableClipperPath; // whole splash clipped out
    }

    final dx = math.max(center.dx, size.width - center.dx);
    final dy = math.max(center.dy, size.height - center.dy);
    final maxRadius = math.sqrt(dx * dx + dy * dy);
    final radius = maxRadius * progress;

    _reusableClipperPath
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height))
      ..addOval(Rect.fromCircle(center: center, radius: radius))
      ..fillType = PathFillType.evenOdd;

    return _reusableClipperPath;
  }

  @override
  bool shouldReclip(_InvertedCircleClipper oldClipper) =>
      oldClipper.progress != progress || oldClipper.center != center;
}

/// Circular clipper for radial mask effects (e.g. map recede).
class _CircleClipper extends CustomClipper<Path> {
  final Offset center;
  final double radius;

  static final Path _reusableCirclePath = Path();

  const _CircleClipper({
    required this.center,
    required this.radius,
  });

  @override
  Path getClip(Size size) {
    _reusableCirclePath.reset();
    if (radius <= 0.0) return _reusableCirclePath;
    _reusableCirclePath.addOval(Rect.fromCircle(center: center, radius: radius));
    return _reusableCirclePath;
  }

  @override
  bool shouldReclip(_CircleClipper oldClipper) =>
      oldClipper.radius != radius || oldClipper.center != center;
}
