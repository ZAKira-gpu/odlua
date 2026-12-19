// ─────────────────────────────────────────
// Screen: App (Root Widget)
// Description: Orchestrates the full app lifecycle — splash → version
//              gate → onboarding → auth check → main layout.
// Contains: App, AuthWrapper, OdluaLayout (bottom-nav shell),
//           _VersionCheckResult, _UserDataLoader, deep-link handler
// ─────────────────────────────────────────

import 'dart:async';
import 'package:odlua/utils/helpers/scroll_visibility.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/authentication/email_verification_screen.dart';
import 'package:odlua/layout/authentication/widgets/terms_consent_screen.dart';
import 'package:odlua/layout/dishes/add_dishes/add_dishes_screen.dart';
import 'package:odlua/layout/authentication/account_type/account_type_screen.dart';
import 'package:odlua/layout/authentication/chef_application/chef_application_screen.dart';
import 'package:odlua/layout/force_update_screen.dart';
import 'package:odlua/layout/onboarding/onboarding.dart';
import 'package:odlua/layout/splash/animated_splash_screen.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/cubit/states.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/theme/theme.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'package:odlua/utils/helpers/onboarding_helper.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/notifications/deep_link_handler.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:odlua/utils/services/daily_quantity_refresh_service.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/services/app_update_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> {
  bool _showSplash = true;
  UpdateRequirement? _versionResult;
  StreamSubscription<UpdateRequirement>? _updateSub;
  bool _hasSeenOnboarding = false;
  late final Future<void> _initFuture;

  @override
  void initState() {
    super.initState();
    _initFuture = _runParallelInit();
    // Live listener: if the minimum version is raised in Firestore while the
    // app is open, the update screen appears immediately (and disappears if
    // the requirement is switched off again).
    _updateSub = AppUpdateService.instance.watch().listen((req) {
      if (!mounted) return;
      if (req.required != (_versionResult?.required ?? false)) {
        setState(() => _versionResult = req);
      }
    });
  }

  @override
  void dispose() {
    _updateSub?.cancel();
    super.dispose();
  }

  Future<void> _runParallelInit() async {
    DebugHelper.logInfo('🚀 _runParallelInit started in background');
    // 1. Version check
    try {
      DebugHelper.logInfo('📦 Starting version check...');
      _versionResult = await AppUpdateService.instance.check();
      DebugHelper.logInfo(
          '✅ Version check done: ${_versionResult?.required}');
    } catch (e) {
      DebugHelper.logError('Version check error: $e');
      _versionResult = null;
    }

    if (_versionResult?.required == true) {
      if (mounted) setState(() {});
      return;
    }

    // 2. Onboarding check
    try {
      DebugHelper.logInfo('📦 Starting onboarding check...');
      _hasSeenOnboarding = await OnboardingHelper.hasSeenOnboarding().timeout(
        const Duration(seconds: 2),
        onTimeout: () => false,
      );
      DebugHelper.logInfo('✅ Onboarding check done: $_hasSeenOnboarding');
    } catch (e) {
      DebugHelper.logError('Onboarding check error: $e');
      _hasSeenOnboarding = false;
    }

    DebugHelper.logInfo('🏁 _runParallelInit complete');
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    DebugHelper.logSuccess(
        'BUILD: Rendering main app with unified animated splash overlay, hasSeenOnboarding=$_hasSeenOnboarding');
    return BlocProvider(
      create: (context) => OdluaCubit()..getUserData(),
      child: _MainAppWithDeepLinkHandler(
        hasSeenOnboarding: _hasSeenOnboarding,
        versionResult: _versionResult,
        showSplash: _showSplash,
        initFuture: _initFuture,
        onSplashComplete: () {
          if (mounted) {
            setState(() => _showSplash = false);
          }
        },
      ),
    );
  }
}

/// Wrapper widget to handle deep link processing after navigator is ready
class _MainAppWithDeepLinkHandler extends StatefulWidget {
  final bool hasSeenOnboarding;
  final UpdateRequirement? versionResult;
  final bool showSplash;
  final Future<void> initFuture;
  final VoidCallback onSplashComplete;

  const _MainAppWithDeepLinkHandler({
    required this.hasSeenOnboarding,
    required this.versionResult,
    required this.showSplash,
    required this.initFuture,
    required this.onSplashComplete,
  });

  @override
  State<_MainAppWithDeepLinkHandler> createState() =>
      _MainAppWithDeepLinkHandlerState();
}

class _MainAppWithDeepLinkHandlerState
    extends State<_MainAppWithDeepLinkHandler> {
  late bool _hasSeenOnboarding;

  @override
  void initState() {
    super.initState();
    _hasSeenOnboarding = widget.hasSeenOnboarding;
    // Re-trigger pending deep links after first frame (when navigator is ready)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      // This ensures the navigatorKey is now attached to a MaterialApp
      // The DeepLinkHandler will automatically process any pending deep links
      DeepLinkHandler.instance.setNavigatorKey(navigatorKey);
    });
  }

  @override
  void didUpdateWidget(covariant _MainAppWithDeepLinkHandler oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.hasSeenOnboarding != oldWidget.hasSeenOnboarding) {
      _hasSeenOnboarding = widget.hasSeenOnboarding;
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentLocale = context.locale;
    return BlocBuilder<OdluaCubit, OdluaStates>(
      builder: (context, state) {
        final isCreamTheme = OdluaCubit.get(context).isCreamTheme;
        return MaterialApp(
          // KEY: Force full rebuild when locale changes so all pushed screens
          // also re-render with the new language immediately — no restart needed.
          key: ValueKey('${currentLocale.languageCode}_$isCreamTheme'),
          navigatorKey: navigatorKey,
          debugShowCheckedModeBanner: false,
          title: 'odlua',
          localizationsDelegates: context.localizationDelegates,
          supportedLocales: context.supportedLocales,
          locale: currentLocale,
          themeMode: ThemeMode.light,
          theme: AppTheme.lightTheme,
          builder: (context, child) {
            final mq = MediaQuery.of(context);
            final clampedScale = mq.textScaler.scale(1.0).clamp(0.85, 1.2);
            final mustUpdate =
                !widget.showSplash && widget.versionResult?.required == true;
            return MediaQuery(
              data: mq.copyWith(textScaler: TextScaler.linear(clampedScale)),
              // The update gate sits above the navigator, so it covers every
              // screen (including ones pushed on top of home) and can't be
              // dismissed with the back button.
              child: mustUpdate
                  ? ForceUpdateScreen(
                      updateMessage: widget.versionResult!
                          .messageFor(context.locale.languageCode),
                      storeUrl: widget.versionResult!.storeUrl,
                    )
                  : (child ?? const SizedBox.shrink()),
            );
          },
          onGenerateRoute: (settings) {
            switch (settings.name) {
              case '/home':
                return MaterialPageRoute(
                  builder: (_) => const OdluaLayout(),
                );
              case '/account_type':
                final userData = settings.arguments as Map<String, dynamic>?;
                return MaterialPageRoute(
                  builder: (_) => AccountTypeScreen(userData: userData ?? {}),
                );
              case '/chef_application':
                final userData = settings.arguments as Map<String, dynamic>?;
                return MaterialPageRoute(
                  builder: (_) => ChefApplicationScreen(userData: userData),
                );
              case '/login':
                return MaterialPageRoute(
                  builder: (_) => const LoginScreen(),
                );
              default:
                return null;
            }
          },
          home: Stack(
            fit: StackFit.expand,
            children: [
              // Base App Canvas (underneath splash, matches prototype .home #FFFDF8)
              if (!widget.showSplash)
                RepaintBoundary(
                  child: !_hasSeenOnboarding
                          ? OnboardingScreen(
                              onFinished: () async {
                                await OnboardingHelper.markOnboardingComplete();
                                if (mounted) {
                                  setState(() {
                                    _hasSeenOnboarding = true;
                                  });
                                }
                              },
                            )
                          : const AuthWrapper(),
                )
              else
                const ColoredBox(color: Color(0xFFFFFDF8)),

              // Single native/animated splash overlay on top
              if (widget.showSplash)
                AnimatedSplashScreen(
                  isAppReady: widget.initFuture,
                  onComplete: widget.onSplashComplete,
                  isCreamTheme: isCreamTheme,
                ),
            ],
          ),
        );
      },
    );
  }
}

class AuthWrapper extends StatefulWidget {
  const AuthWrapper({super.key});

  @override
  State<AuthWrapper> createState() => _AuthWrapperState();
}

class _AuthWrapperState extends State<AuthWrapper> {
  bool _timedOut = false;
  late final Stream<User?> _authStream;
  Timer? _timeoutTimer;

  @override
  void initState() {
    super.initState();
    // Cache the stream so it's stable across rebuilds
    _authStream = FirebaseAuth.instance.authStateChanges();
    // Timeout fallback: if auth check takes too long, proceed with current state
    _timeoutTimer = Timer(const Duration(seconds: 3), () {
      if (mounted && !_timedOut) {
        setState(() => _timedOut = true);
      }
    });
  }

  @override
  void dispose() {
    _timeoutTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: _authStream,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.waiting) {
          _timeoutTimer?.cancel();
        }
        DebugHelper.logInfo(
            'AuthWrapper: connState=${snapshot.connectionState}, hasData=${snapshot.hasData}, timedOut=$_timedOut');
        // If stream hasn't emitted yet, check current user directly (instant offline login)
        if (snapshot.connectionState == ConnectionState.waiting && !_timedOut) {
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser != null) {
            return _UserDataLoader(userId: currentUser.uid);
          }
          return const Scaffold(
            backgroundColor: Color(0xFFFFFDF8),
            body: SizedBox.expand(),
          );
        }

        if (snapshot.hasError) {
          DebugHelper.logError('AuthWrapper: stream error=${snapshot.error}');
          // On auth error, try to proceed with current user if available
          final currentUser = FirebaseAuth.instance.currentUser;
          if (currentUser != null) {
            return const OdluaLayout();
          }
          return const LoginScreen();
        }

        // Use stream data if available, otherwise check current user (offline support)
        final user = snapshot.data ??
            (_timedOut ? FirebaseAuth.instance.currentUser : null);
        if (user != null) {
          DebugHelper.logSuccess(
              'AuthWrapper: user logged in uid=${user.uid}, showing UserDataLoader');
          return _UserDataLoader(userId: user.uid);
        }

        DebugHelper.logInfo('AuthWrapper: no user, showing LoginScreen');
        // User not logged in
        return const LoginScreen();
      },
    );
  }
}

/// Separate widget to load user data with timeout
class _UserDataLoader extends StatefulWidget {
  final String userId;
  const _UserDataLoader({required this.userId});

  @override
  State<_UserDataLoader> createState() => _UserDataLoaderState();
}

class _UserDataLoaderState extends State<_UserDataLoader> {
  bool _needsTermsConsent = false;
  bool _needsEmailVerification = false;
  String _requiredTermsVersion = LegalLinksHelper.activeTermsVersion;

  @override
  void initState() {
    super.initState();
    _loadUserData();
  }

  Future<void> _loadUserData() async {
    try {
      String activeVersion = LegalLinksHelper.activeTermsVersion;
      try {
        final cfg = await FirebaseFirestore.instance
            .collection('app_config')
            .doc('legal_config')
            .get()
            .timeout(const Duration(seconds: 2));
        final v = cfg.data()?['termsVersion']?.toString().trim();
        if (v != null && v.isNotEmpty) {
          activeVersion = v;
        }
      } catch (_) {}

      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.userId)
          .get()
          .timeout(const Duration(seconds: 3));

      if (doc.exists && mounted) {
        final data = doc.data();
        final currentUser = FirebaseAuth.instance.currentUser;
        final requiresEmail = data?['requiresEmailVerification'] == true &&
            !(currentUser?.emailVerified ?? true);
        final storedTerms = data?['termsVersion']?.toString().trim() ?? '';
        final needsTerms = storedTerms != activeVersion;
        if (requiresEmail || needsTerms) {
          setState(() {
            _requiredTermsVersion = activeVersion;
            _needsEmailVerification = requiresEmail;
            _needsTermsConsent = !requiresEmail && needsTerms;
          });
        }
      }
    } catch (e) {
      DebugHelper.logWarning('User data preload failed: $e');
    }

    // Silently reset dish stock once per day for chef users (fire-and-forget)
    DailyQuantityRefreshService.runIfNeeded();
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (_needsEmailVerification && currentUser != null) {
      return EmailVerificationScreen(
        email: currentUser.email ?? '',
        user: currentUser,
        phoneNumber: currentUser.phoneNumber,
      );
    }
    if (_needsTermsConsent) {
      return TermsConsentScreen(
        userId: widget.userId,
        requiredVersion: _requiredTermsVersion,
        onAccepted: () {
          if (mounted) {
            setState(() => _needsTermsConsent = false);
          }
        },
      );
    }
    return const OdluaLayout();
  }
}

class OdluaLayout extends StatefulWidget {
  final String? focusTab;
  final String? focusedMessageId;

  const OdluaLayout({
    super.key,
    this.focusTab,
    this.focusedMessageId,
  });

  @override
  State<OdluaLayout> createState() => _OdluaLayoutState();
}

class _OdluaLayoutState extends State<OdluaLayout> with WidgetsBindingObserver {
  Timer? _presenceTimer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    unawaited(LocationService().init(requestPermission: true));
    _startPresenceHeartbeat();
  }

  void _startPresenceHeartbeat() {
    if (FirebaseAuth.instance.currentUser == null) return;
    unawaited(ChatRepository().updatePresence(true));
    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(
      const Duration(seconds: 60),
      (_) {
        if (FirebaseAuth.instance.currentUser != null) {
          unawaited(ChatRepository().updatePresence(true));
        }
      },
    );
  }

  void _stopPresenceHeartbeat() {
    _presenceTimer?.cancel();
    _presenceTimer = null;
    if (FirebaseAuth.instance.currentUser != null) {
      unawaited(ChatRepository().updatePresence(false));
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPresenceHeartbeat();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _stopPresenceHeartbeat();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stopPresenceHeartbeat();
    super.dispose();
  }

  void _onTabTapped(
    int index,
    OdluaCubit cubit,
    OdluaStates state,
    bool isGuest,
  ) {
    HapticFeedback.lightImpact();
    // Guest users can only access Home (0) and Menu (1)
    if (isGuest && index >= 2) {
      Navigator.pushNamed(context, '/login');
      return;
    }
    // Center '+' button: opens the Share a Meal screen directly
    if (index == 2) {
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => const AddDishesScreen(),
          fullscreenDialog: true,
        ),
      );
      return;
    }
    navBarsVisible.value = true;
    cubit.changeBottomNavBar(index);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<OdluaCubit, OdluaStates>(
      listener: (context, state) {},
      builder: (context, state) {
        final cubit = OdluaCubit.get(context);
        final isGuest = FirebaseAuth.instance.currentUser == null;
        final isDark = Theme.of(context).brightness == Brightness.dark;
        final barBgColor = isDark ? const Color(0xFF1E293B) : MainColors.surfaceColor;
        final borderColor =
            isDark ? const Color(0xFF334155) : MainColors.mainColor.withValues(alpha: 0.08);

        return Scaffold(
          body: cubit.screens[cubit.currentIndex],
          bottomNavigationBar: HideOnScroll(
            fromTop: false,
            child: Container(
            decoration: BoxDecoration(
              color: barBgColor,
              border: Border(
                top: BorderSide(color: borderColor, width: 1),
              ),
              boxShadow: [
                BoxShadow(
                  color: MainColors.mainColor.withValues(alpha: 0.06),
                  blurRadius: 16,
                  offset: const Offset(0, -4),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 62),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      // Tab 0: Home
                      _buildNavItem(
                        index: 0,
                        currentIndex: cubit.currentIndex,
                        icon: Iconsax.home_2,
                        activeIcon: Iconsax.home_15,
                        label: 'Home'.tr(),
                        onTap: () => _onTabTapped(0, cubit, state, isGuest),
                      ),

                      // Tab 1: Explore
                      _buildNavItem(
                        index: 1,
                        currentIndex: cubit.currentIndex,
                        icon: Iconsax.discover_1,
                        activeIcon: Iconsax.discover5,
                        label: 'Explore'.tr(),
                        onTap: () => _onTabTapped(1, cubit, state, isGuest),
                      ),

                      // Tab 2: Floating Action Center Button (Add Food / Share)
                      _buildCenterActionButton(
                        context: context,
                        isActive: cubit.currentIndex == 2,
                        onTap: () => _onTabTapped(2, cubit, state, isGuest),
                      ),

                      // Tab 3: Activity (or Dashboard for sellers)
                      _buildNavItem(
                        index: 3,
                        currentIndex: cubit.currentIndex,
                        icon: Icons.grid_view_rounded,
                        activeIcon: Icons.grid_view_rounded,
                        label: cubit.isSeller ? 'Dashboard'.tr() : 'activity'.tr(),
                        onTap: () => _onTabTapped(3, cubit, state, isGuest),
                      ),

                      // Tab 4: Profile
                      _buildNavItem(
                        index: 4,
                        currentIndex: cubit.currentIndex,
                        icon: Iconsax.user,
                        activeIcon: Iconsax.profile_circle5,
                        label: 'Profile'.tr(),
                        onTap: () => _onTabTapped(4, cubit, state, isGuest),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          ),
        );
      },
    );
  }

  Widget _buildNavItem({
    required int index,
    required int currentIndex,
    required IconData icon,
    required IconData activeIcon,
    required String label,
    required VoidCallback onTap,
  }) {
    final isSelected = currentIndex == index;
    final color = isSelected ? MainColors.mainColor : MainColors.textTertiary;

    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
              decoration: BoxDecoration(
                color: isSelected
                    ? MainColors.mainColor.withValues(alpha: 0.10)
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                isSelected ? activeIcon : icon,
                color: color,
                size: 22,
              ),
            ),
            const SizedBox(height: 2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w500,
                    color: color,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCenterActionButton({
    required BuildContext context,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    final isCompact = MediaQuery.sizeOf(context).width < 360;
    final btnSize = isCompact ? 42.0 : 48.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.symmetric(horizontal: isCompact ? 4 : 6),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Transform.translate(
              offset: const Offset(0, -6),
              child: Container(
                width: btnSize,
                height: btnSize,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      MainColors.accentColor,
                      MainColors.secondaryColor,
                    ],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: MainColors.accentColor.withValues(alpha: 0.40),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Center(
                  child: Icon(
                    Icons.add_rounded,
                    color: Colors.white,
                    size: isCompact ? 24 : 28,
                  ),
                ),
              ),
            ),
            Transform.translate(
              offset: const Offset(0, -4),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  'Add'.tr(),
                  style: TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: isActive ? MainColors.mainColor : MainColors.textTertiary,
                    letterSpacing: -0.2,
                  ),
                  maxLines: 1,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
