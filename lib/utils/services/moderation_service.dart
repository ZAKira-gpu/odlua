// ─────────────────────────────────────────
// Service: ModerationService
// Description: User reporting, blocking, and abuse detection.
//              Reports are handled fully in-app and stored in Firestore
//              (`reports` collection) for the Odlua team to review.
// Contains: reportUser, reportDish, reportMessage, blockUser, isBlocked
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';

class ModerationService {
  ModerationService._();
  static final ModerationService instance = ModerationService._();

  static const String supportEmail = 'support@odlua.com';

  /// Max number of recent chat messages attached to a chat report as evidence.
  static const int _evidenceMessageLimit = 20;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  /// Returns the set of user IDs the current user has blocked.
  Future<Set<String>> getBlockedUserIds() async {
    final uid = _uid;
    if (uid == null) return {};
    try {
      final doc = await _firestore.collection('users').doc(uid).get();
      final ids = List<String>.from(doc.data()?['blockedUserIds'] ?? []);
      return ids.toSet();
    } catch (_) {
      return {};
    }
  }

  /// Returns a stream of blocked user IDs so the feed reacts in real-time.
  Stream<Set<String>> blockedUserIdsStream() {
    final uid = _uid;
    if (uid == null) return Stream.value({});
    return _firestore.collection('users').doc(uid).snapshots().map((doc) {
      final ids = List<String>.from(doc.data()?['blockedUserIds'] ?? []);
      return ids.toSet();
    });
  }

  /// Block [targetUserId]. Adds to the current user's blockedUserIds list.
  Future<void> blockUser(
    String targetUserId, {
    String? targetUserName,
  }) async {
    final uid = _uid;
    if (uid == null || targetUserId.isEmpty || targetUserId == uid) return;
    await _firestore.collection('users').doc(uid).set({
      'blockedUserIds': FieldValue.arrayUnion([targetUserId]),
    }, SetOptions(merge: true));
  }

  /// Unblock [targetUserId].
  Future<void> unblockUser(String targetUserId) async {
    final uid = _uid;
    if (uid == null || targetUserId.isEmpty) return;
    await _firestore.collection('users').doc(uid).set({
      'blockedUserIds': FieldValue.arrayRemove([targetUserId]),
    }, SetOptions(merge: true));
  }

  /// Whether the current user has blocked [targetUserId].
  Future<bool> isBlocked(String targetUserId) async {
    final ids = await getBlockedUserIds();
    return ids.contains(targetUserId);
  }

  // ────────────────────────────────────────────
  // Reporting (in-app → Firestore `reports`)
  // ────────────────────────────────────────────

  /// Report a dish.
  Future<bool> reportDish({
    required String dishId,
    required String chefId,
    required String reason,
    String? reasonCode,
    String? details,
    String? dishName,
    String? chefName,
  }) =>
      _submitReport(
        reportedUserId: chefId,
        reportedUserName: chefName,
        contentType: 'dish',
        contentId: dishId,
        contentTitle: dishName,
        reason: reason,
        reasonCode: reasonCode,
        details: details,
        source: 'dish_details',
      );

  /// Report a user (from chat or a profile).
  Future<bool> reportUser({
    required String userId,
    required String reason,
    String? reasonCode,
    String? details,
    String? userName,
    String? chatId,
    bool alsoBlocked = false,
    String source = 'chat',
  }) =>
      _submitReport(
        reportedUserId: userId,
        reportedUserName: userName,
        contentType: 'user',
        contentId: userId,
        chatId: chatId,
        reason: reason,
        reasonCode: reasonCode,
        details: details,
        alsoBlocked: alsoBlocked,
        source: source,
      );

  /// Report a single chat message.
  Future<bool> reportMessage({
    required String chatId,
    required String messageId,
    required String senderId,
    required String reason,
    String? reasonCode,
    String? details,
    String? senderName,
  }) =>
      _submitReport(
        reportedUserId: senderId,
        reportedUserName: senderName,
        contentType: 'chat_message',
        contentId: messageId,
        chatId: chatId,
        messageId: messageId,
        reason: reason,
        reasonCode: reasonCode,
        details: details,
        source: 'chat',
      );

  Future<Map<String, String>> _resolveUser(String userId) async {
    if (userId.trim().isEmpty) return {};
    try {
      final doc = await _firestore.collection('users').doc(userId).get();
      final data = doc.data();
      if (data == null) return {};
      return {
        'name': (data['chefName'] ??
                data['name'] ??
                data['displayName'] ??
                data['firstName'] ??
                '')
            .toString()
            .trim(),
        'email': (data['email'] ?? '').toString().trim(),
      };
    } catch (_) {
      return {};
    }
  }

  /// Collects the latest messages of [chatId] as evidence for support.
  Future<List<Map<String, dynamic>>> _collectChatEvidence(String chatId) async {
    try {
      final snap = await _firestore
          .collection('chats')
          .doc(chatId)
          .collection('messages')
          .orderBy('createdAt', descending: true)
          .limit(_evidenceMessageLimit)
          .get();
      return snap.docs.reversed.map((d) {
        final m = d.data();
        final created = m['createdAt'];
        return <String, dynamic>{
          'messageId': d.id,
          'senderId': (m['senderId'] ?? '').toString(),
          'type': (m['type'] ?? 'text').toString(),
          'text': (m['text'] ?? m['content'] ?? '').toString(),
          if (m['imageUrl'] != null) 'imageUrl': m['imageUrl'].toString(),
          if (created is Timestamp) 'createdAt': created,
        };
      }).toList();
    } catch (e) {
      DebugHelper.logError('Could not collect chat evidence: $e');
      return [];
    }
  }

  Future<bool> _submitReport({
    required String reportedUserId,
    required String contentType,
    required String contentId,
    required String reason,
    required String source,
    String? reasonCode,
    String? details,
    String? reportedUserName,
    String? contentTitle,
    String? chatId,
    String? messageId,
    bool alsoBlocked = false,
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    final uid = user?.uid;
    if (uid == null) return false;

    try {
      final reported = await _resolveUser(reportedUserId);
      final reportedName = (reportedUserName?.trim().isNotEmpty == true)
          ? reportedUserName!.trim()
          : (reported['name'] ?? '');

      final evidence = (chatId != null && chatId.isNotEmpty)
          ? await _collectChatEvidence(chatId)
          : const <Map<String, dynamic>>[];

      final cleanDetails = details?.trim() ?? '';

      await _firestore.collection('reports').add({
        'reporterId': uid,
        'reporterEmail': user?.email ?? '',
        'reporterName': user?.displayName ?? '',
        'reportedUserId': reportedUserId,
        if (reportedName.isNotEmpty) 'reportedUserName': reportedName,
        if ((reported['email'] ?? '').isNotEmpty)
          'reportedUserEmail': reported['email'],
        'contentType': contentType,
        'contentId': contentId,
        if (contentTitle != null && contentTitle.isNotEmpty)
          'contentTitle': contentTitle,
        if (chatId != null && chatId.isNotEmpty) 'chatId': chatId,
        if (messageId != null && messageId.isNotEmpty) 'messageId': messageId,
        'reason': reason,
        if (reasonCode != null && reasonCode.isNotEmpty)
          'reasonCode': reasonCode,
        if (cleanDetails.isNotEmpty) 'details': cleanDetails,
        if (evidence.isNotEmpty) 'chatEvidence': evidence,
        'alsoBlocked': alsoBlocked,
        'source': source,
        'platform': defaultTargetPlatform.name,
        'status': 'pending',
        'createdAt': FieldValue.serverTimestamp(),
      });
      return true;
    } catch (e) {
      DebugHelper.logError('Error saving report to Firestore: $e');
      return false;
    }
  }
}
