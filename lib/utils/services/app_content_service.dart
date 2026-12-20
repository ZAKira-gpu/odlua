// ─────────────────────────────────────────
// Service: AppContentService
// Description: Home banners (panels) and tutorial stories (Mimo / Tara /
//              Fenn …) managed from the admin dashboard, per language.
//
//   app_banners/{id}   { images: {en,de,fr,ar: url}, category: share|taste|
//                        discover|'' , order, isActive }
//   app_tutorials/{id} { name: {en..}, caption: {en..}, videos: {en..: url},
//                        avatarUrl, category, order, isActive }
//
// When nothing is active in Firestore the app falls back to the bundled
// assets, so the home screen never shows empty.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';

/// Picks the value for [lang], then en → de → any non-empty value.
String pickLang(dynamic value, String lang) {
  if (value is String) return value;
  if (value is! Map) return '';
  for (final k in [lang, 'en', 'de']) {
    final v = value[k];
    if (v is String && v.trim().isNotEmpty) return v;
  }
  for (final v in value.values) {
    if (v is String && v.trim().isNotEmpty) return v;
  }
  return '';
}

class RemoteBanner {
  final String id;
  final Map<String, dynamic> images;
  final String legacyImage;
  final String category;
  final num order;

  RemoteBanner({
    required this.id,
    required this.images,
    required this.legacyImage,
    required this.category,
    required this.order,
  });

  String imageFor(String lang) {
    final v = pickLang(images, lang);
    return v.isNotEmpty ? v : legacyImage;
  }

  factory RemoteBanner.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return RemoteBanner(
      id: d.id,
      images: (m['images'] as Map?)?.cast<String, dynamic>() ?? const {},
      legacyImage: (m['imageUrl'] as String?) ?? '',
      category: (m['category'] as String?) ?? '',
      order: (m['order'] as num?) ?? 999,
    );
  }
}

class RemoteTutorial {
  final String id;
  final dynamic name;
  final dynamic caption;
  final Map<String, dynamic> videos;
  final String avatarUrl;
  final String category;
  final num order;

  RemoteTutorial({
    required this.id,
    required this.name,
    required this.caption,
    required this.videos,
    required this.avatarUrl,
    required this.category,
    required this.order,
  });

  String videoFor(String lang) => pickLang(videos, lang);

  factory RemoteTutorial.fromDoc(DocumentSnapshot<Map<String, dynamic>> d) {
    final m = d.data() ?? const {};
    return RemoteTutorial(
      id: d.id,
      name: m['name'],
      caption: m['caption'],
      videos: (m['videos'] as Map?)?.cast<String, dynamic>() ?? const {},
      avatarUrl: (m['avatarUrl'] as String?) ?? '',
      category: (m['category'] as String?) ?? '',
      order: (m['order'] as num?) ?? 999,
    );
  }
}

class AppContentService {
  AppContentService._();
  static final AppContentService instance = AppContentService._();

  final _db = FirebaseFirestore.instance;

  /// Last values, used as StreamBuilder initialData so widgets that rebuild
  /// (or mount later) render instantly without a flash of fallback content.
  List<RemoteBanner>? lastBanners;
  List<RemoteTutorial>? lastTutorials;

  // Shared broadcast streams so rebuilding home widgets doesn't re-subscribe.
  late final Stream<List<RemoteBanner>> banners = _db
      .collection('app_banners')
      .where('isActive', isEqualTo: true)
      .snapshots()
      .map((s) {
        final list = s.docs
            .map(RemoteBanner.fromDoc)
            .where((b) => b.images.isNotEmpty || b.legacyImage.isNotEmpty)
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
        return lastBanners = list;
      })
      .handleError((_) {})
      .asBroadcastStream();

  late final Stream<List<RemoteTutorial>> tutorials = _db
      .collection('app_tutorials')
      .where('isActive', isEqualTo: true)
      .snapshots()
      .map((s) {
        final list = s.docs
            .map(RemoteTutorial.fromDoc)
            .where((t) => t.videos.isNotEmpty)
            .toList()
          ..sort((a, b) => a.order.compareTo(b.order));
        return lastTutorials = list;
      })
      .handleError((_) {})
      .asBroadcastStream();
}
