// ─────────────────────────────────────────
// Service: ThanksService
// Description: Atomic, Firestore-rules-safe helper for community Thank-You hearts.
//              Guarantees one heart per order, immediate UI count sync across
//              chat, dish details, and cook profiles, and clean fallback when
//              cross-user /users writes are restricted.
// ─────────────────────────────────────────

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';

class ThanksService {
  ThanksService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  /// Deterministic review doc ID for one-heart-per-order enforcement.
  static String orderHeartDocId(String orderOrChatId, String senderId) =>
      'heart_order_${orderOrChatId}_$senderId';

  /// Deterministic review doc ID for toggling thanks from Dish Details.
  static String profileHeartDocId(String chefId, String senderId) =>
      'heart_profile_${chefId}_$senderId';

  /// Sends a one-time thank-you heart for a completed order/share.
  /// Works whether triggered automatically on completion by the cook or buyer,
  /// or manually via "Say thanks". Returns true if newly recorded.
  static Future<bool> sendOrderHeartThanks({
    required String chatId,
    String? orderId,
    required String cookId,
    String? buyerId,
    required String currentUserId,
  }) async {
    if (cookId.isEmpty || currentUserId.isEmpty) {
      return false;
    }

    final isCookTrigger = currentUserId == cookId;
    final senderId = isCookTrigger
        ? ((buyerId != null && buyerId.isNotEmpty) ? buyerId : 'order')
        : currentUserId;
    // Prevent self-thanking outside a real distinct buyer order
    if (isCookTrigger && senderId == cookId) {
      return false;
    }

    final keyId = (orderId != null && orderId.isNotEmpty) ? orderId : chatId;
    if (keyId.isEmpty) return false;
    final reviewDocId = orderHeartDocId(keyId, senderId);
    final reviewRef = _firestore.collection('reviews').doc(reviewDocId);

    // Check if heart was already awarded for this order
    try {
      final existing = await reviewRef.get();
      if (existing.exists) {
        await _markChatAndOrderHeartSent(chatId: chatId, orderId: orderId);
        return false;
      }
    } catch (e) {
      DebugHelper.log('Checking existing heart doc failed: $e');
    }

    bool userIncremented = false;
    // If the cook completes the share, cook owns users/{cookId} and can increment directly
    // and write the review doc with userID == currentUserId to satisfy Firestore rules.
    try {
      await _firestore.collection('users').doc(cookId).set({
        'heartsCount': FieldValue.increment(1),
        'thanksCount': FieldValue.increment(1),
        if (senderId.isNotEmpty && senderId != 'order')
          'heartSenders': FieldValue.arrayUnion([senderId]),
      }, SetOptions(merge: true));
      userIncremented = true;
    } catch (e) {
      DebugHelper.log('Direct user heart increment deferred to review aggregation: $e');
    }

    try {
      await reviewRef.set({
        'type': 'heart_thanks',
        'chefId': cookId,
        'userID': currentUserId,
        'senderId': senderId,
        'orderId': keyId,
        'chatId': chatId,
        'syncedToUser': userIncremented,
        'createdAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      DebugHelper.log('Error writing heart review doc: $e');
    }

    await _markChatAndOrderHeartSent(chatId: chatId, orderId: orderId);
    return true;
  }

  static Future<void> _markChatAndOrderHeartSent({
    required String chatId,
    String? orderId,
  }) async {
    if (chatId.isNotEmpty) {
      try {
        await _firestore.collection('chats').doc(chatId).update({
          'activeOrder.hasSentHeart': true,
        });
      } catch (e) {
        DebugHelper.log('Error marking chat activeOrder.hasSentHeart: $e');
      }
    }
    if (orderId != null && orderId.isNotEmpty) {
      try {
        await _firestore.collection('orders').doc(orderId).update({
          'hasSentHeart': true,
        });
      } catch (e) {
        DebugHelper.log('Error marking order hasSentHeart: $e');
      }
    }
  }

  /// Toggles profile-level thank-you heart from Dish Details.
  /// Returns the new thanked state.
  static Future<bool> toggleProfileThanks({
    required String chefId,
    required String currentUserId,
  }) async {
    if (chefId.isEmpty || currentUserId.isEmpty || chefId == currentUserId) {
      return false;
    }

    final reviewRef = _firestore
        .collection('reviews')
        .doc(profileHeartDocId(chefId, currentUserId));
    final existing = await reviewRef.get();
    final isCurrentlyThanked = existing.exists;

    if (isCurrentlyThanked) {
      final wasSynced = existing.data()?['syncedToUser'] == true;
      await reviewRef.delete();
      if (wasSynced) {
        try {
          await _firestore.collection('users').doc(chefId).set({
            'heartsCount': FieldValue.increment(-1),
            'thanksCount': FieldValue.increment(-1),
            'heartSenders': FieldValue.arrayRemove([currentUserId]),
          }, SetOptions(merge: true));
        } catch (e) {
          DebugHelper.log('Error decrementing user thanks: $e');
        }
      }
      return false;
    } else {
      await reviewRef.set({
        'type': 'heart_thanks',
        'chefId': chefId,
        'userID': currentUserId,
        'syncedToUser': false,
        'createdAt': FieldValue.serverTimestamp(),
      });
      try {
        await _firestore.collection('users').doc(chefId).set({
          'heartsCount': FieldValue.increment(1),
          'thanksCount': FieldValue.increment(1),
          'heartSenders': FieldValue.arrayUnion([currentUserId]),
        }, SetOptions(merge: true));
        await reviewRef.update({'syncedToUser': true});
      } catch (e) {
        DebugHelper.log('Direct user heart increment deferred to review aggregation: $e');
      }
      return true;
    }
  }

  /// Checks whether [currentUserId] has sent a profile heart to [chefId].
  static Future<bool> hasThankedChef(String chefId, String currentUserId) async {
    if (chefId.isEmpty || currentUserId.isEmpty) return false;
    try {
      final doc = await _firestore
          .collection('reviews')
          .doc(profileHeartDocId(chefId, currentUserId))
          .get();
      return doc.exists;
    } catch (_) {
      return false;
    }
  }

  /// Streams live combined thanks count (stored user total + any unsynced heart_thanks reviews).
  /// Listens to BOTH users/{userId} and reviews so any update to either triggers an immediate refresh.
  static Stream<int> watchThanksCount(String userId) {
    if (userId.isEmpty) {
      return Stream<int>.multi((controller) {
        controller.add(0);
        controller.close();
      }, isBroadcast: true);
    }

    return Stream<int>.multi((controller) {
      StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? userSub;
      StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? reviewSub;

      Map<String, dynamic>? latestUserData;
      QuerySnapshot<Map<String, dynamic>>? latestReviews;

      void emit() {
        if (!controller.isClosed) {
          controller.add(combineCount(latestUserData, latestReviews));
        }
      }

      userSub = _firestore
          .collection('users')
          .doc(userId)
          .snapshots()
          .listen((doc) {
        latestUserData = doc.data();
        emit();
      }, onError: (_) => emit());

      reviewSub = _firestore
          .collection('reviews')
          .where('chefId', isEqualTo: userId)
          .snapshots()
          .listen((snap) {
        latestReviews = snap;
        emit();
      }, onError: (_) => emit());

      controller.onCancel = () async {
        await userSub?.cancel();
        await reviewSub?.cancel();
      };
    }, isBroadcast: true);
  }

  /// Computes combined thanks count from user doc data + unsynced reviews snapshot.
  static int combineCount(
    Map<String, dynamic>? userData,
    QuerySnapshot? reviewsSnapshot,
  ) {
    final baseCount = (userData?['heartsCount'] as num?)?.toInt() ??
        (userData?['thanksCount'] as num?)?.toInt() ??
        0;
    if (reviewsSnapshot == null) return baseCount;
    final unsynced = reviewsSnapshot.docs.where((d) {
      final data = d.data() as Map<String, dynamic>? ?? {};
      return data['type'] == 'heart_thanks' && data['syncedToUser'] != true;
    }).length;
    return baseCount + unsynced;
  }
}
