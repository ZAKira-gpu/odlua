// ─────────────────────────────────────────
// Screen: SharePortionReviewScreen
// Description: Page 6 ("Odlua · 5 · Request / review")
//              - Top summary card with dish, cook, location, type
//              - Portions stepper row (Fatima accepts or declines)
//              - Interactive message box (Ask Cook)
//              - Link to cook's profile
//              - 1-hour hold notice
//              - Send request CTA (dark green)
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:odlua/utils/services/thanks_service.dart';

class SharePortionReviewScreen extends StatefulWidget {
  final Dish dish;

  const SharePortionReviewScreen({super.key, required this.dish});

  @override
  State<SharePortionReviewScreen> createState() => _SharePortionReviewScreenState();
}

class _SharePortionReviewScreenState extends State<SharePortionReviewScreen> {
  int _portions = 1;
  final TextEditingController _messageController = TextEditingController();
  bool _isSending = false;
  Map<String, dynamic>? _chefData;

  @override
  void initState() {
    super.initState();
    _loadChefData();
  }

  @override
  void dispose() {
    _messageController.dispose();
    super.dispose();
  }

  Future<void> _loadChefData() async {
    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(widget.dish.chefId)
          .get();
      if (mounted && doc.exists) {
        setState(() => _chefData = doc.data());
      }
    } catch (_) {}
  }

  Future<void> _sendRequest() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
      );
      return;
    }

    final currentUserId = user.uid;
    final cookId = widget.dish.chefId.trim();

    if (cookId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('error_sending_request'.tr()),
          backgroundColor: Colors.red.shade800,
        ),
      );
      return;
    }

    if (currentUserId == cookId) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('dish_details.own_dish'.tr()),
          backgroundColor: Colors.orange,
        ),
      );
      return;
    }

    setState(() => _isSending = true);

    try {
      final currentUserName = user.displayName?.trim().isNotEmpty == true
          ? user.displayName!.trim()
          : 'Neighbor';
      final cookName = widget.dish.chefName.trim().isNotEmpty
          ? widget.dish.chefName.trim()
          : 'Neighbor';
      final cookFirstName = cookName.split(' ').first;
      final buyerFirstName = currentUserName.split(' ').first;

      final chatId = ChatRepository().generateChatId(currentUserId, cookId);
      final participants = [currentUserId, cookId]..sort();
      final orderId = FirebaseFirestore.instance.collection('orders').doc().id;

      final note = _messageController.text.trim();

      // Include customerId/userID and chefId/chefID to satisfy Firestore security rules
      // and ensure sync with both Activity (Share) and Chef Dashboard.
      final orderData = {
        'id': orderId,
        'orderId': orderId,
        'chatId': chatId,
        'dishId': widget.dish.id,
        'dishName': widget.dish.name,
        'dishImage': widget.dish.mainImageUrl,
        'chefId': cookId,
        'chefID': cookId,
        'chefName': cookName,
        'cookId': cookId,
        'cookName': cookName,
        'customerId': currentUserId,
        'userID': currentUserId,
        'customerName': currentUserName,
        'buyerId': currentUserId,
        'buyerName': currentUserName,
        'portions': _portions,
        'quantity': _portions,
        'note': note,
        'status': 'pending',
        'orderType': 'share',
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(hours: 1))),
      };

      final chatOrderData = {
        ...orderData,
        'createdAt': Timestamp.now(),
      };

      // 1. Create order in orders collection (triggers single Cloud Function push notification)
      await FirebaseFirestore.instance.collection('orders').doc(orderId).set(orderData);

      // 2. Set activeOrder, participantData & lastActivity on chat
      final chatRef = FirebaseFirestore.instance.collection('chats').doc(chatId);
      final initialMessageText = note.isNotEmpty
          ? 'Requested $_portions portion(s) of ${widget.dish.name}\n"$note"'
          : 'Requested $_portions portion(s) of ${widget.dish.name}';

      await chatRef.set({
        'id': chatId,
        'chatId': chatId,
        'participants': participants,
        'users': participants,
        'participantData': {
          currentUserId: {
            'name': buyerFirstName,
            'photoUrl': user.photoURL ?? '',
          },
          cookId: {
            'name': cookFirstName,
            'photoUrl': _chefData?['profileImageUrl'] ??
                _chefData?['profileImage'] ??
                _chefData?['photoURL'] ??
                '',
          },
        },
        'lastMessage': {
          'id': orderId,
          'senderId': currentUserId,
          'text': initialMessageText,
          'createdAt': Timestamp.now(),
          'type': 'order_request',
          'status': 'sent',
          'dishName': widget.dish.name,
        },
        'lastActivity': FieldValue.serverTimestamp(),
        'lastMessageTime': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'activeOrder': chatOrderData,
        'unreadCounts': {
          cookId: FieldValue.increment(1),
        },
      }, SetOptions(merge: true));

      // 3. Add initial request message to messages subcollection.
      // Store displayText + messageKey without raw 'text' so Cloud Function sendChatNotification
      // does not fire a second duplicate notification alongside sendNewOrderNotification.
      await chatRef.collection('messages').doc(orderId).set({
        'id': orderId,
        'chatId': chatId,
        'senderId': currentUserId,
        'senderName': currentUserName,
        'receiverId': cookId,
        'displayText': initialMessageText,
        'messageKey': 'portion_request_sent',
        'messageArgs': ['$_portions', widget.dish.name],
        if (note.isNotEmpty) 'note': note,
        'timestamp': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'type': 'order_request',
        'status': 'sent',
        'read': false,
        'isOrderEvent': true,
      }, SetOptions(merge: true));

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('portion_request_sent'.tr(args: ['$_portions', widget.dish.name])),
          backgroundColor: const Color(0xFF173B2F),
        ),
      );

      // Navigate to chat
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => ChatConversationScreen(
            chatId: chatId,
            recipientId: cookId,
            recipientName: cookFirstName.isNotEmpty ? cookFirstName : cookName,
            recipientImage: _chefData?['profileImageUrl'] ??
                _chefData?['profileImage'] ??
                _chefData?['photoURL'],
            isOrderChat: true,
          ),
        ),
      );
    } catch (e, stack) {
      DebugHelper.log('Error sending request: $e\n$stack');
      if (mounted) {
        setState(() => _isSending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('error_sending_request'.tr()),
            backgroundColor: Colors.red.shade800,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dish = widget.dish;
    final isExchange = dish.availabilityType == 'exchange' || dish.tags.contains('exchange');
    final typeLabel = isExchange ? 'Exchange' : 'Share';
    final double liveDist = LocationService().getDistanceToTarget(
      lat: dish.latitude,
      lng: dish.longitude,
      postalCode: dish.postalCode,
      city: dish.city,
      countryCode: dish.effectiveCountryCode,
    );
    final double dist = liveDist >= 0
        ? liveDist
        : (dish.hasDistance && dish.distance >= 0 ? dish.distance : -1.0);
    final String distText = dist >= 0
        ? ' · ~${LocationService().formatDistance(dist, approximate: dish.isApproximateLocation)}'
        : '';
    final locationParts = [
      if (dish.postalCode != null && dish.postalCode!.trim().isNotEmpty)
        dish.postalCode!.trim(),
      if (dish.city != null && dish.city!.trim().isNotEmpty)
        dish.city!.trim(),
    ];
    final locationPrefix =
        locationParts.isNotEmpty ? locationParts.join(' ') : 'Frankfurt';
    final locationText = '$locationPrefix$distText';
    final thanksCount = _chefData?['heartsCount'] ?? _chefData?['thanksCount'] ?? 0;
    final otherMealsCount = _chefData?['sharesCount'] ?? _chefData?['mealsShared'] ?? _chefData?['dishesCount'] ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFFBF8F0),
      appBar: AppBar(
        backgroundColor: const Color(0xFFFBF8F0),
        elevation: 0,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, size: 20, color: Color(0xFF173B2F)),
          onPressed: () => Navigator.pop(context),
        ),
        title: const Text(
          'Review your request',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w800,
            color: Color(0xFF173B2F),
            letterSpacing: -0.3,
          ),
        ),
        centerTitle: false,
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // ── Box 1: Dish Summary Card ──
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF7F2E2),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: const Color(0xFF173B2F).withValues(alpha: 0.08)),
                      ),
                      child: Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 68,
                              height: 68,
                              child: dish.mainImageUrl.isNotEmpty && !dish.mainImageUrl.contains('assets')
                                  ? CachedNetworkImage(memCacheWidth: 600, 
                                      imageUrl: dish.mainImageUrl,
                                      fit: BoxFit.cover,
                                      placeholder: (_, __) => _buildBowlPlaceholder(),
                                      errorWidget: (_, __, ___) => _buildBowlPlaceholder(),
                                    )
                                  : _buildBowlPlaceholder(),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  dish.name,
                                  style: const TextStyle(
                                    fontSize: 15.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF173B2F),
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${dish.chefName} · $locationText',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF56685F),
                                    fontWeight: FontWeight.w500,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  typeLabel,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF173B2F),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Box 2: Portions Stepper Row ──
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Portions',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF173B2F),
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                '${dish.chefName} accepts or declines',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF56685F),
                                ),
                              ),
                            ],
                          ),
                          Row(
                            children: [
                              _stepperButton(
                                icon: Icons.remove,
                                onTap: () {
                                  if (_portions > 1) setState(() => _portions--);
                                },
                              ),
                              Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 14),
                                child: Text(
                                  '$_portions',
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: Color(0xFF173B2F),
                                  ),
                                ),
                              ),
                              _stepperButton(
                                icon: Icons.add,
                                onTap: () {
                                  if (_portions < 2 && _portions < dish.availableStock) {
                                    setState(() => _portions++);
                                  } else {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text('max_portions_hint'.tr()),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Box 3: Direct Chat with Cook Button (Item 21) ──
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: Colors.grey.shade200),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: const BoxDecoration(
                              color: Color(0xFFFBEFD6),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.chat_bubble_outline_rounded,
                              color: Color(0xFF173B2F),
                              size: 20,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  () {
                                    final prefix = 'chat_with'
                                        .tr()
                                        .replaceAll('()', '')
                                        .replaceAll('{}', '')
                                        .trim();
                                    final first = dish.chefName.trim().split(' ').first;
                                    return first.isNotEmpty ? '$prefix $first' : prefix;
                                  }(),
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF173B2F),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'ask_questions_hint'.tr(),
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.grey.shade600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () async {
                              final currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
                              if (currentUserId.isEmpty) {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                                );
                                return;
                              }
                              final cookId = dish.chefId.trim();
                              if (cookId.isEmpty || cookId == currentUserId) return;
                              final first = dish.chefName.trim().split(' ').first;
                              final displayName = first.isNotEmpty ? first : 'Neighbor';
                              final photoUrl = (_chefData?['profileImageUrl'] ??
                                      _chefData?['profileImage'] ??
                                      _chefData?['photoURL'])
                                  ?.toString();
                              final chatId = await ChatRepository().getOrCreateChat(
                                    recipientId: cookId,
                                    recipientName: displayName,
                                    recipientPhotoUrl: photoUrl,
                                  ) ??
                                  ChatRepository().generateChatId(currentUserId, cookId);
                              if (!context.mounted) return;
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatConversationScreen(
                                    chatId: chatId,
                                    recipientId: cookId,
                                    recipientName: displayName,
                                    recipientImage: photoUrl,
                                  ),
                                ),
                              );
                            },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF173B2F),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              elevation: 0,
                            ),
                            child: Text('chat'.tr(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13)),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Box 4: Profile Link Row (Page 6 #4) ──
                    GestureDetector(
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChefProfileScreen(
                              chefId: dish.chefId,
                              isShareCook: true,
                            ),
                          ),
                        );
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.grey.shade200),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'see_profile_named'.tr(args: [dish.chefName.trim().split(' ').first]),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF173B2F),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 8),
                          Flexible(
                            child: StreamBuilder<int>(
                              stream: ThanksService.watchThanksCount(dish.chefId),
                              builder: (context, thanksSnap) {
                                final liveThanks =
                                    thanksSnap.data ?? (thanksCount as num).toInt();
                                return Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '♥ $liveThanks · ${'other_meals_count'.tr(args: ['$otherMealsCount'])}',
                                          maxLines: 1,
                                          style: const TextStyle(
                                            fontSize: 12.5,
                                            color: Color(0xFF56685F),
                                            fontWeight: FontWeight.w500,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Icon(Icons.arrow_forward_ios_rounded,
                                        size: 12, color: Color(0xFF56685F)),
                                  ],
                                );
                              },
                            ),
                          ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // ── Box 5: Hold Notice (Page 6 #5) ──
                    Row(
                      children: [
                        const Icon(Icons.access_time_rounded, size: 16, color: Color(0xFF56685F)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Your portions are held for 1 hour while ${dish.chefName} replies.',
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF56685F),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),

            // ── Box 6: Send Request CTA (Page 6 #6) ──
            Padding(
              padding: EdgeInsets.fromLTRB(
                MediaQuery.sizeOf(context).width < 360 ? 14 : 20,
                8,
                MediaQuery.sizeOf(context).width < 360 ? 14 : 20,
                16,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    onPressed: _isSending ? null : _sendRequest,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF173B2F),
                      foregroundColor: const Color(0xFFFBF8F0),
                      disabledBackgroundColor: Colors.grey.shade300,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16)),
                    ),
                    child: _isSending
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                                color: Colors.white, strokeWidth: 2),
                          )
                        : const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'Send request',
                              maxLines: 1,
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                                letterSpacing: -0.2,
                              ),
                            ),
                          ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepperButton({required IconData icon, required VoidCallback onTap}) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: const Color(0xFF173B2F),
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(icon, color: Colors.white, size: 18),
      ),
    );
  }

  Widget _buildBowlPlaceholder() {
    return Container(
      color: const Color(0xFFFBEFD6),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              '///',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: Color(0xFF173B2F),
                letterSpacing: 2,
              ),
            ),
            const SizedBox(height: 2),
            Container(
              width: 32,
              height: 14,
              decoration: const BoxDecoration(
                color: Color(0xFF173B2F),
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
