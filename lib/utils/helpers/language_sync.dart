// ─────────────────────────────────────────
// Helper: LanguageSync
// Description: Saves the app language on the user document so push
// notifications sent by the server use the same language as the app.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class LanguageSync {
  LanguageSync._();

  static String? _lastSaved;

  /// Writes [code] (en/de/fr/ar) to `users/{uid}.language` when it changed.
  static Future<void> save(String code) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || code.isEmpty) return;
    final key = '${user.uid}:$code';
    if (_lastSaved == key) return;
    _lastSaved = key;
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set(
        {'language': code, 'languageCode': code},
        SetOptions(merge: true),
      );
    } catch (_) {
      _lastSaved = null; // try again next time
    }
  }
}
