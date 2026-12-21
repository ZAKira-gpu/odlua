// ─────────────────────────────────────────
// Seller page data: the extra "personal" profile fields (portrait, roots,
// quote, about answers, kitchen photos, cooking days, voice, signature dish,
// legal info) + follow / stories / reviews access.
// All fields live on users/{sellerId}; empty fields hide their block.
// ─────────────────────────────────────────

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/models/chef_story_model.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Brand tokens from the seller-profile template.
abstract final class SpColors {
  static const green = Color(0xFF173B2F);
  static const saffron = Color(0xFFF4B14C);
  static const cream = Color(0xFFF7F2E2);
  static const paper = Color(0xFFFFFDF8);
  static const line = Color(0xFFEDE3C8);
  static const text2 = Color(0xFF3F544B);
  static const roots = Color(0xFF9A4A26);
  static const danger = Color(0xFFA4512C);
  static const verified = Color(0xFF4E7A3D);
  static const discChip = Color(0xFFDCE7D1);
  static const discBg = Color(0xFFE7EDDD);
  static const shareBg = Color(0xFFFBEFD6);
}

/// Category tint (Taste / Discover / Share).
class SpTint {
  final Color bg;
  final Color shape;
  final Color chip;
  final Color dot;
  const SpTint(this.bg, this.shape, this.chip, this.dot);

  static const taste = SpTint(Color(0xFFF7E6D8), Color(0xFFEFCBB2), Color(0xFFF6DCCB), Color(0xFFD9845B));
  static const discover = SpTint(Color(0xFFE7EDDD), Color(0xFFCCDBBE), Color(0xFFDCE7D1), Color(0xFF6E9A5A));
  static const share = SpTint(Color(0xFFFBEFD6), Color(0xFFF6D99E), Color(0xFFFBE6BC), Color(0xFFD9845B));

  /// Crescent (half-circle) colour beside portraits — one per category, as on odlua.com.
  Color get arc => identical(this, discover)
      ? const Color(0xFF6E9A5A)
      : identical(this, share)
          ? const Color(0xFFF4B14C)
          : const Color(0xFFD9845B);

  static SpTint of(String pillar) => switch (pillar) {
        'discover' => discover,
        'share' => share,
        _ => taste,
      };
}

/// Native names so the chip reads well in every app language.
const kSellerLanguages = <String, String>{
  'ar': 'العربية',
  'de': 'Deutsch',
  'en': 'English',
  'fr': 'Français',
  'tr': 'Türkçe',
  'es': 'Español',
  'it': 'Italiano',
  'fa': 'فارسی',
  'ku': 'Kurdî',
  'ru': 'Русский',
  'uk': 'Українська',
  'pl': 'Polski',
  'zh': '中文',
  'vi': 'Tiếng Việt',
};

const kWeekDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

class KitchenPhoto {
  final String url;
  final String caption;
  const KitchenPhoto(this.url, this.caption);
  Map<String, dynamic> toMap() => {'url': url, 'caption': caption};
}

class SellerExtras {
  final String pillar;
  final String portrait;
  final String personName;
  final String roots;
  final String quote;
  final String aboutWho;
  final String aboutRecipes;
  final String aboutMatters;
  final List<KitchenPhoto> kitchenPhotos;
  final String specialDay;
  final String specialNote;
  final String voiceUrl;
  final int voiceSeconds;
  final String signatureDishId;
  final String signatureStory;
  final String legalCompany;
  final String legalAddress;
  final List<String> languages;
  final Map<String, String> socials;

  const SellerExtras({
    required this.pillar,
    required this.portrait,
    required this.personName,
    required this.roots,
    required this.quote,
    required this.aboutWho,
    required this.aboutRecipes,
    required this.aboutMatters,
    required this.kitchenPhotos,
    required this.specialDay,
    required this.specialNote,
    required this.voiceUrl,
    required this.voiceSeconds,
    required this.signatureDishId,
    required this.signatureStory,
    required this.legalCompany,
    required this.legalAddress,
    required this.languages,
    required this.socials,
  });

  static String _s(dynamic v) => (v ?? '').toString().trim();

  factory SellerExtras.fromMap(Map<String, dynamic> m) {
    final photos = <KitchenPhoto>[];
    final rawPhotos = m['kitchenPhotos'];
    if (rawPhotos is List) {
      for (final p in rawPhotos) {
        if (p is Map && _s(p['url']).isNotEmpty) photos.add(KitchenPhoto(_s(p['url']), _s(p['caption'])));
      }
    }
    final socials = <String, String>{};
    final rawSocial = m['socialLinks'];
    if (rawSocial is Map) {
      rawSocial.forEach((k, v) {
        if (_s(v).isNotEmpty) socials[k.toString()] = _s(v);
      });
    }
    final langs = m['spokenLanguages'];
    String pillar = _s(m['businessPillar']);
    if (pillar.isEmpty) {
      final t = _s(m['businessType']);
      pillar = (t == 'cultural_restaurant' || t == 'bakery' || m['businessApproved'] == true) ? 'taste' : 'share';
    }
    final ownerFirst = _s(m['ownerName']).split(RegExp(r'\s+')).first;
    return SellerExtras(
      pillar: pillar,
      portrait: _s(m['portrait']),
      personName: _s(m['personName']).isNotEmpty ? _s(m['personName']) : ownerFirst,
      roots: _s(m['roots']),
      quote: _s(m['quote']),
      aboutWho: _s(m['aboutWho']),
      aboutRecipes: _s(m['aboutRecipes']),
      aboutMatters: _s(m['aboutMatters']),
      kitchenPhotos: photos,
      specialDay: _s(m['specialDay']),
      specialNote: _s(m['specialNote']),
      voiceUrl: _s(m['voiceUrl']),
      voiceSeconds: (m['voiceSeconds'] is num) ? (m['voiceSeconds'] as num).toInt() : 0,
      signatureDishId: _s(m['signatureDishId']),
      signatureStory: _s(m['signatureStory']),
      legalCompany: _s(m['legalCompany']),
      legalAddress: _s(m['legalAddress']),
      languages: langs is List ? langs.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : const [],
      socials: socials,
    );
  }

  SpTint get tint => SpTint.of(pillar);

  /// (question key, answer) pairs that were filled in.
  List<(String, String)> get about => [
        if (aboutWho.isNotEmpty) ('slr_q_who', aboutWho),
        if (aboutRecipes.isNotEmpty) ('slr_q_recipes', aboutRecipes),
        if (aboutMatters.isNotEmpty) ('slr_q_matters', aboutMatters),
      ];

  String languageLine() => languages.map((c) => kSellerLanguages[c] ?? c).join(' · ');
}

class SellerReview {
  final String uid;
  String name;
  final double rating;
  final String comment;
  final List<String> tags;
  final DateTime? at;
  SellerReview(this.uid, this.name, this.rating, this.comment, this.tags, this.at);
}

class SellerReviews {
  final List<SellerReview> list;
  final double average;
  final List<String> topTags;
  const SellerReviews(this.list, this.average, this.topTags);
  static const empty = SellerReviews([], 0, []);

  SellerReview? get top {
    final withText = list.where((r) => r.comment.isNotEmpty).toList();
    if (withText.isEmpty) return null;
    withText.sort((a, b) {
      final c = b.rating.compareTo(a.rating);
      return c != 0 ? c : (b.at ?? DateTime(2000)).compareTo(a.at ?? DateTime(2000));
    });
    return withText.first;
  }
}

class SellerService {
  SellerService._();
  static final instance = SellerService._();

  final _db = FirebaseFirestore.instance;
  String? get uid => FirebaseAuth.instance.currentUser?.uid;

  // ── Follow ────────────────────────────────
  DocumentReference<Map<String, dynamic>>? _followRef(String sellerId) {
    final u = uid;
    if (u == null) return null;
    return _db.collection('follows').doc('${u}_$sellerId');
  }

  Stream<bool> watchFollow(String sellerId) {
    final r = _followRef(sellerId);
    if (r == null) return Stream.value(false);
    return r.snapshots().map((d) => d.exists).handleError((_) => false);
  }

  /// Number of customers following [sellerId].
  Future<int> followerCount(String sellerId) async {
    try {
      final agg = await _db.collection('follows').where('sellerId', isEqualTo: sellerId).count().get();
      return agg.count ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Seller ids the current user follows, newest first.
  Stream<List<String>> watchFollowing() {
    final u = uid;
    if (u == null) return Stream.value(const []);
    return _db.collection('follows').where('followerId', isEqualTo: u).snapshots().map((s) {
      final docs = s.docs.toList()
        ..sort((a, b) {
          final ta = a.data()['createdAt'], tb = b.data()['createdAt'];
          if (ta is Timestamp && tb is Timestamp) return tb.compareTo(ta);
          return 0;
        });
      return docs.map((d) => (d.data()['sellerId'] ?? '').toString()).where((id) => id.isNotEmpty).toList();
    });
  }

  Future<void> setFollow(String sellerId, bool follow) async {
    final u = uid;
    final r = _followRef(sellerId);
    if (u == null || r == null) return;
    final fav = _db.collection('users').doc(u).collection('favoriteChefs').doc(sellerId);
    if (follow) {
      await r.set({'followerId': u, 'sellerId': sellerId, 'createdAt': FieldValue.serverTimestamp()});
      await fav.set({'addedAt': FieldValue.serverTimestamp()});
    } else {
      await r.delete();
      await fav.delete();
    }
  }

  // ── Stories ───────────────────────────────
  Future<List<ChefStory>> loadStories(String sellerId) async {
    try {
      final s = await _db.collection('chef_stories').where('chefId', isEqualTo: sellerId).limit(20).get();
      final list = s.docs.map(ChefStory.fromFirestore).where((x) => !x.isExpired).toList()
        ..sort((a, b) => a.createdAt.compareTo(b.createdAt));
      return list;
    } catch (e) {
      DebugHelper.log('Seller stories failed: $e');
      return [];
    }
  }

  static const _seenKey = 'seen_story_ids';

  Future<Set<String>> seenStories() async {
    final p = await SharedPreferences.getInstance();
    return (p.getStringList(_seenKey) ?? const []).toSet();
  }

  Future<void> markSeen(Iterable<String> ids) async {
    final p = await SharedPreferences.getInstance();
    final set = (p.getStringList(_seenKey) ?? const []).toSet()..addAll(ids);
    final list = set.toList();
    await p.setStringList(_seenKey, list.length > 300 ? list.sublist(list.length - 300) : list);
  }

  // ── Reviews ───────────────────────────────
  Future<SellerReviews> loadReviews(String sellerId) async {
    try {
      final snap = await _db.collection('reviews').where('chefId', isEqualTo: sellerId).limit(80).get();
      final list = <SellerReview>[];
      final tagCount = <String, int>{};
      for (final d in snap.docs) {
        final m = d.data();
        final r = (m['rating'] as num?)?.toDouble() ?? 0;
        if (r <= 0) continue;
        final tags = m['tags'] is List ? (m['tags'] as List).map((e) => e.toString()).toList() : <String>[];
        for (final t in tags) {
          tagCount[t] = (tagCount[t] ?? 0) + 1;
        }
        final ts = m['createdAt'];
        list.add(SellerReview(
          (m['userID'] ?? m['customerId'] ?? '').toString(),
          (m['reviewerName'] ?? m['customerName'] ?? '').toString(),
          r,
          (m['comment'] ?? '').toString().trim(),
          tags,
          ts is Timestamp ? ts.toDate() : null,
        ));
      }
      list.sort((a, b) => (b.at ?? DateTime(2000)).compareTo(a.at ?? DateTime(2000)));
      final missing = list.where((r) => r.name.isEmpty && r.uid.isNotEmpty).map((r) => r.uid).toSet().take(12);
      final names = <String, String>{};
      for (final id in missing) {
        try {
          final u = await _db.collection('users').doc(id).get();
          final n = (u.data()?['name'] ?? u.data()?['firstName'] ?? '').toString().trim();
          if (n.isNotEmpty) names[id] = n;
        } catch (_) {}
      }
      for (final r in list) {
        if (r.name.isEmpty) r.name = names[r.uid] ?? '';
        final parts = r.name.trim().split(RegExp(r'\s+'));
        if (parts.length > 1 && parts.last.isNotEmpty) r.name = '${parts.first} ${parts.last[0].toUpperCase()}.';
      }
      final avg = list.isEmpty ? 0.0 : list.map((r) => r.rating).reduce((a, b) => a + b) / list.length;
      final tags = tagCount.keys.toList()..sort((a, b) => tagCount[b]!.compareTo(tagCount[a]!));
      return SellerReviews(list, avg, tags.take(4).toList());
    } catch (e) {
      DebugHelper.log('Seller reviews failed: $e');
      return SellerReviews.empty;
    }
  }
}

// ── The odlua "O" shape ───────────────────────
RRect oRRect(Rect r) {
  final w = r.width, h = r.height;
  return RRect.fromRectAndCorners(
    r,
    topLeft: Radius.elliptical(w * .50, h * .54),
    topRight: Radius.elliptical(w * .47, h * .50),
    bottomRight: Radius.elliptical(w * .52, h * .50),
    bottomLeft: Radius.elliptical(w * .48, h * .46),
  );
}

class OShapeClipper extends CustomClipper<Path> {
  const OShapeClipper();
  @override
  Path getClip(Size size) => Path()..addRRect(oRRect(Offset.zero & size));
  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

/// Content clipped to the O shape with a coloured frame and optional shadow.
class OFrame extends StatelessWidget {
  final Widget child;
  final double border;
  final Color borderColor;
  final bool shadow;
  const OFrame({super.key, required this.child, this.border = 0, this.borderColor = SpColors.paper, this.shadow = false});

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _OFramePainter(borderColor, shadow),
      child: Padding(
        padding: EdgeInsets.all(border),
        child: ClipPath(clipper: const OShapeClipper(), child: child),
      ),
    );
  }
}

/// odlua.com portrait: category-tinted O-shape offset behind the photo,
/// photo in the O shape, and the brand crescent hugging the top-start side.
/// RTL mirrors the crescent automatically.
class OPortrait extends StatelessWidget {
  final double width;
  final double height;
  final Widget child;
  final SpTint tint;
  final Color? arcColor;
  final double border;
  final bool backShape;
  const OPortrait({
    super.key,
    required this.width,
    required this.height,
    required this.child,
    required this.tint,
    this.arcColor,
    this.border = 5,
    this.backShape = true,
  });

  @override
  Widget build(BuildContext context) {
    final rtl = Directionality.of(context).name == 'rtl';
    final arcW = width * .86;
    final arcH = arcW * 370 / 770;
    return SizedBox(
      width: width,
      height: height,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          if (backShape)
            Positioned.fill(
              child: Transform.translate(
                offset: Offset(rtl ? -width * .08 : width * .08, height * .07),
                child: Transform.rotate(
                  angle: (rtl ? -7 : 7) * math.pi / 180,
                  child: ClipPath(clipper: const OShapeClipper(), child: ColoredBox(color: tint.shape)),
                ),
              ),
            ),
          Positioned.fill(child: OFrame(border: border, shadow: true, child: child)),
          PositionedDirectional(
            start: -width * .07,
            top: -height * .13,
            child: Transform(
              alignment: Alignment.center,
              transform: Matrix4.diagonal3Values(rtl ? -1 : 1, 1, 1),
              child: CustomPaint(size: Size(arcW, arcH), painter: _CrescentPainter(arcColor ?? tint.arc)),
            ),
          ),
        ],
      ),
    );
  }
}

/// Filled crescent traced from the odlua.com `#arc` symbol (normalised 0..1).
class _CrescentPainter extends CustomPainter {
  final Color color;
  _CrescentPainter(this.color);

  static const _pts = <double>[
    0.9938, 0.2381, 0.9832, 0.2195, 0.9429, 0.1678, 0.9008, 0.1241, 0.8696, 0.0970, 0.8217, 0.0622,
    0.7897, 0.0451, 0.7174, 0.0192, 0.6795, 0.0141, 0.6273, 0.0141, 0.5835, 0.0211, 0.5129, 0.0465,
    0.4321, 0.0976, 0.3622, 0.1597, 0.2991, 0.2300, 0.2377, 0.3162, 0.1956, 0.3870, 0.1661, 0.4430,
    0.1282, 0.5270, 0.0966, 0.6076, 0.0590, 0.7251, 0.0409, 0.7916, 0.0206, 0.8792, 0.0075, 0.9543,
    0.0064, 0.9808, 0.0113, 0.9857, 0.0181, 0.9754, 0.0836, 0.8195, 0.1627, 0.6603, 0.1981, 0.5973,
    0.3049, 0.4195, 0.3588, 0.3422, 0.3874, 0.3065, 0.4287, 0.2630, 0.4892, 0.2095, 0.5549, 0.1673,
    0.6171, 0.1400, 0.6971, 0.1224, 0.7518, 0.1224, 0.8166, 0.1330, 0.8814, 0.1586, 0.9353, 0.1935,
    0.9909, 0.2427, 0.9932, 0.2424,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..moveTo(_pts[0] * size.width, _pts[1] * size.height);
    for (var i = 2; i < _pts.length; i += 2) {
      path.lineTo(_pts[i] * size.width, _pts[i + 1] * size.height);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color..isAntiAlias = true);
  }

  @override
  bool shouldRepaint(covariant _CrescentPainter old) => old.color != color;
}

class _OFramePainter extends CustomPainter {
  final Color color;
  final bool shadow;
  _OFramePainter(this.color, this.shadow);

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()..addRRect(oRRect(Offset.zero & size));
    if (shadow) canvas.drawShadow(path.shift(const Offset(0, 4)), const Color(0x55173B2F), 10, false);
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(covariant _OFramePainter old) => old.color != color || old.shadow != shadow;
}
