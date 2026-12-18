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
import 'package:odlua/layout/profile/allergy_tags/allergy_tags_screen.dart';
import 'package:odlua/layout/profile/delete_account/delete_account_screen.dart';
import 'package:odlua/layout/profile/personal_data/personal_data_screen.dart';
import 'package:odlua/layout/profile/saved_addresses.dart';
import 'package:odlua/layout/profile/support/contact_support/contact_support_screen.dart';
import 'package:odlua/layout/profile/support/help_center/help_center_screen.dart';
import 'package:odlua/layout/authentication/chef_application/chef_application_screen.dart';
import 'package:odlua/layout/seller/business_onboarding/business_application_service.dart';
import 'package:odlua/layout/seller/business_onboarding/business_onboarding_flow.dart';
import 'package:odlua/layout/seller/business_onboarding/business_profile_edit_screen.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:odlua/utils/services/thanks_service.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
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
  bool _isChef = false;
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
        setState(() {
          userData = doc.data();
          _isChef = userData?['isChef'] == true;
          _isOrganization = userData?['isOrganization'] == true;
          _isLoading = false;
        });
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
      backgroundColor: const Color(0xFFF4F6F8),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Center(
                      child: Column(
                        children: [
                          // Avatar with soft peach background (Page 12 #1)
                          Container(
                            width: 80,
                            height: 80,
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              color: Color(0xFFF7E6D8),
                            ),
                            child: ClipOval(
                              child: (userData?['photoURL'] != null &&
                                      userData!['photoURL']!
                                          .toString()
                                          .isNotEmpty)
                                  ? CachedNetworkImage(
                                      imageUrl: userData!['photoURL']!,
                                      fit: BoxFit.cover,
                                      errorWidget: (context, url, error) =>
                                          Center(
                                        child: Text(
                                          _getInitials(_displayName),
                                          style: const TextStyle(
                                            fontSize: 32,
                                            fontWeight: FontWeight.w800,
                                            color: Color(0xFF173B2F),
                                          ),
                                        ),
                                      ),
                                    )
                                  : Center(
                                      child: Text(
                                        _getInitials(_displayName),
                                        style: const TextStyle(
                                          fontSize: 32,
                                          fontWeight: FontWeight.w800,
                                          color: Color(0xFF173B2F),
                                        ),
                                      ),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          // Name
                          Text(
                            _displayName,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF1A1A1A),
                            ),
                          ),
                          const SizedBox(height: 4),
                          // Subtitle: Thanks + City (Screen 11, live via ThanksService)
                          StreamBuilder<int>(
                            stream: ThanksService.watchThanksCount(
                                FirebaseAuth.instance.currentUser?.uid ?? ''),
                            builder: (context, thanksSnap) {
                              final docThanks =
                                  (userData?['heartsCount'] as num?)?.toInt() ??
                                      (userData?['thanksCount'] as num?)
                                          ?.toInt() ??
                                      0;
                              final liveThanks = thanksSnap.data ?? docThanks;
                              final count = liveThanks > docThanks
                                  ? liveThanks
                                  : docThanks;
                              final place = [userData?['postalCode'], userData?['city']]
                                  .where((e) => e != null && e.toString().trim().isNotEmpty)
                                  .join(' ');
                              return Text(
                                '❤️ ${'thanks_count'.tr(args: [
                                      count.toString()
                                    ])}${place.isNotEmpty ? ' · $place' : ''}',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: textSecondary,
                                ),
                              );
                            },
                          ),
                          // View Public Page Button
                          const SizedBox(height: 12),
                          OutlinedButton.icon(
                            onPressed: () {
                              final uid = FirebaseAuth.instance.currentUser?.uid;
                              if (uid != null && uid.isNotEmpty) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (_) => ChefProfileScreen(
                                      chefId: uid,
                                      isShareCook: !_isChef,
                                    ),
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Iconsax.shop, size: 16),
                            label: Text('view_my_public_page'.tr()),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: mainColor,
                              side: BorderSide(color: mainColor),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                            ),
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 20),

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
                              ? const Color(0xFF15803D)
                              : const Color(0xFFD97706),
                          title: 'phone_verification'.tr(),
                          subtitle: phone.isNotEmpty
                              ? phone
                              : 'verify_phone_now'.tr(),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: isVerified
                                  ? const Color(0xFFDCFCE7)
                                  : const Color(0xFFFEF3C7),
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
                                    ? const Color(0xFF166534)
                                    : const Color(0xFF92400E),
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
                    if (!_isChef) ...[
                      GestureDetector(
                        onTap: () => BusinessApplicationService.isEligible(userData)
                            ? BusinessOnboardingFlow.open(context, userData: userData)
                                .then((_) => _fetchUserData())
                            : Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChefApplicationScreen(userData: userData),
                                ),
                              ).then((_) => _fetchUserData()),
                        child: Container(
                          padding: const EdgeInsets.all(18),
                          decoration: BoxDecoration(
                            color: const Color(0xFF173B2F),
                            borderRadius: BorderRadius.circular(20),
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
                                  color: Colors.white.withValues(alpha: 0.12),
                                  shape: BoxShape.circle,
                                ),
                                child: const Icon(
                                  Icons.storefront_rounded,
                                  color: Colors.white,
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
                              const Icon(Icons.arrow_forward_ios_rounded, color: Colors.white, size: 16),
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
                            : BusinessApplicationService.isEligible(userData)
                            ? BusinessOnboardingFlow.open(context, userData: userData)
                                .then((_) => _fetchUserData())
                            : Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => ChefApplicationScreen(userData: userData)),
                              ).then((_) => _fetchUserData()),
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
                      iconColor: Colors.red,
                      titleColor: Colors.red,
                      onTap: _signOut,
                    ),

                    _buildCard(
                      icon: Iconsax.trash,
                      title: 'delete_account'.tr(),
                      iconColor: Colors.red,
                      titleColor: Colors.red,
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
                          Colors.grey.shade400,
                          BlendMode.srcIn,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'app_version'.tr(),
                        style: TextStyle(
                          color: Colors.grey.shade400,
                          fontSize: 12,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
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
            color: Colors.grey.shade500,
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
              color: mainColor,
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
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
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
      color: Colors.white,
      shape: const CircleBorder(),
      elevation: 2,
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
      backgroundColor: Colors.white,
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
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'help_and_contact'.tr(),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: mainColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Iconsax.message_question, color: mainColor),
                ),
                title: Text('profile_help_center'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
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
                    color: mainColor.withValues(alpha: 0.1),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(Iconsax.call, color: mainColor),
                ),
                title: Text('profile_contact_support'.tr(), style: const TextStyle(fontWeight: FontWeight.w600)),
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
      backgroundColor: Colors.white,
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
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'terms_and_policies'.tr(),
                style:
                    const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              ...items.map(
                (item) => ListTile(
                  leading: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: mainColor.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Iconsax.document_text,
                        color: mainColor, size: 18),
                  ),
                  title: Text(
                    item.title,
                    style: const TextStyle(fontWeight: FontWeight.w600),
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
      padding: const EdgeInsets.only(left: 4),
      child: Text(
        label.toUpperCase(),
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.grey.shade500,
          letterSpacing: 0.8,
        ),
      ),
    );
  }



  Widget _buildLanguageCard(BuildContext context) {
    final currentLocale = context.locale;
    final languageName = _getLanguageDisplayName(currentLocale.languageCode);

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: () => _showLanguageBottomSheet(context),
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade600.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    Iconsax.language_circle,
                    size: 18,
                    color: Colors.grey.shade600,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'profile_select_language'.tr(),
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF1A1A1A),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        languageName,
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey.shade500,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: Colors.grey.shade400,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showLanguageBottomSheet(BuildContext context) {
    final supportedLocales = context.supportedLocales;
    final currentLocale = context.locale;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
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
                      color: Colors.grey.shade300,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'select_language'.tr(),
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                const SizedBox(height: 16),
                ...supportedLocales.map((locale) {
                  final isSelected = locale == currentLocale;
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? mainColor.withValues(alpha: 0.1)
                          : Colors.grey.shade50,
                      borderRadius: BorderRadius.circular(12),
                      border: isSelected
                          ? Border.all(color: mainColor.withValues(alpha: 0.3))
                          : null,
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
                          color: isSelected ? mainColor : Colors.black87,
                        ),
                      ),
                      trailing: isSelected
                          ? Icon(Iconsax.tick_circle5,
                              color: mainColor, size: 22)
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
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                // Icon container
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (iconColor ?? Colors.grey.shade600)
                        .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    icon,
                    size: 18,
                    color: iconColor ?? Colors.grey.shade600,
                  ),
                ),
                const SizedBox(width: 14),
                // Text
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: titleColor ?? const Color(0xFF1A1A1A),
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            fontSize: 12,
                            color: Colors.grey.shade500,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[
                  const SizedBox(width: 8),
                  trailing,
                ],
                const SizedBox(width: 4),
                // Arrow
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: Colors.grey.shade400,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

}
