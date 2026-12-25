// Seller QR links: https://go.odlua.com/<slug>?s=p|s|t|w
// Opens the seller page, counts the visit and remembers it for 7 days so
// an order placed afterwards is attributed to the QR code.

import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:app_links/app_links.dart';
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
    if (uri.host != host) return;
    final slug = uri.pathSegments.isEmpty ? '' : uri.pathSegments.first.toLowerCase();
    if (!RegExp(r'^[a-z0-9-]{2,40}$').hasMatch(slug)) return;
    final key = uri.toString();
    if (key == _lastHandled) return; // same link reported twice on cold start
    _lastHandled = key;
    await _open(slug, uri.queryParameters['s'] ?? '', count: true);
  }

  Future<void> _open(String slug, String s, {required bool count}) async {
    try {
      final res = await FirebaseFunctions.instance
          .httpsCallable('recordQrVisit')
          .call({'slug': slug, 's': s, 'count': count});
      final sellerId = (res.data is Map ? res.data['sellerId'] : null)?.toString() ?? '';
      if (sellerId.isEmpty) return;
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_visitKey, jsonEncode({
        'sellerId': sellerId,
        's': s,
        'at': DateTime.now().millisecondsSinceEpoch,
      }));
      await DeepLinkHandler.instance.handleDeepLink({'type': 'seller_story', 'sellerId': sellerId});
    } catch (e) {
      debugPrint('QR link open failed: $e');
    }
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
      final slug = (ref['utm_content'] ?? '').toLowerCase();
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
