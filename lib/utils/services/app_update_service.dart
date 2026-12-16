// ─────────────────────────────────────────
// Service: AppUpdateService
// Description: Forced-update gate controlled from Firestore.
//
// Firestore document:  app_config/version_control
//   forceUpdate            bool    master switch (false = nobody is blocked)
//   minimumAndroidVersion  string  e.g. "2.1.5"   (users below are blocked)
//   minimumIOSVersion      string  e.g. "2.1.5"
//   minimumAndroidBuild    number  optional, e.g. 23 (checked when versions equal)
//   minimumIOSBuild        number  optional
//   updateMessage          map     optional {en, de, fr, ar}
//   storeUrls              map     optional {android, ios}
//
// Behaviour:
//   • Listens to the document in real time, so turning the switch on blocks
//     users immediately, even if the app is already open.
//   • Remembers the last requirement on the device, so a user who was told to
//     update can't bypass the gate by going offline or killing the app.
//   • If the requirement can't be loaded and nothing is remembered, the app is
//     allowed to start (never lock people out because of a network problem).
// ─────────────────────────────────────────

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:odlua/utils/helpers/cache_helper.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:package_info_plus/package_info_plus.dart';

class UpdateRequirement {
  final bool required;
  final Map<String, String> messages;
  final String storeUrl;

  const UpdateRequirement({
    required this.required,
    this.messages = const {},
    this.storeUrl = '',
  });

  static const none = UpdateRequirement(required: false);

  /// Message in [languageCode], falling back to English, then empty.
  String messageFor(String languageCode) =>
      messages[languageCode] ?? messages['en'] ?? '';
}

class AppUpdateService {
  AppUpdateService._();
  static final AppUpdateService instance = AppUpdateService._();

  static const String androidStoreUrl =
      'https://play.google.com/store/apps/details?id=com.app.odlua';
  static const String iosStoreUrl = 'https://apps.apple.com/app/id6758343247';

  static const String _cacheKey = 'app_update_requirement_v1';

  DocumentReference<Map<String, dynamic>> get _doc => FirebaseFirestore
      .instance
      .collection('app_config')
      .doc('version_control');

  PackageInfo? _packageInfo;

  Future<PackageInfo> _info() async =>
      _packageInfo ??= await PackageInfo.fromPlatform();

  /// Default store link for the current platform.
  static String get defaultStoreUrl =>
      Platform.isIOS ? iosStoreUrl : androidStoreUrl;

  /// One-shot check used at startup. Tries the server first, then the
  /// on-device memory of the last known requirement.
  Future<UpdateRequirement> check({
    Duration timeout = const Duration(seconds: 5),
  }) async {
    try {
      final snap = await _doc
          .get(const GetOptions(source: Source.serverAndCache))
          .timeout(timeout);
      return await _evaluateAndRemember(snap.data());
    } catch (e) {
      DebugHelper.logWarning('Update check failed, using cached rule: $e');
      return _evaluate(_readCachedConfig());
    }
  }

  /// Live updates of the requirement (emits whenever the document changes).
  Stream<UpdateRequirement> watch() {
    return _doc
        .snapshots()
        .asyncMap((snap) => _evaluateAndRemember(snap.data()))
        .handleError((Object e) {
      DebugHelper.logWarning('Update watch error: $e');
    });
  }

  // ── Internals ─────────────────────────────────────────────

  Future<UpdateRequirement> _evaluateAndRemember(
      Map<String, dynamic>? data) async {
    _writeCachedConfig(data);
    return _evaluate(data);
  }

  Future<UpdateRequirement> _evaluate(Map<String, dynamic>? data) async {
    if (data == null) return UpdateRequirement.none;
    if (data['forceUpdate'] != true) return UpdateRequirement.none;

    final isIOS = Platform.isIOS;
    final minVersion =
        (isIOS ? data['minimumIOSVersion'] : data['minimumAndroidVersion'])
            ?.toString()
            .trim();
    final minBuild =
        _toInt(isIOS ? data['minimumIOSBuild'] : data['minimumAndroidBuild']);

    if ((minVersion == null || minVersion.isEmpty) && minBuild == null) {
      return UpdateRequirement.none;
    }

    final info = await _info();
    final currentBuild = int.tryParse(info.buildNumber) ?? 0;

    bool outdated = false;
    if (minVersion != null && minVersion.isNotEmpty) {
      final cmp = compareVersions(info.version, minVersion);
      if (cmp < 0) {
        outdated = true;
      } else if (cmp == 0 && minBuild != null && currentBuild < minBuild) {
        outdated = true;
      }
    } else if (minBuild != null && currentBuild < minBuild) {
      outdated = true;
    }

    if (!outdated) return UpdateRequirement.none;

    final messages = <String, String>{};
    final rawMessages = data['updateMessage'];
    if (rawMessages is Map) {
      rawMessages.forEach((k, v) {
        if (v != null && v.toString().trim().isNotEmpty) {
          messages[k.toString()] = v.toString();
        }
      });
    }

    String storeUrl = '';
    final urls = data['storeUrls'];
    if (urls is Map) {
      storeUrl = (isIOS ? urls['ios'] : urls['android'])?.toString() ?? '';
    }
    if (storeUrl.trim().isEmpty) storeUrl = defaultStoreUrl;

    DebugHelper.logInfo(
        'Force update required: current ${info.version}+${info.buildNumber}, '
        'minimum $minVersion${minBuild != null ? '+$minBuild' : ''}');

    return UpdateRequirement(
      required: true,
      messages: messages,
      storeUrl: storeUrl,
    );
  }

  /// Compares dotted versions ("2.1.5" vs "2.1"). Ignores any "+build" or
  /// "-suffix". Returns <0 if [a] < [b], 0 if equal, >0 if [a] > [b].
  static int compareVersions(String a, String b) {
    List<int> parse(String v) => v
        .split(RegExp(r'[+\-]'))
        .first
        .split('.')
        .map((p) => int.tryParse(p.trim()) ?? 0)
        .toList();
    final pa = parse(a);
    final pb = parse(b);
    final len = pa.length > pb.length ? pa.length : pb.length;
    for (var i = 0; i < len; i++) {
      final x = i < pa.length ? pa[i] : 0;
      final y = i < pb.length ? pb[i] : 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  static int? _toInt(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toInt();
    return int.tryParse(v.toString());
  }

  void _writeCachedConfig(Map<String, dynamic>? data) {
    try {
      if (data == null) {
        CacheHelper.removeData(key: _cacheKey);
        return;
      }
      // Only keep JSON-safe fields we use.
      final keep = <String, dynamic>{
        for (final k in const [
          'forceUpdate',
          'minimumAndroidVersion',
          'minimumIOSVersion',
          'minimumAndroidBuild',
          'minimumIOSBuild',
          'updateMessage',
          'storeUrls',
        ])
          if (data[k] != null) k: data[k],
      };
      CacheHelper.saveData(key: _cacheKey, value: jsonEncode(keep));
    } catch (_) {}
  }

  Map<String, dynamic>? _readCachedConfig() {
    try {
      final raw = CacheHelper.getData(key: _cacheKey);
      if (raw is String && raw.isNotEmpty) {
        return Map<String, dynamic>.from(jsonDecode(raw) as Map);
      }
    } catch (_) {}
    return null;
  }
}
