// ─────────────────────────────────────────
// Screen: ProfileScreen
// Description: Current user’s profile hub — avatar, stats, settings
//              tiles (personal data, addresses, cards, allergies,
//              language, support, logout, delete account).
// Contains: Profile header, settings list, sign-out, navigation
// ─────────────────────────────────────────
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/authentication/phone_verification_screen.dart';
import 'package:odlua/layout/client_orders/client_orders_screen.dart';
import 'package:odlua/layout/favorites/favorites_screen.dart';
import 'package:odlua/layout/follow/follow_list_screen.dart';
import 'package:odlua/layout/profile/allergy_tags/allergy_tags_screen.dart';
import 'package:odlua/layout/profile/delete_account/delete_account_screen.dart';
import 'package:odlua/layout/profile/personal_data/personal_data_screen.dart';
import 'package:odlua/layout/profile/saved_addresses.dart';
import 'package:odlua/layout/profile/support/contact_support/contact_support_screen.dart';
import 'package:odlua/layout/profile/support/help_center/help_center_screen.dart';
import 'package:odlua/layout/seller/business_onboarding/business_onboarding_flow.dart';
import 'package:odlua/layout/seller/business_onboarding/business_profile_edit_screen.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/helpers/cache_helper.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:odlua/utils/services/thanks_service.dart';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:odlua/utils/constants/image_strings.dart';
import 'package:url_launcher/url_launcher.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  bool _isLoading = true;
  bool _isSeller = false;
  bool _isOrganization = false;
  Map<String, dynamic>? userData;

  String get _displayName =>
      userData?['name'] as String? ??
      FirebaseAuth.instance.currentUser?.displayName ??
      'User'.tr();

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get()
          .timeout(const Duration(seconds: 4));

      if (mounted && doc.exists) {
        final fetched = doc.data();
        final isSeller = fetched?['businessApproved'] == true;
        setState(() {
          userData = fetched;
          _isSeller = isSeller;
          _isOrganization = fetched?['isOrganization'] == true;
          _isLoading = false;
        });
        try {
          final cubit = OdluaCubit.get(context);
          if (cubit.isSeller != isSeller) {
            cubit.getUserData(forceRefresh: true);
          }
        } catch (_) {}
      } else if (mounted) {
        setState(() => _isLoading = false);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _signOut() async {
    await ChatRepository().updatePresence(false);
    await CacheHelper.removeData(key: 'cachedRoleUid');
    await CacheHelper.removeData(key: 'isSeller');
    await CacheHelper.removeData(key: 'businessPillar');
    await CacheHelper.removeData(key: 'businessType');
    await FirebaseAuth.instance.signOut();
    if (!mounted) return;
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  }


  String _getInitials(String name) {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return 'U';
    final parts = trimmed.split(' ');
    if (parts.length == 1) {
      return parts[0].isNotEmpty ? parts[0][0].toUpperCase() : 'U';
    }
    final firstChar = parts.first.isNotEmpty ? parts.first[0] : '';
    final lastChar = parts.last.isNotEmpty ? parts.last[0] : '';
    final initials = '$firstChar$lastChar'.toUpperCase();
    return initials.isNotEmpty ? initials : 'U';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SpColors.paper,
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: SpColors.green))
          : SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildHeader(),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                      child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ─────────────────────────────────────────────────────────
                    // MY ACTIVITY (PDF Page 12 #2)
                    // ─────────────────────────────────────────────────────────
                    _buildSectionLabel('my_activity'.tr()),
                    const SizedBox(height: 10),

                    _buildCard(
                      icon: Iconsax.receipt_2,
                      title: 'my_orders_and_requests'.tr(),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const ClientOrdersScreen()),
                      ),
                    ),

                    _buildCard(
                      icon: Icons.bookmark_border_rounded,
                      title: 'saved'.tr(),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const FavoritesScreen()),
                      ),
                    ),

                    _buildCard(
                      icon: Iconsax.profile_2user,
                      title: 'following_tab'.tr(),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const FollowListScreen()),
                      ),
                    ),

                    const SizedBox(height: 20),

                    // ─────────────────────────────────────────────────────────
                    // ACCOUNT SECTION (PDF Page 33)
                    // ─────────────────────────────────────────────────────────
                    _buildSectionLabel('account'.tr()),
                    const SizedBox(height: 10),

                    _buildCard(
                      icon: Iconsax.user,
                      title: 'profile_personal_data'.tr(),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const PersonalDataScreen()),
                      ).then((_) => _fetchUserData()),
                    ),

                    Builder(
                      builder: (context) {
                        final phone = userData?['phone']?.toString() ?? '';
                        final isVerified =
                            userData?['phoneVerified'] == true &&
                                phone.isNotEmpty;
                        return _buildCard(
                          icon: Icons.phone_android_rounded,
                          iconColor: isVerified
                              ? SpColors.verified
                              : SpColors.roots,
                          title: 'phone_verification'.tr(),
                          subtitle: phone.isNotEmpty
                              ? phone
                              : 'verify_phone_now'.tr(),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isVerified
                                  ? SpColors.discChip
                                  : SpColors.shareBg,
                              borderRadius: BorderRadius.circular(99),
                            ),
                            child: Text(
                              isVerified
                                  ? 'phone_verified'.tr()
                                  : 'phone_not_verified'.tr(),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: isVerified
                                    ? SpColors.green
                                    : SpColors.roots,
                              ),
                            ),
                          ),
                          onTap: () async {
                            final verified = await Navigator.push<bool>(
                              context,
                              MaterialPageRoute(
                                builder: (_) => PhoneVerificationScreen(
                                  initialPhone: phone,
                                  isPostSignup: false,
                                ),
                              ),
                            );
                            if (verified == true && mounted) {
                              _fetchUserData();
                            }
                          },
                        );
                      },
                    ),

                    // Organizations don't use saved personal addresses
                    if (!_isOrganization)
                      _buildCard(
                        icon: Iconsax.location,
                        title: 'profile_saved_addresses'.tr(),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const SavedAddressesScreen()),
                        ),
                      ),

                    _buildCard(
                      icon: Iconsax.warning_2,
                      title: 'profile_allergy_tags'.tr(),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const AllergyTagsScreen()),
                      ).then((_) => _fetchUserData()),
                    ),

                    // Language Switcher - matches card style
                    _buildLanguageCard(context),

                    const SizedBox(height: 20),

                    // ── START SELLING ON ODLUA (Page 12 #4) ──
                    if (!_isSeller) ...[
                      GestureDetector(
                        onTap: () => BusinessOnboardingFlow.open(context, userData: userData)
                            .then((_) => _fetchUserData()),
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: SpColors.green,
                            borderRadius: BorderRadius.circular(24),
                            boxShadow: [
                              BoxShadow(
                                color: const Color(0xFF173B2F).withValues(alpha: 0.18),
                                blurRadius: 14,
                                offset: const Offset(0, 5),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: SpColors.saffron,
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.storefront_rounded,
                                  color: SpColors.green,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'start_selling_on_odlua'.tr(),
                                      style: const TextStyle(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    const Text(
                                      'Home chef, restaurant, bakery, farm or shop',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.white70,
                                        height: 1.25,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(Icons.arrow_forward_rounded, color: SpColors.saffron, size: 20),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 20),
                    ] else ...[
                      _buildSectionLabel('business'.tr()),
                      const SizedBox(height: 10),

                      _buildCard(
                        icon: Iconsax.setting_2,
                        title: 'business_settings'.tr(),
                        onTap: () => userData?['businessApproved'] == true
                            ? Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => const BusinessProfileEditScreen()),
                              ).then((_) => _fetchUserData())
                            : BusinessOnboardingFlow.open(context, userData: userData)
                                .then((_) => _fetchUserData()),
                      ),
                      const SizedBox(height: 20),
                    ],

                    // ─────────────────────────────────────────────────────────
                    // SUPPORT & LEGAL
                    // ─────────────────────────────────────────────────────────
                    _buildSectionLabel('support'.tr()),
                    const SizedBox(height: 10),

                    _buildCard(
                      icon: Iconsax.message_question,
                      title: 'help_and_contact'.tr(),
                      onTap: () => _showHelpAndContactModal(context),
                    ),

                    _buildCard(
                      icon: Iconsax.document_text,
                      title: 'terms_and_policies'.tr(),
                      onTap: () => _showTermsAndPoliciesModal(context),
                    ),

                    const SizedBox(height: 20),
                    // ─────────────────────────────────────────────────────────
                    // ACCOUNT ACTIONS
                    // ─────────────────────────────────────────────────────────
                    _buildCard(
                      icon: Iconsax.logout,
                      title: 'logout'.tr(),
                      iconColor: SpColors.danger,
                      titleColor: SpColors.danger,
                      onTap: _signOut,
                    ),

                    _buildCard(
                      icon: Iconsax.trash,
                      title: 'delete_account'.tr(),
                      iconColor: SpColors.danger,
                      titleColor: SpColors.danger,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                            builder: (_) => const DeleteAccountScreen()),
                      ),
                    ),

                    const SizedBox(height: 28),
                    _buildSocialMediaSection(),
                    const SizedBox(height: 24),
                    Center(
                      child: SvgPicture.asset(
                        NImages.logoSymbol,
                        height: 28,
                        width: 28,
                        colorFilter: ColorFilter.mode(
                          SpColors.green.withValues(alpha: 0.35),
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'app_version'.tr(),
                        style: TextStyle(
                          color: SpColors.text2,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
                    ),
                  ],
                ),
              ),
    );
  }

  Widget _buildSocialMediaSection() {
    return Column(
      children: [
        Text(
          'follow_us'.tr(),
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: SpColors.text2,
            letterSpacing: 0.5,
          ),
        ),
        const SizedBox(height: 12),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _buildSocialSvgIcon(
              svgAsset: 'assets/logos/instagram.svg',
              label: 'Instagram',
              url: 'https://www.instagram.com/odlua.app?igsi=MXA2bmE2ZDRscGg3NA==',
            ),
            const SizedBox(width: 16),
            _buildSocialSvgIcon(
              svgAsset: 'assets/logos/tiktok.svg',
              label: 'TikTok',
              url: 'https://www.tiktok.com/@odlua.app?_r=1&_t=ZS-997t1ruOTRq',
            ),
            const SizedBox(width: 16),
            _buildSocialIcon(
              icon: Iconsax.global,
              label: 'Website',
              color: SpColors.green,
              url: 'https://odlua.com',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSocialSvgIcon({
    required String svgAsset,
    required String label,
    required String url,
  }) {
    return Material(
      color: SpColors.cream,
      shape: const CircleBorder(),
      elevation: 0,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      child: InkWell(
        onTap: () => _launchExternalUrl(url),
        customBorder: const CircleBorder(),
        child: Container(
          width: 44,
          height: 44,
          padding: const EdgeInsets.all(10),
          alignment: Alignment.center,
          child: SvgPicture.asset(
            svgAsset,
            fit: BoxFit.contain,
          ),
        ),
      ),
    );
  }

  Widget _buildSocialIcon({
    required IconData icon,
    required String label,
    required Color color,
    required String url,
  }) {
    return Material(
      color: SpColors.cream,
      shape: const CircleBorder(),
      elevation: 0,
      shadowColor: Colors.black.withValues(alpha: 0.08),
      child: InkWell(
        onTap: () => _launchExternalUrl(url),
        customBorder: const CircleBorder(),
        child: Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          child: Icon(icon, color: color, size: 22),
        ),
      ),
    );
  }

  Future<void> _launchExternalUrl(String urlString) async {
    try {
      final uri = Uri.parse(urlString);
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!launched) {
        await launchUrl(
          uri,
          mode: LaunchMode.platformDefault,
        );
      }
    } catch (e) {
      debugPrint('Error launching URL ($urlString): $e');
    }
  }


  void _showHelpAndContactModal(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: SpColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: SpColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'help_and_contact'.tr(),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: SpColors.green),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: SpColors.cream,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Iconsax.message_question, color: SpColors.green),
                ),
                title: Text('profile_help_center'.tr(), style: const TextStyle(fontWeight: FontWeight.w700, color: SpColors.green)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpCenterScreen()));
                },
              ),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: SpColors.cream,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Iconsax.call, color: SpColors.green),
                ),
                title: Text('profile_contact_support'.tr(), style: const TextStyle(fontWeight: FontWeight.w700, color: SpColors.green)),
                trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 14),
                onTap: () {
                  Navigator.pop(ctx);
                  Navigator.push(context, MaterialPageRoute(builder: (_) => const ContactSupportScreen()));
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showTermsAndPoliciesModal(BuildContext context) {
    final items = <({String title, String url})>[
      (
        title: 'legal_menu_impressum'.tr(),
        url: LegalLinksHelper.impressumUrl,
      ),
      (
        title: 'legal_menu_privacy'.tr(),
        url: LegalLinksHelper.privacyUrl,
      ),
      (
        title: 'legal_menu_terms'.tr(),
        url: LegalLinksHelper.termsUrl,
      ),
      (
        title: 'legal_menu_purchases'.tr(),
        url: LegalLinksHelper.purchasesUrl,
      ),
      (
        title: 'legal_menu_sellers'.tr(),
        url: LegalLinksHelper.sellersUrl,
      ),
      (
        title: 'legal_menu_contact'.tr(),
        url: LegalLinksHelper.contactUrl,
      ),
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: SpColors.paper,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: SpColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'terms_and_policies'.tr(),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: SpColors.green),
              ),
              const SizedBox(height: 12),
              ...items.map(
                (item) => ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: SpColors.cream,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Iconsax.document_text,
                        color: SpColors.green, size: 18),
                  ),
                  title: Text(
                    item.title,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: SpColors.green),
                  ),
                  trailing: Icon(
                    Icons.open_in_new_rounded,
                    size: 16,
                    color: Colors.grey.shade500,
                  ),
                  onTap: () {
                    Navigator.pop(ctx);
                    LegalLinksHelper.openInAppUrl(item.url, context: context);
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionLabel(String label) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, top: 4),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsetsDirectional.only(end: 6),
            decoration: BoxDecoration(color: SpColors.saffron, borderRadius: BorderRadius.circular(4)),
          ),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: SpColors.green,
              letterSpacing: 0.5,
            ),
          ),
        ],
      ),
    );
  }

  // ── Brand header: tint background, blob, O-shaped photo ──
  Widget _buildHeader() {
    final photo = (userData?['photoURL'] ?? '').toString();
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
    final tint = _isSeller
        ? SpTint.of((userData?['businessPillar'] ?? 'taste').toString())
        : SpTint.share;
    Widget initials() => Container(
          color: tint.shape,
          alignment: Alignment.center,
          child: Text(
            _getInitials(_displayName),
            style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w900, color: SpColors.green),
          ),
        );
    return Container(
      width: double.infinity,
      color: tint.bg,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          PositionedDirectional(
            end: -70,
            top: -30,
            child: Transform.rotate(
              angle: 0.14,
              child: Container(
                width: 240,
                height: 210,
                decoration: BoxDecoration(
                  color: tint.shape,
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.elliptical(100, 118),
                    topRight: Radius.elliptical(140, 100),
                    bottomRight: Radius.elliptical(108, 110),
                    bottomLeft: Radius.elliptical(132, 92),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      SizedBox(
                        width: 96,
                        height: 110,
                        child: OFrame(
                          border: 4,
                          shadow: true,
                          child: photo.isNotEmpty
                              ? CachedNetworkImage(memCacheWidth: 600, 
                                  imageUrl: photo,
                                  fit: BoxFit.cover,
                                  errorWidget: (_, __, ___) => initials(),
                                )
                              : initials(),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _displayName,
                              style: const TextStyle(
                                fontSize: 24,
                                height: 1.2,
                                fontWeight: FontWeight.w900,
                                color: SpColors.green,
                              ),
                            ),
                            const SizedBox(height: 8),
                            StreamBuilder<int>(
                              stream: ThanksService.watchThanksCount(uid),
                              builder: (context, thanksSnap) {
                                final docThanks = (userData?['heartsCount'] as num?)?.toInt() ??
                                    (userData?['thanksCount'] as num?)?.toInt() ??
                                    0;
                                final liveThanks = thanksSnap.data ?? docThanks;
                                final count = liveThanks > docThanks ? liveThanks : docThanks;
                                final place = [userData?['postalCode'], userData?['city']]
                                    .where((e) => e != null && e.toString().trim().isNotEmpty)
                                    .join(' ');
                                return Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    if (!_isSeller)
                                      _headerChip('❤️ ${'thanks_count'.tr(args: [count.toString()])}'),
                                    if (place.isNotEmpty) _headerChip('📍 $place'),
                                  ],
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: OutlinedButton.icon(
                      onPressed: () {
                        if (uid.isEmpty) return;
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChefProfileScreen(chefId: uid, isShareCook: !_isSeller),
                          ),
                        );
                      },
                      icon: const Icon(Iconsax.shop, size: 18),
                      label: Text('view_my_public_page'.tr(),
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900)),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SpColors.green,
                        backgroundColor: SpColors.paper.withValues(alpha: 0.6),
                        side: const BorderSide(color: SpColors.green, width: 2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _headerChip(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: SpColors.paper, borderRadius: BorderRadius.circular(999)),
        child: Text(text,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SpColors.green)),
      );



  Widget _buildLanguageCard(BuildContext context) {
    final currentLocale = context.locale;
    final languageName = _getLanguageDisplayName(currentLocale.languageCode);

    return _buildCard(
      icon: Iconsax.language_circle,
      title: 'profile_select_language'.tr(),
      subtitle: languageName,
      onTap: () => _showLanguageBottomSheet(context),
    );
  }
  void _showLanguageBottomSheet(BuildContext context) {
    final supportedLocales = context.supportedLocales;
    final currentLocale = context.locale;

    showModalBottomSheet(
      context: context,
      backgroundColor: SpColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: SpColors.line,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'select_language'.tr(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: SpColors.green,
                  ),
                ),
                const SizedBox(height: 16),
                ...supportedLocales.map((locale) {
                  final isSelected = locale == currentLocale;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? SpColors.cream
                          : SpColors.paper,
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? Border.all(color: SpColors.green, width: 1.5)
                          : Border.all(color: SpColors.line),
                    ),
                    child: ListTile(
                      onTap: () {
                        context.setLocale(locale);
                        Navigator.pop(ctx);
                      },
                      leading: Text(
                        _getFlag(locale.languageCode),
                        style: const TextStyle(fontSize: 24),
                      ),
                      title: Text(
                        _getLanguageDisplayName(locale.languageCode),
                        style: TextStyle(
                          fontWeight:
                              isSelected ? FontWeight.w600 : FontWeight.w500,
                          color: SpColors.green,
                        ),
                      ),
                      trailing: isSelected
                          ? const Icon(Iconsax.tick_circle5,
                              color: SpColors.green, size: 22)
                          : null,
                    ),
                  );
                }),
              ],
            ),
          ),
        ),
      );
      },
    );
  }

  String _getLanguageDisplayName(String lang) {
    switch (lang) {
      case 'en':
        return 'English';
      case 'ar':
        return 'العربية';
      case 'de':
        return 'Deutsch';
      case 'fr':
        return 'Français';
      default:
        return 'English';
    }
  }

  String _getFlag(String lang) {
    switch (lang) {
      case 'en':
        return '🇺🇸';
      case 'ar':
        return '🇸🇦';
      case 'de':
        return '🇩🇪';
      case 'fr':
        return '🇫🇷';
      default:
        return '🌐';
    }
  }

  Widget _buildCard({
    required IconData icon,
    required String title,
    String? subtitle,
    Color? iconColor,
    Color? titleColor,
    Widget? trailing,
    VoidCallback? onTap,
  }) {
    final danger = titleColor != null;
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: SpColors.paper,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: SpColors.line),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: danger ? const Color(0xFFF6DCCB) : SpColors.cream,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Icon(icon, size: 20, color: iconColor ?? SpColors.green),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: titleColor ?? SpColors.green,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(subtitle, style: const TextStyle(fontSize: 12.5, color: SpColors.text2)),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing,
                ],
                const SizedBox(width: 4),
                Icon(
                  Directionality.of(context).name == 'rtl'
                      ? Icons.chevron_left_rounded
                      : Icons.chevron_right_rounded,
                  size: 22,
                  color: danger ? titleColor : SpColors.text2,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
