// ─────────────────────────────────────────
// Screen: BusinessReviewStatusScreen
// Description: Shown after "Send for review".
//   • under_review → "We'll reply within 48 hours" + page-readiness checklist
//   • approved     → "<Name> is approved ✓" + test order, QR poster, open page
//   • rejected     → reason + edit & resend
// Approval is done by the Odlua team by setting
// business_applications/{uid}.status = "approved" (console / admin).
// ─────────────────────────────────────────

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:ui' as ui;

import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/seller/business_onboarding/business_application_service.dart';
import 'package:odlua/layout/seller/business_onboarding/business_onboarding_flow.dart';
import 'package:odlua/layout/seller/business_onboarding/business_profile_edit_screen.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/layout/taste/kitchen_page.dart';
import 'package:odlua/layout/taste/seller/taste_add_dish_screen.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';

class BusinessReviewStatusScreen extends StatefulWidget {
  const BusinessReviewStatusScreen({super.key});

  @override
  State<BusinessReviewStatusScreen> createState() => _BusinessReviewStatusScreenState();
}

class _BusinessReviewStatusScreenState extends State<BusinessReviewStatusScreen> {
  final _db = FirebaseFirestore.instance;
  String get _uid => FirebaseAuth.instance.currentUser!.uid;

  StreamSubscription? _appSub;
  StreamSubscription? _userSub;
  StreamSubscription? _dishSub;

  Map<String, dynamic>? _appData;
  Map<String, dynamic> _user = {};
  int _dishCount = 0;
  bool _busy = false;
  bool _profileSynced = false;

  @override
  void initState() {
    super.initState();
    _appSub = _db.collection('business_applications').doc(_uid).snapshots().listen((s) {
      if (!mounted) return;
      setState(() => _appData = s.data());
      _maybeSyncApprovedProfile();
    });
    _userSub = _db.collection('users').doc(_uid).snapshots().listen((s) {
      if (mounted) setState(() => _user = s.data() ?? {});
    });
    _dishSub = _db
        .collection('dishes')
        .where('chefID', isEqualTo: _uid)
        .snapshots()
        .listen((s) {
      if (mounted) setState(() => _dishCount = s.docs.length);
    }, onError: (e) => DebugHelper.logError('Dish count failed: $e'));
  }

  @override
  void dispose() {
    _appSub?.cancel();
    _userSub?.cancel();
    _dishSub?.cancel();
    super.dispose();
  }

  String get _status => (_appData?['status'] ?? BusinessAppStatus.underReview).toString();
  String get _businessName =>
      (_appData?['businessName'] ?? _user['businessName'] ?? '').toString();

  /// Once approved, copy the application into the public seller profile.
  Future<void> _maybeSyncApprovedProfile() async {
    if (_profileSynced || _status != BusinessAppStatus.approved || _appData == null) return;
    _profileSynced = true;
    final a = BusinessApplication.fromMap(_appData!);
    try {
      final userSnap = await _db.collection('users').doc(_uid).get();
      final u = userSnap.data() ?? {};
      if (u['businessApplicationSynced'] == true) return;
      final bizName = a.businessName.trim();
      final logo = (u['image'] ?? u['profileImage'] ?? '').toString();
      await _db.collection('users').doc(_uid).set({
        'userType': 'seller',
        // One identity: the account shows as the business from now on.
        if (bizName.isNotEmpty) ...{
          'ownerName': (u['ownerName'] ?? u['name'] ?? '').toString(),
          'name': bizName,
          'displayName': bizName,
        },
        if (logo.isNotEmpty) 'photoURL': logo,
        'businessPillar': a.pillar,
        'businessType': a.businessType,
        'businessName': a.businessName,
        'chefName': a.businessName,
        'cuisine': a.cuisines.isNotEmpty ? a.cuisines.first : null,
        'cuisines': a.cuisines,
        'pickupAddress': a.address,
        'offersPickup': a.pickup,
        'offersDelivery': a.delivery,
        'deliveryRadiusKm': a.deliveryRadiusKm,
        'deliveryFee': a.deliveryFee,
        'minOrder': a.minOrder,
        'openDays': a.openDays,
        'openFrom': a.openFrom,
        'openTo': a.openTo,
        'operatingSchedule': a.openDays.join(', '),
        'acceptedPayments': a.payments,
        'isVerified': true,
        'businessApproved': true,
        'businessApplicationSynced': true,
        'acceptingOrders': false,
        'storeStatus': 'paused',
        'followHours': true,
        'businessApprovedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) {
        try {
          OdluaCubit.get(context).getUserData();
        } catch (_) {}
      }
    } catch (e) {
      _profileSynced = false;
      DebugHelper.logError('Sync approved profile failed: $e');
    }
  }

  // ── Checklist actions ──────────────────────────────────────
  Future<void> _uploadImage(String field) async {
    final x = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      maxWidth: field == 'cover' ? 1800 : 800,
      imageQuality: 85,
    );
    if (x == null) return;
    setState(() => _busy = true);
    try {
      final bytes = await x.readAsBytes();
      final ref = FirebaseStorage.instance
          .ref()
          .child('business_media')
          .child(_uid)
          .child('${field}_${DateTime.now().millisecondsSinceEpoch}.jpg');
      await ref.putData(bytes, SettableMetadata(contentType: 'image/jpeg'));
      final url = await ref.getDownloadURL();
      await _db.collection('users').doc(_uid).set({
        field: url,
        if (field == 'image') 'profileImage': url,
        if (field == 'image') 'photoURL': url,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      DebugHelper.logError('Upload $field failed: $e');
      if (mounted) boSnack(context, 'bo_err_upload'.tr());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editAbout() async {
    final ctrl = TextEditingController(text: (_user['bio'] ?? '').toString());
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: BoColors.card,
        title: Text(bizKey('bo_check_about', isDiscoverBusiness(_user)).tr()),
        content: TextField(
          controller: ctrl,
          maxLines: 5,
          maxLength: 400,
          autofocus: true,
          decoration: InputDecoration(hintText: 'bo_about_hint'.tr()),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text('save'.tr())),
        ],
      ),
    );
    if (text == null) return;
    await _db.collection('users').doc(_uid).set(
        {'bio': text, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
  }

  Future<void> _editSocial() async {
    final current = Map<String, dynamic>.from((_user['socialLinks'] as Map?) ?? {});
    final keys = ['instagram', 'facebook', 'tiktok', 'website'];
    final ctrls = {for (final k in keys) k: TextEditingController(text: (current[k] ?? '').toString())};
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: BoColors.card,
        title: Text('bo_check_social'.tr()),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: keys
                .map((k) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: TextField(
                        controller: ctrls[k],
                        keyboardType: TextInputType.url,
                        decoration: InputDecoration(labelText: 'bo_social_$k'.tr()),
                      ),
                    ))
                .toList(),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text('cancel'.tr())),
          TextButton(onPressed: () => Navigator.pop(ctx, true), child: Text('save'.tr())),
        ],
      ),
    );
    final values = {for (final k in keys) k: ctrls[k]!.text.trim()};
    if (ok != true) return;
    values.removeWhere((_, v) => v.isEmpty);
    await _db.collection('users').doc(_uid).set(
        {'socialLinks': values, 'updatedAt': FieldValue.serverTimestamp()}, SetOptions(merge: true));
  }

  // ── Build ──────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: _appData == null
          ? const Center(child: CircularProgressIndicator(color: BoColors.green))
          : SafeArea(
              child: Stack(
                children: [
                  switch (_status) {
                    BusinessAppStatus.approved => _approved(),
                    BusinessAppStatus.rejected => _rejected(),
                    _ => _underReview(),
                  },
                  if (_busy)
                    const Positioned.fill(
                      child: ColoredBox(
                        color: Color(0x33000000),
                        child: Center(child: CircularProgressIndicator(color: BoColors.green)),
                      ),
                    ),
                ],
              ),
            ),
    );
  }

  Widget _topBar() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Row(
          children: [
            BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
            const SizedBox(width: 12),
            Text('bo_your_business'.tr(),
                style: const TextStyle(
                    fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
          ],
        ),
      );

  /// Opens the Taste "Add a dish" screen. While under review the public
  /// profile isn't synced yet, so the kitchen is built from the application.
  void _openAddDish() {
    final a = _appData ?? const <String, dynamic>{};
    final kitchen = TasteKitchen.fromMap(_uid, {
      ..._user,
      if (a['businessName'] != null) 'businessName': a['businessName'],
      if (a['businessType'] != null) 'businessType': a['businessType'],
      if (a['cuisines'] is List) 'cuisines': a['cuisines'],
      if (a['address'] is Map) 'pickupAddress': a['address'],
      if (a['pickup'] != null) 'offersPickup': a['pickup'],
      if (a['delivery'] != null) 'offersDelivery': a['delivery'],
    });
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => TasteAddDishScreen(kitchen: kitchen)),
    );
  }

  /// Leave onboarding and land on a main tab (0 = home, 3 = seller space).
  void _goToTab(int index) {
    final cubit = OdluaCubit.get(context);
    cubit.getUserData(forceRefresh: true);
    cubit.changeBottomNavBar(index);
    Navigator.of(context).popUntil((r) => r.isFirst);
  }

  /// Two bottom buttons at the end of onboarding: work on my profile / home.
  Widget _endButtons({required VoidCallback onProfile}) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
        child: Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 48,
                child: OutlinedButton(
                  onPressed: () => _goToTab(0),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: BoColors.green,
                    side: const BorderSide(color: BoColors.green, width: 1.4),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
                  ),
                  child: Text('bo_go_home'.tr(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: BoPrimaryButton(label: 'bo_work_on_profile'.tr(), onPressed: onProfile),
            ),
          ],
        ),
      );

  // ── Under review ───────────────────────────────────────────
  Widget _underReview() {
    final items = <_CheckItem>[
      _CheckItem('bo_check_logo'.tr(), null, (_user['image'] ?? '').toString().isNotEmpty,
          () => _uploadImage('image')),
      _CheckItem('bo_check_cover'.tr(), null, (_user['cover'] ?? '').toString().isNotEmpty,
          () => _uploadImage('cover')),
      _CheckItem(bizKey('bo_check_about', isDiscoverBusiness(_user)).tr(), null, (_user['bio'] ?? '').toString().trim().isNotEmpty,
          _editAbout),
      _CheckItem(
        'bo_check_dishes'.tr(),
        'bo_check_dishes_count'.tr(args: ['${_dishCount.clamp(0, 3)}']),
        _dishCount >= 3,
        _openAddDish,
      ),
      _CheckItem('bo_check_social'.tr(), 'bo_optional'.tr(),
          ((_user['socialLinks'] as Map?) ?? {}).isNotEmpty, _editSocial),
    ];
    final done = items.where((i) => i.done).length;
    final pct = (done / items.length * 100).round();

    return Column(
      children: [
        _topBar(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
            children: [
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(18),
                  gradient: const LinearGradient(
                    colors: [BoColors.green, BoColors.greenLight],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('⏳ ${'bo_under_review'.tr()}',
                        style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: Color(0xFFF4B14C))),
                    const SizedBox(height: 6),
                    Text('bo_reply_48h'.tr(),
                        style: const TextStyle(
                            fontSize: 20, fontWeight: FontWeight.w800, color: Colors.white)),
                    const SizedBox(height: 6),
                    Text('bo_meanwhile'.tr(),
                        style: const TextStyle(fontSize: 12.5, color: Colors.white70, height: 1.35)),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text('bo_page_ready'.tr(args: ['$pct']),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                  ),
                  Text('$done/${items.length}',
                      style: const TextStyle(fontSize: 13, color: BoColors.muted)),
                ],
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: done / items.length,
                  minHeight: 6,
                  backgroundColor: BoColors.border,
                  color: BoColors.terracotta,
                ),
              ),
              const SizedBox(height: 14),
              ...items.map((i) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: _checkTile(i),
                  )),
            ],
          ),
        ),
        _endButtons(onProfile: () {
          // Jump to the next unfinished item of the page checklist.
          final next = items.where((i) => !i.done).toList();
          if (next.isNotEmpty) {
            next.first.onTap();
          } else {
            Navigator.push(context, MaterialPageRoute(builder: (_) => const BusinessProfileEditScreen()));
          }
        }),
      ],
    );
  }

  Widget _checkTile(_CheckItem i) {
    return BoCard(
      onTap: i.onTap,
      child: Row(
        children: [
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i.done ? BoColors.sage : Colors.transparent,
              border: Border.all(color: i.done ? BoColors.sage : BoColors.muted, width: 1.5),
            ),
            child: i.done ? const Icon(Icons.check_rounded, size: 15, color: Colors.white) : null,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i.title,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: i.done ? BoColors.muted : BoColors.text,
                    decoration: i.done ? TextDecoration.lineThrough : null,
                  ),
                ),
                if (i.subtitle != null)
                  Text(i.subtitle!, style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
              ],
            ),
          ),
          if (!i.done)
            ElevatedButton(
              onPressed: i.onTap,
              style: ElevatedButton.styleFrom(
                backgroundColor: BoColors.green,
                foregroundColor: Colors.white,
                elevation: 0,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                visualDensity: VisualDensity.compact,
              ),
              child: Text('bo_add'.tr()),
            ),
        ],
      ),
    );
  }

  // ── Rejected ───────────────────────────────────────────────
  Widget _rejected() {
    final reason = (_appData?['rejectionReason'] ?? '').toString();
    return Column(
      children: [
        _topBar(),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              BoCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('bo_rejected_title'.tr(),
                        style: const TextStyle(
                            fontSize: 18, fontWeight: FontWeight.w800, color: BoColors.text)),
                    const SizedBox(height: 8),
                    Text(reason.isNotEmpty ? reason : 'bo_rejected_body'.tr(),
                        style: const TextStyle(fontSize: 13.5, color: BoColors.muted, height: 1.4)),
                  ],
                ),
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(16),
          child: BoPrimaryButton(
            label: 'bo_edit_and_resend'.tr(),
            onPressed: () async {
              await resetBusinessApplicationToDraft();
              if (!mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const BusinessOnboardingFlow()),
              );
            },
          ),
        ),
      ],
    );
  }

  // ── Approved ───────────────────────────────────────────────
  Widget _approved() {
    final name = _businessName.isEmpty ? 'Odlua' : _businessName;
    final initial = name.characters.first.toUpperCase();
    final avatar = (_user['image'] ?? '').toString();
    return Column(
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            children: [
              const Center(
                child: Text('✦  ✦  ✦',
                    style: TextStyle(color: Color(0xFFF4B14C), fontSize: 12, letterSpacing: 4)),
              ),
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 104,
                  height: 104,
                  padding: const EdgeInsets.all(4),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFFF4B14C),
                  ),
                  child: CircleAvatar(
                    backgroundColor: BoColors.card,
                    backgroundImage: avatar.isNotEmpty ? NetworkImage(avatar) : null,
                    child: avatar.isEmpty
                        ? Text(initial,
                            style: const TextStyle(
                                fontSize: 40, fontWeight: FontWeight.w700, color: BoColors.text))
                        : null,
                  ),
                ),
              ),
              const SizedBox(height: 18),
              Text('bo_is_approved'.tr(args: [name]),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 24, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 8),
              Text('bo_welcome_verified'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 13, color: BoColors.muted, height: 1.4)),
              const SizedBox(height: 22),
              _actionTile('✏️', 'bo_edit_profile'.tr(), 'bo_edit_profile_sub'.tr(), () {
                Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const BusinessProfileEditScreen()));
              }),
              const SizedBox(height: 10),
              _actionTile('🧪', 'bo_test_order'.tr(), 'bo_test_order_sub'.tr(), _openTestOrder),
              const SizedBox(height: 10),
              _actionTile('🔖', 'bo_qr_poster'.tr(), 'bo_qr_poster_sub'.tr(), _openQrPoster),
              const SizedBox(height: 10),
              _actionTile('👀', 'bo_open_my_page'.tr(), '', () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => isTasteBusiness(_user) || isDiscoverBusiness(_user)
                        ? KitchenPage(kitchenId: _uid)
                        : ChefProfileScreen(chefId: _uid),
                  ),
                );
              }),
            ],
          ),
        ),
        _endButtons(onProfile: () => _goToTab(3)),
        Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Text('bo_you_decide'.tr(),
              style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
        ),
      ],
    );
  }

  Widget _actionTile(String emoji, String title, String subtitle, VoidCallback onTap) {
    final rtl = Directionality.of(context) == ui.TextDirection.rtl;
    return BoCard(
      onTap: onTap,
      child: Row(
        children: [
          Text(emoji, style: const TextStyle(fontSize: 20)),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: const TextStyle(
                        fontSize: 14.5, fontWeight: FontWeight.w700, color: BoColors.text)),
                if (subtitle.isNotEmpty)
                  Text(subtitle, style: const TextStyle(fontSize: 11.5, color: BoColors.muted)),
              ],
            ),
          ),
          Icon(rtl ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
              color: BoColors.muted),
        ],
      ),
    );
  }

  String get _pageLink => 'https://odlua.com/?chef=$_uid';

  void _openQrPoster() {
    final name = _businessName;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: BoColors.card,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(name,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w800, color: BoColors.text)),
              const SizedBox(height: 4),
              Text('bo_qr_scan_hint'.tr(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: BoColors.border),
                ),
                child: QrImageView(
                  data: _pageLink,
                  size: 220,
                  eyeStyle: const QrEyeStyle(eyeShape: QrEyeShape.square, color: BoColors.green),
                  dataModuleStyle: const QrDataModuleStyle(
                      dataModuleShape: QrDataModuleShape.square, color: BoColors.green),
                ),
              ),
              const SizedBox(height: 18),
              BoPrimaryButton(
                label: 'bo_share_link'.tr(),
                onPressed: () => Share.share(
                  '${'bo_share_text'.tr(args: [name])}\n$_pageLink',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openTestOrder() {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const _TestOrderScreen()));
  }
}

class _CheckItem {
  final String title;
  final String? subtitle;
  final bool done;
  final VoidCallback onTap;
  _CheckItem(this.title, this.subtitle, this.done, this.onTap);
}

/// Local practice order — nothing is saved, nobody pays.
class _TestOrderScreen extends StatefulWidget {
  const _TestOrderScreen();

  @override
  State<_TestOrderScreen> createState() => _TestOrderScreenState();
}

class _TestOrderScreenState extends State<_TestOrderScreen> {
  int _stage = 0; // 0 new, 1 accepted, 2 preparing, 3 ready, 4 done

  static const _stages = [
    'bo_test_stage_new',
    'bo_test_stage_accepted',
    'bo_test_stage_preparing',
    'bo_test_stage_ready',
    'bo_test_stage_done',
  ];
  static const _actions = [
    'bo_test_accept',
    'bo_test_start',
    'bo_test_mark_ready',
    'bo_test_handover',
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: [
                  BoCircleButton(icon: Icons.close_rounded, onTap: () => Navigator.pop(context)),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text('bo_test_order'.tr(),
                        style: const TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700, color: BoColors.text)),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: BoColors.shareTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text('🧪 ${'bo_test_banner'.tr()}',
                        style: const TextStyle(fontSize: 12.5, color: BoColors.text)),
                  ),
                  const SizedBox(height: 14),
                  BoCard(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Text('#TEST-001',
                                style: TextStyle(
                                    fontWeight: FontWeight.w800, color: BoColors.text)),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: _stage >= 4 ? BoColors.discTint : BoColors.tasteTint,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text(_stages[_stage].tr(),
                                  style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: BoColors.text)),
                            ),
                          ],
                        ),
                        const Divider(height: 22),
                        _line('2 × Couscous', '€ 24.00'),
                        _line('1 × Mint tea', '€ 3.50'),
                        const Divider(height: 22),
                        _line('bo_test_total'.tr(), '€ 27.50', bold: true),
                        const SizedBox(height: 6),
                        Text('${'bo_pickup'.tr()} · 19:30',
                            style: const TextStyle(fontSize: 12, color: BoColors.muted)),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),
                  ...List.generate(4, (i) {
                    final reached = _stage > i;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        children: [
                          Icon(reached ? Icons.check_circle_rounded : Icons.radio_button_unchecked,
                              size: 18, color: reached ? BoColors.sage : BoColors.muted),
                          const SizedBox(width: 10),
                          Text(_stages[i + 1].tr(),
                              style: TextStyle(
                                  fontSize: 13,
                                  color: reached ? BoColors.text : BoColors.muted,
                                  fontWeight: reached ? FontWeight.w700 : FontWeight.w500)),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: BoPrimaryButton(
                label: _stage < 4 ? _actions[_stage].tr() : 'done'.tr(),
                onPressed: () {
                  if (_stage < 4) {
                    setState(() => _stage++);
                    if (_stage == 4) boSnack(context, 'bo_test_well_done'.tr(), error: false);
                  } else {
                    Navigator.pop(context);
                  }
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _line(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          children: [
            Expanded(
              child: Text(a,
                  style: TextStyle(
                      fontSize: 13.5,
                      color: BoColors.text,
                      fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
            ),
            Text(b,
                style: TextStyle(
                    fontSize: 13.5,
                    color: BoColors.text,
                    fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
          ],
        ),
      );
}
