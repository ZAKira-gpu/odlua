// ─────────────────────────────────────────
// Screen: ChatConversationScreen
// Description: Real-time one-on-one messaging with text, images,
//              read receipts, typing indicators, and moderation.
// Contains: Message list, input bar, image viewer, block/report
// ─────────────────────────────────────────
// Private, calm, and safe feeling chat experience with smooth animations,
// proper message grouping, and clean state management.
// ============================================================================

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/helpers/user_photo.dart';
import 'package:odlua/utils/models/chat_models.dart';
import 'package:odlua/utils/services/chat_controller.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:odlua/utils/services/order_sync_service.dart';
import 'package:odlua/utils/services/thanks_service.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'package:odlua/layout/chat/widgets/full_screen_image_viewer.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/widgets/report_user_sheet.dart';

class ChatConversationScreen extends StatefulWidget {
  final String chatId;
  final String recipientId;
  final String recipientName;
  final String? recipientImage;
  final bool isOrderChat;

  const ChatConversationScreen({
    super.key,
    required this.chatId,
    required this.recipientId,
    required this.recipientName,
    this.recipientImage,
    this.isOrderChat = false,
  });

  @override
  State<ChatConversationScreen> createState() => _ChatConversationScreenState();
}

class _ChatConversationScreenState extends State<ChatConversationScreen>
    with WidgetsBindingObserver {
  late final ChatConversationController _controller;
  late final Stream<bool> _onlineStatusStream;
  final TextEditingController _textController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  final FocusNode _focusNode = FocusNode();
  bool _showThankYouHearts = false;
  String _photo = '';
  bool _recipientIsSeller = false;
  final Set<String> _reconciledOrderKeys = {};

  void _triggerHeartsAnimation() {
    setState(() => _showThankYouHearts = true);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) setState(() => _showThankYouHearts = false);
    });
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _onlineStatusStream =
        ChatRepository().streamUserOnlineStatus(widget.recipientId);
    _controller = ChatConversationController(
      chatId: widget.chatId,
      recipientId: widget.recipientId,
      recipientName: widget.recipientName,
      recipientImage: widget.recipientImage,
    );
    _controller.addListener(_onStateChange);
    _controller.initialize();
    _photo = (widget.recipientImage ?? '').trim();
    // Always use the person's current picture from their profile.
    UserPhoto.of(widget.recipientId).then((url) {
      if (mounted && url.isNotEmpty && url != _photo) setState(() => _photo = url);
    });
    // Business sellers (Taste / Discover) don't collect thank-you hearts.
    if (widget.recipientId.isNotEmpty) {
      FirebaseFirestore.instance
          .collection('users')
          .doc(widget.recipientId)
          .get()
          .then((d) {
        if (mounted && d.data()?['businessApproved'] == true) {
          setState(() => _recipientIsSeller = true);
        }
      }).catchError((_) {});
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _controller.onResume();
    } else if (state == AppLifecycleState.paused) {
      _controller.onPause();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_onStateChange);
    _controller.dispose();
    _textController.dispose();
    _scrollController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onStateChange() {
    if (mounted) {
      setState(() {});
      _scrollToBottomIfNeeded();
    }
  }

  void _scrollToBottomIfNeeded() {
    if (_scrollController.hasClients) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scrollController.hasClients && mounted) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
          );
        }
      });
    }
  }

  void _onSendPressed() {
    final text = _textController.text.trim();
    if (text.isEmpty) return;

    HapticFeedback.lightImpact();
    _textController.clear();
    _controller.sendMessage(text);
  }

  void _onTextChanged(String text) {
    _controller.onTextChanged(text);
    setState(() {}); // Update send button state
  }

  @override
  Widget build(BuildContext context) {
    final state = _controller.state;

    return Scaffold(
      backgroundColor: backgroundColor,
      body: Stack(
        children: [
          Column(
            children: [
              _buildAppBar(),
              if (!_controller.isOnline) _buildOfflineBanner(),
              if (state.isBlocked) _buildBlockedBanner(),
              if (state.isBlockedByOther) _buildBlockedByOtherBanner(),
              _buildPinnedOrderHeader(),
              Expanded(child: _buildContent()),
              if (state.isTyping) _buildTypingIndicator(),
              if (!state.isBlocked && !state.isBlockedByOther) ...[
                _buildMessageInput(),
              ],
            ],
          ),
          if (_showThankYouHearts) _buildFloatingHearts(),
        ],
      ),
    );
  }

  // ============================================================================
  // PINNED ORDER HEADER (Screen 5)
  // ============================================================================

  Widget _buildPinnedOrderHeader() {
    return StreamBuilder<DocumentSnapshot>(
      stream: FirebaseFirestore.instance.collection('chats').doc(widget.chatId).snapshots(),
      builder: (context, snapshot) {
        if (!snapshot.hasData || !snapshot.data!.exists) {
          return const SizedBox.shrink();
        }

        final data = snapshot.data!.data() as Map<String, dynamic>? ?? {};
        final activeOrder = data['activeOrder'] as Map<String, dynamic>?;
        if (activeOrder == null) return const SizedBox.shrink();

        final status = (activeOrder['status'] ?? 'pending').toString();
        final dishName = (activeOrder['dishName'] ?? 'Dish').toString();
        final dishImage = (activeOrder['dishImage'] ?? '').toString();
        final portions = (activeOrder['portions'] as num? ??
                activeOrder['quantity'] as num? ??
                1)
            .toInt();
        final cookId = (activeOrder['cookId'] ??
                activeOrder['chefId'] ??
                activeOrder['chefID'] ??
                '')
            .toString();
        final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
        final isCook = currentUserId.isNotEmpty && currentUserId == cookId;
        final kind = (activeOrder['orderType'] ?? activeOrder['type'])?.toString();
        final isShareOrder = kind == 'share' || (kind == null && !_recipientIsSeller);

        if (status == 'completed' &&
            (activeOrder['stockDecremented'] != true ||
                activeOrder['hasSentHeart'] != true)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            _reconcileCompletedOrderStockIfNeeded(activeOrder);
          });
        }

        Color statusColor;
        Color statusBg;
        String statusText;

        switch (status) {
          case 'accepted':
            statusColor = const Color(0xFF3B6D11);
            statusBg = const Color(0xFFDCFCE7);
            statusText = 'order_status_accepted'.tr();
            break;
          case 'completed':
            statusColor = mainColor;
            statusBg = const Color(0xFFE7EDDD);
            statusText = 'order_status_completed'.tr();
            break;
          case 'cancelled':
            statusColor = const Color(0xFFA32D2D);
            statusBg = const Color(0xFFFEE2E2);
            statusText = 'order_status_cancelled'.tr();
            break;
          default:
            statusColor = const Color(0xFF854F0B);
            statusBg = const Color(0xFFFEF3C7);
            statusText = 'order_status_pending'.tr();
        }

        return Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: surfaceColor,
            border: Border(
              bottom: BorderSide(color: mainColor.withValues(alpha: 0.1)),
            ),
            boxShadow: [
              BoxShadow(
                color: mainColor.withValues(alpha: 0.04),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            children: [
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 44,
                      height: 44,
                      child: dishImage.isNotEmpty
                          ? CachedNetworkImage(memCacheWidth: 600, 
                              imageUrl: dishImage,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => Container(
                                color: creamColor,
                                child: Icon(Icons.restaurant, color: mainColor, size: 20),
                              ),
                            )
                          : Container(
                              color: creamColor,
                              child: Icon(Icons.restaurant, color: mainColor, size: 20),
                            ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dishName,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '$portions ${'portions_unit'.tr()}',
                          style: TextStyle(
                            fontSize: 11.5,
                            color: textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 112),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: statusColor.withValues(alpha: 0.3)),
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          statusText,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: statusColor,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              // Action buttons depending on state and role
              if (status == 'pending' && isCook) ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _updateOrderStatus(
                          'cancelled',
                          'request_declined_msg'.tr(),
                          messageKey: 'request_declined_msg',
                          activeOrder: activeOrder,
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFFA32D2D),
                          side: const BorderSide(color: Color(0xFFA32D2D)),
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('decline'.tr(),
                              maxLines: 1,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 12.5)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _updateOrderStatus(
                          'accepted',
                          'request_accepted_msg'.tr(args: [dishName]),
                          messageKey: 'request_accepted_msg',
                          messageArgs: [dishName],
                          activeOrder: activeOrder,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3B6D11),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 38),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          elevation: 0,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('accept'.tr(),
                              maxLines: 1,
                              style: const TextStyle(
                                  fontWeight: FontWeight.w800, fontSize: 12.5)),
                        ),
                      ),
                    ),
                  ],
                ),
              ],

              if (status == 'accepted') ...[
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton(
                        onPressed: () => _markAsPickedUp(activeOrder),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3B6D11),
                          foregroundColor: Colors.white,
                          minimumSize: const Size(0, 40),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 10, vertical: 8),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                          elevation: 0,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('picked_up'.tr(),
                              maxLines: 1,
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 18, color: Color(0xFFA32D2D)),
                      tooltip: 'not_picked_up'.tr(),
                      onPressed: () => _updateOrderStatus(
                        'cancelled',
                        'not_picked_up_msg'.tr(),
                        messageKey: 'not_picked_up_msg',
                        activeOrder: activeOrder,
                      ),
                    ),
                  ],
                ),
              ],

              if (status == 'completed' && !isCook && isShareOrder) ...[
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCFCE7),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFF3B6D11).withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.favorite_rounded, color: Color(0xFFEF4444), size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'enjoy_meal_say_thanks'.tr(args: [widget.recipientName]),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF173B2F),
                          ),
                        ),
                      ),
                      if (activeOrder['hasSentHeart'] == true) ...[
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: const [
                            Icon(Icons.check_circle_rounded, color: Color(0xFF3B6D11), size: 16),
                            SizedBox(width: 4),
                            Text(
                              'Sent ❤️',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                fontSize: 11,
                                color: Color(0xFF3B6D11),
                              ),
                            ),
                          ],
                        ),
                      ] else ...[
                        ElevatedButton(
                          onPressed: () => _sendHeartThanks(activeOrder),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF173B2F),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            elevation: 0,
                          ),
                          child: Text(
                            'send_love_button'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 11),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  // ============================================================================
  // FLOATING HEARTS ANIMATION (Screen 5)
  // ============================================================================

  Widget _buildFloatingHearts() {
    return IgnorePointer(
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.favorite_rounded, color: Color(0xFFEF4444), size: 76)
                .animate()
                .scale(duration: 400.ms, curve: Curves.elasticOut)
                .fadeOut(delay: 1800.ms, duration: 600.ms),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.black87,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                'thank_you_heart'.tr(),
                style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 14),
              ),
            ).animate().fadeIn(duration: 300.ms).fadeOut(delay: 1800.ms, duration: 600.ms),
          ],
        ),
      ),
    );
  }

  Future<void> _sendLocalizedOrderEventMessage({
    required String fallbackText,
    required String messageKey,
    List<String>? messageArgs,
    bool skipRemotePush = false,
  }) async {
    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
    if (currentUserId.isEmpty || widget.chatId.isEmpty) return;

    final chatRef = FirebaseFirestore.instance.collection('chats').doc(widget.chatId);
    final msgRef = chatRef.collection('messages').doc();

    await msgRef.set({
      'id': msgRef.id,
      'chatId': widget.chatId,
      'senderId': currentUserId,
      'senderName': _controller.currentUserName,
      'receiverId': widget.recipientId,
      if (skipRemotePush) 'displayText': fallbackText else 'text': fallbackText,
      'messageKey': messageKey,
      if (messageArgs != null) 'messageArgs': messageArgs,
      'type': 'text',
      'status': 'sent',
      'createdAt': FieldValue.serverTimestamp(),
      'isOrderEvent': true,
    });

    await chatRef.set({
      'lastMessage': {
        'id': msgRef.id,
        'senderId': currentUserId,
        'text': fallbackText,
        'createdAt': Timestamp.now(),
        'type': 'text',
        'status': 'sent',
      },
      'lastActivity': FieldValue.serverTimestamp(),
      'unreadCounts': {
        widget.recipientId: FieldValue.increment(1),
      },
    }, SetOptions(merge: true));
  }

  Future<void> _reconcileCompletedOrderStockIfNeeded(
      Map<String, dynamic> activeOrder) async {
    final orderKey = (activeOrder['orderId'] ??
            '${widget.chatId}_${activeOrder['dishId'] ?? ''}')
        .toString();
    if (_reconciledOrderKeys.contains(orderKey)) return;
    _reconciledOrderKeys.add(orderKey);

    try {
      await OrderSyncService.syncCompletedOrder(
        chatId: widget.chatId,
        orderId: activeOrder['orderId']?.toString(),
        orderData: activeOrder,
      );
    } catch (e) {
      DebugHelper.log('Error reconciling completed order stock: $e');
    }
  }

  Future<void> _updateOrderStatus(
    String newStatus,
    String messageText, {
    String? messageKey,
    List<String>? messageArgs,
    Map<String, dynamic>? activeOrder,
  }) async {
    try {
      final chatDocRef =
          FirebaseFirestore.instance.collection('chats').doc(widget.chatId);
      final chatSnap = await chatDocRef.get();
      final orderData = activeOrder ??
          (chatSnap.data()?['activeOrder'] as Map<String, dynamic>?);

      await chatDocRef.update({'activeOrder.status': newStatus});

      // Also sync to orders collection if orderId exists
      final orderId = orderData?['orderId']?.toString();
      if (orderId != null && orderId.isNotEmpty) {
        try {
          await FirebaseFirestore.instance
              .collection('orders')
              .doc(orderId)
              .update({
            'status': newStatus,
            'updatedAt': FieldValue.serverTimestamp(),
          });
        } catch (e) {
          DebugHelper.log('Error updating orders collection: $e');
        }
      }

      if (newStatus == 'completed') {
        await OrderSyncService.syncCompletedOrder(
          chatId: widget.chatId,
          orderId: orderId,
          orderData: orderData,
        );
      }

      if (messageKey != null) {
        // Cloud Function sendOrderNotification already sends push for completed/cancelled statuses
        final skipPush = newStatus == 'completed' || newStatus == 'cancelled';
        await _sendLocalizedOrderEventMessage(
          fallbackText: messageText,
          messageKey: messageKey,
          messageArgs: messageArgs,
          skipRemotePush: skipPush,
        );
      } else {
        _controller.sendMessage(messageText);
      }
    } catch (e) {
      DebugHelper.log('Error updating order status: $e');
    }
  }

  void _markAsPickedUp(Map<String, dynamic> activeOrder) {
    _updateOrderStatus(
      'completed',
      '❤️ ${'portion_picked_up_thanks'.tr()}',
      messageKey: 'portion_picked_up_thanks',
      activeOrder: activeOrder,
    );
    _triggerHeartsAnimation();
  }

  Future<void> _sendHeartThanks(Map<String, dynamic> activeOrder) async {
    if (activeOrder['hasSentHeart'] == true) return;
    final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
    final cookId = activeOrder['cookId']?.toString() ??
        activeOrder['chefId']?.toString() ??
        widget.recipientId;
    if (currentUserId.isEmpty || cookId.isEmpty) return;

    HapticFeedback.mediumImpact();

    try {
      final buyerId = (activeOrder['buyerId'] ??
              activeOrder['customerId'] ??
              activeOrder['userID'] ??
              '')
          .toString();
      final newlySent = await ThanksService.sendOrderHeartThanks(
        chatId: widget.chatId,
        orderId: activeOrder['orderId']?.toString(),
        cookId: cookId,
        buyerId: buyerId,
        currentUserId: currentUserId,
      );

      if (newlySent) {
        await _sendLocalizedOrderEventMessage(
          fallbackText: '❤️ ${'portion_picked_up_thanks'.tr()}',
          messageKey: 'portion_picked_up_thanks',
        );
        _triggerHeartsAnimation();
      }
    } catch (e) {
      DebugHelper.log('Error sending heart: $e');
    }
  }

  // ============================================================================
  // APP BAR
  // ============================================================================

  Widget _buildAppBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              // Back button
              _buildIconButton(
                icon: Icons.arrow_back_rounded,
                onTap: () => Navigator.pop(context),
              ),
              const SizedBox(width: 8),

              // Avatar & Name (Clickable to open user profile)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    if (widget.recipientId.isNotEmpty) {
                      Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) =>
                              ChefProfileScreen(chefId: widget.recipientId),
                        ),
                      );
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    children: [
                      _buildHeaderAvatar(),
                      const SizedBox(width: 12),
                      Expanded(child: _buildHeaderInfo()),
                    ],
                  ),
                ),
              ),

              // Menu
              _buildMenuButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildIconButton({
    required IconData icon,
    required VoidCallback onTap,
    Color? color,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: (color ?? mainColor).withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: color ?? mainColor, size: 20),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderAvatar() {
    return Container(
      width: 42,
      height: 42,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: mainColor.withValues(alpha: 0.1),
          width: 2,
        ),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(21),
        child: _photo.isNotEmpty
            ? CachedNetworkImage(memCacheWidth: 200,
                imageUrl: _photo,
                fit: BoxFit.cover,
                placeholder: (_, __) => _buildAvatarPlaceholder(size: 18),
                errorWidget: (_, __, ___) => _buildAvatarPlaceholder(size: 18),
              )
            : _buildAvatarPlaceholder(size: 18),
      ),
    );
  }

  Widget _buildHeaderInfo() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          widget.recipientName,
          style: TextStyle(
            color: textColor,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            if (_recipientIsSeller)
              const SizedBox.shrink()
            else if (widget.recipientId.isNotEmpty)
              StreamBuilder<int>(
                stream: ThanksService.watchThanksCount(widget.recipientId),
                builder: (context, snapshot) {
                  final thanks = snapshot.data ?? 0;
                  return Text(
                    '❤️ ${'thanks_count'.tr(args: [thanks.toString()])}',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: textSecondary,
                    ),
                  );
                },
              )
            else
              Text(
                '❤️ ${'thanks_count'.tr(args: ['0'])}',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: textSecondary,
                ),
              ),
            if (!_recipientIsSeller) const SizedBox(width: 8),
            Flexible(child: _buildOnlineStatus()),
          ],
        ),
      ],
    );
  }

  Widget _buildOnlineStatus() {
    return StreamBuilder<bool>(
      stream: _onlineStatusStream,
      builder: (context, snapshot) {
        final isOnline = !snapshot.hasError && (snapshot.data ?? false);

        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isOnline
                    ? const Color(0xFF4ADE80)
                    : textColor.withValues(alpha: 0.3),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                isOnline ? 'online'.tr() : 'offline'.tr(),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: textColor.withValues(alpha: 0.5),
                  fontSize: 13,
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMenuButton() {
    final state = _controller.state;

    return PopupMenuButton<String>(
      icon: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: mainColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Icon(Icons.more_vert_rounded, color: mainColor, size: 20),
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      color: Colors.white,
      elevation: 8,
      onSelected: _handleMenuAction,
      itemBuilder: (_) => [
        PopupMenuItem(
          value: state.isBlocked ? 'unblock' : 'block',
          child: Row(
            children: [
              Icon(
                state.isBlocked ? Icons.lock_open_rounded : Icons.block_rounded,
                color: state.isBlocked ? Colors.green : Colors.red,
                size: 20,
              ),
              const SizedBox(width: 12),
              Text(state.isBlocked ? 'unblock'.tr() : 'block_user'.tr()),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'report',
          child: Row(
            children: [
              Icon(Icons.flag_rounded, color: Colors.orange.shade600, size: 20),
              const SizedBox(width: 12),
              Text('report_user'.tr()),
            ],
          ),
        ),
        const PopupMenuDivider(),
        PopupMenuItem(
          value: 'clear',
          child: Row(
            children: [
              Icon(Icons.delete_sweep_rounded,
                  color: Colors.red.shade400, size: 20),
              const SizedBox(width: 12),
              Text('clear_chat'.tr()),
            ],
          ),
        ),
      ],
    );
  }

  void _handleMenuAction(String action) {
    HapticFeedback.lightImpact();

    switch (action) {
      case 'block':
        _showBlockConfirmation();
        break;
      case 'unblock':
        _controller.unblockUser();
        _showSnackBar('user_unblocked'.tr(), isSuccess: true);
        break;
      case 'report':
        _showReportConfirmation();
        break;
      case 'clear':
        _showClearChatConfirmation();
        break;
    }
  }

  // ============================================================================
  // BANNERS
  // ============================================================================

  Widget _buildOfflineBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      color: Colors.grey.shade800,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Icon(Icons.cloud_off_rounded, color: Colors.white, size: 16),
          const SizedBox(width: 8),
          Text(
            'no_connection'.tr(),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 12,
            height: 12,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: Colors.white.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 200.ms).slideY(begin: -0.5);
  }

  Widget _buildBlockedBanner() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.orange.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.block_rounded, color: Colors.orange.shade700, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'you_blocked_this_user'.tr(),
              style: TextStyle(
                color: Colors.orange.shade800,
                fontSize: 14,
              ),
            ),
          ),
          TextButton(
            onPressed: () {
              _controller.unblockUser();
              _showSnackBar('user_unblocked'.tr(), isSuccess: true);
            },
            child: Text(
              'unblock'.tr(),
              style: TextStyle(
                color: mainColor,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBlockedByOtherBanner() {
    return Container(
      margin: const EdgeInsets.all(16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.red.withValues(alpha: 0.2)),
      ),
      child: Row(
        children: [
          Icon(Icons.block_rounded, color: Colors.red.shade600, size: 20),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'blocked_by_user'.tr(),
              style: TextStyle(
                color: Colors.red.shade700,
                fontSize: 14,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // CONTENT
  // ============================================================================

  Widget _buildContent() {
    final state = _controller.state;

    if (state.hasError) {
      return _fitWhenSqueezed(_buildErrorState());
    }

    if (state.isLoading) {
      return _fitWhenSqueezed(_buildLoadingState());
    }

    if (state.messages.isEmpty) {
      return _fitWhenSqueezed(_buildEmptyState());
    }

    return _buildMessageList();
  }

  Widget _buildLoadingState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          SizedBox(
            width: 48,
            height: 48,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: mainColor,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'loading_messages'.tr(),
            style: TextStyle(
              color: textColor.withValues(alpha: 0.5),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }

  /// Centered placeholders scroll when the keyboard leaves little room,
  /// instead of overflowing.
  Widget _fitWhenSqueezed(Widget child) {
    return LayoutBuilder(
      builder: (context, c) => SingleChildScrollView(
        physics: const ClampingScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: c.maxHeight),
          child: Center(child: child),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 40, vertical: 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              width: 80,
              height: 80,
              decoration: BoxDecoration(
                color: mainColor.withValues(alpha: 0.08),
                shape: BoxShape.circle,
              ),
              child: Icon(
                Icons.waving_hand_rounded,
                size: 36,
                color: mainColor.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 24),
            Text(
              'say_hello'.tr(),
              style: TextStyle(
                color: textColor,
                fontSize: 20,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'start_conversation_with'.tr(args: [widget.recipientName]),
              style: TextStyle(
                color: textColor.withValues(alpha: 0.5),
                fontSize: 14,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.wifi_off_rounded,
            size: 48,
            color: Colors.red.shade300,
          ),
          const SizedBox(height: 16),
          Text(
            'connection_error'.tr(),
            style: TextStyle(
              color: textColor,
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          TextButton.icon(
            onPressed: () => _controller.initialize(),
            icon: const Icon(Icons.refresh_rounded),
            label: Text('retry'.tr()),
          ),
        ],
      ),
    );
  }

  // ============================================================================
  // MESSAGE LIST
  // ============================================================================

  Widget _buildMessageList() {
    final messages = _controller.state.messages;

    return ListView.builder(
      controller: _scrollController,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      physics: const BouncingScrollPhysics(),
      itemCount: messages.length,
      itemBuilder: (context, index) {
        final message = messages[index];
        final previousMessage = index > 0 ? messages[index - 1] : null;
        final nextMessage =
            index < messages.length - 1 ? messages[index + 1] : null;

        return _buildMessageItem(message, previousMessage, nextMessage, index);
      },
    );
  }

  Widget _buildMessageItem(
    ChatMessage message,
    ChatMessage? previousMessage,
    ChatMessage? nextMessage,
    int index,
  ) {
    final isSender = message.senderId == _controller.currentUserId;
    final showDateSeparator = previousMessage == null ||
        !_isSameDay(previousMessage.createdAt, message.createdAt);
    final isGroupStart = previousMessage == null ||
        previousMessage.senderId != message.senderId ||
        !_isSameMinute(previousMessage.createdAt, message.createdAt);
    final isGroupEnd = nextMessage == null ||
        nextMessage.senderId != message.senderId ||
        !_isSameMinute(message.createdAt, nextMessage.createdAt);

    return Column(
      children: [
        if (showDateSeparator) _buildDateSeparator(message.createdAt),
        _buildMessageBubble(
          message,
          isSender,
          isGroupStart: isGroupStart,
          isGroupEnd: isGroupEnd,
        )
            .animate(delay: (index * 20).ms)
            .fadeIn(duration: 200.ms)
            .slideX(begin: isSender ? 0.02 : -0.02),
      ],
    );
  }

  Widget _buildDateSeparator(DateTime date) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Center(
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            color: mainColor.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            _formatDateHeader(date),
            style: TextStyle(
              color: mainColor,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildMessageBubble(
    ChatMessage message,
    bool isSender, {
    required bool isGroupStart,
    required bool isGroupEnd,
  }) {
    final isFailed = message.status == MessageStatus.failed;
    final isSending = message.status.isInFlight;

    return GestureDetector(
      onLongPress: () => _showMessageOptions(message),
      onTap: isFailed ? () => _retryMessage(message) : null,
      child: Padding(
        padding: EdgeInsets.only(
          top: isGroupStart ? 6 : 2,
          bottom: isGroupEnd ? 6 : 2,
        ),
        child: Row(
          mainAxisAlignment:
              isSender ? MainAxisAlignment.end : MainAxisAlignment.start,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (!isSender) const SizedBox(width: 8),
            Flexible(
              child: Opacity(
                opacity: isSending ? 0.7 : 1.0,
                child: Container(
                  constraints: BoxConstraints(
                    maxWidth: (MediaQuery.of(context).size.width * 0.72)
                        .clamp(0.0, 480.0),
                  ),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: isFailed
                        ? Colors.red.shade50
                        : (isSender ? mainColor : Colors.white),
                    borderRadius: BorderRadius.only(
                      topLeft:
                          Radius.circular(isSender || !isGroupStart ? 18 : 4),
                      topRight:
                          Radius.circular(!isSender || !isGroupStart ? 18 : 4),
                      bottomLeft:
                          Radius.circular(isSender || !isGroupEnd ? 18 : 4),
                      bottomRight:
                          Radius.circular(!isSender || !isGroupEnd ? 18 : 4),
                    ),
                    border: isFailed
                        ? Border.all(color: Colors.red.shade200)
                        : null,
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.05),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (message.isDeleted)
                        Text(
                          'message_deleted'.tr(),
                          style: TextStyle(
                            color: isSender
                                ? Colors.white.withValues(alpha: 0.7)
                                : textColor.withValues(alpha: 0.5),
                            fontSize: 14,
                            fontStyle: FontStyle.italic,
                          ),
                        )
                      else
                        _buildMessageContent(message, isSender),
                      const SizedBox(height: 4),
                      _buildMessageFooter(
                          message, isSender, isFailed, isSending),
                    ],
                  ),
                ),
              ),
            ),
            if (isSender) const SizedBox(width: 8),
          ],
        ),
      ),
    );
  }

  Widget _buildMessageContent(ChatMessage message, bool isSender) {
    switch (message.type) {
      case MessageType.image:
        return _buildImageContent(message);
      case MessageType.video:
        return _buildVideoContent(message);
      default:
        String display = message.text ?? '';
        if (message.messageKey != null && message.messageKey!.isNotEmpty) {
          final translated = (message.messageArgs != null && message.messageArgs!.isNotEmpty)
              ? message.messageKey!.tr(args: message.messageArgs)
              : message.messageKey!.tr();
          if (message.messageKey == 'portion_picked_up_thanks') {
            display = '❤️ $translated';
          } else if (message.messageKey == 'portion_request_sent') {
            display = (message.note != null && message.note!.isNotEmpty)
                ? '🍲 $translated\n"${message.note}"'
                : '🍲 $translated';
          } else {
            display = translated;
          }
        }
        return Text(
          display,
          style: TextStyle(
            color: isSender ? Colors.white : textColor,
            fontSize: 15,
            height: 1.4,
          ),
        );
    }
  }

  Widget _buildImageContent(ChatMessage message) {
    if (message.mediaUrls == null || message.mediaUrls!.isEmpty) {
      return const SizedBox();
    }

    return GestureDetector(
      onTap: () => _openImageViewer(message.mediaUrls!),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: CachedNetworkImage(memCacheWidth: 600, 
          imageUrl: message.mediaUrls!.first,
          width: 200,
          height: 150,
          fit: BoxFit.cover,
          placeholder: (_, __) => Container(
            width: 200,
            height: 150,
            color: Colors.grey.shade200,
            child: Center(
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: mainColor,
              ),
            ),
          ),
          errorWidget: (_, __, ___) => Container(
            width: 200,
            height: 150,
            color: Colors.grey.shade200,
            child: const Icon(Icons.broken_image_rounded, color: Colors.grey),
          ),
        ),
      ),
    );
  }

  Widget _buildVideoContent(ChatMessage message) {
    return Stack(
      alignment: Alignment.center,
      children: [
        _buildImageContent(message),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.5),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.play_arrow_rounded,
            color: Colors.white,
            size: 28,
          ),
        ),
      ],
    );
  }

  Widget _buildMessageFooter(
    ChatMessage message,
    bool isSender,
    bool isFailed,
    bool isSending,
  ) {
    final statusTextColor = isSender
        ? Colors.white.withValues(alpha: 0.7)
        : textColor.withValues(alpha: 0.4);

    if (isFailed) {
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.error_outline_rounded,
              color: Colors.red.shade600, size: 14),
          const SizedBox(width: 4),
          Text(
            'tap_to_retry'.tr(),
            style: TextStyle(
              color: Colors.red.shade600,
              fontSize: 11,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          DateFormat('HH:mm').format(message.createdAt),
          style: TextStyle(
            color: statusTextColor,
            fontSize: 11,
          ),
        ),
        if (isSender) ...[
          const SizedBox(width: 4),
          _buildStatusIcon(message.status, isSending),
        ],
      ],
    );
  }

  Widget _buildStatusIcon(MessageStatus status, bool isSending) {
    if (isSending) {
      return SizedBox(
        width: 12,
        height: 12,
        child: CircularProgressIndicator(
          strokeWidth: 1.5,
          color: Colors.white.withValues(alpha: 0.7),
        ),
      );
    }

    IconData icon;
    Color color;

    switch (status) {
      case MessageStatus.sent:
        icon = Icons.done_rounded;
        color = Colors.white.withValues(alpha: 0.7);
        break;
      case MessageStatus.delivered:
        icon = Icons.done_all_rounded;
        color = Colors.white.withValues(alpha: 0.7);
        break;
      case MessageStatus.read:
        icon = Icons.done_all_rounded;
        color = const Color(0xFF7DD3FC); // Light blue for read
        break;
      default:
        icon = Icons.done_rounded;
        color = Colors.white.withValues(alpha: 0.7);
    }

    return Icon(icon, size: 14, color: color);
  }

  // ============================================================================
  // TYPING INDICATOR
  // ============================================================================

  Widget _buildTypingIndicator() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ...List.generate(
                  3,
                  (index) => Container(
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: mainColor.withValues(alpha: 0.4),
                      shape: BoxShape.circle,
                    ),
                  )
                      .animate(
                        onPlay: (controller) => controller.repeat(),
                      )
                      .scale(
                        delay: (index * 150).ms,
                        duration: 600.ms,
                        begin: const Offset(0.8, 0.8),
                        end: const Offset(1.2, 1.2),
                        curve: Curves.easeInOut,
                      )
                      .then()
                      .scale(
                        duration: 600.ms,
                        begin: const Offset(1.2, 1.2),
                        end: const Offset(0.8, 0.8),
                        curve: Curves.easeInOut,
                      ),
                ),
              ],
            ),
          ),
        ],
      ),
    ).animate().fadeIn(duration: 200.ms);
  }

  // ============================================================================
  // MESSAGE INPUT
  // ============================================================================

  Widget _buildMessageInput() {
    final hasText = _textController.text.trim().isNotEmpty;
    final isSending = _controller.state.isSending;

    return Container(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        MediaQuery.viewPaddingOf(context).bottom + 12,
      ),
      decoration: BoxDecoration(
        color: Colors.white,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, -2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Attachment button
          _buildInputButton(
            icon: Icons.add_rounded,
            onTap: _showAttachmentOptions,
          ),
          const SizedBox(width: 10),

          // Text field
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: backgroundColor,
                borderRadius: BorderRadius.circular(24),
              ),
              child: TextField(
                controller: _textController,
                focusNode: _focusNode,
                onChanged: _onTextChanged,
                onSubmitted: (_) => _onSendPressed(),
                maxLines: 4,
                minLines: 1,
                textCapitalization: TextCapitalization.sentences,
                style: TextStyle(color: textColor, fontSize: 15),
                decoration: InputDecoration(
                  hintText: 'type_message'.tr(),
                  hintStyle: TextStyle(
                    color: textColor.withValues(alpha: 0.4),
                    fontSize: 15,
                  ),
                  border: InputBorder.none,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 12,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),

          // Send button
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: hasText || isSending
                  ? mainColor
                  : mainColor.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(22),
              boxShadow: hasText
                  ? [
                      BoxShadow(
                        color: mainColor.withValues(alpha: 0.3),
                        blurRadius: 8,
                        offset: const Offset(0, 3),
                      ),
                    ]
                  : null,
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: (hasText && !isSending) ? _onSendPressed : null,
                child: Center(
                  child: isSending
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(
                          Icons.send_rounded,
                          color: Colors.white,
                          size: 20,
                        ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInputButton({
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: mainColor.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(22),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(22),
          onTap: () {
            HapticFeedback.lightImpact();
            onTap();
          },
          child: Icon(icon, color: mainColor, size: 22),
        ),
      ),
    );
  }

  // ============================================================================
  // DIALOGS & ACTIONS
  // ============================================================================

  void _showAttachmentOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'share'.tr(),
                  style: TextStyle(
                    color: textColor,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 24),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                  children: [
                    _buildAttachmentOption(
                      icon: Icons.photo_library_rounded,
                      label: 'gallery'.tr(),
                      color: Colors.purple,
                      onTap: () {
                        Navigator.pop(context);
                        _controller.sendImageMessage();
                      },
                    ),
                    _buildAttachmentOption(
                      icon: Icons.camera_alt_rounded,
                      label: 'camera'.tr(),
                      color: Colors.blue,
                      onTap: () {
                        Navigator.pop(context);
                        _controller.takeAndSendPhoto();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    ),
  );
  }

  Widget _buildAttachmentOption({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: color, size: 28),
          ),
          const SizedBox(height: 8),
          Text(
            label,
            style: TextStyle(
              color: textColor,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  void _showMessageOptions(ChatMessage message) {
    HapticFeedback.mediumImpact();

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        margin: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
        ),
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              if (message.text != null && message.text!.isNotEmpty)
                _buildOptionTile(
                  icon: Icons.copy_rounded,
                  label: 'copy'.tr(),
                  onTap: () {
                    Navigator.pop(context);
                    Clipboard.setData(ClipboardData(text: message.text!));
                    _showSnackBar('copied'.tr(), isSuccess: true);
                  },
                ),
              if (message.senderId == _controller.currentUserId)
                _buildOptionTile(
                  icon: Icons.delete_outline_rounded,
                  label: 'delete'.tr(),
                  color: Colors.red,
                  onTap: () {
                    Navigator.pop(context);
                    _controller.deleteMessage(message.id);
                  },
                ),
              _buildOptionTile(
                icon: Icons.flag_outlined,
                label: 'report'.tr(),
                color: Colors.orange,
                onTap: () async {
                  Navigator.pop(context);
                  final ok = await _controller.reportMessage(
                    message.id,
                    message.senderId,
                  );
                  if (mounted) {
                    _showSnackBar(
                      ok ? 'report_flow.sent'.tr() : 'moderation.report_failed'.tr(),
                      isSuccess: ok,
                    );
                  }
                },
              ),
              const SizedBox(height: 16),
            ],
          ),
        ),
      ),
    ),
  );
  }

  Widget _buildOptionTile({
    required IconData icon,
    required String label,
    Color? color,
    required VoidCallback onTap,
  }) {
    return ListTile(
      leading: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: (color ?? mainColor).withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: color ?? mainColor, size: 20),
      ),
      title: Text(
        label,
        style: TextStyle(
          color: color ?? textColor,
          fontWeight: FontWeight.w500,
        ),
      ),
      onTap: onTap,
    );
  }

  void _showBlockConfirmation() {
    final targetName = widget.recipientName.trim().isNotEmpty
        ? widget.recipientName.trim()
        : 'user'.tr();
    showDialog(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('block_user'.tr()),
        content: Text('block_user_confirmation'.tr(args: [targetName])),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogCtx),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(dialogCtx);
              final ok = await _controller.blockUser();
              if (mounted) {
                _showSnackBar(
                  ok ? 'user_blocked'.tr() : 'failed_to_block_user'.tr(),
                  isSuccess: ok,
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text('block'.tr()),
          ),
        ],
      ),
    );
  }

  Future<void> _showReportConfirmation() async {
    final targetName = widget.recipientName.trim().isNotEmpty
        ? widget.recipientName.trim()
        : 'user'.tr();
    final result = await showReportUserSheet(
      context,
      userId: widget.recipientId,
      userName: targetName,
      chatId: widget.chatId,
      source: 'chat',
      onBlock: () => _controller.blockUser(),
    );
    if (result == null || !mounted) return;
    _showSnackBar(
      result.blocked
          ? 'report_flow.sent_and_blocked'.tr()
          : 'report_flow.sent'.tr(),
      isSuccess: true,
    );
  }

  void _showClearChatConfirmation() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text('clear_chat'.tr()),
        content: Text('clear_chat_confirmation'.tr()),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text('cancel'.tr()),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(context);
              _controller.clearChat();
              _showSnackBar('chat_cleared'.tr(), isSuccess: true);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text('clear'.tr()),
          ),
        ],
      ),
    );
  }

  void _retryMessage(ChatMessage message) {
    HapticFeedback.lightImpact();
    _controller.retryMessage(message.id);
  }

  void _openImageViewer(List<String> urls) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => FullScreenImageViewer(
          imageUrls: urls,
          initialIndex: 0,
        ),
      ),
    );
  }

  void _showSnackBar(String message, {bool isSuccess = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isSuccess ? Colors.green : Colors.red,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ============================================================================
  // HELPERS
  // ============================================================================

  Widget _buildAvatarPlaceholder({double size = 24}) {
    return Container(
      color: mainColor.withValues(alpha: 0.08),
      child: Icon(Icons.person_rounded, color: mainColor, size: size),
    );
  }

  bool _isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  bool _isSameMinute(DateTime a, DateTime b) {
    return _isSameDay(a, b) && a.hour == b.hour && a.minute == b.minute;
  }

  String _formatDateHeader(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = today.subtract(const Duration(days: 1));
    final messageDate = DateTime(date.year, date.month, date.day);

    if (messageDate == today) return 'today'.tr();
    if (messageDate == yesterday) return 'yesterday'.tr();
    return DateFormat('EEEE, MMM d').format(date);
  }
}
