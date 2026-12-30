// ─────────────────────────────────────────
// Taste models: kitchens (restaurants / bakeries), menu dishes, orders.
// Kitchens are `users` docs synced by the business onboarding.
// Dishes are `dishes` docs (chefID = kitchen uid).
// Orders are `orders` docs with `type: 'taste'`.
// ─────────────────────────────────────────

import 'dart:math' as math;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';

const kTasteBusinessTypes = {'cultural_restaurant', 'bakery'};

/// Discover businesses (farm, beekeeper, producer, shop). They use the same
/// seller dashboard as Taste kitchens but are not listed on the Taste page.
const kDiscoverBusinessTypes = {'farm', 'beekeeper', 'producer', 'shop', 'artisanal'};

/// Default menu sections per business family.
const kRestaurantSections = ['starters', 'mains', 'desserts', 'soft_drinks'];
const kBakerySections = ['bread', 'pastries', 'cakes_sweets', 'savoury'];
const kShopSections = ['products'];

/// Normalizes legacy/duplicate menu section keys to a single canonical key.
String normalizeMenuSectionKey(String raw) {
  final k = raw.trim();
  if (k.isEmpty) return 'mains';
  switch (k.toLowerCase()) {
    case 'main_course':
    case 'main':
    case 'mains':
    case 'meal':
    case 'meals':
    case 'dish':
    case 'dishes':
      return 'mains';
    case 'dessert':
    case 'desserts':
      return 'desserts';
    case 'starter':
    case 'starters':
    case 'appetizer':
    case 'appetizers':
      return 'starters';
    case 'soft_drink':
    case 'soft_drinks':
    case 'drink':
    case 'drinks':
    case 'beverage':
    case 'beverages':
      return 'soft_drinks';
    case 'snack':
    case 'snacks':
      return 'snacks';
    case 'pastry':
    case 'pastries':
      return 'pastries';
    case 'bread':
    case 'breads':
      return 'bread';
    case 'cake':
    case 'cakes':
    case 'sweet':
    case 'sweets':
    case 'cakes_sweets':
      return 'cakes_sweets';
    case 'savory':
    case 'savoury':
      return 'savoury';
    default:
      return k;
  }
}

/// Label of a built-in section key. Custom sections (no translation) show a
/// clean human-readable name instead of raw snake_case.
String sectionLabel(String key) {
  final canon = normalizeMenuSectionKey(key);
  for (final k in ['menu_sec_$canon', 'discover_$canon', 'menu_sec_$key', 'discover_$key']) {
    final t = k.tr();
    if (t != k) return t;
  }
  final words = key.replaceAll('_', ' ').trim();
  if (words.isEmpty) return key;
  return words[0].toUpperCase() + words.substring(1);
}

/// Kitchen wording for restaurants / bakeries, "business" wording for the
/// other sellers: returns `${key}_biz` for Discover businesses.
String bizKey(String key, bool isDiscover) => isDiscover ? '${key}_biz' : key;

bool isDiscoverBusiness(Map<String, dynamic> u) {
  final type = (u['businessType'] ?? '').toString();
  final pillar = (u['businessPillar'] ?? '').toString();
  return pillar == 'discover' || kDiscoverBusinessTypes.contains(type);
}

/// Minutes a kitchen has to accept a new order.
const kAcceptWindowMinutes = 10;

/// Extra preparation minutes while a kitchen is "busy".
const kBusyExtraMinutes = 15;

bool isTasteBusiness(Map<String, dynamic> u) {
  final type = (u['businessType'] ?? '').toString();
  final pillar = (u['businessPillar'] ?? '').toString();
  return pillar == 'taste' || kTasteBusinessTypes.contains(type);
}

double _d(dynamic v, [double fallback = 0]) {
  if (v is num) return v.toDouble();
  return double.tryParse(v?.toString() ?? '') ?? fallback;
}

int _i(dynamic v, [int fallback = 0]) {
  if (v is num) return v.toInt();
  return int.tryParse(v?.toString() ?? '') ?? fallback;
}

List<String> _sl(dynamic v) =>
    v is List ? v.map((e) => e.toString()).where((e) => e.isNotEmpty).toList() : <String>[];

DateTime? _dt(dynamic v) {
  if (v is Timestamp) return v.toDate();
  if (v is String) return DateTime.tryParse(v);
  return null;
}

String todayKey([DateTime? now]) => DateFormat('yyyy-MM-dd').format(now ?? DateTime.now());

/// Great-circle distance in km.
double haversineKm(double lat1, double lng1, double lat2, double lng2) {
  const r = 6371.0;
  final dLat = (lat2 - lat1) * math.pi / 180;
  final dLng = (lng2 - lng1) * math.pi / 180;
  final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(lat1 * math.pi / 180) *
          math.cos(lat2 * math.pi / 180) *
          math.sin(dLng / 2) *
          math.sin(dLng / 2);
  return 2 * r * math.asin(math.sqrt(a));
}

abstract final class StoreStatus {
  static const open = 'open';
  static const busy = 'busy';
  static const paused = 'paused';
}

class TasteKitchen {
  final String id;
  final String name;
  final String businessType;
  final List<String> cuisines;
  final String image;
  final String cover;
  final String bio;
  final bool verified;
  final double rating;
  final int reviewCount;
  final Map<String, dynamic>? address;
  final bool offersPickup;
  final bool offersDelivery;
  final double deliveryRadiusKm;
  final double deliveryFee;
  final double minOrder;
  final List<String> openDays;
  final String openFrom;
  final String openTo;
  final List<String> payments;
  final String storeStatus;
  final bool followHours;
  final int prepMinutes;
  final DateTime? approvedAt;
  final Map<String, dynamic> raw;

  TasteKitchen({
    required this.id,
    required this.name,
    required this.businessType,
    required this.cuisines,
    required this.image,
    required this.cover,
    required this.bio,
    required this.verified,
    required this.rating,
    required this.reviewCount,
    required this.address,
    required this.offersPickup,
    required this.offersDelivery,
    required this.deliveryRadiusKm,
    required this.deliveryFee,
    required this.minOrder,
    required this.openDays,
    required this.openFrom,
    required this.openTo,
    required this.payments,
    required this.storeStatus,
    required this.followHours,
    required this.prepMinutes,
    required this.approvedAt,
    required this.raw,
  });

  factory TasteKitchen.fromMap(String id, Map<String, dynamic> m) {
    final addr = m['pickupAddress'] ?? m['exactLocation'] ?? m['defaultAddress'];
    String status = (m['storeStatus'] ?? '').toString();
    if (status.isEmpty) {
      status = m['acceptingOrders'] == false ? StoreStatus.paused : StoreStatus.open;
    }
    final cuisines = _sl(m['cuisines']);
    if (cuisines.isEmpty && (m['cuisine'] ?? '').toString().isNotEmpty) {
      cuisines.add(m['cuisine'].toString());
    }
    return TasteKitchen(
      id: id,
      name: (m['businessName'] ?? m['chefName'] ?? m['name'] ?? '').toString(),
      businessType: (m['businessType'] ?? 'cultural_restaurant').toString(),
      cuisines: cuisines,
      image: (m['image'] ?? m['profileImage'] ?? '').toString(),
      cover: (m['cover'] ?? '').toString(),
      bio: (m['bio'] ?? '').toString(),
      verified: m['isVerified'] == true || m['businessApproved'] == true,
      rating: _d(m['rating']),
      reviewCount: _i(m['reviewCount'] ?? m['reviewsCount']),
      address: addr is Map ? Map<String, dynamic>.from(addr) : null,
      offersPickup: m['offersPickup'] != false,
      offersDelivery: m['offersDelivery'] == true,
      deliveryRadiusKm: _d(m['deliveryRadiusKm'], 5),
      deliveryFee: _d(m['deliveryFee']),
      minOrder: _d(m['minOrder']),
      openDays: _sl(m['openDays']),
      openFrom: (m['openFrom'] ?? '').toString(),
      openTo: (m['openTo'] ?? '').toString(),
      payments: _sl(m['acceptedPayments']),
      storeStatus: status,
      followHours: m['followHours'] != false,
      prepMinutes: _i(m['prepMinutes'], 20),
      approvedAt: _dt(m['businessApprovedAt'] ?? m['chefSince']),
      raw: m,
    );
  }

  bool get isBakery => businessType == 'bakery';
  bool get isDiscover =>
      raw['businessPillar'] == 'discover' || kDiscoverBusinessTypes.contains(businessType);

  /// Title of the menu as chosen by the seller ("Menu", "Products", ...).
  String get menuTitle {
    final t = (raw['menuTitle'] ?? '').toString().trim();
    if (t.isNotEmpty) return t;
    return isDiscover ? 'ts_products'.tr() : 'ts_tab_menu'.tr();
  }

  List<String> get defaultSections =>
      isDiscover ? kShopSections : (isBakery ? kBakerySections : kRestaurantSections);

  /// Ordered section keys (custom list from the seller, else defaults),
  /// normalized and deduplicated so legacy keys never create duplicate tabs.
  List<String> get sections {
    final custom = _sl(raw['menuSections']);
    final src = custom.isNotEmpty ? custom : defaultSections;
    final out = <String>[];
    for (final s in src) {
      final canon = normalizeMenuSectionKey(s);
      if (!out.contains(canon)) out.add(canon);
    }
    return out;
  }

  Map<String, String> get sectionNames {
    final m = raw['menuSectionNames'];
    if (m is! Map) return const {};
    return {
      for (final e in m.entries)
        if (e.value.toString().trim().isNotEmpty)
          normalizeMenuSectionKey(e.key.toString()): e.value.toString().trim(),
    };
  }

  /// Display name of a section: the seller's name if set, else the built-in label.
  String sectionName(String key) {
    final canon = normalizeMenuSectionKey(key);
    return sectionNames[canon] ?? sectionNames[key] ?? sectionLabel(canon);
  }

  /// Sections to show for a list of dishes: configured order first (only the
  /// ones with dishes unless [includeEmpty]), then any other categories found.
  List<String> sectionsFor(Iterable<String> present, {bool includeEmpty = false}) {
    final p = present.map(normalizeMenuSectionKey).toSet();
    final base = sections;
    return [
      ...base.where((s) => includeEmpty || p.contains(s)),
      ...p.where((s) => !base.contains(s)),
    ];
  }
  String get initial => name.trim().isNotEmpty ? name.trim().substring(0, 1).toUpperCase() : '?';

  double? get lat => _coord(true);
  double? get lng => _coord(false);

  double? _coord(bool isLat) {
    final a = address;
    if (a == null) return null;
    final c = a['coordinates'];
    if (c is GeoPoint) return isLat ? c.latitude : c.longitude;
    if (c is Map) return _d(isLat ? (c['latitude'] ?? c['lat']) : (c['longitude'] ?? c['lng']));
    final v = isLat ? (a['latitude'] ?? a['lat']) : (a['longitude'] ?? a['lng']);
    return v == null ? null : _d(v);
  }

  String get addressLine {
    final a = address;
    if (a == null) return '';
    final street = [a['streetName'], a['buildingNumber']]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .join(' ');
    final city = [a['postalCode'], a['city']]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .join(' ');
    final parts = [street, city].where((e) => e.isNotEmpty).toList();
    if (parts.isNotEmpty) return parts.join(', ');
    return (a['formattedAddress'] ?? '').toString();
  }

  String get streetLine {
    final a = address;
    if (a == null) return '';
    final street = [a['streetName'], a['buildingNumber']]
        .where((e) => e != null && e.toString().trim().isNotEmpty)
        .join(' ');
    return street.isNotEmpty ? street : addressLine;
  }

  double? distanceFrom(double? userLat, double? userLng) {
    if (userLat == null || userLng == null || lat == null || lng == null) return null;
    if (lat == 0 && lng == 0) return null;
    return haversineKm(userLat, userLng, lat!, lng!);
  }

  bool get hasHours => openDays.isNotEmpty && openFrom.contains(':') && openTo.contains(':');

  static int _mins(String hhmm) {
    final p = hhmm.split(':');
    return (int.tryParse(p[0]) ?? 0) * 60 + (int.tryParse(p.length > 1 ? p[1] : '0') ?? 0);
  }

  static const _dayKeys = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  bool withinHours([DateTime? at]) {
    if (!hasHours) return true;
    final now = at ?? DateTime.now();
    final from = _mins(openFrom);
    final to = _mins(openTo);
    final cur = now.hour * 60 + now.minute;
    final today = _dayKeys[now.weekday - 1];
    final yesterday = _dayKeys[(now.weekday + 5) % 7];
    if (to > from) return openDays.contains(today) && cur >= from && cur < to;
    // Closes after midnight.
    return (openDays.contains(today) && cur >= from) ||
        (openDays.contains(yesterday) && cur < to);
  }

  /// Whether customers can send an order right now.
  bool get isOpenNow {
    if (storeStatus == StoreStatus.paused) return false;
    if (followHours && !withinHours()) return false;
    return true;
  }

  bool get isBusy => storeStatus == StoreStatus.busy;

  int get currentPrepMinutes => prepMinutes + (isBusy ? kBusyExtraMinutes : 0);

  /// Next opening time label, e.g. "12:00" or "Tue 12:00". Null if unknown.
  String? nextOpenLabel() {
    if (!hasHours) return null;
    final now = DateTime.now();
    final from = _mins(openFrom);
    final cur = now.hour * 60 + now.minute;
    for (var add = 0; add < 8; add++) {
      final day = now.add(Duration(days: add));
      final key = _dayKeys[day.weekday - 1];
      if (!openDays.contains(key)) continue;
      if (add == 0 && cur >= from) continue;
      return add == 0 ? openFrom : '${'bo_day_${key.toLowerCase()}'.tr()} $openFrom';
    }
    return null;
  }

  bool get isNew {
    if (approvedAt == null) return reviewCount == 0;
    return DateTime.now().difference(approvedAt!).inDays < 21;
  }
}

class DishOption {
  final String label;
  final double extra;
  const DishOption(this.label, this.extra);

  Map<String, dynamic> toMap() => {'label': label, 'extra': extra};
  factory DishOption.fromMap(Map m) => DishOption((m['label'] ?? '').toString(), _d(m['extra']));
}

class TasteDish {
  final String id;
  final String chefId;
  final String name;
  final String description;
  final double price;
  final List<String> images;
  final String section;
  final String soldAs;
  final List<String> allergens;
  final bool isAvailable;
  final String soldOutOn;
  final bool popular;
  final List<DishOption> sizes;
  final Map<String, dynamic> diet;
  final String portionInfo;
  final DateTime? createdAt;

  TasteDish({
    required this.id,
    required this.chefId,
    required this.name,
    required this.description,
    required this.price,
    required this.images,
    required this.section,
    required this.soldAs,
    required this.allergens,
    required this.isAvailable,
    required this.soldOutOn,
    required this.popular,
    required this.sizes,
    required this.diet,
    required this.portionInfo,
    required this.createdAt,
  });

  factory TasteDish.fromDoc(DocumentSnapshot doc) {
    final m = (doc.data() as Map<String, dynamic>?) ?? {};
    final allergies = m['allergies'];
    final allergens = <String>[];
    if (allergies is Map) {
      allergies.forEach((k, v) {
        if (v == true) allergens.add(k.toString());
      });
    } else if (allergies is List) {
      allergens.addAll(allergies.map((e) => e.toString()));
    }
    final sizesRaw = m['sizes'];
    return TasteDish(
      id: doc.id,
      chefId: (m['chefID'] ?? m['chefId'] ?? '').toString(),
      name: (m['name'] ?? '').toString(),
      description: (m['description'] ?? '').toString(),
      price: _d(m['price']),
      images: _sl(m['imageURLs']),
      section: normalizeMenuSectionKey((m['category'] ?? 'mains').toString()),
      soldAs: (m['soldAs'] ?? 'portion').toString(),
      allergens: allergens,
      isAvailable: m['isAvailable'] != false,
      soldOutOn: (m['soldOutOn'] ?? '').toString(),
      popular: m['popular'] == true,
      sizes: sizesRaw is List
          ? sizesRaw.whereType<Map>().map(DishOption.fromMap).where((o) => o.label.isNotEmpty).toList()
          : const [],
      diet: m['dietaryOptions'] is Map ? Map<String, dynamic>.from(m['dietaryOptions']) : {},
      portionInfo: (m['portionInfo'] ?? '').toString(),
      createdAt: _dt(m['createdAt']),
    );
  }

  String get image => images.isNotEmpty ? images.first : '';

  /// Sold out for today only (comes back automatically tomorrow).
  bool get soldOutToday => !isAvailable && soldOutOn == todayKey();

  /// Customers can order: either available, or "sold out" was set on an earlier day.
  bool get orderable => isAvailable || (soldOutOn.isNotEmpty && soldOutOn != todayKey());
}

class CartLine {
  final TasteDish dish;
  final DishOption? size;
  int qty;
  String note;

  CartLine({required this.dish, this.size, this.qty = 1, this.note = ''});

  String get key => '${dish.id}|${size?.label ?? ''}|$note';
  double get unitPrice => dish.price + (size?.extra ?? 0);
  double get total => unitPrice * qty;

  Map<String, dynamic> toMap() => {
        'dishId': dish.id,
        'name': dish.name,
        'image': dish.image,
        if (size != null) 'size': size!.label,
        'unitPrice': unitPrice,
        'qty': qty,
        if (note.isNotEmpty) 'note': note,
      };
}

abstract final class TasteOrderStatus {
  static const pending = 'pending';
  static const accepted = 'accepted';
  static const preparing = 'preparing';
  static const ready = 'ready';
  static const completed = 'completed';
  static const cancelled = 'cancelled';
  static const notPickedUp = 'not_picked_up';

  static const active = {pending, accepted, preparing, ready};
}

class TasteOrderItem {
  final String dishId;
  final String name;
  final String image;
  final String size;
  final double unitPrice;
  final int qty;
  final String note;

  TasteOrderItem.fromMap(Map m)
      : dishId = (m['dishId'] ?? '').toString(),
        name = (m['name'] ?? '').toString(),
        image = (m['image'] ?? '').toString(),
        size = (m['size'] ?? '').toString(),
        unitPrice = _d(m['unitPrice']),
        qty = _i(m['qty'], 1),
        note = (m['note'] ?? '').toString();

  double get total => unitPrice * qty;
}

class TasteOrder {
  final String id;
  final int number;
  final String chefId;
  final String kitchenName;
  final String kitchenImage;
  final String kitchenAddress;
  final double? kitchenLat;
  final double? kitchenLng;
  final String customerId;
  final String customerName;
  final List<TasteOrderItem> items;
  final double itemsTotal;
  final double deliveryFee;
  final double total;
  final String fulfillment;
  final String deliveryAddress;
  final String schedule;
  final DateTime? scheduledFor;
  final String note;
  final String status;
  final String pickupCode;
  final DateTime? createdAt;
  final DateTime? acceptedAt;
  final DateTime? preparingAt;
  final DateTime? readyAt;
  final DateTime? readyMarkedAt;
  final DateTime? completedAt;
  final DateTime? cancelledAt;
  final String cancelledBy;
  final bool reviewed;
  final String paymentMethod;
  final String businessType;
  final String businessPillar;

  TasteOrder({
    required this.id,
    required this.number,
    required this.chefId,
    required this.kitchenName,
    required this.kitchenImage,
    required this.kitchenAddress,
    required this.kitchenLat,
    required this.kitchenLng,
    required this.customerId,
    required this.customerName,
    required this.items,
    required this.itemsTotal,
    required this.deliveryFee,
    required this.total,
    required this.fulfillment,
    required this.deliveryAddress,
    required this.schedule,
    required this.scheduledFor,
    required this.note,
    required this.status,
    required this.pickupCode,
    required this.createdAt,
    required this.acceptedAt,
    required this.readyAt,
    required this.readyMarkedAt,
    required this.completedAt,
    required this.cancelledAt,
    required this.cancelledBy,
    required this.reviewed,
    this.paymentMethod = 'cash',
    this.preparingAt,
    this.businessType = '',
    this.businessPillar = '',
  });

  /// Order from a farm / shop / producer (not a kitchen).
  bool get isDiscover => businessPillar == 'discover' || kDiscoverBusinessTypes.contains(businessType);

  factory TasteOrder.fromDoc(DocumentSnapshot doc) {
    final m = (doc.data() as Map<String, dynamic>?) ?? {};
    var items = m['items'] is List
        ? (m['items'] as List).whereType<Map>().map(TasteOrderItem.fromMap).toList()
        : <TasteOrderItem>[];
    // Single-dish orders (placed from a dish page) have no items list.
    if (items.isEmpty && (m['dishName'] ?? '').toString().isNotEmpty) {
      final q = _i(m['quantity'], 1);
      final t = _d(m['totalPrice'] ?? m['total']);
      items = [
        TasteOrderItem.fromMap({
          'dishId': m['dishId'],
          'name': m['dishName'],
          'image': m['dishImage'],
          'unitPrice': q > 0 ? t / q : t,
          'qty': q,
        }),
      ];
    }
    final rawStatus = (m['status'] ?? TasteOrderStatus.pending).toString();
    return TasteOrder(
      id: doc.id,
      number: _i(m['orderNumber']),
      chefId: (m['chefId'] ?? '').toString(),
      kitchenName: (m['chefName'] ?? '').toString(),
      kitchenImage: (m['kitchenImage'] ?? '').toString(),
      kitchenAddress: (m['kitchenAddress'] ?? '').toString(),
      kitchenLat: m['kitchenLat'] == null ? null : _d(m['kitchenLat']),
      kitchenLng: m['kitchenLng'] == null ? null : _d(m['kitchenLng']),
      customerId: (m['customerId'] ?? '').toString(),
      customerName: (m['customerName'] ?? '').toString(),
      items: items,
      itemsTotal: _d(m['itemsTotal'] ?? m['totalPrice'] ?? m['total']),
      deliveryFee: _d(m['deliveryFee']),
      total: _d(m['total'] ?? m['totalPrice']),
      fulfillment: (m['fulfillment'] ?? 'pickup').toString(),
      deliveryAddress: (m['deliveryAddress'] ?? '').toString(),
      schedule: (m['schedule'] ?? 'asap').toString(),
      scheduledFor: _dt(m['scheduledFor']),
      note: (m['note'] ?? '').toString(),
      status: switch (rawStatus) {
        // Older order flows use other words for the same steps.
        'accepted' || 'confirmed' || 'paid' => TasteOrderStatus.accepted,
        'rejected' || 'declined' => TasteOrderStatus.cancelled,
        _ => rawStatus,
      },
      pickupCode: (m['pickupCode'] ?? '').toString(),
      createdAt: _dt(m['createdAt']),
      acceptedAt: _dt(m['acceptedAt']),
      preparingAt: _dt(m['preparingAt']),
      readyAt: _dt(m['readyAt']),
      readyMarkedAt: _dt(m['readyMarkedAt']),
      completedAt: _dt(m['completedAt']),
      cancelledAt: _dt(m['cancelledAt']),
      cancelledBy: (m['cancelledBy'] ?? '').toString(),
      reviewed: m['reviewed'] == true,
      paymentMethod: (m['paymentMethod'] ?? 'cash').toString() == 'card' ? 'card' : 'cash',
      businessType: (m['businessType'] ?? '').toString(),
      businessPillar: (m['businessPillar'] ?? '').toString(),
    );
  }

  int get itemCount => items.fold(0, (s, i) => s + i.qty);
  bool get isDelivery => fulfillment == 'delivery';
  bool get isActive => TasteOrderStatus.active.contains(status);
  String get numberLabel => number > 0 ? '#$number' : '#${id.substring(0, 4).toUpperCase()}';

  DateTime? get acceptDeadline =>
      createdAt?.add(const Duration(minutes: kAcceptWindowMinutes));

  /// Pending but the kitchen did not answer in time (Taste only; Discover has no accept window).
  bool get isExpired {
    if (isDiscover || status != TasteOrderStatus.pending) return false;
    final d = acceptDeadline;
    return d != null && DateTime.now().isAfter(d);
  }

  String get itemNames => items.map((i) => i.name).join(' · ');
}

String hhmm(DateTime? t) => t == null ? '--:--' : DateFormat('HH:mm').format(t);
