// ─────────────────────────────────────────
// Helper: UserPhoto
// Description: One place to read a user's profile picture. Older accounts
// store it under different field names, and chats/orders sometimes saved
// an empty photo, so we fall back to the user document.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';

class UserPhoto {
  UserPhoto._();

  static const _fields = [
    'photoURL',
    'image',
    'profileImage',
    'profileImageUrl',
    'photoUrl',
    'avatar',
  ];

  /// First non-empty picture field of a user document.
  static String pick(Map<String, dynamic>? m) {
    if (m == null) return '';
    for (final f in _fields) {
      final v = m[f];
      if (v is String && v.trim().startsWith('http')) return v.trim();
    }
    return '';
  }

  static final Map<String, Future<String>> _cache = {};

  /// Picture of [uid], read once per app session.
  static Future<String> of(String uid) {
    if (uid.isEmpty) return Future.value('');
    return _cache.putIfAbsent(uid, () async {
      try {
        final d = await FirebaseFirestore.instance.collection('users').doc(uid).get();
        return pick(d.data());
      } catch (_) {
        _cache.remove(uid);
        return '';
      }
    });
  }

  /// Forget a cached picture (e.g. after the user changed theirs).
  static void evict(String uid) => _cache.remove(uid);
}
