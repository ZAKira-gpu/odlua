// ─────────────────────────────────────────
// Service: BusinessApplicationService
// Description: Draft / submit / watch the Taste & Discover business
//              application stored at `business_applications/{uid}`.
//              Documents are uploaded to Storage under
//              `business_documents/{uid}/{docKey}_{timestamp}.{ext}`.
// ─────────────────────────────────────────

import 'dart:typed_data';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';

/// Status values of an application.
abstract final class BusinessAppStatus {
  static const draft = 'draft';
  static const underReview = 'under_review';
  static const approved = 'approved';
  static const rejected = 'rejected';
}

/// Business families shown on the intro screen.
abstract final class BusinessPillar {
  static const taste = 'taste';
  static const discover = 'discover';
}

class BusinessTypeOption {
  final String id;
  final String pillar;
  final String emoji;
  final String titleKey;
  final String subtitleKey;

  /// Home chef is only available in some countries (not in Germany).
  final bool restricted;

  const BusinessTypeOption({
    required this.id,
    required this.pillar,
    required this.emoji,
    required this.titleKey,
    required this.subtitleKey,
    this.restricted = false,
  });
}

const List<BusinessTypeOption> kBusinessTypes = [
  BusinessTypeOption(
    id: 'cultural_restaurant',
    pillar: BusinessPillar.taste,
    emoji: '🍽️',
    titleKey: 'bo_type_restaurant',
    subtitleKey: 'bo_type_restaurant_sub',
  ),
  BusinessTypeOption(
    id: 'bakery',
    pillar: BusinessPillar.taste,
    emoji: '🥐',
    titleKey: 'bo_type_bakery',
    subtitleKey: 'bo_type_bakery_sub',
  ),
  BusinessTypeOption(
    id: 'home_chef',
    pillar: BusinessPillar.taste,
    emoji: '🧑‍🍳',
    titleKey: 'bo_type_home_chef',
    subtitleKey: 'bo_type_home_chef_sub',
    restricted: true,
  ),
  BusinessTypeOption(
    id: 'farm',
    pillar: BusinessPillar.discover,
    emoji: '🌾',
    titleKey: 'bo_type_farm',
    subtitleKey: 'bo_type_farm_sub',
  ),
  BusinessTypeOption(
    id: 'beekeeper',
    pillar: BusinessPillar.discover,
    emoji: '🐝',
    titleKey: 'bo_type_beekeeper',
    subtitleKey: 'bo_type_beekeeper_sub',
  ),
  BusinessTypeOption(
    id: 'producer',
    pillar: BusinessPillar.discover,
    emoji: '🫒',
    titleKey: 'bo_type_producer',
    subtitleKey: 'bo_type_producer_sub',
  ),
  BusinessTypeOption(
    id: 'shop',
    pillar: BusinessPillar.discover,
    emoji: '🏪',
    titleKey: 'bo_type_shop',
    subtitleKey: 'bo_type_shop_sub',
  ),
];

BusinessTypeOption? businessTypeById(String? id) {
  for (final t in kBusinessTypes) {
    if (t.id == id) return t;
  }
  return null;
}

/// A required document for review.
class RequiredDocument {
  final String key;
  final String titleKey;
  final String subtitleKey;
  const RequiredDocument(this.key, this.titleKey, this.subtitleKey);
}

/// The document list depends on the business type (and later on country).
List<RequiredDocument> requiredDocumentsFor(String businessType) {
  const registration = RequiredDocument(
    'business_registration',
    'bo_doc_registration',
    'bo_doc_registration_sub',
  );
  const foodReg = RequiredDocument(
    'food_registration',
    'bo_doc_food',
    'bo_doc_food_sub',
  );
  const id = RequiredDocument('owner_id', 'bo_doc_id', 'bo_doc_id_sub');

  switch (businessType) {
    case 'shop':
      return const [registration, foodReg, id];
    case 'farm':
    case 'beekeeper':
    case 'producer':
      return const [registration, foodReg, id];
    default:
      return const [registration, foodReg, id];
  }
}

/// Mutable in-memory model of the application.
class BusinessApplication {
  String pillar;
  String businessType;
  String businessName;
  String ownerName;
  String phone;
  String email;
  Map<String, dynamic>? address; // StructuredAddress.toFirestore()
  String? addressText;
  List<String> cuisines;

  bool pickup;
  bool delivery;
  double deliveryRadiusKm;
  double deliveryFee;
  double minOrder;
  List<String> openDays;
  String openFrom;
  String openTo;
  List<String> payments;

  /// docKey -> {url, name, uploadedAt}
  Map<String, Map<String, dynamic>> documents;

  bool acceptedTerms;
  bool acceptedFoodSafety;
  bool acceptedFees;

  String status;
  int step;

  BusinessApplication({
    this.pillar = BusinessPillar.taste,
    this.businessType = 'cultural_restaurant',
    this.businessName = '',
    this.ownerName = '',
    this.phone = '',
    this.email = '',
    this.address,
    this.addressText,
    List<String>? cuisines,
    this.pickup = true,
    this.delivery = false,
    this.deliveryRadiusKm = 5,
    this.deliveryFee = 2,
    this.minOrder = 15,
    List<String>? openDays,
    this.openFrom = '12:00',
    this.openTo = '22:30',
    List<String>? payments,
    Map<String, Map<String, dynamic>>? documents,
    this.acceptedTerms = false,
    this.acceptedFoodSafety = false,
    this.acceptedFees = false,
    this.status = BusinessAppStatus.draft,
    this.step = 0,
  })  : cuisines = cuisines ?? ['region_north_africa'],
        openDays = openDays ?? ['Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'],
        payments = payments ?? ['cash', 'card'],
        documents = documents ?? {};

  Map<String, dynamic> toMap() => {
        'pillar': pillar,
        'businessType': businessType,
        'businessName': businessName,
        'ownerName': ownerName,
        'phone': phone,
        'email': email,
        'address': address,
        'addressText': addressText,
        'cuisines': cuisines,
        'pickup': pickup,
        'delivery': delivery,
        'deliveryRadiusKm': deliveryRadiusKm,
        'deliveryFee': deliveryFee,
        'minOrder': minOrder,
        'openDays': openDays,
        'openFrom': openFrom,
        'openTo': openTo,
        'payments': payments,
        'documents': documents,
        'acceptedTerms': acceptedTerms,
        'acceptedFoodSafety': acceptedFoodSafety,
        'acceptedFees': acceptedFees,
        'status': status,
        'step': step,
      };

  factory BusinessApplication.fromMap(Map<String, dynamic> m) {
    List<String> strList(dynamic v, List<String> fallback) =>
        v is List ? v.map((e) => e.toString()).toList() : fallback;
    double d(dynamic v, double f) => v is num ? v.toDouble() : f;

    final docs = <String, Map<String, dynamic>>{};
    final rawDocs = m['documents'];
    if (rawDocs is Map) {
      rawDocs.forEach((k, v) {
        if (v is Map) docs[k.toString()] = Map<String, dynamic>.from(v);
      });
    }

    return BusinessApplication(
      pillar: (m['pillar'] ?? BusinessPillar.taste).toString(),
      businessType: (m['businessType'] ?? 'cultural_restaurant').toString(),
      businessName: (m['businessName'] ?? '').toString(),
      ownerName: (m['ownerName'] ?? '').toString(),
      phone: (m['phone'] ?? '').toString(),
      email: (m['email'] ?? '').toString(),
      address: m['address'] is Map
          ? Map<String, dynamic>.from(m['address'] as Map)
          : null,
      addressText: m['addressText']?.toString(),
      cuisines: strList(m['cuisines'], ['region_north_africa']),
      pickup: m['pickup'] != false,
      delivery: m['delivery'] == true,
      deliveryRadiusKm: d(m['deliveryRadiusKm'], 5),
      deliveryFee: d(m['deliveryFee'], 2),
      minOrder: d(m['minOrder'], 15),
      openDays: strList(
          m['openDays'], ['Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']),
      openFrom: (m['openFrom'] ?? '12:00').toString(),
      openTo: (m['openTo'] ?? '22:30').toString(),
      payments: strList(m['payments'], ['cash', 'card']),
      documents: docs,
      acceptedTerms: m['acceptedTerms'] == true,
      acceptedFoodSafety: m['acceptedFoodSafety'] == true,
      acceptedFees: m['acceptedFees'] == true,
      status: (m['status'] ?? BusinessAppStatus.draft).toString(),
      step: (m['step'] is num) ? (m['step'] as num).toInt() : 0,
    );
  }
}

class BusinessApplicationService {
  BusinessApplicationService._();
  static final BusinessApplicationService instance =
      BusinessApplicationService._();

  final _db = FirebaseFirestore.instance;

  /// Whether the entry point is visible.
  ///
  /// Launch market is Germany: only users with a +49 phone number.
  /// TODO(launch): set [kOpenForTesting] to false before release.
  static const bool kOpenForTesting = true;

  static bool isEligible(Map<String, dynamic>? userData) {
    if (kOpenForTesting) return true;
    final phone = (userData?['phone'] ??
            FirebaseAuth.instance.currentUser?.phoneNumber ??
            '')
        .toString()
        .replaceAll(' ', '');
    return phone.startsWith('+49') || phone.startsWith('0049');
  }

  String? get _uid => FirebaseAuth.instance.currentUser?.uid;

  DocumentReference<Map<String, dynamic>>? get _ref =>
      _uid == null ? null : _db.collection('business_applications').doc(_uid);

  Future<BusinessApplication?> load() async {
    final ref = _ref;
    if (ref == null) return null;
    final snap = await ref.get();
    if (!snap.exists || snap.data() == null) return null;
    return BusinessApplication.fromMap(snap.data()!);
  }

  Stream<BusinessApplication?> watch() {
    final ref = _ref;
    if (ref == null) return const Stream.empty();
    return ref.snapshots().map((s) =>
        s.exists && s.data() != null ? BusinessApplication.fromMap(s.data()!) : null);
  }

  Future<void> saveDraft(BusinessApplication app) async {
    final ref = _ref;
    if (ref == null) return;
    await ref.set({
      ...app.toMap(),
      'uid': _uid,
      'status': BusinessAppStatus.draft,
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> submit(BusinessApplication app) async {
    final ref = _ref;
    if (ref == null) throw StateError('not_signed_in');
    app.status = BusinessAppStatus.underReview;
    await ref.set({
      ...app.toMap(),
      'uid': _uid,
      'status': BusinessAppStatus.underReview,
      'submittedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Uploads a document and returns its metadata map.
  Future<Map<String, dynamic>> uploadDocument({
    required String docKey,
    required Uint8List bytes,
    required String fileName,
  }) async {
    final uid = _uid;
    if (uid == null) throw StateError('not_signed_in');
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : 'jpg';
    final contentType = switch (ext) {
      'pdf' => 'application/pdf',
      'png' => 'image/png',
      'heic' => 'image/heic',
      'webp' => 'image/webp',
      _ => 'image/jpeg',
    };
    final ref = FirebaseStorage.instance
        .ref()
        .child('business_documents')
        .child(uid)
        .child('${docKey}_${DateTime.now().millisecondsSinceEpoch}.$ext');
    await ref.putData(bytes, SettableMetadata(contentType: contentType));
    final url = await ref.getDownloadURL();
    return {
      'url': url,
      'path': ref.fullPath,
      'name': fileName,
      'contentType': contentType,
      'uploadedAt': DateTime.now().toIso8601String(),
    };
  }
}
