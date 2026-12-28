// ─────────────────────────────────────────
// Service: DeepLinkHandler
// Description: Handles incoming deep links and routes to the correct screen.
// Contains: processLink, pendingLink, navigatorKey
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/dishes/dish_details_screen.dart';
import 'package:odlua/layout/taste/seller/taste_dashboard_screen.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/layout/client_orders/client_orders_screen.dart';
import 'package:odlua/layout/notifications/notifications_screen.dart';
import 'package:odlua/layout/seller/business_onboarding/business_review_status_screen.dart';
import 'package:odlua/layout/seller/seller_page/seller_page.dart';
import 'package:odlua/layout/taste/seller/my_qr_screen.dart';
import 'package:odlua/layout/follow/follow_list_screen.dart';
import 'package:odlua/layout/taste/taste_order_status_screen.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/services/chat_controller.dart';

class DeepLinkHandler {
  static final DeepLinkHandler _instance = DeepLinkHandler._internal();
  factory DeepLinkHandler() => _instance;
  DeepLinkHandler._internal();

  static DeepLinkHandler get instance => _instance;

  GlobalKey<NavigatorState>? _navigatorKey;

  // Store pending deep link for when app is still loading
  Map<String, dynamic>? _pendingDeepLink;

  void setNavigatorKey(GlobalKey<NavigatorState> key) {
    _navigatorKey = key;

    // Process any pending deep link once navigator is set
    if (_pendingDeepLink != null) {
      DebugHelper.logInfo(
          '🔗 Processing pending deep link after navigator set');
      handleDeepLink(_pendingDeepLink!);
      _pendingDeepLink = null;
    }
  }

  /// Handle deep link navigation. Returns true if handled successfully.
  Future<bool> handleDeepLink(Map<String, dynamic> data) async {
    try {
      final type = data['type']?.toString();
      DebugHelper.logInfo('🔗 Handling deep link of type: $type');
      DebugHelper.logInfo('🔗 Deep link data: $data');

      // Wait for navigator to be ready with retry mechanism
      // This is critical for app opened from terminated state
      bool navigatorReady = await _waitForNavigator();

      if (!navigatorReady) {
        // Store for later processing if navigator not ready
        DebugHelper.logWarning(
            '⚠️ Navigator not ready, storing pending deep link');
        _pendingDeepLink = data;
        return false;
      }

      final navigator = _navigatorKey!.currentState!;

      switch (type) {
        case 'chat_message':
          return _navigateToChat(navigator, data);
        case 'new_order':
        case 'order_created':
        case 'order_update':
        case 'order_confirmed':
        case 'order_preparing':
        case 'order_ready':
        case 'order_completed':
        case 'order_cancelled':
          return _navigateToOrders(navigator, data);
        case 'business_application':
          navigator.push(MaterialPageRoute(
              builder: (_) => const BusinessReviewStatusScreen()));
          return true;
        case 'dish_detail':
          return _navigateToDish(navigator, data);
        case 'seller_story':
          final sellerId = (data['sellerId'] ?? '').toString();
          if (sellerId.isEmpty) return _navigateToNotifications(navigator, data);
          navigator.push(MaterialPageRoute(builder: (_) => SellerPage(sellerId: sellerId)));
          return true;
        case 'new_follower':
          navigator.push(MaterialPageRoute(
              builder: (_) =>
                  const FollowListScreen(mode: FollowListMode.followers)));
          return true;
        case 'new_review':
        case 'review_thanks':
        case 'new_dish':
        case 'end_of_day_box':
          final sellerId = (data['sellerId'] ?? data['chefId'] ?? '').toString();
          if (sellerId.isEmpty) return _navigateToNotifications(navigator, data);
          navigator.push(MaterialPageRoute(builder: (_) => SellerPage(sellerId: sellerId)));
          return true;
        case 'qr_ready':
          navigator.push(MaterialPageRoute(builder: (_) => const MyQrScreen()));
          return true;
        case 'custom_dish_request':
          return _navigateToOrders(navigator, {...data, 'screen': 'chef_order_management'});
        case 'admin_application':
        case 'admin_report':
          return _navigateToNotifications(navigator, data);
        case 'general':
        case 'promo':
        case 'marketing':
        case 'notification':
          // For general notifications, navigate to notifications screen
          return _navigateToNotifications(navigator, data);
        default:
          // For unknown types, navigate to notifications as fallback
          DebugHelper.logWarning(
              '⚠️ Unknown deep link type: $type, navigating to notifications');
          return _navigateToNotifications(navigator, data);
      }
    } catch (e) {
      DebugHelper.logError('❌ Error handling deep link: $e');
      return false;
    }
  }

  /// Wait for navigator to be ready with retry mechanism
  Future<bool> _waitForNavigator() async {
    const maxRetries = 30; // Increased from 10 - app may take longer to load
    const retryDelay = Duration(milliseconds: 200);

    for (int i = 0; i < maxRetries; i++) {
      if (_navigatorKey != null && _navigatorKey!.currentState != null) {
        DebugHelper.logInfo('✅ Navigator ready after ${i + 1} attempts');
        return true;
      }
      if (i % 5 == 0) {
        // Log every 5 attempts to reduce noise
        DebugHelper.logInfo(
            '⏳ Waiting for navigator (attempt ${i + 1}/$maxRetries)');
      }
      await Future.delayed(retryDelay);
    }

    DebugHelper.logWarning(
        '⚠️ Navigator still not ready after $maxRetries attempts');
    return false;
  }

  bool _navigateToChat(NavigatorState navigator, Map<String, dynamic> data) {
    final chatId = data['chatId']?.toString();
    final recipientId =
        data['senderId']?.toString() ?? data['recipientId']?.toString();
    final recipientName = data['senderName']?.toString() ?? 'Chat';
    final recipientImage = data['senderImage']?.toString();

    if (chatId == null && recipientId == null) {
      DebugHelper.logWarning(
          '⚠️ Cannot navigate to chat: missing chatId and recipientId');
      return false;
    }

    // Check if user is already in this chat - skip navigation to prevent duplicates
    if (chatId != null && ChatConversationController.isInChat(chatId)) {
      DebugHelper.logInfo(
          'ℹ️ User already in chat $chatId, skipping navigation');
      return true;
    }

    // Use the new chat conversation screen
    navigator.push(
      MaterialPageRoute(
        builder: (_) => ChatConversationScreen(
          chatId: chatId ?? '',
          recipientId: recipientId ?? '',
          recipientName: recipientName,
          recipientImage: recipientImage,
        ),
      ),
    );
    DebugHelper.logSuccess('✅ Navigated to chat: $chatId');
    return true;
  }

  bool _navigateToOrders(NavigatorState navigator, Map<String, dynamic> data) {
    // Check if user is a chef (order notifications for chefs go to chef dashboard)
    // For now, navigate to client orders - could be enhanced to check user role
    final screen = data['screen']?.toString();

    if (screen == 'chef_order_management') {
      // Sellers: go to their own dashboard tab (Taste or Discover).
      try {
        final cubit = OdluaCubit.get(navigator.context);
        navigator.popUntil((r) => r.isFirst);
        cubit.changeBottomNavBar(3);
        return true;
      } catch (_) {}
      navigator.push(
        MaterialPageRoute(
          builder: (_) => const TasteDashboardScreen(),
        ),
      );
      DebugHelper.logSuccess('✅ Navigated to chef dashboard');
    } else if ((data['orderId'] ?? '').toString().isNotEmpty &&
        data['orderKind']?.toString() != 'share') {
      // Customers: open the live tracking screen of this order.
      navigator.push(
        MaterialPageRoute(
          builder: (_) => TasteOrderStatusScreen(orderId: data['orderId'].toString()),
        ),
      );
    } else {
      navigator.push(
        MaterialPageRoute(
          builder: (_) => const ClientOrdersScreen(),
        ),
      );
      DebugHelper.logSuccess('✅ Navigated to client orders');
    }
    return true;
  }

  Future<bool> _navigateToDish(NavigatorState navigator, Map<String, dynamic> data) async {
    final dishId = (data['dishId'] ?? '').toString().trim();
    if (dishId.isEmpty) return false;
    try {
      final doc = await FirebaseFirestore.instance.collection('dishes').doc(dishId).get();
      if (!doc.exists || doc.data() == null) return false;
      final d = doc.data()!;
      final chefId = (d['chefID'] ?? d['chefId'] ?? '').toString().trim();
      final cat = (d['category'] ?? '').toString().toLowerCase();
      final avail = (d['availabilityType'] ?? '').toString().toLowerCase();
      final isShare = d['isSharing'] == true ||
          cat == 'share' ||
          avail == 'donate' ||
          avail == 'exchange';

      // Share dishes open directly in DishDetailsScreen.
      if (isShare || chefId.isEmpty) {
        final dish = Dish.fromFirestore(doc);
        navigator.push(MaterialPageRoute(builder: (_) => DishDetailsScreen(dish: dish)));
        return true;
      }

      // Taste / Discover menu items open on the seller page with that dish sheet raised.
      final userDoc = await FirebaseFirestore.instance.collection('users').doc(chefId).get();
      final approved = userDoc.data()?['businessApproved'] == true;
      if (approved) {
        navigator.push(
          MaterialPageRoute(builder: (_) => SellerPage(sellerId: chefId, initialDishId: dishId)),
        );
      } else {
        final dish = Dish.fromFirestore(doc);
        navigator.push(MaterialPageRoute(builder: (_) => DishDetailsScreen(dish: dish)));
      }
      return true;
    } catch (e) {
      DebugHelper.logError('❌ Error navigating to dish $dishId: $e');
      return false;
    }
  }

  bool _navigateToNotifications(
      NavigatorState navigator, Map<String, dynamic> data) {
    navigator.push(
      MaterialPageRoute(
        builder: (_) => const NotificationsScreen(),
      ),
    );
    DebugHelper.logSuccess('✅ Navigated to notifications');
    return true;
  }
}
