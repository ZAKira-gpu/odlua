// ─────────────────────────────────────────
// Widget: HomeHeaderWidget
// Description: Top section of the home screen — greeting, user
//              location display, avatar, and notification bell.
// Contains: Location label, avatar, notification badge
// ─────────────────────────────────────────

import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:odlua/layout/home/widgets/header/location_selection_modal.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'package:odlua/layout/chat/chat_list_screen.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:odlua/utils/constants/image_strings.dart';

class HomeHeaderWidget extends StatefulWidget {
  const HomeHeaderWidget({super.key});

  @override
  State<HomeHeaderWidget> createState() => _HomeHeaderWidgetState();
}

class _HomeHeaderWidgetState extends State<HomeHeaderWidget> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final LocationService _locationService = LocationService();

  StreamSubscription<QuerySnapshot>? _chatsSubscription;
  int _totalUnreadCount = 0;
  String _currentUserId = '';

  @override
  void initState() {
    super.initState();
    _locationService.addListener(_onLocationChanged);
    _initializeUnreadCount();
  }

  @override
  void dispose() {
    _locationService.removeListener(_onLocationChanged);
    _chatsSubscription?.cancel();
    super.dispose();
  }

  void _onLocationChanged() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) setState(() {});
    });
  }

  Future<void> _initializeUnreadCount() async {
    final user = _auth.currentUser;
    if (user == null) return;

    _currentUserId = user.uid;

    try {
      _chatsSubscription = _firestore
          .collection('chats')
          .where('participants', arrayContains: _currentUserId)
          .snapshots()
          .listen(_onChatsUpdate, onError: _onChatsError);
    } catch (e) {
      DebugHelper.logError('header.error_initializing_unread'.tr(), error: e);
    }
  }

  void _onChatsUpdate(QuerySnapshot snapshot) {
    int totalUnread = 0;

    for (final doc in snapshot.docs) {
      final data = doc.data() as Map<String, dynamic>;
      final unreadCounts =
          Map<String, dynamic>.from(data['unreadCounts'] ?? {});
      final unreadCount = (unreadCounts[_currentUserId] as num? ?? 0).toInt();
      totalUnread += unreadCount;
    }

    if (mounted) {
      setState(() {
        _totalUnreadCount = totalUnread;
      });
    }
  }

  void _onChatsError(error) {
    DebugHelper.logError('header.error_unread_stream'.tr(), error: error);
  }

  void _showLanguageDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('select_language'.tr()),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildLanguageOption(context, 'English', const Locale('en')),
            _buildLanguageOption(context, 'العربية', const Locale('ar')),
            _buildLanguageOption(context, 'Deutsch', const Locale('de')),
            _buildLanguageOption(context, 'Français', const Locale('fr')),
          ],
        ),
      ),
    );
  }

  Widget _buildLanguageOption(
      BuildContext context, String name, Locale locale) {
    final isSelected = context.locale == locale;
    return ListTile(
      title: Text(name),
      trailing: isSelected
          ? const Icon(Icons.check_circle, color: Colors.green)
          : null,
      onTap: () async {
        await context.setLocale(locale);
        if (!context.mounted) return;
        Navigator.pop(context);
        setState(() {});
      },
    );
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    String greetingKey;
    if (hour >= 5 && hour < 12) {
      greetingKey = 'greeting_morning';
    } else if (hour >= 12 && hour < 17) {
      greetingKey = 'greeting_afternoon';
    } else {
      greetingKey = 'greeting_evening';
    }
    final greeting = greetingKey.tr();

    final user = _auth.currentUser;
    final displayName = user?.displayName?.trim();
    if (displayName != null && displayName.isNotEmpty) {
      final firstName = displayName.split(' ').first;
      return '$greeting, $firstName';
    }
    return greeting;
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 360;
    final horizontalPad = isCompact ? 12.0 : AppSpacing.screenMarginLarge;

    return Padding(
      padding: EdgeInsets.symmetric(horizontal: horizontalPad),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── 1. Top Bar: Brand Wordmark (Left) + Actions (Right) ──
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Official brand logo
              SvgPicture.asset(
                NImages.logoWordmark,
                height: isCompact ? 22 : 28,
              ),
              SizedBox(width: isCompact ? 6 : 8),

              // Actions: Location pill, Language, Messages
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    // Location Pill (shows Postal Code + City, taps open GPS/Manual sheet)
                    Flexible(
                      child: GestureDetector(
                        onTap: () => LocationSelectionModal.show(context),
                        child: Container(
                          padding: EdgeInsets.symmetric(
                            horizontal: isCompact ? 7 : 9,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            color: shareTint,
                            borderRadius: BorderRadius.circular(99),
                            border: Border.all(
                                color: const Color(0xFFF6D99E).withValues(alpha: 0.9)),
                            boxShadow: [
                              BoxShadow(
                                color: mainColor.withValues(alpha: 0.04),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.location_on,
                                  size: 13, color: mainColor),
                              const SizedBox(width: 3),
                              Flexible(
                                child: Text(
                                  _locationService.displayLocation,
                                  style: TextStyle(
                                    fontSize: isCompact ? 11.0 : 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: textPrimary,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 2),
                              Icon(Icons.keyboard_arrow_down,
                                  size: 14, color: textSecondary),
                            ],
                          ),
                        ),
                      ),
                    ),
                    SizedBox(width: isCompact ? 4 : 6),
                    _buildModernIconButton(
                      context,
                      Icons.language,
                      () => _showLanguageDialog(context),
                      isCompact: isCompact,
                    ),
                    SizedBox(width: isCompact ? 4 : 6),
                    _buildModernIconButton(
                      context,
                      Iconsax.message,
                      () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const ChatListScreen()),
                        );
                      },
                      badgeCount: _totalUnreadCount,
                      isCompact: isCompact,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 8),

          // ── 2. Greeting Section (Page 2 #2) ──
          Text(
            _getGreeting(),
            style: TextStyle(
              fontSize: isCompact ? 19 : 22,
              fontWeight: FontWeight.w800,
              color: textPrimary,
              letterSpacing: -0.4,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _buildModernIconButton(
      BuildContext context, IconData icon, VoidCallback onTap,
      {int badgeCount = 0, bool isCompact = false}) {
    return GestureDetector(
      onTap: onTap,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            padding: EdgeInsets.all(isCompact ? 6.5 : AppSpacing.s8),
            decoration: BoxDecoration(
              color: surfaceColor,
              borderRadius: BorderRadius.circular(AppSpacing.radiusM),
              border: Border.all(color: mainColor.withValues(alpha: 0.12)),
              boxShadow: [
                BoxShadow(
                  color: mainColor.withValues(alpha: 0.04),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Icon(
              icon,
              size: isCompact ? 18 : 20,
              color: mainColor,
            ),
          ),
          if (badgeCount > 0)
            Positioned(
              right: -4,
              top: -4,
              child: Container(
                padding: const EdgeInsets.all(3.5),
                decoration: BoxDecoration(
                  color: accentColor,
                  shape: BoxShape.circle,
                  border: Border.all(color: Colors.white, width: 1.8),
                ),
                constraints: const BoxConstraints(
                  minWidth: 18,
                  minHeight: 18,
                ),
                child: Text(
                  badgeCount > 9 ? '9+' : badgeCount.toString(),
                  style: TextStyle(
                    color: mainColor,
                    fontSize: 8.5,
                    fontWeight: FontWeight.w900,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class HeaderWidget extends StatelessWidget {
  const HeaderWidget({super.key});

  @override
  Widget build(BuildContext context) =>
      Scaffold(body: Center(child: Text('header_widget'.tr())));
}
