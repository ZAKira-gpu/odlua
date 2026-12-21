// ─────────────────────────────────────────
// Screen: ClientOrdersScreen
// Description: Shows the buyer’s order history with status tabs
//              (active / completed / cancelled). Real-time Firestore.
// Contains: Order list, status chips, order detail navigation
// ─────────────────────────────────────────

// screens/client_orders_screen.dart
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:odlua/utils/components/odlua_empty_state.dart';
import 'package:odlua/utils/models/dish_model.dart';
import 'package:odlua/utils/theme/custom_themes/app_spacing.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/services/chat_service.dart';
import 'package:odlua/utils/services/thanks_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:iconsax/iconsax.dart';

class ClientOrdersScreen extends StatefulWidget {
  const ClientOrdersScreen({super.key});

  @override
  State<ClientOrdersScreen> createState() => _ClientOrdersScreenState();
}

class _ClientOrdersScreenState extends State<ClientOrdersScreen> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;
  int _selectedFilter = 0;
  final List<String> _filters = [
    'all',
    'pending',
    'confirmed',
    'completed',
    'cancelled'
  ];

  // Helper method to safely convert dynamic maps to Map<String, dynamic>
  Map<String, dynamic> _convertToStringKeyMap(dynamic data) {
    if (data == null) return {};
    if (data is Map<String, dynamic>) return data;
    if (data is Map<dynamic, dynamic>) return Map<String, dynamic>.from(data);
    return {};
  }

  // Helper method to safely convert any date type to DateTime
  DateTime _toDateTime(dynamic date) {
    if (date == null) return DateTime.now();
    if (date is DateTime) return date;
    if (date is Timestamp) return date.toDate();
    if (date is String) {
      try {
        return DateTime.parse(date);
      } catch (e) {
        return DateTime.now();
      }
    }
    return DateTime.now();
  }

  // Helper method to safely convert any date type to Timestamp
  Timestamp _toTimestamp(dynamic date) {
    if (date == null) return Timestamp.now();
    if (date is Timestamp) return date;
    if (date is DateTime) return Timestamp.fromDate(date);
    if (date is String) {
      try {
        return Timestamp.fromDate(DateTime.parse(date));
      } catch (e) {
        return Timestamp.now();
      }
    }
    return Timestamp.now();
  }

  Stream<QuerySnapshot> _getClientOrders() {
    final user = _auth.currentUser;
    if (user == null) return const Stream.empty();

    return _firestore
        .collection('orders')
        .where('customerId', isEqualTo: user.uid)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .handleError((error) {
      DebugHelper.log('Client orders stream error: $error');
    });
  }

  Widget _buildFilterChips() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.s12),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.screenMarginLarge),
        child: Row(
          children: List.generate(_filters.length, (index) {
            final isSelected = _selectedFilter == index;
            return GestureDetector(
              onTap: () => setState(() => _selectedFilter = index),
              child: Container(
                margin: const EdgeInsetsDirectional.only(end: AppSpacing.s8),
                padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.s16, vertical: 10),
                constraints: const BoxConstraints(minHeight: 44),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: isSelected ? SpColors.green : SpColors.paper,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: isSelected ? SpColors.green : SpColors.line,
                  ),
                ),
                child: Text(
                  _filters[index].tr(),
                  style: TextStyle(
                    color: isSelected ? Colors.white : SpColors.text2,
                    fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 14,
                    letterSpacing: -0.2,
                  ),
                ),
              ),
            );
          }),
        ),
      ),
    );
  }

  Dish _createDishFromOrderData(
      Map<String, dynamic> orderData, Map<String, dynamic> dishData) {
    return Dish(
      id: orderData['dishId'] ?? '',
      name: dishData['name'] ?? orderData['dishName'] ?? 'Unknown Dish'.tr(),
      description: dishData['description'] ?? '',
      price: (dishData['price'] ?? orderData['unitPrice'] ?? 0).toDouble(),
      currency: dishData['currency'] ?? orderData['currency'] ?? 'EUR',
      chefId: orderData['chefId'] ?? '',
      chefName:
          dishData['chefName'] ?? orderData['chefName'] ?? 'Unknown Chef'.tr(),
      stock: dishData['stock'] ?? 0,
      preparationTimeMins: dishData['preparationTimeMins'] ?? 30,
      imageUrls: List<String>.from(dishData['imageURLs'] ?? []),
      category: dishData['category'] ?? 'general',
      rating: (dishData['ratingsAverage'] ?? 0).toDouble(),
      ratingsCount: dishData['ratingsCount'] ?? 0,
      createdAt: _toTimestamp(
          dishData['createdAt']), // Fixed: Use Timestamp instead of DateTime
      updatedAt: _toTimestamp(
          dishData['updatedAt']), // Fixed: Use Timestamp instead of DateTime
      ingredients: List<String>.from(dishData['ingredients'] ?? []),
      // Required fields for Dish model
      availableStock:
          (dishData['stock'] ?? 0) - (dishData['reservedCount'] ?? 0),
      tags: List<String>.from(dishData['tags'] ?? []),
      availabilityType: dishData['availabilityType'] ??
          'donate', // Changed from 'sell' - sell feature disabled
      dietaryOptions: _convertToStringKeyMap(dishData['dietaryOptions'] ?? {}),
      allergies: Map<String, bool>.from(dishData['allergies'] ?? {}),
      location: _convertToStringKeyMap(dishData['location'] ?? {}),
      deliveryAvailable: dishData['deliveryAvailable'] ?? false,
      pickupAvailable: dishData['pickupAvailable'] ?? false,
      isAvailable: dishData['isAvailable'] ?? true,
      isFeatured: dishData['isFeatured'] ?? false,
      isRecommended: dishData['isRecommended'] ?? false,
      distance: -1,
    );
  }

  Widget _buildOrderItem(DocumentSnapshot orderDoc) {
    final orderData = _convertToStringKeyMap(orderDoc.data());
    final dishData = _convertToStringKeyMap(orderData['dishData']);
    final dish = _createDishFromOrderData(orderData, dishData);
    final status = (orderData['status'] ?? '').toString();
    final quantity = orderData['quantity'] ?? 1;
    final createdAt = _toDateTime(orderData['createdAt']);
    final tint = SpTint.of((orderData['category'] ?? dish.category).toString());
    final statusColor = _getStatusColor(status);
    final image = dish.imageUrls.isNotEmpty
        ? dish.imageUrls.first
        : (orderData['dishImage'] ?? orderData['imageUrl'] ?? '').toString();

    return Container(
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 10),
      decoration: BoxDecoration(
        color: SpColors.paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SpColors.line),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => _showOrderDetails(orderDoc, orderData, dish),
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Row(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: SizedBox(
                    width: 76,
                    height: 76,
                    child: image.isNotEmpty
                        ? CachedNetworkImage(
                            imageUrl: image,
                            memCacheWidth: 300,
                            fit: BoxFit.cover,
                            placeholder: (_, __) => Container(color: tint.bg),
                            errorWidget: (_, __, ___) => Container(
                              color: tint.bg,
                              child: const Icon(Icons.restaurant_rounded, color: SpColors.green),
                            ),
                          )
                        : Container(
                            color: tint.bg,
                            child: const Icon(Icons.restaurant_rounded, color: SpColors.green),
                          ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dish.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: SpColors.green),
                      ),
                      const SizedBox(height: 3),
                      Row(
                        children: [
                          Container(
                            width: 6,
                            height: 6,
                            margin: const EdgeInsetsDirectional.only(end: 6),
                            decoration: BoxDecoration(color: tint.dot, shape: BoxShape.circle),
                          ),
                          Expanded(
                            child: Text(
                              dish.chefName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, color: SpColors.text2, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: statusColor.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(24),
                            ),
                            child: Text(
                              _getStatusText(status),
                              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: statusColor),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              'x$quantity · ${DateFormat('dd MMM, HH:mm', context.locale.languageCode).format(createdAt)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, color: SpColors.text2),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_right_rounded, color: SpColors.text2),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _showOrderDetails(
      DocumentSnapshot orderDoc, Map<String, dynamic> orderData, Dish dish) {
    // Convert order data safely for the modal
    final safeOrderData = _convertToStringKeyMap(orderData);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: SpColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return Container(
          padding: const EdgeInsets.all(20),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: SpColors.line,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'order_details'.tr(),
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: SpColors.green,
                ),
              ),
              const SizedBox(height: 16),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: _getStatusColor(safeOrderData['status'] ?? '')
                      .withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Text(
                  _getStatusText(safeOrderData['status'] ?? ''),
                  style: TextStyle(
                    color: _getStatusColor(safeOrderData['status'] ?? ''),
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildDetailRow('order_id'.tr(), orderDoc.id),
              _buildDetailRow(
                  'quantity'.tr(), 'x${safeOrderData['quantity'] ?? 1}'),

              if (safeOrderData['createdAt'] != null)
                _buildDetailRow('order_date'.tr(),
                    '${DateFormat('MMM dd, yyyy').format(_toDateTime(safeOrderData['createdAt']))} at ${DateFormat('HH:mm').format(_toDateTime(safeOrderData['createdAt']))}'),
              // Show cancellation reason if order is cancelled
              if (safeOrderData['status'] == 'cancelled') ...[
                if (safeOrderData['cancellationReason'] != null &&
                    safeOrderData['cancellationReason'].toString().isNotEmpty)
                  _buildDetailRow('order.cancel_reason'.tr(),
                      safeOrderData['cancellationReason'].toString()),
                if (safeOrderData['cancelledBy'] != null)
                  _buildDetailRow(
                    safeOrderData['cancelledBy'] == 'chef'
                        ? 'order.cancelled_by_chef'.tr()
                        : 'order.cancelled_by_consumer'.tr(),
                    safeOrderData['cancelledBy'].toString(),
                  ),
              ],
              const SizedBox(height: 20),
              // Say thanks Heart CTA for completed orders (Feedback Item 4)
              if (safeOrderData['status'] == 'completed' &&
                  (safeOrderData['orderType'] == 'share' ||
                      safeOrderData['type'] == 'share') &&
                  ((safeOrderData['chefId'] ??
                              safeOrderData['chefID'] ??
                              safeOrderData['cookId'] ??
                              '')
                          .toString())
                      .isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: StatefulBuilder(
                    builder: (sheetCtx, setSheetState) {
                      final cookId = (safeOrderData['chefId'] ??
                              safeOrderData['chefID'] ??
                              safeOrderData['cookId'] ??
                              '')
                          .toString();
                      final cookName = (safeOrderData['chefName'] ??
                              safeOrderData['cookName'] ??
                              'Neighbor')
                          .toString();
                      final alreadySent = safeOrderData['hasSentHeart'] == true;
                      return SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: alreadySent
                              ? null
                              : () async {
                                  final uid = _auth.currentUser?.uid ?? '';
                                  if (uid.isEmpty) return;
                                  final chatId = (safeOrderData['chatId']
                                              ?.toString()
                                              .isNotEmpty ==
                                          true)
                                      ? safeOrderData['chatId'].toString()
                                      : (uid.compareTo(cookId) < 0
                                          ? '${uid}_$cookId'
                                          : '${cookId}_$uid');
                                  final sent =
                                      await ThanksService.sendOrderHeartThanks(
                                    chatId: chatId,
                                    orderId: orderDoc.id,
                                    cookId: cookId,
                                    currentUserId: uid,
                                  );
                                  if (sent) {
                                    setSheetState(() {
                                      safeOrderData['hasSentHeart'] = true;
                                    });
                                    if (mounted) {
                                      ScaffoldMessenger.of(this.context)
                                          .showSnackBar(
                                        SnackBar(
                                          content: Text('thanks_sent_to'.tr(
                                              args: [
                                                cookName.split(' ').first
                                              ])),
                                          backgroundColor: SpColors.green,
                                        ),
                                      );
                                    }
                                  }
                                },
                          icon: Icon(
                            Icons.favorite_rounded,
                            size: 18,
                            color: alreadySent
                                ? const Color(0xFF3B6D11)
                                : const Color(0xFFEF4444),
                          ),
                          label: Text(
                            alreadySent ? 'sent_thanks'.tr() : 'say_thanks'.tr(),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: alreadySent
                                ? const Color(0xFFDCFCE7)
                                : const Color(0xFFFBEFD6),
                            foregroundColor: alreadySent
                                ? const Color(0xFF3B6D11)
                                : SpColors.green,
                            disabledBackgroundColor: const Color(0xFFDCFCE7),
                            disabledForegroundColor: const Color(0xFF3B6D11),
                            elevation: 0,
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(24),
                              side: BorderSide(
                                color: alreadySent
                                    ? const Color(0xFF6E9A5A)
                                    : const Color(0xFFF4B14C),
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              // Show cancel button for pending, confirmed, or reserved orders
              if (safeOrderData['status'] == 'pending' ||
                  safeOrderData['status'] == 'confirmed' ||
                  safeOrderData['status'] == 'reserved')
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: () => _showCancellationBottomSheet(
                          orderDoc.id, safeOrderData),
                      icon: const Icon(Iconsax.close_circle, size: 20),
                      label: Text('order.cancel_order'.tr()),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SpColors.danger,
                        side: const BorderSide(color: SpColors.danger, width: 1.4),
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                ),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        _messageChef(
                            safeOrderData['chefId'] ?? '',
                            safeOrderData['chefName'] ?? 'Chef'.tr(),
                            orderDoc.id);
                      },
                      icon: const Icon(Icons.message_rounded, size: 20),
                      label: Text('message_chef'.tr()),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: SpColors.green,
                        side: const BorderSide(color: SpColors.green, width: 1.4),
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: () => Navigator.pop(context),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: SpColors.green,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: Text('close'.tr()),
                    ),
                  ),
                ],
              ),
              // Safe area padding at bottom
              SizedBox(
                height: MediaQuery.of(context).padding.bottom + 16,
              ),
            ],
          ),
        ),
      );
      },
    );
  }

  Future<void> _messageChef(
      String chefId, String chefName, String orderId) async {
    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    if (!mounted) return;

    final result = await ChatService.navigateToChat(
      context: context,
      recipientId: chefId,
      recipientName: chefName,
    );

    if (!result.success && mounted) {
      DebugHelper.logError('Error opening chat: ${result.error}');
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('failed_to_open_chat'.tr()),
          backgroundColor: SpColors.danger,
        ),
      );
    }
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: const TextStyle(
              color: SpColors.text2,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: SpColors.green,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status) {
      case 'pending':
      case 'reserved':
        return const Color(0xFFB7791F); // saffron-dark (readable on paper)
      case 'confirmed':
      case 'accepted':
      case 'paid':
        return SpColors.verified;
      case 'completed':
        return SpColors.green;
      case 'declined':
      case 'cancelled':
        return SpColors.danger;
      default:
        return SpColors.text2;
    }
  }

  String _getStatusText(String status) {
    switch (status) {
      case 'reserved':
      case 'pending':
        return 'pending'.tr();
      case 'accepted':
        return 'accepted'.tr();
      case 'confirmed':
        return 'confirmed'.tr();
      case 'paid':
        return 'paid'.tr();
      case 'completed':
        return 'completed'.tr();
      case 'declined':
        return 'declined'.tr();
      case 'expired':
        return 'expired'.tr();
      case 'cancelled':
        return 'cancelled'.tr();
      default:
        return status;
    }
  }

  Widget _buildEmptyState() {
    return OdluaEmptyState.noOrdersYet();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SpColors.cream,
      appBar: AppBar(
        title: Text(
          'my_orders_and_requests'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 20,
            color: SpColors.green,
          ),
        ),
        centerTitle: true,
        backgroundColor: SpColors.cream,
        foregroundColor: SpColors.green,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Column(
        children: [
          _buildFilterChips(),
          const SizedBox(height: AppSpacing.s4),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _getClientOrders(),
              builder: (context, snapshot) {
                if (snapshot.hasError) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.error_outline_rounded,
                            size: 56, color: SpColors.danger),
                        const SizedBox(height: 16),
                        Text(
                          'error_loading_orders'.tr(),
                          style: const TextStyle(color: SpColors.text2, fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  );
                }

                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(
                      child: CircularProgressIndicator(color: SpColors.green, strokeWidth: 2.5));
                }

                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return _buildEmptyState();
                }

                List<DocumentSnapshot> orders = snapshot.data!.docs;

                if (_selectedFilter > 0) {
                  final filterStatus = _filters[_selectedFilter];
                  orders = orders.where((order) {
                    final orderData = _convertToStringKeyMap(order.data());
                    var status = (orderData['status'] ?? '').toString();
                    if (status == 'reserved') status = 'pending';
                    if (status == 'accepted' || status == 'paid') status = 'confirmed';
                    if (status == 'declined') status = 'cancelled';
                    return status == filterStatus;
                  }).toList();
                }

                if (orders.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.filter_alt_off_rounded,
                            size: 56, color: SpColors.line),
                        const SizedBox(height: 16),
                        Text(
                          'no_orders_filter'.tr(),
                          style: const TextStyle(
                            color: SpColors.text2,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 16),
                  itemCount: orders.length,
                  itemBuilder: (context, index) {
                    return _buildOrderItem(orders[index]);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  void _showCancellationBottomSheet(
      String orderId, Map<String, dynamic> orderData) {
    final TextEditingController _reasonController = TextEditingController();
    bool _isLoading = false;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: SpColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Container(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(context).viewInsets.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: Colors.grey.shade300,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'order.cancel_order'.tr(),
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: SpColors.green,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'order.cancel_confirm'.tr(),
                    style: const TextStyle(
                      fontSize: 15,
                      color: SpColors.text2,
                    ),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: _reasonController,
                    maxLength: 200,
                    maxLines: 3,
                    decoration: InputDecoration(
                      labelText: 'order.cancel_reason'.tr(),
                      hintText: 'order.cancel_reason_write'.tr(),
                      filled: true,
                      fillColor: SpColors.cream,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(color: SpColors.line),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(color: SpColors.line),
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(18),
                        borderSide: const BorderSide(color: SpColors.green, width: 1.4),
                      ),
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: _isLoading
                          ? null
                          : () async {
                              final reason = _reasonController.text.trim();
                              if (reason.isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('order.cancel_reason_required'.tr()),
                                    backgroundColor: SpColors.roots,
                                  ),
                                );
                                return;
                              }
                              setState(() => _isLoading = true);

                              try {
                                final updateData = <String, dynamic>{
                                  'status': 'cancelled',
                                  'updatedAt': FieldValue.serverTimestamp(),
                                  'cancelledBy': 'consumer',
                                  'cancellationReason': reason,
                                };

                                await _firestore
                                    .collection('orders')
                                    .doc(orderId)
                                    .update(updateData);

                                // Restore stock
                                try {
                                  final dishId =
                                      orderData['dishId']?.toString();
                                  final quantity = orderData['quantity'];
                                  if (dishId != null && quantity != null) {
                                    await _firestore
                                        .collection('dishes')
                                        .doc(dishId)
                                        .update({
                                      'stock': FieldValue.increment(quantity),
                                      'availableStock':
                                          FieldValue.increment(quantity),
                                    });
                                  }
                                } catch (e) {
                                  // Non-critical error
                                }

                                if (!context.mounted) return;
                                Navigator.pop(context); // Close bottom sheet

                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content:
                                        Text('order.cancelled_success'.tr()),
                                    backgroundColor: SpColors.verified,
                                  ),
                                );
                              } catch (e) {
                                if (!context.mounted) return;
                                Navigator.pop(context);
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text('order.cancel_failed'.tr()),
                                    backgroundColor: SpColors.danger,
                                  ),
                                );
                              } finally {
                                setState(() => _isLoading = false);
                              }
                            },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: SpColors.danger,
                        foregroundColor: Colors.white,
                        elevation: 0,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(24),
                        ),
                      ),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            )
                          : Text('order.cancel_order'.tr()),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      style: TextButton.styleFrom(
                        foregroundColor: SpColors.green,
                        minimumSize: const Size.fromHeight(48),
                      ),
                      child: Text('cancel_action'.tr()),
                    ),
                  ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class OrderInfo {
  final String orderId;
  final String orderStatus;
  final int quantity;
  final DateTime? orderDate;

  const OrderInfo({
    required this.orderId,
    required this.orderStatus,
    required this.quantity,
    this.orderDate,
  });
}
