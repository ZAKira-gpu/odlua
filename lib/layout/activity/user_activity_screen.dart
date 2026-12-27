// ─────────────────────────────────────────
// Screen: UserActivityScreen ("Activity / نشاطي")
// Description: Activity hub for regular users (Phase 1 Screen 8).
//              Displays thank-you hearts counter, active incoming portion
//              request banner with 1-hr hold countdown, Requests tab,
//              and My Shares tab with "Share again" functionality.
// ─────────────────────────────────────────

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/dishes/add_dishes/add_dishes_screen.dart';
import 'package:odlua/layout/dishes/edit_dish/edit_dish.dart';
import 'package:odlua/layout/taste/taste_order_status_screen.dart';
import 'package:odlua/utils/components/odlua_empty_state.dart';
import 'package:odlua/utils/constants/image_strings.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/services/order_sync_service.dart';
import 'package:odlua/utils/services/thanks_service.dart';

class UserActivityScreen extends StatefulWidget {
  const UserActivityScreen({super.key});

  @override
  State<UserActivityScreen> createState() => _UserActivityScreenState();
}

class _UserActivityScreenState extends State<UserActivityScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;
  Timer? _countdownTimer;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    OrderSyncService.reconcileCookCompletedShares();
    // Periodic ticker to refresh the 1-hr hold countdown display smoothly
    _countdownTimer = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _tabController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, authSnapshot) {
        final user = authSnapshot.data ?? FirebaseAuth.instance.currentUser;

        if (user == null) {
          return Scaffold(
            backgroundColor: const Color(0xFFFBF8F2),
            appBar: AppBar(
              title: Text(
                'activity'.tr(),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                  color: Color(0xFF173B2F),
                  letterSpacing: -0.3,
                ),
              ),
              backgroundColor: Colors.white,
              elevation: 0,
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Iconsax.user, size: 56, color: Colors.grey),
                    const SizedBox(height: 16),
                    Text(
                      'please_login'.tr(),
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF173B2F),
                      ),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const LoginScreen()),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF173B2F),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: Text('login'.tr()),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        return Scaffold(
          backgroundColor: const Color(0xFFFBF8F2),
          appBar: AppBar(
            title: const Text(
              'My activity',
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 20,
                color: Color(0xFF173B2F),
                letterSpacing: -0.3,
              ),
            ),
            centerTitle: false,
            backgroundColor: const Color(0xFFFBF8F2),
            elevation: 0,
            surfaceTintColor: Colors.transparent,
            actions: [
              if (!OdluaCubit.get(context).isSeller)
              StreamBuilder<int>(
                stream: ThanksService.watchThanksCount(user.uid),
                builder: (context, thanksSnap) {
                  final hearts = thanksSnap.data ?? 0;
                  return Container(
                    margin: const EdgeInsets.only(right: 16),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFBEFD6),
                      borderRadius: BorderRadius.circular(99),
                      border: Border.all(color: const Color(0xFFF6D99E)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('♥', style: TextStyle(color: Color(0xFFD9845B), fontSize: 13)),
                        const SizedBox(width: 4),
                        Text(
                          'thanks_count'.tr(args: [hearts.toString()]),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF173B2F),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ],
          ),
          body: Column(
            children: [
              // Pinned top section: Hearts counter + Incoming request alert
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  children: [
                    // 1. Thank-you Hearts Banner (Share cooks only)
                    if (!OdluaCubit.get(context).isSeller) ...[
                      _buildHeartsBanner(user),
                      const SizedBox(height: 10),
                    ],

                    // 2. Active Incoming Request Alert (1-Hour Hold Countdown)
                    _buildIncomingRequestAlert(user),
                  ],
                ),
              ),

              // TabBar Navigation
              Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 10),
                height: 44,
                decoration: BoxDecoration(
                  color: const Color(0xFFEDE8D8),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TabBar(
                  controller: _tabController,
                  indicator: BoxDecoration(
                    color: const Color(0xFF173B2F),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicatorPadding: const EdgeInsets.all(3),
                  labelColor: Colors.white,
                  unselectedLabelColor: const Color(0xFF56685F),
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w500,
                    fontSize: 13.5,
                  ),
                  dividerColor: Colors.transparent,
                  tabs: [
                    Tab(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Iconsax.bag_2, size: 16),
                            const SizedBox(width: 6),
                            Text('requests'.tr(), maxLines: 1),
                          ],
                        ),
                      ),
                    ),
                    Tab(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Iconsax.heart, size: 16),
                            const SizedBox(width: 6),
                            Text('my_shares'.tr(), maxLines: 1),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Tab Views: Requests & My Shares with separate smooth scrolling
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildRequestsTab(user),
                    _buildMySharesTab(user),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────
  // 1. HEARTS COUNTER BANNER
  // ─────────────────────────────────────────
  Widget _buildHeartsBanner(User user) {
    return StreamBuilder<int>(
      stream: ThanksService.watchThanksCount(user.uid),
      builder: (context, snapshot) {
        final heartsCount = snapshot.data ?? 0;

        return Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [Color(0xFFFBEFD6), Color(0xFFF6D99E)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFF4B14C).withValues(alpha: 0.3)),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFFF4B14C).withValues(alpha: 0.12),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Text('❤️', style: TextStyle(fontSize: 22)),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$heartsCount ${'hearts_received_title'.tr()}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF5C3800),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'hearts_received_desc'.tr(),
                      style: const TextStyle(
                        fontSize: 12,
                        color: Color(0xFF7A5210),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────
  // 2. INCOMING REQUEST ALERT BANNER (1-Hour Hold)
  // Queries orders by chefId alone (NO composite index needed)
  // and client-side filters for pending status.
  // Also checks chats for activeOrder.cookId.
  // ─────────────────────────────────────────
  Widget _buildIncomingRequestAlert(User user) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('chefId', isEqualTo: user.uid)
          .snapshots(),
      builder: (context, orderSnapshot) {
        // Filter pending orders client-side (safe from missing composite indexes)
        final pendingOrderDocs = orderSnapshot.data?.docs.where((d) {
          final m = d.data() as Map<String, dynamic>;
          final status = (m['status'] ?? 'pending').toString().toLowerCase();
          return status == 'pending';
        }).toList() ?? [];

        if (pendingOrderDocs.isNotEmpty) {
          final doc = pendingOrderDocs.first;
          final data = doc.data() as Map<String, dynamic>;
          return _buildPendingAlertCard(
            orderId: doc.id,
            data: data,
            onAccept: () => _handleAccept(doc.id, data),
            onDecline: () => _handleDecline(doc.id, data),
          );
        }

        // Secondary fallback: check chats for activeOrder where cookId == user.uid
        return StreamBuilder<QuerySnapshot>(
          stream: FirebaseFirestore.instance
              .collection('chats')
              .where('participants', arrayContains: user.uid)
              .snapshots(),
          builder: (context, chatSnapshot) {
            final chatDocs = chatSnapshot.data?.docs ?? [];
            for (final cDoc in chatDocs) {
              final cData = cDoc.data() as Map<String, dynamic>;
              final activeOrder = cData['activeOrder'] as Map<String, dynamic>?;
              if (activeOrder != null) {
                final cookId = activeOrder['cookId'] ?? '';
                final status = (activeOrder['status'] ?? 'pending').toString().toLowerCase();
                if (cookId == user.uid && status == 'pending') {
                  return _buildPendingAlertCard(
                    orderId: cDoc.id,
                    data: activeOrder,
                    onAccept: () => _handleAccept(cDoc.id, activeOrder),
                    onDecline: () => _handleDecline(cDoc.id, activeOrder),
                  );
                }
              }
            }
            return const SizedBox.shrink();
          },
        );
      },
    );
  }

  Widget _buildPendingAlertCard({
    required String orderId,
    required Map<String, dynamic> data,
    required VoidCallback onAccept,
    required VoidCallback onDecline,
  }) {
    final buyerName = data['customerName'] ?? data['buyerName'] ?? 'Someone'.tr();
    final dishName = data['dishName'] ?? data['title'] ?? 'Meal'.tr();
    final portions = data['portions'] ?? data['quantity'] ?? 1;

    DateTime createdAt;
    if (data['createdAt'] is Timestamp) {
      createdAt = (data['createdAt'] as Timestamp).toDate();
    } else {
      createdAt = DateTime.now();
    }

    final expiresAt = createdAt.add(const Duration(hours: 1));
    final diff = expiresAt.difference(DateTime.now());
    final minutesLeft = diff.inMinutes.clamp(0, 60);

    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E7),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFF4B14C), width: 1.5),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFFF4B14C).withValues(alpha: 0.2),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFF4B14C),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'new_incoming_request'.tr(),
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              Row(
                children: [
                  const Icon(Iconsax.clock, size: 14, color: Color(0xFFB45309)),
                  const SizedBox(width: 4),
                  Text(
                    '$minutesLeft ${'min_left'.tr()}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFFB45309),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            '$buyerName ${'requested_portion_of'.tr()} "$dishName" ($portions ${'portions_unit'.tr()})',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              color: Color(0xFF173B2F),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: onDecline,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: Colors.red.shade700,
                    side: BorderSide(color: Colors.red.shade300),
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 10),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('decline'.tr(), maxLines: 1),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: ElevatedButton(
                  onPressed: onAccept,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF173B2F),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 8, vertical: 10),
                    minimumSize: const Size(0, 42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('accept'.tr(), maxLines: 1),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _handleAccept(String docId, Map<String, dynamic> data) async {
    try {
      // 1. Update orders collection if exists
      await FirebaseFirestore.instance.collection('orders').doc(docId).set({
        'status': 'accepted',
        'acceptedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      // 2. Also update chat if exists
      final chatId = data['chatId'] ?? docId;
      await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
        'activeOrder': {
          ...data,
          'status': 'accepted',
        },
      }, SetOptions(merge: true));

      // Do not decrement stock prematurely on accept; stock is decremented atomically
      // when marked 'Picked up' / 'completed' (Item 20).

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('order_status_accepted'.tr()),
            backgroundColor: const Color(0xFF173B2F),
          ),
        );
      }
    } catch (e) {
      DebugHelper.logError('Error accepting portion request: $e');
    }
  }

  Future<void> _handleDecline(String docId, Map<String, dynamic> data) async {
    try {
      await FirebaseFirestore.instance.collection('orders').doc(docId).set({
        'status': 'declined',
        'declinedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

      final chatId = data['chatId'] ?? docId;
      await FirebaseFirestore.instance.collection('chats').doc(chatId).set({
        'activeOrder': {
          ...data,
          'status': 'declined',
        },
      }, SetOptions(merge: true));

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('order_status_cancelled'.tr()),
          ),
        );
      }
    } catch (e) {
      DebugHelper.logError('Error declining portion request: $e');
    }
  }

  // ─────────────────────────────────────────
  // 3. REQUESTS TAB (What I requested from others)
  // Queries orders by customerId (safe single-field query)
  // ─────────────────────────────────────────
  Widget _buildRequestsTab(User user) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('orders')
          .where('customerId', isEqualTo: user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return OdluaEmptyState.noRequestsYet();
        }

        // Sort by createdAt descending client-side (no composite index needed)
        final sortedDocs = List<QueryDocumentSnapshot>.from(docs)
          ..sort((a, b) {
            final aData = a.data() as Map<String, dynamic>;
            final bData = b.data() as Map<String, dynamic>;
            final aTime = (aData['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
            final bTime = (bData['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
            return bTime.compareTo(aTime);
          });

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          physics: const BouncingScrollPhysics(),
          itemCount: sortedDocs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final orderDocId = sortedDocs[index].id;
            final data = sortedDocs[index].data() as Map<String, dynamic>;
            final dishName = data['dishName'] ?? data['title'] ?? 'Shared meal'.tr();
            final cookName = data['chefName'] ?? data['cookName'] ?? 'Neighbour'.tr();
            final status = (data['status'] ?? 'pending').toString();
            final portions = data['portions'] ?? data['quantity'] ?? 1;
            final cookId = (data['chefId'] ?? data['chefID'] ?? data['cookId'] ?? '').toString();
            final hasSentHeart = data['hasSentHeart'] == true;
            final chatId = (data['chatId']?.toString().isNotEmpty == true)
                ? data['chatId'].toString()
                : (user.uid.compareTo(cookId) < 0
                    ? '${user.uid}_$cookId'
                    : '${cookId}_${user.uid}');

            final isTaste = data['orderType'] != 'share' && data['type'] != 'share';
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => isTaste
                      ? TasteOrderStatusScreen(orderId: orderDocId)
                      : ChatConversationScreen(
                          chatId: chatId,
                          recipientId: cookId,
                          recipientName: cookName,
                        ),
                ),
              ),
              child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _mealThumb(
                        url: _extractImageUrl(data),
                        size: 44,
                        bg: const Color(0xFFFBEFD6),
                        fallbackEmoji: '🍲',
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              dishName,
                              style: const TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF173B2F),
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${'from'.tr()} $cookName · $portions ${'portions_unit'.tr()}',
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.grey.shade600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      _buildStatusPill(status),
                    ],
                  ),
                  if ((status == 'completed' && cookId.isNotEmpty) ||
                      cookId.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.end,
                      children: [
                        if (status == 'completed' && cookId.isNotEmpty && !isTaste)
                          GestureDetector(
                            onTap: hasSentHeart
                                ? null
                                : () async {
                                    final sent = await ThanksService
                                        .sendOrderHeartThanks(
                                      chatId: chatId,
                                      orderId: orderDocId,
                                      cookId: cookId,
                                      buyerId: user.uid,
                                      currentUserId: user.uid,
                                    );
                                    if (!context.mounted) return;
                                    if (sent) {
                                      ScaffoldMessenger.of(context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text('thanks_sent_to'.tr(
                                              args: [
                                                cookName
                                                    .toString()
                                                    .split(' ')
                                                    .first
                                              ])),
                                          backgroundColor:
                                              const Color(0xFF173B2F),
                                        ),
                                      );
                                    }
                                  },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: hasSentHeart
                                    ? const Color(0xFFDCFCE7)
                                    : const Color(0xFFFBEFD6),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: hasSentHeart
                                      ? const Color(0xFF6E9A5A)
                                      : const Color(0xFFF4B14C),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.favorite_rounded,
                                    size: 13,
                                    color: hasSentHeart
                                        ? const Color(0xFF3B6D11)
                                        : const Color(0xFFEF4444),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    hasSentHeart
                                        ? 'sent_thanks'.tr()
                                        : 'say_thanks'.tr(),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: hasSentHeart
                                          ? const Color(0xFF3B6D11)
                                          : const Color(0xFF173B2F),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        if (cookId.isNotEmpty)
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatConversationScreen(
                                    chatId: chatId,
                                    recipientId: cookId,
                                    recipientName: cookName,
                                  ),
                                ),
                              );
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 12, vertical: 6),
                              decoration: BoxDecoration(
                                color: const Color(0xFF173B2F)
                                    .withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(Iconsax.message,
                                      size: 13, color: Color(0xFF173B2F)),
                                  const SizedBox(width: 4),
                                  Text(
                                    'chat'.tr(),
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF173B2F),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            );
          },
        );
      },
    );
  }

  Future<void> _reactivateMyShare(
      String dishId, Map<String, dynamic> data) async {
    try {
      final savedPortions =
          (data['portions'] as num? ?? data['stock'] as num? ?? 2).toInt();
      final newStock = savedPortions > 0 ? savedPortions : 2;
      await FirebaseFirestore.instance.collection('dishes').doc(dishId).update({
        'isAvailable': true,
        'isHidden': false,
        'stock': newStock,
        'availableStock': newStock,
        'quantityAvailable': newStock,
        'portions': newStock,
        'reservedCount': 0,
        'createdAt': FieldValue.serverTimestamp(),
        'expirationDate':
            Timestamp.fromDate(DateTime.now().add(const Duration(days: 3))),
        'autoDeactivatedAt': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('listing_active'.tr()),
            backgroundColor: const Color(0xFF173B2F),
          ),
        );
      }
    } catch (e) {
      DebugHelper.logError('Error reactivating share: $e');
    }
  }

  Future<void> _setShareAvailable(String dishId, bool available) async {
    try {
      await FirebaseFirestore.instance.collection('dishes').doc(dishId).update({
        'isAvailable': available,
        'isHidden': !available,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text((available ? 'listing_active' : 'listing_paused').tr()),
            backgroundColor: const Color(0xFF173B2F),
          ),
        );
      }
    } catch (e) {
      DebugHelper.logError('Error updating share availability: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('error_occurred'.tr())),
        );
      }
    }
  }

  Widget _shareAction({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    bool primary = false,
  }) {
    const green = Color(0xFF173B2F);
    return SizedBox(
      height: 44,
      child: Material(
        color: primary ? green : const Color(0xFFF7F2E2),
        borderRadius: BorderRadius.circular(22),
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 16, color: primary ? Colors.white : green),
                  const SizedBox(width: 5),
                  Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: primary ? Colors.white : green,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────
  // 4. MY SHARES TAB (Meals I shared + "Share again" / "Reactivate")
  // Supports both chefID and chefId field variants safely
  // ─────────────────────────────────────────
  Widget _buildMySharesTab(User user) {
    return StreamBuilder<QuerySnapshot>(
      stream: FirebaseFirestore.instance
          .collection('dishes')
          .where('chefID', isEqualTo: user.uid)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
          return const Center(child: CircularProgressIndicator());
        }

        final docs = snapshot.data?.docs ?? [];
        if (docs.isEmpty) {
          return OdluaEmptyState(
            imagePath: NImages.emptyNoRequestsYetPng,
            title: 'no_shares_yet'.tr(),
            description: 'share_meal_with_neighbours_desc'.tr(),
            actionLabel: 'share_a_meal_now'.tr(),
            actionIcon: Iconsax.add_circle,
            onAction: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (_) => const AddDishesScreen(),
                ),
              );
            },
          );
        }

        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          physics: const BouncingScrollPhysics(),
          itemCount: docs.length,
          separatorBuilder: (_, __) => const SizedBox(height: 12),
          itemBuilder: (context, index) {
            final doc = docs[index];
            final data = doc.data() as Map<String, dynamic>;
            final title = data['name'] ?? data['title'] ?? 'Dish'.tr();
            final stock = (data['availableStock'] as num? ?? data['stock'] as num? ?? 0).toInt();
            final createdAtRaw = data['createdAt'];
            final DateTime? createdDt = createdAtRaw is Timestamp
                ? createdAtRaw.toDate()
                : (createdAtRaw is String ? DateTime.tryParse(createdAtRaw) : null);
            final bool isNew = createdDt != null &&
                DateTime.now().difference(createdDt).inHours < 12;
            final bool isOver72Hours = createdDt == null ||
                DateTime.now().difference(createdDt).inHours >= 72;
            // Paused by the cook (still has portions and time left) vs. expired.
            final bool isPaused =
                data['isAvailable'] == false && stock > 0 && !isOver72Hours;
            final bool isExpired = stock <= 0 || isOver72Hours || data['isAvailable'] == false;

            return Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.grey.shade200),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.03),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                Row(
                children: [
                  _mealThumb(
                    url: _extractImageUrl(data),
                    size: 52,
                    bg: isExpired
                        ? Colors.grey.shade100
                        : const Color(0xFFE7EDDD),
                    fallbackEmoji: isExpired ? '⌛' : '🍲',
                    dimmed: isExpired,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                title,
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF173B2F),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (isNew && !isExpired) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF4B14C),
                                  borderRadius: BorderRadius.circular(5),
                                ),
                                child: Text(
                                  'badge_new'.tr(),
                                  style: const TextStyle(
                                    color: Color(0xFF173B2F),
                                    fontSize: 9,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          isPaused
                              ? 'listing_paused'.tr()
                              : isExpired
                                  ? 'completed_or_expired'.tr()
                                  : '$stock ${'portions_left'.tr()}',
                          style: TextStyle(
                            fontSize: 12,
                            color: isExpired ? Colors.grey : const Color(0xFF173B2F),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: _shareAction(
                        icon: Iconsax.edit_2,
                        label: 'edit'.tr(),
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => EditDishScreen(dishId: doc.id)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: isPaused
                          ? _shareAction(
                              icon: Iconsax.play,
                              label: 'resume_listing'.tr(),
                              onTap: () => _setShareAvailable(doc.id, true),
                            )
                          : isExpired
                              ? _shareAction(
                                  icon: Iconsax.refresh_circle,
                                  label: 'reactivate'.tr(),
                                  onTap: () => _reactivateMyShare(doc.id, data),
                                )
                              : _shareAction(
                                  icon: Iconsax.pause,
                                  label: 'pause_listing'.tr(),
                                  onTap: () => _setShareAvailable(doc.id, false),
                                ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _shareAction(
                        icon: Iconsax.refresh,
                        label: 'share_again'.tr(),
                        primary: true,
                        onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(builder: (_) => const AddDishesScreen()),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              ),
            );
          },
        );
      },
    );
  }

  String _extractImageUrl(Map<String, dynamic> data) {
    for (final listKey in const ['imageURLs', 'images']) {
      final v = data[listKey];
      if (v is List) {
        for (final item in v) {
          final s = item?.toString().trim() ?? '';
          if (s.startsWith('http')) return s;
        }
      }
    }
    for (final key in const ['dishImage', 'imageUrl', 'image', 'photoUrl']) {
      final s = data[key]?.toString().trim() ?? '';
      if (s.startsWith('http')) return s;
    }
    final items = data['items'];
    if (items is List) {
      for (final item in items) {
        if (item is Map) {
          final s = item['image']?.toString().trim() ?? '';
          if (s.startsWith('http')) return s;
        }
      }
    }
    return '';
  }

  Widget _mealThumb({
    required String url,
    required double size,
    required Color bg,
    required String fallbackEmoji,
    bool dimmed = false,
  }) {
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Center(
        child: Text(fallbackEmoji, style: const TextStyle(fontSize: 22)),
      ),
    );
    if (url.isEmpty) return fallback;
    final img = ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: CachedNetworkImage(
        imageUrl: url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        memCacheWidth: 200,
        placeholder: (_, __) => Container(width: size, height: size, color: bg),
        errorWidget: (_, __, ___) => fallback,
      ),
    );
    return dimmed ? Opacity(opacity: 0.55, child: img) : img;
  }

  Widget _buildStatusPill(String status) {
    Color bg;
    Color fg;
    String label;

    switch (status.toLowerCase()) {
      case 'accepted':
      case 'confirmed':
        bg = const Color(0xFFEAF3DE);
        fg = const Color(0xFF276A3C);
        label = 'order_status_accepted'.tr();
        break;
      case 'preparing':
        bg = const Color(0xFFFBE7DC);
        fg = const Color(0xFFA4512C);
        label = 'ts_st_pill_preparing'.tr();
        break;
      case 'ready':
        bg = const Color(0xFFEAF3DE);
        fg = const Color(0xFF4E7A3D);
        label = 'ts_st_pill_ready'.tr();
        break;
      case 'not_picked_up':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFA4512C);
        label = 'ts_st_pill_not_picked'.tr();
        break;
      case 'completed':
      case 'delivered':
        bg = const Color(0xFFE0F2FE);
        fg = const Color(0xFF0369A1);
        label = 'order_status_completed'.tr();
        break;
      case 'declined':
      case 'cancelled':
        bg = const Color(0xFFFEE2E2);
        fg = const Color(0xFFDC2626);
        label = 'order_status_cancelled'.tr();
        break;
      case 'pending':
      default:
        bg = const Color(0xFFFEF3C7);
        fg = const Color(0xFFD97706);
        label = 'order_status_pending'.tr();
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }
}
