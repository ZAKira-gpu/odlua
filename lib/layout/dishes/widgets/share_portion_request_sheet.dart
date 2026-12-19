// ─────────────────────────────────────────
// Widget: SharePortionRequestSheet
// Description: Screen 4: Share portion request review sheet.
//              - Portions selector (max 2 portions for community sharing)
//              - Note to cook (e.g. 'Ask Fatima')
//              - 1-hour hold notice: auto-cancels if not accepted within 1h
//              - Sends request and opens chat with pinned status
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:iconsax/iconsax.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/location/location_services.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class SharePortionRequestSheet extends StatefulWidget {
  final Dish dish;

  const SharePortionRequestSheet({super.key, required this.dish});

  static Future<void> show(BuildContext context, Dish dish) {
    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SharePortionRequestSheet(dish: dish),
    );
  }

  @override
  State<SharePortionRequestSheet> createState() => _SharePortionRequestSheetState();
}

class _SharePortionRequestSheetState extends State<SharePortionRequestSheet> {
  int _portions = 1;
  final TextEditingController _noteController = TextEditingController();
  bool _isSending = false;

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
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
    if (cookId.isEmpty || currentUserId == cookId) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            currentUserId == cookId
                ? 'dish_details.own_dish'.tr()
                : 'error_sending_request'.tr(),
          ),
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

      // Deterministic chat ID
      final chatId = ChatRepository().generateChatId(currentUserId, cookId);
      final participants = [currentUserId, cookId]..sort();
      final orderId = FirebaseFirestore.instance.collection('orders').doc().id;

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
        'note': _noteController.text.trim(),
        'status': 'pending', // pending, accepted, completed, cancelled
        'orderType': 'share',
        'createdAt': FieldValue.serverTimestamp(),
        'expiresAt': Timestamp.fromDate(DateTime.now().add(const Duration(hours: 1))),
      };

      final chatOrderData = {
        ...orderData,
        'createdAt': Timestamp.now(),
      };

      final noteText = _noteController.text.trim();
      final msgContent = noteText.isNotEmpty
          ? '🍲 ${'portion_request_sent'.tr(args: ['$_portions', widget.dish.name])}\n"$noteText"'
          : '🍲 ${'portion_request_sent'.tr(args: ['$_portions', widget.dish.name])}';

      // Create document in 'orders' collection (triggers Cloud Function notification)
      await FirebaseFirestore.instance.collection('orders').doc(orderId).set(orderData);

      // Update or create chat document with active order
      final chatRef = FirebaseFirestore.instance.collection('chats').doc(chatId);
      await chatRef.set({
        'id': chatId,
        'chatId': chatId,
        'participants': participants,
        'participantData': {
          currentUserId: {'name': buyerFirstName, 'photoUrl': user.photoURL ?? ''},
          cookId: {'name': cookFirstName, 'photoUrl': ''},
        },
        'lastMessage': {
          'id': orderId,
          'senderId': currentUserId,
          'text': msgContent,
          'createdAt': Timestamp.now(),
          'type': 'order_request',
          'status': 'sent',
          'dishName': widget.dish.name,
        },
        'lastActivity': FieldValue.serverTimestamp(),
        'lastMessageTime': FieldValue.serverTimestamp(),
        'activeOrder': chatOrderData,
        'unreadCounts': {
          cookId: FieldValue.increment(1),
        },
      }, SetOptions(merge: true));

      // Add request message to chat messages subcollection (without raw 'text' to prevent duplicate push)
      await chatRef.collection('messages').doc(orderId).set({
        'id': orderId,
        'chatId': chatId,
        'senderId': currentUserId,
        'senderName': currentUserName,
        'receiverId': cookId,
        'displayText': msgContent,
        'messageKey': 'portion_request_sent',
        'messageArgs': ['$_portions', widget.dish.name],
        if (noteText.isNotEmpty) 'note': noteText,
        'type': 'order_request',
        'status': 'sent',
        'createdAt': FieldValue.serverTimestamp(),
        'isOrderEvent': true,
      });

      if (!mounted) return;
      setState(() => _isSending = false);
      Navigator.pop(context); // close bottom sheet

      // Navigate to chat
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatConversationScreen(
            chatId: chatId,
            recipientId: cookId,
            recipientName: cookFirstName.isNotEmpty ? cookFirstName : cookName,
            recipientImage: null,
            isOrderChat: true,
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        setState(() => _isSending = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('error_sending_request'.tr())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final dish = widget.dish;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bgColor = isDark ? const Color(0xFF1E293B) : surfaceColor;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom +
        MediaQuery.of(context).viewPadding.bottom;

    return SafeArea(
      top: false,
      child: Container(
        padding: EdgeInsets.only(
          left: AppSpacing.s20,
          right: AppSpacing.s20,
          top: AppSpacing.s16,
          bottom: AppSpacing.s24 + bottomInset,
        ),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.15),
              blurRadius: 24,
              offset: const Offset(0, -6),
            ),
          ],
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: textSecondary.withValues(alpha: 0.25),
                borderRadius: BorderRadius.circular(99),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s16),

          // Header: Dish summary
          Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: SizedBox(
                  width: 64,
                  height: 64,
                  child: dish.mainImageUrl.isNotEmpty
                      ? CachedNetworkImage(memCacheWidth: 600, 
                          imageUrl: dish.mainImageUrl,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Container(color: creamColor),
                          errorWidget: (_, __, ___) => Container(
                            color: creamColor,
                            child: Icon(Icons.restaurant, color: mainColor),
                          ),
                        )
                      : Container(
                          color: creamColor,
                          child: Icon(Icons.restaurant, color: mainColor),
                        ),
                ),
              ),
              const SizedBox(width: AppSpacing.s12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      dish.name,
                      style: TextStyle(
                        fontSize: 16.5,
                        fontWeight: FontWeight.w900,
                        color: textPrimary,
                        letterSpacing: -0.3,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Builder(
                      builder: (context) {
                        final double liveDist = LocationService().getDistanceToTarget(
                          lat: dish.latitude,
                          lng: dish.longitude,
                          postalCode: dish.postalCode,
                          city: dish.city,
                          countryCode: dish.effectiveCountryCode,
                        );
                        final double dist = liveDist >= 0
                            ? liveDist
                            : (dish.hasDistance && dish.distance >= 0
                                ? dish.distance
                                : -1.0);
                        final String distSuffix = dist >= 0
                            ? ' · ~${LocationService().formatDistance(dist, approximate: dish.isApproximateLocation)}'
                            : '';
                        final locParts = [
                          if (dish.postalCode != null &&
                              dish.postalCode!.trim().isNotEmpty)
                            dish.postalCode!.trim(),
                          if (dish.city != null && dish.city!.trim().isNotEmpty)
                            dish.city!.trim(),
                        ];
                        final locText = locParts.isNotEmpty
                            ? locParts.join(' ')
                            : '60385 Frankfurt';
                        return Text(
                          '${dish.chefName} · $locText$distSuffix',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: textSecondary,
                            fontWeight: FontWeight.w500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        );
                      },
                    ),
                    const SizedBox(height: 4),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                      decoration: BoxDecoration(
                        color: const Color(0xFFFBEFD6),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: const Color(0xFFF6D99E)),
                      ),
                      child: Text(
                        dish.availabilityType == 'exchange' ? 'exchange'.tr() : 'hub_share'.tr(),
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Icon(Icons.close_rounded, color: textSecondary, size: 22),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.s20),

          // Portion Count selector (Max 2 portions for community sharing)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: creamColor.withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: mainColor.withValues(alpha: 0.08)),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'portions_needed'.tr(),
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        color: textPrimary,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      'fatima_accepts_declines'.tr(args: [dish.chefName]),
                      style: TextStyle(
                        fontSize: 11.5,
                        color: textSecondary,
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    InkWell(
                      onTap: _portions > 1 ? () => setState(() => _portions--) : null,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: surfaceColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: mainColor.withValues(alpha: 0.15)),
                        ),
                        child: Icon(
                          Iconsax.minus,
                          size: 16,
                          color: _portions > 1 ? textPrimary : textSecondary.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Text(
                        '$_portions',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w900,
                          color: textPrimary,
                        ),
                      ),
                    ),
                    InkWell(
                      onTap: _portions < 2 ? () => setState(() => _portions++) : null,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: surfaceColor,
                          shape: BoxShape.circle,
                          border: Border.all(color: mainColor.withValues(alpha: 0.15)),
                        ),
                        child: Icon(
                          Iconsax.add,
                          size: 16,
                          color: _portions < 2 ? textPrimary : textSecondary.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s16),

          // Note to cook
          TextField(
            controller: _noteController,
            maxLines: 2,
            style: TextStyle(fontSize: 14, color: textPrimary),
            decoration: InputDecoration(
              hintText: '${'message_to_cook_hint'.tr()} ${dish.chefName}...',
              hintStyle: TextStyle(fontSize: 13, color: textTertiary),
              filled: true,
              fillColor: surfaceColor,
              contentPadding: const EdgeInsets.all(14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: mainColor.withValues(alpha: 0.15)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: mainColor.withValues(alpha: 0.12)),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide(color: mainColor, width: 1.5),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),

          // Cook Profile link
          InkWell(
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
            borderRadius: BorderRadius.circular(12),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
              child: Row(
                children: [
                  Icon(Icons.person_outline_rounded, size: 16, color: mainColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'see_profile_named'.tr(args: [dish.chefName]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: mainColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Icon(Icons.arrow_forward_ios_rounded, size: 11, color: Color(0xFF56685F)),
                ],
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.s12),

          // 1-Hour Hold Notice
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7).withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0xFFF6D99E)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Iconsax.timer_1, size: 18, color: Color(0xFF854F0B)),
                const SizedBox(width: AppSpacing.s10),
                Expanded(
                  child: Text(
                    'one_hour_hold_notice'.tr(),
                    style: const TextStyle(
                      fontSize: 12,
                      color: Color(0xFF854F0B),
                      height: 1.35,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AppSpacing.s20),

          // Send Request Button
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isSending ? null : _sendRequest,
                style: ElevatedButton.styleFrom(
                  backgroundColor: mainColor,
                  foregroundColor: creamColor,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  elevation: 0,
                ),
                child: _isSending
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          'send_portion_request'.tr(),
                          maxLines: 1,
                          style: const TextStyle(
                              fontWeight: FontWeight.w900, fontSize: 15),
                        ),
                      ),
              ),
            ),
          ),
            ],
          ),
        ),
      ),
    );
  }
}
