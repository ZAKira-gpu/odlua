// ─────────────────────────────────────────
// TasteService: Firestore access for Taste (kitchens, menu, orders, reviews)
// TasteCart: one order = one kitchen.
// ─────────────────────────────────────────

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:odlua/layout/taste/taste_models.dart';
import 'package:odlua/utils/helpers/qr_link_service.dart';

class TasteService {
  TasteService._();
  static final instance = TasteService._();

  final _db = FirebaseFirestore.instance;
  String? get uid => FirebaseAuth.instance.currentUser?.uid;

  // ── Kitchens ──────────────────────────────
  Stream<List<TasteKitchen>> watchKitchens() {
    return _db
        .collection('users')
        .where('businessApproved', isEqualTo: true)
        .snapshots()
        .map((s) => s.docs
            .where((d) => isTasteBusiness(d.data()))
            .map((d) => TasteKitchen.fromMap(d.id, d.data()))
            .where((k) => k.name.isNotEmpty)
            .toList());
  }

  Stream<TasteKitchen?> watchKitchen(String id) {
    return _db.collection('users').doc(id).snapshots().map(
        (d) => d.exists ? TasteKitchen.fromMap(d.id, d.data() ?? {}) : null);
  }

  Future<void> updateMyKitchen(Map<String, dynamic> data) async {
    final u = uid;
    if (u == null) return;
    await _db.collection('users').doc(u).set(
      {...data, 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
  }

  /// Saves End-of-Day Box settings on the seller's user doc and publishes (or
  /// hides) the corresponding `dishes/eod_{uid}` listing so customers see it
  /// immediately in Explore / Share / Taste.
  Future<void> saveAndPublishEndOfDayBox({
    required TasteKitchen kitchen,
    required Map<String, dynamic> box,
    required String title,
    required String description,
  }) async {
    final u = uid;
    if (u == null) return;
    final enabled = box['enabled'] == true;
    final skippedToday = box['skipDate'] == todayKey();
    final publish = enabled && !skippedToday;
    final boxes = ((box['boxes'] as num?)?.toInt() ?? 1).clamp(1, 999);
    final originalPrice = (box['originalPrice'] as num?)?.toDouble() ?? 0.0;
    final price = (box['price'] as num?)?.toDouble() ?? 0.0;
    final discountPct = originalPrice > 0
        ? (((1 - (price / originalPrice)) * 100).round()).clamp(0, 100)
        : (price == 0 ? 100 : 0);
    final isFree = price <= 0;
    final from = (box['from'] ?? '21:30').toString();
    final to = (box['to'] ?? '22:00').toString();
    final includedRaw = box['includedDishes'];
    final includedDishes = includedRaw is List
        ? includedRaw
            .whereType<Map>()
            .map((m) => Map<String, dynamic>.from(m))
            .where((m) => (m['name'] ?? '').toString().trim().isNotEmpty)
            .toList()
        : <Map<String, dynamic>>[];
    final includedDishNames = includedDishes
        .map((m) => (m['name'] ?? '').toString().trim())
        .where((s) => s.isNotEmpty)
        .toList();
    final customImg = (box['imageUrl'] ?? '').toString().trim();
    final firstDishImg = includedDishes
        .map((m) => (m['image'] ?? '').toString().trim())
        .firstWhere((s) => s.startsWith('http'), orElse: () => '');
    final fallbackHero = kitchen.cover.isNotEmpty ? kitchen.cover : kitchen.image;
    final hero = customImg.startsWith('http')
        ? customImg
        : (firstDishImg.isNotEmpty ? firstDishImg : fallbackHero);
    final addr = kitchen.raw['pickupAddress'] ?? kitchen.raw['exactLocation'];
    final coords = addr is Map ? addr['coordinates'] : null;

    final normalizedBox = <String, dynamic>{
      ...box,
      'enabled': enabled,
      'from': from,
      'to': to,
      'boxes': boxes,
      'originalPrice': double.parse(originalPrice.toStringAsFixed(2)),
      'price': double.parse(price.toStringAsFixed(2)),
      'discountPercent': discountPct,
      'imageUrl': customImg,
      'includedDishes': includedDishes,
      'includedDishNames': includedDishNames,
    };

    final batch = _db.batch();
    batch.set(
      _db.collection('users').doc(u),
      {'endOfDayBox': normalizedBox, 'updatedAt': FieldValue.serverTimestamp()},
      SetOptions(merge: true),
    );
    batch.set(
      _db.collection('dishes').doc('eod_$u'),
      {
        'chefID': u,
        'chefId': u,
        'chefName': kitchen.name,
        if (kitchen.image.isNotEmpty) 'chefImage': kitchen.image,
        'name': title,
        'title': title,
        'description': description,
        'type': 'end_of_day_box',
        'isEndOfDayBox': true,
        'includedDishes': includedDishes,
        'includedDishNames': includedDishNames,
        'category': isFree ? 'share' : (kitchen.isDiscover ? 'discover' : 'taste'),
        'businessType': isFree ? 'sharing' : kitchen.businessType,
        'businessPillar': isFree ? 'share' : (kitchen.isDiscover ? 'discover' : 'taste'),
        'sellerBusinessType': kitchen.businessType,
        'isSharing': isFree,
        'availabilityType': isFree ? 'donate' : 'sell',
        'price': normalizedBox['price'],
        'originalPrice': normalizedBox['originalPrice'],
        'discountPercent': discountPct,
        'currency': 'EUR',
        'stock': boxes,
        'availableStock': boxes,
        'quantityAvailable': boxes,
        'portions': boxes,
        'pickupFrom': from,
        'pickupTo': to,
        if (hero.isNotEmpty) 'imageURLs': [hero],
        if (addr != null) 'pickupAddress': addr,
        if (coords != null) 'coordinates': coords,
        'isAvailable': publish,
        'isHidden': !publish,
        'autoDeactivatedAt': null,
        'expirationDate': Timestamp.fromDate(DateTime.now().add(const Duration(days: 1))),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      },
      SetOptions(merge: true),
    );
    await batch.commit();
  }

  // ── Menu ──────────────────────────────────
  Stream<List<TasteDish>> watchMenu(String chefId) {
    return _db
        .collection('dishes')
        .where('chefID', isEqualTo: chefId)
        .snapshots()
        .map((s) {
      final list = s.docs
          .where((d) {
            final m = d.data();
            final cat = (m['category'] ?? '').toString().toLowerCase();
            final avail = (m['availabilityType'] ?? 'sell').toString().toLowerCase();
            final pillar = (m['businessPillar'] ?? '').toString().toLowerCase();
            final price = (m['price'] is num)
                ? (m['price'] as num).toDouble()
                : (double.tryParse((m['price'] ?? '').toString()) ?? 0.0);
            return m['isSharing'] != true &&
                m['isEndOfDayBox'] != true &&
                cat != 'share' &&
                pillar != 'share' &&
                avail != 'donate' &&
                avail != 'exchange' &&
                price > 0;
          })
          .map(TasteDish.fromDoc)
          .toList();
      list.sort((a, b) => (a.createdAt ?? DateTime(2000)).compareTo(b.createdAt ?? DateTime(2000)));
      return list;
    });
  }

  /// Live average rating + count from `reviews` for each seller ID, so listing
  /// cards and SellerPage always show the exact same rating.
  Future<Map<String, ({double avg, int count})>> loadLiveRatings(Iterable<String> chefIds) async {
    final ids = chefIds.where((id) => id.isNotEmpty).toSet().toList();
    final out = <String, ({double avg, int count})>{};
    await Future.wait(ids.map((id) async {
      try {
        final snap = await _db.collection('reviews').where('chefId', isEqualTo: id).limit(120).get();
        var sum = 0.0;
        var count = 0;
        for (final doc in snap.docs) {
          final r = (doc.data()['rating'] as num?)?.toDouble() ?? 0;
          if (r > 0) {
            sum += r;
            count++;
          }
        }
        out[id] = (avg: count > 0 ? sum / count : 0.0, count: count);
      } catch (_) {}
    }));
    return out;
  }

  Future<void> setDishAvailable(TasteDish dish, bool available) {
    return _db.collection('dishes').doc(dish.id).update({
      'isAvailable': available,
      'soldOutOn': available ? FieldValue.delete() : todayKey(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> deleteDish(String id) => _db.collection('dishes').doc(id).delete();

  // ── Favourites ────────────────────────────
  DocumentReference<Map<String, dynamic>>? _favRef(String chefId) {
    final u = uid;
    if (u == null) return null;
    return _db.collection('users').doc(u).collection('favoriteChefs').doc(chefId);
  }

  Stream<bool> watchFavorite(String chefId) {
    final r = _favRef(chefId);
    if (r == null) return Stream.value(false);
    return r.snapshots().map((d) => d.exists);
  }

  Future<void> toggleFavorite(String chefId, bool current) async {
    final r = _favRef(chefId);
    if (r == null) return;
    if (current) {
      await r.delete();
    } else {
      await r.set({'addedAt': FieldValue.serverTimestamp()});
    }
  }

  Future<List<String>> myAllergies() async {
    final u = uid;
    if (u == null) return [];
    try {
      final d = await _db.collection('users').doc(u).get();
      final a = d.data()?['allergies'];
      return a is List ? a.map((e) => e.toString()).toList() : [];
    } catch (_) {
      return [];
    }
  }

  // ── Orders ────────────────────────────────
  Future<int> _nextOrderNumber(String chefId) async {
    final ref = _db.collection('taste_counters').doc(chefId);
    try {
      return await _db.runTransaction<int>((tx) async {
        final snap = await tx.get(ref);
        final next = ((snap.data()?['next'] as num?)?.toInt() ?? 0) + 1;
        tx.set(ref, {'next': next});
        return next;
      });
    } catch (_) {
      return 0; // falls back to an id-based label
    }
  }

  Future<String> placeOrder({
    required TasteKitchen kitchen,
    required List<CartLine> lines,
    required String note,
    required String fulfillment,
    required String deliveryAddress,
    required DateTime? scheduledFor,
    String paymentMethod = 'cash',
  }) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) throw StateError('not_signed_in');

    String customerName = user.displayName ?? '';
    try {
      final me = await _db.collection('users').doc(user.uid).get();
      final m = me.data() ?? {};
      final n = (m['name'] ?? m['username'] ?? '').toString().trim();
      if (n.isNotEmpty) customerName = n;
    } catch (_) {}
    if (customerName.trim().isEmpty) customerName = 'Customer';
    customerName = customerName.trim().split(' ').first;

    final number = await _nextOrderNumber(kitchen.id);
    final itemsTotal = lines.fold<double>(0, (s, l) => s + l.total);
    final fee = fulfillment == 'delivery' ? kitchen.deliveryFee : 0.0;
    final code = (1000 + math.Random.secure().nextInt(9000)).toString();
    final ref = _db.collection('orders').doc();
    final qty = lines.fold<int>(0, (s, l) => s + l.qty);
    // Came from this seller's QR code in the last 7 days → count the order.
    final qrRef = await QrLinkService.refFor(kitchen.id);

    await ref.set({
      'type': 'taste',
      'orderNumber': number,
      'chefId': kitchen.id,
      'chefName': kitchen.name,
      'kitchenImage': kitchen.image,
      'businessType': kitchen.businessType,
      if (kitchen.isDiscover) 'businessPillar': 'discover',
      'kitchenAddress': kitchen.addressLine,
      if (kitchen.lat != null) 'kitchenLat': kitchen.lat,
      if (kitchen.lng != null) 'kitchenLng': kitchen.lng,
      'customerId': user.uid,
      'customerName': customerName,
      'items': lines.map((l) => l.toMap()).toList(),
      // Fields read by the existing notification functions.
      'dishName': lines.map((l) => l.dish.name).join(', '),
      'quantity': qty,
      'itemsTotal': itemsTotal,
      'deliveryFee': fee,
      'total': itemsTotal + fee,
      'totalPrice': itemsTotal + fee,
      'currency': 'EUR',
      'fulfillment': fulfillment,
      if (fulfillment == 'delivery') 'deliveryAddress': deliveryAddress,
      'schedule': scheduledFor == null ? 'asap' : 'later',
      if (scheduledFor != null) 'scheduledFor': Timestamp.fromDate(scheduledFor),
      'note': note.trim(),
      'paymentMethod': paymentMethod,
      if (qrRef != null) 'qrRef': qrRef,
      'status': TasteOrderStatus.pending,
      'pickupCode': code,
      // Taste orders are menus: no stock to decrement and no "heart" review.
      'stockDecremented': true,
      'hasSentHeart': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Stream<TasteOrder?> watchOrder(String id) => _db
      .collection('orders')
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? TasteOrder.fromDoc(d) : null);

  Stream<List<TasteOrder>> watchKitchenOrders(String chefId) {
    // Every order addressed to this seller, whichever screen placed it
    // (cart checkout or a single dish page).
    return _db.collection('orders').where('chefId', isEqualTo: chefId).snapshots().map((s) {
      final list = s.docs
          .where((d) => d.data()['type'] != 'share' && d.data()['orderType'] != 'share')
          .map(TasteOrder.fromDoc)
          .toList();
      list.sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
      return list;
    });
  }

  Stream<List<TasteOrder>> watchMyOrders() {
    final u = uid;
    if (u == null) return Stream.value(const []);
    return _db.collection('orders').where('customerId', isEqualTo: u).snapshots().map((s) {
      final list = s.docs
          .where((d) => d.data()['type'] == 'taste')
          .map(TasteOrder.fromDoc)
          .toList();
      list.sort((a, b) => (b.createdAt ?? DateTime.now()).compareTo(a.createdAt ?? DateTime.now()));
      return list;
    });
  }

  Future<void> _update(String id, Map<String, dynamic> data) =>
      _db.collection('orders').doc(id).update({...data, 'updatedAt': FieldValue.serverTimestamp()});

  Future<void> acceptOrder(TasteOrder o, int? readyInMinutes) {
    final data = <String, dynamic>{
      'status': TasteOrderStatus.accepted,
      'acceptedAt': FieldValue.serverTimestamp(),
    };
    if (readyInMinutes != null) {
      data['readyAt'] = Timestamp.fromDate(DateTime.now().add(Duration(minutes: readyInMinutes)));
    }
    return _update(o.id, data);
  }

  /// Seller started cooking the accepted order.
  Future<void> startPreparing(TasteOrder o) => _update(o.id, {
        'status': TasteOrderStatus.preparing,
        'preparingAt': FieldValue.serverTimestamp(),
      });

  Future<void> declineOrder(TasteOrder o, {String by = 'chef'}) => _update(o.id, {
        'status': TasteOrderStatus.cancelled,
        'cancelledBy': by,
        'cancelledAt': FieldValue.serverTimestamp(),
        if (by == 'chef') 'cancellationReason': 'Declined by the kitchen',
      });

  Future<void> addMinutes(TasteOrder o, int minutes) {
    final base = o.readyAt ?? DateTime.now();
    return _update(o.id, {'readyAt': Timestamp.fromDate(base.add(Duration(minutes: minutes)))});
  }

  Future<void> markReady(TasteOrder o) => _update(o.id, {
        'status': TasteOrderStatus.ready,
        'readyMarkedAt': FieldValue.serverTimestamp(),
      });

  /// Completes the order. The customer confirms it once they have the food.
  Future<void> markPickedUp(TasteOrder o, {String by = 'customer'}) => _update(o.id, {
        'status': TasteOrderStatus.completed,
        'completedAt': FieldValue.serverTimestamp(),
        'completedBy': by,
      });

  Future<void> markNotPickedUp(TasteOrder o) => _update(o.id, {
        'status': TasteOrderStatus.notPickedUp,
        'completedAt': FieldValue.serverTimestamp(),
      });

  Future<void> sendReview({
    required TasteOrder order,
    required int rating,
    required List<String> tags,
    required String text,
  }) async {
    final u = uid;
    if (u == null) return;
    await _db.collection('reviews').doc('taste_${order.id}').set({
      'type': 'taste',
      'userID': u,
      'chefId': order.chefId,
      'orderId': order.id,
      'rating': rating,
      'tags': tags,
      'comment': text.trim(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    await _update(order.id, {'reviewed': true});
  }
}

/// In-memory cart. One order = one kitchen.
class TasteCart extends ChangeNotifier {
  TasteCart._();
  static final instance = TasteCart._();

  TasteKitchen? kitchen;
  final List<CartLine> lines = [];
  String note = '';

  int get count => lines.fold(0, (s, l) => s + l.qty);
  double get total => lines.fold(0, (s, l) => s + l.total);
  bool get isEmpty => lines.isEmpty;

  bool isFromOtherKitchen(TasteKitchen k) => kitchen != null && kitchen!.id != k.id && lines.isNotEmpty;

  void add(TasteKitchen k, TasteDish dish, {DishOption? size, int qty = 1, String note = ''}) {
    if (isFromOtherKitchen(k)) clear(notify: false);
    kitchen = k;
    final line = CartLine(dish: dish, size: size, qty: qty, note: note.trim());
    final existing = lines.where((l) => l.key == line.key);
    if (existing.isNotEmpty) {
      existing.first.qty += qty;
    } else {
      lines.add(line);
    }
    notifyListeners();
  }

  void setQty(CartLine line, int qty) {
    if (qty <= 0) {
      lines.remove(line);
      if (lines.isEmpty) note = '';
    } else {
      line.qty = qty;
    }
    notifyListeners();
  }

  void refreshKitchen(TasteKitchen k) {
    if (kitchen?.id == k.id) kitchen = k;
  }

  void clear({bool notify = true}) {
    lines.clear();
    kitchen = null;
    note = '';
    if (notify) notifyListeners();
  }
}
