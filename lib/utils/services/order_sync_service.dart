// ─────────────────────────────────────────
// Service: OrderSyncService
// Description: Shared atomic stock decrement & automatic thank-you heart
//              reconciliation for completed share/exchange orders across
//              Chat, Activity, Dashboard, and Home.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/services/thanks_service.dart';

class OrderSyncService {
  OrderSyncService._();

  static final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  static final Set<String> _inFlightKeys = <String>{};
  static DateTime? _lastBulkSyncAt;

  /// Decrements dish stock once and awards the automatic thank-you heart once
  /// for a completed order/chat share. Safe to call from either cook or buyer,
  /// and safe to call multiple times (idempotent via Firestore flags).
  static Future<bool> syncCompletedOrder({
    String? chatId,
    String? orderId,
    Map<String, dynamic>? orderData,
  }) async {
    final syncKey = (orderId != null && orderId.isNotEmpty)
        ? 'order_$orderId'
        : 'chat_${chatId ?? ''}';
    if (syncKey == 'chat_' || _inFlightKeys.contains(syncKey)) {
      return false;
    }
    _inFlightKeys.add(syncKey);

    try {
      final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
      if (currentUserId.isEmpty) return false;

      Map<String, dynamic>? orderDocData;
      if (orderId != null && orderId.isNotEmpty) {
        try {
          final snap = await _firestore.collection('orders').doc(orderId).get();
          orderDocData = snap.data();
        } catch (e) {
          DebugHelper.log('OrderSyncService: Error reading order $orderId: $e');
        }
      }

      Map<String, dynamic>? chatActiveOrder;
      final resolvedChatId = (chatId != null && chatId.isNotEmpty)
          ? chatId
          : (orderData?['chatId'] ?? orderDocData?['chatId'])?.toString();

      if (resolvedChatId != null && resolvedChatId.isNotEmpty) {
        try {
          final chatSnap =
              await _firestore.collection('chats').doc(resolvedChatId).get();
          final ao = chatSnap.data()?['activeOrder'];
          if (ao is Map) {
            chatActiveOrder = Map<String, dynamic>.from(ao);
          }
        } catch (e) {
          DebugHelper.log(
              'OrderSyncService: Error reading chat $resolvedChatId: $e');
        }
      }

      final merged = <String, dynamic>{
        if (orderDocData != null) ...orderDocData,
        if (chatActiveOrder != null) ...chatActiveOrder,
        if (orderData != null) ...orderData,
      };

      final resolvedOrderId =
          (orderId != null && orderId.isNotEmpty)
              ? orderId
              : (merged['orderId'] ?? merged['id'])?.toString();

      final dishId = (merged['dishId'] ?? merged['dishID'])?.toString() ?? '';
      final portions = ((merged['portions'] ??
                  merged['quantity'] ??
                  1) as num)
              .toInt()
              .clamp(1, 999);

      final cookId = (merged['cookId'] ??
              merged['chefId'] ??
              merged['chefID'] ??
              '')
          .toString();
      final buyerId = (merged['buyerId'] ??
              merged['customerId'] ??
              merged['userID'] ??
              '')
          .toString();

      final isCook = currentUserId.isNotEmpty && currentUserId == cookId;

      final alreadyDecremented = merged['stockDecremented'] == true ||
          orderDocData?['stockDecremented'] == true ||
          chatActiveOrder?['stockDecremented'] == true;

      bool decremented = alreadyDecremented;

      if (!alreadyDecremented && dishId.isNotEmpty) {
        try {
          final dishRef = _firestore.collection('dishes').doc(dishId);
          await _firestore.runTransaction((tx) async {
            final dishSnap = await tx.get(dishRef);
            if (!dishSnap.exists) return;
            final data = dishSnap.data() ?? {};
            final currentStock = (data['availableStock'] as num? ??
                    data['stock'] as num? ??
                    data['quantityAvailable'] as num? ??
                    data['portions'] as num? ??
                    1)
                .toInt();
            final newStock = (currentStock - portions).clamp(0, 99999);
            final updates = <String, dynamic>{
              'availableStock': newStock,
              'stock': newStock,
              'updatedAt': FieldValue.serverTimestamp(),
            };
            if (isCook ||
                data['chefID'] == currentUserId ||
                data['chefId'] == currentUserId) {
              updates['quantityAvailable'] = newStock;
              updates['portions'] = newStock;
            }
            tx.update(dishRef, updates);
          });
          decremented = true;
        } catch (e) {
          DebugHelper.log(
              'OrderSyncService: Dish transaction deferred ($dishId): $e');
        }
      }

      if (decremented && !alreadyDecremented) {
        if (resolvedChatId != null && resolvedChatId.isNotEmpty) {
          try {
            await _firestore.collection('chats').doc(resolvedChatId).update({
              'activeOrder.stockDecremented': true,
            });
          } catch (e) {
            DebugHelper.log('OrderSyncService: Error marking chat synced: $e');
          }
        }
        if (resolvedOrderId != null && resolvedOrderId.isNotEmpty) {
          try {
            await _firestore.collection('orders').doc(resolvedOrderId).update({
              'stockDecremented': true,
            });
          } catch (e) {
            DebugHelper.log('OrderSyncService: Error marking order synced: $e');
          }
        }
        if (cookId.isNotEmpty && isCook) {
          try {
            await _firestore.collection('users').doc(cookId).set({
              'sharesCount': FieldValue.increment(portions),
              'mealsShared': FieldValue.increment(portions),
            }, SetOptions(merge: true));
          } catch (e) {
            DebugHelper.log(
                'OrderSyncService: Error incrementing sharesCount: $e');
          }
        }
      }

      // Automatically record one thank-you heart when a share/order completes
      final isShareOrder = (merged['orderType'] ?? merged['type'])?.toString() == 'share';
      if (cookId.isNotEmpty && isShareOrder && merged['hasSentHeart'] != true) {
        await ThanksService.sendOrderHeartThanks(
          chatId: resolvedChatId ?? '',
          orderId: resolvedOrderId,
          cookId: cookId,
          buyerId: buyerId,
          currentUserId: currentUserId,
        );
      }

      return decremented;
    } finally {
      _inFlightKeys.remove(syncKey);
    }
  }

  /// Background sweep run for the signed-in cook across their completed orders
  /// and chats so any share completed by a buyer in chat immediately updates
  /// dish portions and awards the automatic thank-you heart.
  static Future<void> reconcileCookCompletedShares({bool force = false}) async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null || uid.isEmpty) return;

    final now = DateTime.now();
    if (!force &&
        _lastBulkSyncAt != null &&
        now.difference(_lastBulkSyncAt!).inSeconds < 15) {
      return;
    }
    _lastBulkSyncAt = now;

    try {
      // 1. Reconcile completed orders belonging to this cook
      final ordersByChefId = await _firestore
          .collection('orders')
          .where('chefId', isEqualTo: uid)
          .get();
      final ordersByChefID = await _firestore
          .collection('orders')
          .where('chefID', isEqualTo: uid)
          .get();

      final seenOrderIds = <String>{};
      for (final doc in [...ordersByChefId.docs, ...ordersByChefID.docs]) {
        if (!seenOrderIds.add(doc.id)) continue;
        final data = doc.data();
        final status = (data['status'] ?? '').toString().toLowerCase();
        if (status == 'completed' &&
            (data['stockDecremented'] != true || data['hasSentHeart'] != true)) {
          await syncCompletedOrder(
            chatId: data['chatId']?.toString(),
            orderId: doc.id,
            orderData: data,
          );
        }
      }

      // 2. Reconcile completed activeOrder chats for this cook
      final chatsSnap = await _firestore
          .collection('chats')
          .where('participants', arrayContains: uid)
          .get();

      for (final cDoc in chatsSnap.docs) {
        final ao = cDoc.data()['activeOrder'];
        if (ao is! Map) continue;
        final activeOrder = Map<String, dynamic>.from(ao);
        final cookId = (activeOrder['cookId'] ??
                activeOrder['chefId'] ??
                activeOrder['chefID'] ??
                '')
            .toString();
        final status = (activeOrder['status'] ?? '').toString().toLowerCase();
        if (cookId == uid &&
            status == 'completed' &&
            (activeOrder['stockDecremented'] != true ||
                activeOrder['hasSentHeart'] != true)) {
          await syncCompletedOrder(
            chatId: cDoc.id,
            orderId: activeOrder['orderId']?.toString(),
            orderData: activeOrder,
          );
        }
      }
    } catch (e) {
      DebugHelper.log('OrderSyncService: Bulk cook reconcile error: $e');
    }
  }
}
