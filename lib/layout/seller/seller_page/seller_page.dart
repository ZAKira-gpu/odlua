// ─────────────────────────────────────────
// Screen: SellerPage — the unified seller profile (template
// odlua-seller-profile-template). Header with O-shaped portrait, hidden
// "About" card (+), stories row, sticky Menu / Reviews / Photos tabs,
// signature dish, menu, guests and a sticky cart bar.
// ─────────────────────────────────────────

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/chat/widgets/full_screen_image_viewer.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/seller/business_onboarding/business_profile_edit_screen.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/layout/stories/story_viewer_screen.dart';
import 'package:odlua/layout/taste/ask_sheet.dart';
import 'package:odlua/layout/taste/dish_sheet.dart';
import 'package:odlua/layout/taste/taste_cart_screen.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/layout/taste/taste_service.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';
import 'package:odlua/utils/helpers/qr_link_service.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/models/chef_story_model.dart';
import 'package:odlua/utils/services/moderation_service.dart';
import 'package:odlua/utils/widgets/report_user_sheet.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:video_player/video_player.dart';

class SellerPage extends StatefulWidget {
  final String sellerId;
  final String? initialDishId;
  const SellerPage({super.key, required this.sellerId, this.initialDishId});

  @override
  State<SellerPage> createState() => _SellerPageState();
}

class _SellerPageState extends State<SellerPage> {
  final _svc = SellerService.instance;
  final _cart = TasteCart.instance;
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _doc =
      FirebaseFirestore.instance.collection('users').doc(widget.sellerId).snapshots();
  late final Stream<List<TasteDish>> _menu = TasteService.instance.watchMenu(widget.sellerId);
  late final Stream<bool> _follow = _svc.watchFollow(widget.sellerId);

  final _aboutKey = GlobalKey();
  bool _aboutOpen = false;
  String _tab = 'menu';
  String _cat = 'all';
  List<ChefStory> _stories = const [];
  Set<String> _seen = const {};
  SellerReviews _reviews = SellerReviews.empty;
  bool _reviewsLoaded = false;
  bool _followBusy = false;
  int? _followers;
  bool _initialDishOpened = false;

  VideoPlayerController? _voice;
  bool _voicePlaying = false;

  bool get _isOwn => _svc.uid == widget.sellerId;
  bool get _reduceMotion => MediaQuery.of(context).disableAnimations;
  bool get _rtl => Directionality.of(context) == ui.TextDirection.rtl;

  @override
  void initState() {
    super.initState();
    _cart.addListener(_refresh);
    _loadSide();
  }

  @override
  void dispose() {
    _cart.removeListener(_refresh);
    _voice?.removeListener(_onVoice);
    _voice?.dispose();
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  Future<void> _loadSide() async {
    final results = await Future.wait([
      _svc.loadStories(widget.sellerId),
      _svc.seenStories(),
      _svc.loadReviews(widget.sellerId),
      _svc.followerCount(widget.sellerId),
    ]);
    if (!mounted) return;
    setState(() {
      _followers = results[3] as int;
      _stories = results[0] as List<ChefStory>;
      _seen = results[1] as Set<String>;
      _reviews = results[2] as SellerReviews;
      _reviewsLoaded = true;
    });
  }

  // ── Actions ─────────────────────────────────
  Future<void> _openStories([int index = 0]) async {
    if (_stories.isEmpty) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => StoryViewerScreen(stories: _stories, initialIndex: index)),
    );
    await _svc.markSeen(_stories.map((s) => s.id));
    final seen = await _svc.seenStories();
    if (mounted) setState(() => _seen = seen);
  }

  Future<void> _toggleFollow(bool following) async {
    if (_svc.uid == null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      return;
    }
    if (_followBusy) return;
    setState(() => _followBusy = true);
    try {
      await _svc.setFollow(widget.sellerId, !following);
      if (mounted && _followers != null) {
        setState(() => _followers = (_followers! + (following ? -1 : 1)).clamp(0, 1 << 30));
      }
      if (mounted && !following) boSnack(context, 'slr_follow_on'.tr(), error: false);
    } catch (_) {
      if (mounted) boSnack(context, 'bo_err_send'.tr());
    } finally {
      if (mounted) setState(() => _followBusy = false);
    }
  }

  void _toggleAbout() {
    setState(() => _aboutOpen = !_aboutOpen);
    if (_aboutOpen) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final ctx = _aboutKey.currentContext;
        if (ctx == null) return;
        Scrollable.ensureVisible(
          ctx,
          duration: _reduceMotion ? Duration.zero : const Duration(milliseconds: 350),
          curve: Curves.easeOut,
        );
      });
    }
  }

  Future<void> _toggleVoice(String url) async {
    try {
      if (_voice == null) {
        final c = VideoPlayerController.networkUrl(Uri.parse(url));
        _voice = c;
        c.addListener(_onVoice);
        await c.initialize();
      }
      final c = _voice!;
      if (c.value.isPlaying) {
        await c.pause();
      } else {
        if (c.value.position >= c.value.duration && c.value.duration > Duration.zero) {
          await c.seekTo(Duration.zero);
        }
        await c.play();
      }
    } catch (_) {
      if (mounted) boSnack(context, 'slr_voice_error'.tr());
    }
  }

  void _onVoice() {
    final playing = _voice?.value.isPlaying == true;
    if (playing != _voicePlaying && mounted) setState(() => _voicePlaying = playing);
  }

  Future<void> _openDish(TasteKitchen k, TasteDish d) async {
    if (_isOwn) return;
    if (!d.orderable) {
      boSnack(context, 'ts_sold_out_today'.tr());
      return;
    }
    if (!k.isOpenNow) {
      boSnack(context, bizKey('ts_kitchen_closed_order', k.isDiscover).tr());
      return;
    }
    if (_cart.isFromOtherKitchen(k)) {
      final ok = await tsConfirm(
        context,
        title: 'ts_new_order_title'.tr(),
        message: bizKey('ts_new_order_msg', k.isDiscover || _cart.kitchen!.isDiscover)
            .tr(args: [_cart.kitchen!.name, k.name]),
        confirm: 'ts_start_new_order'.tr(),
      );
      if (!ok || !mounted) return;
    }
    if (!mounted) return;
    await showDishSheet(context, kitchen: k, dish: d);
  }

  Future<void> _report(String name) async {
    if (_svc.uid == null) {
      Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
      return;
    }
    final result = await showReportUserSheet(
      context,
      userId: widget.sellerId,
      userName: name,
      source: 'seller_profile',
      onBlock: () async {
        try {
          await ModerationService.instance.blockUser(widget.sellerId, targetUserName: name);
          return true;
        } catch (_) {
          return false;
        }
      },
    );
    if (!mounted || result == null || !result.reported) return;
    boSnack(context, result.blocked ? 'report_flow.sent_and_blocked'.tr() : 'report_flow.sent'.tr(), error: false);
  }

  Future<void> _openLink(String key, String value) async {
    var v = value.trim();
    if (!v.startsWith('http')) {
      final handle = v.replaceAll('@', '');
      v = switch (key) {
        'instagram' => 'https://instagram.com/$handle',
        'facebook' => 'https://facebook.com/$handle',
        'tiktok' => 'https://www.tiktok.com/@$handle',
        _ => 'https://$v',
      };
    }
    final uri = Uri.tryParse(v);
    if (uri != null) await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  double? _distance(TasteKitchen k) {
    final p = LocationService().currentPosition;
    return k.distanceFrom((p?['latitude'] as num?)?.toDouble(), (p?['longitude'] as num?)?.toDouble());
  }

  String _openText(TasteKitchen k) {
    if (k.storeStatus == StoreStatus.paused) return 'ts_paused_now'.tr();
    if (k.isOpenNow) return k.hasHours ? 'ts_open_until'.tr(args: [k.openTo]) : 'ts_open_now'.tr();
    final n = k.nextOpenLabel();
    return n != null ? 'ts_opens_at'.tr(args: [n]) : 'ts_closed'.tr();
  }

  // ── Build ───────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream: _doc,
      builder: (context, ds) {
        final doc = ds.data;
        if (doc == null || !doc.exists) {
          return Scaffold(
            backgroundColor: SpColors.paper,
            body: Center(
              child: ds.connectionState == ConnectionState.waiting
                  ? const CircularProgressIndicator(color: SpColors.green)
                  : Text('ts_kitchen_not_found'.tr()),
            ),
          );
        }
        final m = doc.data() ?? {};
        final k = TasteKitchen.fromMap(doc.id, m);
        final x = SellerExtras.fromMap(m);
        _cart.refreshKitchen(k);
        return StreamBuilder<List<TasteDish>>(
          stream: _menu,
          builder: (context, ms) {
            final dishes = ms.data ?? const <TasteDish>[];
            final loading = ms.connectionState == ConnectionState.waiting && !ms.hasData;
            final showCart = !_isOwn && !_cart.isEmpty && _cart.kitchen?.id == k.id;
            if (!_initialDishOpened && !loading && widget.initialDishId != null) {
              TasteDish? target;
              for (final d in dishes) {
                if (d.id == widget.initialDishId) {
                  target = d;
                  break;
                }
              }
              if (target != null) {
                _initialDishOpened = true;
                final picked = target;
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted) showDishSheet(context, kitchen: k, dish: picked);
                });
              }
            }
            return Scaffold(
              backgroundColor: SpColors.paper,
              body: Column(
                children: [
                  Expanded(
                    child: CustomScrollView(
                      slivers: [
                        SliverToBoxAdapter(child: _header(k, x)),
                        if (_aboutOpen) SliverToBoxAdapter(child: _about(k, x)),
                        SliverToBoxAdapter(child: _Wave(color: x.tint.bg)),
                        if (_stories.isNotEmpty) SliverToBoxAdapter(child: _storiesRow(k, x)),
                        SliverPersistentHeader(pinned: true, delegate: _TabsDelegate(child: _tabs(k))),
                        ..._tabContent(k, x, dishes, loading),
                        SliverToBoxAdapter(child: SizedBox(height: showCart ? 24 : 40)),
                      ],
                    ),
                  ),
                  if (showCart) _cartBar(k),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // ── 1. Header ───────────────────────────────
  Widget _header(TasteKitchen k, SellerExtras x) {
    final t = x.tint;
    final d = _distance(k);
    final city = (k.address?['city'] ?? '').toString().trim();
    final place = [if (city.isNotEmpty) city, if (d != null) kmLabel(d)].join(' · ');
    final pillarLabel = switch (x.pillar) {
      'discover' => 'tab_discover'.tr(),
      'share' => 'hub_share'.tr(),
      _ => 'tab_taste'.tr(),
    };
    final eyebrow = [pillarLabel, if (!k.isDiscover && k.cuisines.isNotEmpty) k.cuisines.first.tr()].join(' · ');
    final hasUnseen = _stories.any((s) => !_seen.contains(s.id));
    final portrait = x.portrait.isNotEmpty ? x.portrait : k.image;

    return Container(
      color: t.bg,
      child: Stack(
        clipBehavior: Clip.hardEdge,
        children: [
          if (k.cover.isNotEmpty) ...[
            Positioned.fill(
              child: Image.network(k.cover, fit: BoxFit.cover, errorBuilder: (_, __, ___) => const SizedBox()),
            ),
            Positioned.fill(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      t.bg.withValues(alpha: 0.65),
                      t.bg.withValues(alpha: 0.88),
                    ],
                  ),
                ),
              ),
            ),
          ] else
            PositionedDirectional(
              start: -80,
              top: 60,
              child: Transform.rotate(
                angle: 8 * math.pi / 180,
                child: Container(
                  width: 290,
                  height: 250,
                  decoration: BoxDecoration(
                    color: t.shape,
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.elliptical(122, 140),
                      topRight: Radius.elliptical(168, 120),
                      bottomRight: Radius.elliptical(130, 130),
                      bottomLeft: Radius.elliptical(160, 110),
                    ),
                  ),
                ),
              ),
            ),
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _iconBtn(_rtl ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded, 'slr_back'.tr(),
                          () => Navigator.maybePop(context)),
                      const Spacer(),
                      _iconBtn(Icons.ios_share_rounded, 'slr_share'.tr(), () {
                        final url = QrLinkService.profileLinkFor(k.id, slug: (k.raw['qrSlug'] ?? '').toString());
                        Share.share('${'bo_share_text'.tr(args: [k.name])}\n$url', subject: k.name);
                      }),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      _portrait(portrait, k.initial, t, hasUnseen, x.personName.isNotEmpty ? x.personName : k.name),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(children: [
                              _dot(t.dot),
                              Flexible(
                                child: Text(eyebrow,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .4, color: SpColors.green)),
                              ),
                            ]),
                            const SizedBox(height: 2),
                            Text(k.name,
                                style: const TextStyle(
                                    fontSize: 26, height: 1.25, fontWeight: FontWeight.w900, color: SpColors.green)),
                            if (k.verified) ...[
                              const SizedBox(height: 8),
                              _chip(
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  const Icon(Icons.verified_rounded, size: 15, color: SpColors.verified),
                                  const SizedBox(width: 5),
                                  Text('slr_verified'.tr(), style: _chipStyle),
                                ]),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (x.quote.isNotEmpty) ...[
                    const SizedBox(height: 20),
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: '«${x.quote}» '),
                        if (x.personName.isNotEmpty)
                          TextSpan(text: '– ${x.personName}', style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                      style: const TextStyle(fontSize: 15, height: 1.7, color: SpColors.green),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (_followers != null && (_followers! > 0 || _isOwn))
                        _chip(Text('👥 ${'slr_followers'.plural(_followers!, args: ['${_followers!}'])}', style: _chipStyle)),
                      if (place.isNotEmpty) _chip(Text('📍 $place', style: _chipStyle)),
                      if (x.languages.isNotEmpty) _chip(Text('${'slr_speaks'.tr()}: ${x.languageLine()}', style: _chipStyle)),
                      _chip(Text('● ${_openText(k)}',
                          style: _chipStyle.copyWith(color: k.isOpenNow ? TsColors.openGreen : SpColors.danger))),
                    ],
                  ),
                  const SizedBox(height: 16),
                  _actions(k, x),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  static const _chipStyle = TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SpColors.green);

  Widget _chip(Widget child, {Color color = SpColors.paper}) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(999)),
        child: child,
      );

  Widget _dot(Color c) => Container(
        width: 7,
        height: 7,
        margin: const EdgeInsetsDirectional.only(end: 6),
        decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(4)),
      );

  Widget _iconBtn(IconData icon, String label, VoidCallback onTap) => Semantics(
        button: true,
        label: label,
        child: Material(
          color: SpColors.paper,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: SizedBox(width: 44, height: 44, child: Icon(icon, size: 21, color: SpColors.green)),
          ),
        ),
      );

  Widget _portrait(String url, String initial, SpTint t, bool unseen, String name) {
    final hasStories = _stories.isNotEmpty;
    return Semantics(
      button: hasStories,
      label: hasStories ? '$name – ${'slr_stories'.tr()}' : name,
      child: GestureDetector(
        onTap: hasStories ? () => _openStories() : null,
        child: SizedBox(
          width: 150,
          height: 182,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              OPortrait(
                width: 150,
                height: 172,
                tint: t,
                child: url.isNotEmpty
                      ? TsImage(url: url)
                      : Container(
                          color: t.shape,
                          alignment: Alignment.center,
                          child: Text(initial,
                              style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w900, color: SpColors.green)),
                        ),
              ),
              if (unseen)
                Positioned(
                  left: 0,
                  right: 0,
                  bottom: 0,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
                      decoration: BoxDecoration(color: SpColors.saffron, borderRadius: BorderRadius.circular(999)),
                      child: Text('slr_new_story'.tr(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: SpColors.green)),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _actions(TasteKitchen k, SellerExtras x) {
    final plus = Semantics(
      button: true,
      label: _aboutOpen ? 'slr_hide_details'.tr() : 'slr_show_details'.tr(),
      child: GestureDetector(
        onTap: _toggleAbout,
        child: Container(
          width: 48,
          height: 48,
          decoration: const BoxDecoration(
            color: SpColors.saffron,
            shape: BoxShape.circle,
            boxShadow: [BoxShadow(color: Color(0x73F4B14C), blurRadius: 14, offset: Offset(0, 6))],
          ),
          child: Icon(_aboutOpen ? Icons.remove_rounded : Icons.add_rounded, color: SpColors.green, size: 26),
        ),
      ),
    );

    if (_isOwn) {
      return Row(children: [
        Expanded(
          child: _btn(
            label: 'bo_edit_profile'.tr(),
            icon: Icons.edit_outlined,
            primary: true,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const BusinessProfileEditScreen())),
          ),
        ),
        const SizedBox(width: 8),
        plus,
      ]);
    }

    return StreamBuilder<bool>(
      stream: _follow,
      builder: (_, s) {
        final following = s.data == true;
        return Row(children: [
          Expanded(
            child: _btn(
              label: following ? 'slr_following'.tr() : 'slr_follow'.tr(),
              icon: following ? Icons.check_rounded : Icons.add_rounded,
              primary: !following,
              onTap: () => _toggleFollow(following),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: _btn(
              label: 'slr_message'.tr(),
              icon: Icons.chat_bubble_outline_rounded,
              primary: false,
              onTap: () => showAskSheet(context, sellerId: k.id, name: k.name, image: k.image),
            ),
          ),
          const SizedBox(width: 8),
          plus,
        ]);
      },
    );
  }

  Widget _btn({required String label, required IconData icon, required bool primary, required VoidCallback onTap}) {
    return Material(
      color: primary ? SpColors.green : Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(24),
        side: primary ? BorderSide.none : const BorderSide(color: SpColors.green, width: 2),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: SizedBox(
          height: 48,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: primary ? SpColors.paper : SpColors.green),
              const SizedBox(width: 6),
              Flexible(
                child: Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w900, color: primary ? SpColors.paper : SpColors.green)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── 2. About ────────────────────────────────
  Widget _h2(String t) => Padding(
        padding: const EdgeInsets.only(top: 20, bottom: 8),
        child: Text(t, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: SpColors.green)),
      );

  Widget _about(TasteKitchen k, SellerExtras x) {
    final t = x.tint;
    final pays = k.payments.map((p) => 'bo_pay_$p'.tr()).join(', ');
    final address = x.legalAddress.isNotEmpty ? x.legalAddress : k.addressLine;
    final infoRows = <(String, String)>[
      ('slr_seller'.tr(), 'slr_commercial'.tr()),
      if (x.legalCompany.isNotEmpty) ('slr_company'.tr(), x.legalCompany),
      if (address.isNotEmpty) ('slr_address'.tr(), address),
      if (k.offersPickup) ('ts_pickup'.tr(), 'ts_approx_min'.tr(args: ['${k.currentPrepMinutes}'])),
      if (k.offersDelivery)
        (
          'ts_delivery'.tr(),
          'ts_delivery_info'.tr(args: [
            k.deliveryRadiusKm.toStringAsFixed(0),
            eur(context, k.deliveryFee),
            eur(context, k.minOrder),
          ]),
        ),
      if (pays.isNotEmpty) ('ts_payment'.tr(), pays),
    ];

    return Container(
      key: _aboutKey,
      color: t.bg,
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 18),
        decoration: BoxDecoration(
          color: SpColors.paper,
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [BoxShadow(color: Color(0x1F173B2F), blurRadius: 18, offset: Offset(0, 6))],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (x.voiceUrl.isNotEmpty) _voiceButton(x),
            if (k.bio.isNotEmpty) ...[
              if (x.voiceUrl.isNotEmpty) const SizedBox(height: 14),
              Text(k.bio, style: const TextStyle(fontSize: 14, height: 1.7, color: SpColors.text2)),
            ],
            if (x.kitchenPhotos.isNotEmpty) ...[
              _h2(bizKey('slr_from_kitchen', k.isDiscover).tr()),
              _polaroids(x),
            ],
            if (k.openDays.isNotEmpty) ...[
              _h2('bo_opening_hours'.tr()),
              _week(k, x),
              if (!k.isDiscover && x.specialNote.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 8),
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(color: SpColors.shareBg, borderRadius: BorderRadius.circular(14)),
                  child: Text(x.specialNote,
                      style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: SpColors.green)),
                ),
            ],
            if (x.socials.isNotEmpty) ...[
              _h2('slr_also_follow'.tr()),
              _socials(x),
            ],
            _h2('slr_good_to_know'.tr()),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              decoration: BoxDecoration(color: SpColors.cream, borderRadius: BorderRadius.circular(16)),
              child: Column(children: [
                for (var i = 0; i < infoRows.length; i++)
                  _legalRow(infoRows[i].$1, infoRows[i].$2, last: i == infoRows.length - 1),
              ]),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _link('slr_all_details'.tr(), SpColors.green, () => _showDetails(k, x)),
                if (!_isOwn) _link('slr_report'.tr(), SpColors.danger, () => _report(k.name)),
              ],
            ),
            const SizedBox(height: 14),
            Material(
              color: SpColors.cream,
              borderRadius: BorderRadius.circular(22),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: _toggleAbout,
                child: SizedBox(
                  height: 44,
                  child: Center(
                    child: Text('− ${'slr_hide_details'.tr()}',
                        style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w900, color: SpColors.green)),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _link(String label, Color color, VoidCallback onTap) => InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Text(label,
              style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: color,
                  decoration: TextDecoration.underline,
                  decorationColor: color)),
        ),
      );

  Widget _legalRow(String a, String b, {bool last = false}) => Container(
        padding: const EdgeInsets.symmetric(vertical: 9),
        decoration: BoxDecoration(
          border: last ? null : const Border(bottom: BorderSide(color: SpColors.line)),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(a, style: const TextStyle(fontSize: 13, color: SpColors.text2)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(b,
                  textAlign: TextAlign.end,
                  style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: SpColors.green)),
            ),
          ],
        ),
      );

  Widget _voiceButton(SellerExtras x) {
    final secs = x.voiceSeconds;
    final dur = secs > 0 ? ' · ${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}' : '';
    final who = x.personName.isNotEmpty ? x.personName : '';
    return Material(
      color: SpColors.green,
      borderRadius: BorderRadius.circular(28),
      child: InkWell(
        borderRadius: BorderRadius.circular(28),
        onTap: () => _toggleVoice(x.voiceUrl),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
          child: Row(children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: SpColors.saffron, shape: BoxShape.circle),
              child: Icon(_voicePlaying ? Icons.pause_rounded : Icons.play_arrow_rounded, color: SpColors.green),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(who.isNotEmpty ? 'slr_tells_story'.tr(args: [who]) : 'slr_voice'.tr(),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: SpColors.paper)),
                  Text('${'slr_voice'.tr()}$dur', style: const TextStyle(fontSize: 12, color: Color(0xCCFFFDF8))),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _polaroids(SellerExtras x) {
    const angles = [3.0, -2.0, 2.0];
    final photos = x.kitchenPhotos.take(3).toList();
    return Row(
      children: [
        for (var i = 0; i < photos.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Transform.rotate(
              angle: (_reduceMotion ? 0 : angles[i]) * math.pi / 180,
              child: GestureDetector(
                onTap: () => _viewImage(photos[i].url),
                child: Container(
                  padding: const EdgeInsets.fromLTRB(6, 6, 6, 4),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    boxShadow: [BoxShadow(color: Color(0x24173B2F), blurRadius: 14, offset: Offset(0, 6))],
                  ),
                  child: Column(children: [
                    AspectRatio(aspectRatio: 1 / 1.1, child: TsImage(url: photos[i].url)),
                    const SizedBox(height: 2),
                    Text(photos[i].caption,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SpColors.green)),
                  ]),
                ),
              ),
            ),
          ),
        ],
        for (var i = photos.length; i < 3; i++) ...[const SizedBox(width: 8), const Expanded(child: SizedBox())],
      ],
    );
  }

  Widget _week(TasteKitchen k, SellerExtras x) {
    return Row(
      children: [
        for (var i = 0; i < kWeekDays.length; i++) ...[
          if (i > 0) const SizedBox(width: 4),
          Expanded(child: _day(kWeekDays[i], k, x)),
        ],
      ],
    );
  }

  Widget _day(String d, TasteKitchen k, SellerExtras x) {
    final on = k.openDays.contains(d);
    final special = !k.isDiscover && on && x.specialDay == d;
    final label = 'bo_day_${d.toLowerCase()}'.tr();
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: special ? SpColors.green : SpColors.cream,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(children: [
        Text(label,
            maxLines: 1,
            overflow: TextOverflow.fade,
            softWrap: false,
            style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: special ? SpColors.paper : (on ? SpColors.green : const Color(0xFF6B7A73)))),
        const SizedBox(height: 2),
        on
            ? Text('●',
                style: TextStyle(fontSize: 11, height: 1.6, color: special ? SpColors.saffron : x.tint.dot))
            : FittedBox(
                child: Text('slr_closed'.tr(),
                    style: const TextStyle(fontSize: 9, height: 1.9, color: Color(0xFF6B7A73)))),
      ]),
    );
  }

  Widget _socials(SellerExtras x) {
    const marks = {'instagram': 'IG', 'facebook': 'FB', 'tiktok': 'TT', 'website': 'WW'};
    const names = {'instagram': 'Instagram', 'facebook': 'Facebook', 'tiktok': 'TikTok'};
    final entries = x.socials.entries.toList();
    return LayoutBuilder(builder: (_, c) {
      final w = (c.maxWidth - 8) / 2;
      return Wrap(
        spacing: 8,
        runSpacing: 8,
        children: entries.map((e) {
          return SizedBox(
            width: w,
            child: Material(
              color: SpColors.cream,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => _openLink(e.key, e.value),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  child: Row(children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(color: x.tint.chip, borderRadius: BorderRadius.circular(9)),
                      child: Text(marks[e.key] ?? e.key.substring(0, math.min(2, e.key.length)).toUpperCase(),
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: SpColors.green)),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(names[e.key] ?? 'slr_website'.tr(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: SpColors.green)),
                    ),
                  ]),
                ),
              ),
            ),
          );
        }).toList(),
      );
    });
  }

  void _viewImage(String url) => openImageViewer(context, [url]);

  void _showDetails(TasteKitchen k, SellerExtras x) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: SpColors.paper,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        Widget row(IconData icon, String title, String value) => Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(icon, size: 20, color: SpColors.green),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: SpColors.green)),
                    Text(value, style: const TextStyle(fontSize: 13, height: 1.5, color: SpColors.text2)),
                  ]),
                ),
              ]),
            );
        final days = k.openDays.map((d) => 'bo_day_${d.toLowerCase()}'.tr()).join(', ');
        final pays = k.payments.map((p) => 'bo_pay_$p'.tr()).join(', ');
        final address = x.legalAddress.isNotEmpty ? x.legalAddress : k.addressLine;
        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(k.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: SpColors.green)),
              const SizedBox(height: 4),
              Text('slr_imprint'.tr(), style: const TextStyle(fontSize: 13, color: SpColors.text2)),
              const SizedBox(height: 16),
              row(Icons.storefront_outlined, 'slr_seller'.tr(), 'slr_commercial'.tr()),
              if (x.legalCompany.isNotEmpty) row(Icons.business_outlined, 'slr_company'.tr(), x.legalCompany),
              if (address.isNotEmpty) row(Icons.place_outlined, 'slr_address'.tr(), address),
              if (k.hasHours) row(Icons.schedule_rounded, 'ts_opening_hours'.tr(), '$days\n${k.openFrom}–${k.openTo}'),
              if (k.offersPickup)
                row(Icons.shopping_bag_outlined, 'ts_pickup'.tr(), 'ts_approx_min'.tr(args: ['${k.currentPrepMinutes}'])),
              if (k.offersDelivery)
                row(Icons.delivery_dining_outlined, 'ts_delivery'.tr(),
                    'ts_delivery_info'.tr(args: [k.deliveryRadiusKm.toStringAsFixed(0), eur(context, k.deliveryFee), eur(context, k.minOrder)])),
              if (pays.isNotEmpty) row(Icons.payments_outlined, 'ts_payment'.tr(), pays),
            ],
          ),
        );
      },
    );
  }

  // ── 3. Stories ──────────────────────────────
  Widget _storiesRow(TasteKitchen k, SellerExtras x) {
    final fallback = x.portrait.isNotEmpty ? x.portrait : k.image;
    return Padding(
      padding: const EdgeInsets.only(top: 10, bottom: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Row(children: [
              _dot(SpColors.saffron),
              Text(bizKey('slr_stories_title', k.isDiscover).tr(),
                  style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .4, color: SpColors.green)),
            ]),
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 100,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: _stories.length,
              separatorBuilder: (_, __) => const SizedBox(width: 12),
              itemBuilder: (_, i) {
                final s = _stories[i];
                final unseen = !_seen.contains(s.id);
                final thumb = s.isVideo ? fallback : s.mediaUrl;
                return GestureDetector(
                  onTap: () => _openStories(i),
                  child: SizedBox(
                    width: 74,
                    child: Column(children: [
                      SizedBox(
                        width: 70,
                        height: 74,
                        child: OFrame(
                          border: 3,
                          borderColor: unseen ? SpColors.saffron : SpColors.line,
                          child: OFrame(
                            border: 3,
                            child: thumb.isNotEmpty ? TsImage(url: thumb) : Container(color: x.tint.shape),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(s.caption.isNotEmpty ? s.caption : s.timeAgo,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SpColors.green)),
                    ]),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // ── 4. Tabs ─────────────────────────────────
  Widget _tabs(TasteKitchen k) {
    Widget tab(String id, String label) {
      final sel = _tab == id;
      return Semantics(
        selected: sel,
        button: true,
        child: Material(
          color: sel ? SpColors.green : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
          child: InkWell(
            borderRadius: BorderRadius.circular(999),
            onTap: () => setState(() => _tab = id),
            child: Container(
              constraints: const BoxConstraints(minHeight: 36),
              padding: const EdgeInsets.symmetric(horizontal: 16),
              alignment: Alignment.center,
              child: Text(label,
                  style: TextStyle(
                      fontSize: 14, fontWeight: FontWeight.w900, color: sel ? SpColors.paper : SpColors.green)),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 53,
      decoration: const BoxDecoration(
        color: SpColors.paper,
        border: Border(bottom: BorderSide(color: SpColors.line)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      child: Row(children: [
        tab('menu', k.menuTitle),
        const SizedBox(width: 6),
        tab('reviews', 'slr_tab_reviews'.tr()),
        const SizedBox(width: 6),
        tab('photos', 'slr_tab_photos'.tr()),
      ]),
    );
  }

  List<Widget> _tabContent(TasteKitchen k, SellerExtras x, List<TasteDish> dishes, bool loading) {
    switch (_tab) {
      case 'reviews':
        return [SliverToBoxAdapter(child: _guests(x, all: true))];
      case 'photos':
        return [_photos(x, dishes)];
      default:
        if (loading) {
          return const [
            SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.all(40),
                child: Center(child: CircularProgressIndicator(color: SpColors.green)),
              ),
            ),
          ];
        }
        final sig = k.isDiscover ? null : _signature(x, dishes);
        final eod = _endOfDayCard(k);
        return [
          if (eod != null) SliverToBoxAdapter(child: eod),
          if (sig != null) SliverToBoxAdapter(child: _signatureCard(k, x, sig)),
          ..._menuSlivers(k, x, dishes),
          SliverToBoxAdapter(child: _guests(x)),
        ];
    }
  }

  // ── End-of-Day Box highlight (when published) ──
  Widget? _endOfDayCard(TasteKitchen k) {
    final raw = k.raw['endOfDayBox'];
    if (raw is! Map) return null;
    final box = Map<String, dynamic>.from(raw);
    if (box['enabled'] != true || box['skipDate'] == todayKey()) return null;
    final from = (box['from'] ?? '21:30').toString();
    final to = (box['to'] ?? '22:00').toString();
    final count = (box['boxes'] as num?)?.toInt() ?? 0;
    if (count <= 0) return null;
    final orig = (box['originalPrice'] as num?)?.toDouble() ?? 0;
    final price = (box['price'] as num?)?.toDouble() ?? 0;
    final pct = orig > 0
        ? (((1 - (price / orig)) * 100).round()).clamp(0, 100)
        : (price <= 0 ? 100 : (box['discountPercent'] as num?)?.toInt() ?? 0);
    final savings = orig > price ? orig - price : 0.0;
    final customImg = (box['imageUrl'] ?? '').toString().trim();
    final includedNames = box['includedDishNames'] is List
        ? (box['includedDishNames'] as List).map((e) => e.toString().trim()).where((e) => e.isNotEmpty).toList()
        : (box['includedDishes'] is List
            ? (box['includedDishes'] as List)
                .whereType<Map>()
                .map((m) => (m['name'] ?? '').toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : <String>[]);
    final firstDishImg = box['includedDishes'] is List
        ? (box['includedDishes'] as List)
            .whereType<Map>()
            .map((m) => (m['image'] ?? '').toString().trim())
            .firstWhere((e) => e.startsWith('http'), orElse: () => '')
        : '';
    final boxImg = customImg.startsWith('http') ? customImg : firstDishImg;

    final boxTint = k.isDiscover ? SpTint.discover : SpTint.taste;
    final boxAccent = k.isDiscover ? const Color(0xFF4E7A3D) : const Color(0xFF9A4A26);

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 14, 20, 2),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: boxTint.bg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: boxTint.dot.withValues(alpha: 0.75), width: 1.6),
      ),
      child: Row(
        children: [
          if (boxImg.isNotEmpty) ...[
            GestureDetector(
              onTap: () => openImageViewer(context, [boxImg]),
              child: TsImage(
                url: boxImg,
                width: 60,
                height: 60,
                radius: BorderRadius.circular(14),
              ),
            ),
            const SizedBox(width: 12),
          ] else ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: price <= 0 ? SpColors.saffron : boxAccent,
                borderRadius: BorderRadius.circular(99),
              ),
              child: Text(
                price <= 0 ? 'ts_eod_free'.tr() : '-$pct%',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w900,
                  color: price <= 0 ? SpColors.green : SpColors.paper,
                ),
              ),
            ),
            const SizedBox(width: 12),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'ts_eod_box'.tr(),
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: boxAccent),
                      ),
                    ),
                    if (boxImg.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: price <= 0 ? SpColors.saffron : boxAccent,
                          borderRadius: BorderRadius.circular(99),
                        ),
                        child: Text(
                          price <= 0 ? 'ts_eod_free'.tr() : '-$pct%',
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w900,
                            color: price <= 0 ? SpColors.green : SpColors.paper,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'ts_eod_pickup_window'.tr(args: [from, to, '$count']),
                  style: const TextStyle(fontSize: 12, color: SpColors.text2),
                ),
                if (includedNames.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    'ts_eod_contains'.tr(args: [includedNames.join(', ')]),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: SpColors.green),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    if (orig > 0 && orig > price) ...[
                      Text(
                        eur(context, orig),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: SpColors.text2,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                      const SizedBox(width: 6),
                    ],
                    Text(
                      price > 0 ? eur(context, price) : 'ts_eod_free'.tr(),
                      style: TextStyle(fontSize: 15, fontWeight: FontWeight.w900, color: boxAccent),
                    ),
                    if (savings > 0) ...[
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'ts_eod_save_amount'.tr(args: [eur(context, savings)]),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: TsColors.openGreen,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 5. Signature dish ───────────────────────
  TasteDish? _signature(SellerExtras x, List<TasteDish> dishes) {
    if (dishes.isEmpty) return null;
    if (x.signatureDishId.isNotEmpty) {
      for (final d in dishes) {
        if (d.id == x.signatureDishId) return d;
      }
    }
    for (final d in dishes) {
      if (d.popular) return d;
    }
    return null;
  }

  Widget _signatureCard(TasteKitchen k, SellerExtras x, TasteDish d) {
    final story = x.signatureStory.isNotEmpty ? x.signatureStory : d.description;
    final tags = <String>[
      k.sectionName(d.section),
      if (d.portionInfo.isNotEmpty) d.portionInfo,
    ];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            _dot(x.tint.dot),
            Text('slr_house_dish'.tr(),
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, letterSpacing: .4, color: SpColors.green)),
          ]),
          const SizedBox(height: 8),
          Container(
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: SpColors.paper,
              borderRadius: BorderRadius.circular(24),
              boxShadow: const [BoxShadow(color: Color(0x1F173B2F), blurRadius: 18, offset: Offset(0, 6))],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                GestureDetector(
                  onTap: () => _openDish(k, d),
                  child: Container(
                    height: 200,
                    color: x.tint.bg,
                    child: Stack(children: [
                      Positioned(
                        left: 34,
                        right: 34,
                        top: 14,
                        height: 172,
                        child: ClipPath(
                          clipper: const OShapeClipper(),
                          child: d.image.isNotEmpty ? TsImage(url: d.image) : Container(color: x.tint.shape),
                        ),
                      ),
                      PositionedDirectional(
                        start: 12,
                        top: 12,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                          decoration: BoxDecoration(color: SpColors.saffron, borderRadius: BorderRadius.circular(999)),
                          child: Text('slr_family_recipe'.tr(),
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: SpColors.green)),
                        ),
                      ),
                    ]),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(d.name,
                          style: const TextStyle(fontSize: 20, height: 1.3, fontWeight: FontWeight.w900, color: SpColors.green)),
                      if (story.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(story, style: const TextStyle(fontSize: 13, height: 1.7, color: SpColors.text2)),
                      ],
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: tags
                            .map((t) => Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                                  decoration: BoxDecoration(color: x.tint.chip, borderRadius: BorderRadius.circular(999)),
                                  child: Text(t,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: SpColors.green)),
                                ))
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                      Row(children: [
                        Expanded(
                          child: Text(
                            d.orderable ? eur(context, d.price) : 'ts_sold_out_today'.tr(),
                            style: TextStyle(
                                fontSize: 19,
                                fontWeight: FontWeight.w900,
                                color: d.orderable ? SpColors.green : TsColors.red),
                          ),
                        ),
                        if (!_isOwn && d.orderable)
                          SizedBox(
                            width: 110,
                            child: _btn(
                              label: 'slr_add'.tr(),
                              icon: Icons.add_rounded,
                              primary: true,
                              onTap: () => _openDish(k, d),
                            ),
                          ),
                      ]),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── 6. Menu ─────────────────────────────────
  List<String> _sectionsFor(TasteKitchen k, List<TasteDish> dishes) =>
      k.sectionsFor(dishes.map((d) => d.section));

  List<Widget> _menuSlivers(TasteKitchen k, SellerExtras x, List<TasteDish> dishes) {
    final cats = ['all', ..._sectionsFor(k, dishes)];
    if (!cats.contains(_cat)) _cat = 'all';
    final list = _cat == 'all' ? dishes : dishes.where((d) => d.section == _cat).toList();
    return [
      SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.only(top: 16),
          child: SizedBox(
            height: 36,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 20),
              itemCount: cats.length,
              separatorBuilder: (_, __) => const SizedBox(width: 6),
              itemBuilder: (_, i) {
                final c = cats[i];
                final sel = c == _cat;
                return Material(
                  color: sel ? SpColors.green : SpColors.cream,
                  borderRadius: BorderRadius.circular(999),
                  child: InkWell(
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => setState(() => _cat = c),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      alignment: Alignment.center,
                      child: Text(c == 'all' ? 'slr_all'.tr() : k.sectionName(c),
                          style: TextStyle(
                              fontSize: 13, fontWeight: FontWeight.w700, color: sel ? SpColors.paper : SpColors.green)),
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
      if (list.isEmpty)
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(40),
            child: Text('ts_menu_empty'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: SpColors.text2)),
          ),
        )
      else
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 0),
          sliver: SliverList.builder(
            itemCount: list.length,
            itemBuilder: (_, i) => _itemRow(k, x, list[i]),
          ),
        ),
    ];
  }

  Widget _itemRow(TasteKitchen k, SellerExtras x, TasteDish d) {
    final soldOut = !d.orderable;
    return InkWell(
      onTap: () => _openDish(k, d),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: SpColors.line))),
        child: Row(children: [
          SizedBox(
            width: 72,
            height: 72,
            child: ClipPath(
              clipper: const OShapeClipper(),
              child: d.image.isNotEmpty ? TsImage(url: d.image, grey: soldOut) : Container(color: x.tint.bg),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(d.name,
                    style: TextStyle(
                        fontSize: 15,
                        height: 1.4,
                        fontWeight: FontWeight.w900,
                        color: soldOut ? SpColors.text2 : SpColors.green)),
                if (d.description.isNotEmpty)
                  Text(d.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 12, height: 1.5, color: SpColors.text2)),
                const SizedBox(height: 2),
                Text(soldOut ? 'ts_sold_out_today'.tr() : eur(context, d.price),
                    style: TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w900, color: soldOut ? TsColors.red : SpColors.green)),
              ],
            ),
          ),
          if (!_isOwn && !soldOut) ...[
            const SizedBox(width: 8),
            Semantics(
              button: true,
              label: '${'slr_add'.tr()} ${d.name}',
              child: Material(
                color: SpColors.cream,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _openDish(k, d),
                  child: const SizedBox(width: 44, height: 44, child: Icon(Icons.add_rounded, color: SpColors.green)),
                ),
              ),
            ),
          ],
        ]),
      ),
    );
  }

  // ── 7. Guests ───────────────────────────────
  Widget _guests(SellerExtras x, {bool all = false}) {
    final r = _reviews;
    if (!_reviewsLoaded) {
      return const Padding(
        padding: EdgeInsets.all(30),
        child: Center(child: CircularProgressIndicator(color: SpColors.green)),
      );
    }
    if (r.list.isEmpty) {
      return all
          ? Padding(
              padding: const EdgeInsets.all(40),
              child: Text('slr_no_reviews'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: SpColors.text2)),
            )
          : const SizedBox.shrink();
    }
    final top = r.top;
    final shown = all ? r.list.where((e) => e.comment.isNotEmpty).toList() : [if (top != null) top];
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('slr_guests_say'.tr(), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: SpColors.green)),
          const SizedBox(height: 4),
          Text('★ ${r.average.toStringAsFixed(1)} · ${'slr_n_reviews'.tr(args: ['${r.list.length}'])}',
              style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: SpColors.text2)),
          if (r.topTags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: r.topTags
                  .map((t) => Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(color: SpColors.discBg, borderRadius: BorderRadius.circular(999)),
                        child: Text('ts_tag_$t'.tr(),
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SpColors.green)),
                      ))
                  .toList(),
            ),
          ],
          for (final rv in shown)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(top: 12),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(color: SpColors.cream, borderRadius: BorderRadius.circular(20)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('«${rv.comment}»',
                    style: const TextStyle(fontSize: 15, height: 1.7, fontWeight: FontWeight.w700, color: SpColors.green)),
                const SizedBox(height: 6),
                Text(
                    [
                      if (rv.name.isNotEmpty) rv.name,
                      '★' * rv.rating.round().clamp(1, 5),
                      if (rv.at != null) DateFormat.yMMMd(context.locale.toString()).format(rv.at!),
                    ].join(' · '),
                    style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SpColors.text2)),
              ]),
            ),
          if (!all && r.list.length > 1)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: _link('slr_all_reviews'.tr(), SpColors.green, () => setState(() => _tab = 'reviews')),
            ),
        ],
      ),
    );
  }

  // ── Photos tab ──────────────────────────────
  Widget _photos(SellerExtras x, List<TasteDish> dishes) {
    final urls = <String>[
      ...x.kitchenPhotos.map((p) => p.url),
      for (final d in dishes) ...d.images,
    ].where((u) => u.isNotEmpty).toList();
    if (urls.isEmpty) {
      return SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.all(40),
          child: Text('slr_no_photos'.tr(), textAlign: TextAlign.center, style: const TextStyle(color: SpColors.text2)),
        ),
      );
    }
    return SliverPadding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 0),
      sliver: SliverGrid.builder(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 3,
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: .9,
        ),
        itemCount: urls.length,
        itemBuilder: (_, i) => GestureDetector(
          onTap: () => openImageViewer(context, urls, i),
          child: ClipPath(clipper: const OShapeClipper(), child: TsImage(url: urls[i])),
        ),
      ),
    );
  }

  // ── 8. Cart bar ─────────────────────────────
  Widget _cartBar(TasteKitchen k) {
    final pickup = k.hasHours ? 'slr_pickup_hours'.tr(args: [k.openFrom, k.openTo]) : '';
    return Container(
      decoration: const BoxDecoration(
        color: SpColors.paper,
        border: Border(top: BorderSide(color: SpColors.line)),
        boxShadow: [BoxShadow(color: Color(0x14173B2F), blurRadius: 18, offset: Offset(0, -6))],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(children: [
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${'slr_n_items'.tr(args: ['${_cart.count}'])} · ${eur(context, _cart.total)}',
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: SpColors.green)),
                  if (pickup.isNotEmpty)
                    Text(pickup, style: const TextStyle(fontSize: 12, color: SpColors.text2)),
                ],
              ),
            ),
            Material(
              color: SpColors.green,
              borderRadius: BorderRadius.circular(25),
              child: InkWell(
                borderRadius: BorderRadius.circular(25),
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const TasteCartScreen())),
                child: Container(
                  height: 50,
                  padding: const EdgeInsets.symmetric(horizontal: 22),
                  alignment: Alignment.center,
                  child: Text('slr_view_cart'.tr(),
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w900, color: SpColors.paper)),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Soft wave between the tinted header and the paper body.
class _Wave extends StatelessWidget {
  final Color color;
  const _Wave({required this.color});

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 22,
        width: double.infinity,
        child: CustomPaint(painter: _WavePainter(color)),
      );
}

class _WavePainter extends CustomPainter {
  final Color color;
  _WavePainter(this.color);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final path = Path()
      ..moveTo(0, 0)
      ..lineTo(w, 0)
      ..lineTo(w, h * .35)
      ..cubicTo(w * .75, h * 1.1, w * .5, -h * .2, w * .25, h * .6)
      ..quadraticBezierTo(w * .12, h, 0, h * .55)
      ..close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _WavePainter old) => old.color != color;
}

class _TabsDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  _TabsDelegate({required this.child});

  @override
  double get minExtent => 53;
  @override
  double get maxExtent => 53;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) => child;

  @override
  bool shouldRebuild(covariant _TabsDelegate oldDelegate) => true;
}
