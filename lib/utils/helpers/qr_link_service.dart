// Seller QR links: https://go.odlua.com/<slug>?s=p|s|t|w
// Opens the seller page, counts the visit and remembers it for 7 days so
// an order placed afterwards is attributed to the QR code.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:app_links/app_links.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:flutter/foundation.dart';
import 'package:odlua/utils/notifications/deep_link_handler.dart';
import 'package:play_install_referrer/play_install_referrer.dart';
import 'package:shared_preferences/shared_preferences.dart';

class QrLinkService {
  QrLinkService._();
  static final QrLinkService instance = QrLinkService._();

  static const host = 'go.odlua.com';
  static const _visitKey = 'qr_last_visit';
  static const _referrerKey = 'qr_referrer_checked';
  static const _window = Duration(days: 7);

  final _appLinks = AppLinks();
  StreamSubscription<Uri>? _sub;
  String _lastHandled = '';

  static String linkFor(String slug, [String? s]) =>
      'https://$host/$slug${s == null ? '' : '?s=$s'}';

  /// Deep link that opens this seller's profile directly in the app.
  static String profileLinkFor(String sellerId, {String slug = ''}) =>
      slug.isNotEmpty ? linkFor(slug) : 'https://$host/u/$sellerId';

  /// Deep link that opens a specific dish / plate directly in the app.
  static String dishLinkFor(String dishId) => 'https://$host/d/$dishId';

  Future<void> init() async {
    if (kIsWeb) return;
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) unawaited(_handle(initial));
    } catch (e) {
      debugPrint('QR link initial: $e');
    }
    _sub ??= _appLinks.uriLinkStream.listen(_handle, onError: (e) => debugPrint('QR link: $e'));
    unawaited(_checkInstallReferrer());
  }

  Future<void> _handle(Uri uri) async {
    if (uri.host != host || uri.pathSegments.isEmpty) return;
    final key = uri.toString();
    if (key == _lastHandled) return; // same link reported twice on cold start
    // Dish share links: https://go.odlua.com/d/<dishId>
    if (uri.pathSegments.length >= 2 && uri.pathSegments.first == 'd') {
      final dishId = uri.pathSegments[1];
      if (!RegExp(r'^[A-Za-z0-9_-]{6,64}$').hasMatch(dishId)) return;
      _lastHandled = key;
      await DeepLinkHandler.instance.handleDeepLink({'type': 'dish_detail', 'dishId': dishId});
      return;
    }
    // Fallback share links without a slug: https://go.odlua.com/u/<sellerId>
    if (uri.pathSegments.length >= 2 && uri.pathSegments.first == 'u') {
      final uid = uri.pathSegments[1];
      if (!RegExp(r'^[A-Za-z0-9_-]{6,64}$').hasMatch(uid)) return;
      _lastHandled = key;
      await DeepLinkHandler.instance.handleDeepLink({'type': 'seller_story', 'sellerId': uid});
      return;
    }
    final slug = uri.pathSegments.first.toLowerCase();
    if (!RegExp(r'^[a-z0-9-]{2,40}$').hasMatch(slug)) return;
    _lastHandled = key;
    await _open(slug, uri.queryParameters['s'] ?? '', count: true);
  }

  Future<void> _open(String slug, String s, {required bool count}) async {
    String sellerId = '';
    try {
      final res = await FirebaseFunctions.instance
          .httpsCallable('recordQrVisit')
          .call({'slug': slug, 's': s, 'count': count});
      sellerId = (res.data is Map ? res.data['sellerId'] : null)?.toString() ?? '';
    } catch (e) {
      debugPrint('QR recordQrVisit failed, falling back to Firestore: $e');
    }
    if (sellerId.isEmpty) {
      try {
        final doc = await FirebaseFirestore.instance.collection('qr_slugs').doc(slug).get();
        sellerId = (doc.data()?['uid'] ?? '').toString();
      } catch (e) {
        debugPrint('QR slug lookup failed: $e');
      }
    }
    if (sellerId.isEmpty) return;
    try {
      if (count) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_visitKey, jsonEncode({
          'sellerId': sellerId,
          's': s,
          'at': DateTime.now().millisecondsSinceEpoch,
        }));
      }
    } catch (_) {}
    await DeepLinkHandler.instance.handleDeepLink({'type': 'seller_story', 'sellerId': sellerId});
  }

  // Android: after an install from the QR code, Google Play passes the
  // seller slug as install referrer, so the first launch opens that seller.
  Future<void> _checkInstallReferrer() async {
    if (!Platform.isAndroid) return;
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool(_referrerKey) == true) return;
    await prefs.setBool(_referrerKey, true);
    try {
      final details = await PlayInstallReferrer.installReferrer;
      final ref = Uri.splitQueryString(details.installReferrer ?? '');
      if (ref['utm_source'] != 'odlua_qr') return;
      final content = ref['utm_content'] ?? '';
      if (content.startsWith('d_')) {
        final dishId = content.substring(2);
        if (RegExp(r'^[A-Za-z0-9_-]{6,64}$').hasMatch(dishId)) {
          await DeepLinkHandler.instance.handleDeepLink({'type': 'dish_detail', 'dishId': dishId});
        }
        return;
      }
      if (content.startsWith('u_')) {
        final uid = content.substring(2);
        if (RegExp(r'^[A-Za-z0-9_-]{6,64}$').hasMatch(uid)) {
          await DeepLinkHandler.instance.handleDeepLink({'type': 'seller_story', 'sellerId': uid});
        }
        return;
      }
      final slug = content.toLowerCase();
      if (slug.isEmpty) return;
      // The visit was already counted when the link redirected to Play.
      await _open(slug, ref['utm_campaign'] ?? '', count: false);
    } catch (e) {
      debugPrint('Install referrer: $e');
    }
  }

  /// `{sellerId, s}` when the customer came from this seller's QR code in
  /// the last 7 days; otherwise null.
  static Future<Map<String, dynamic>?> refFor(String sellerId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_visitKey);
      if (raw == null) return null;
      final m = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final at = DateTime.fromMillisecondsSinceEpoch((m['at'] as num?)?.toInt() ?? 0);
      if (m['sellerId'] != sellerId || DateTime.now().difference(at) > _window) return null;
      return {'sellerId': sellerId, 's': (m['s'] ?? '').toString()};
    } catch (_) {
      return null;
    }
  }
}
