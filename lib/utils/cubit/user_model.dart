// ─────────────────────────────────────────
// Model: UserModel
// Description: Dart model for the Firestore users collection document.
// Contains: fromMap, toMap, role, location, allergies
// ─────────────────────────────────────────

class UserModel {
  String? name;
  String? email;
  String? phone;
  String? uID;
  String? image;
  String? cover;
  String? bio;
  /// 'customer' or 'seller'. A seller is an approved business.
  String userType;
  bool isEmailVerified;
  bool isOrganization;
  String? organizationName;
  bool hideAddressTitle;
  String? businessType; // 'home_chef', 'bakery', 'cultural_restaurant', 'sharing'
  // Read-only (set by the business onboarding); not written back by toMap().
  String? businessPillar;
  bool businessApproved;
  String? businessName;
  String? cuisine;
  String? operatingSchedule;
  String? nextAvailable;
  String? pickupMinutes;
  List<String>? acceptedPayments;
  List<String>? spokenLanguages;
  bool isVerified;
  bool isPremium;
  int ordersCompletedCount;
  double rating;
  int reviewsCount;

  UserModel({
    this.name,
    this.email,
    this.phone,
    this.uID,
    this.image,
    this.cover,
    this.bio,
    this.isEmailVerified = false,
    this.userType = 'customer',
    this.isOrganization = false,
    this.organizationName,
    this.hideAddressTitle = false,
    this.businessType,
    this.businessPillar,
    this.businessApproved = false,
    this.businessName,
    this.cuisine,
    this.operatingSchedule,
    this.nextAvailable,
    this.pickupMinutes,
    this.acceptedPayments,
    this.spokenLanguages,
    this.isVerified = false,
    this.isPremium = false,
    this.ordersCompletedCount = 0,
    this.rating = 5.0,
    this.reviewsCount = 0,
  });

  // Convert JSON to UserModel
  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      name: json['name'] ?? "No Name",
      email: json['email'] ?? "No Email",
      phone: json['phone'] ?? "No Phone",
      uID: json['uID'] ?? "",
      image: json['image'] ?? "default_image.png",
      cover: json['cover'] ?? "",
      bio: json['bio'] ?? "No bio available",
      isEmailVerified: json['isEmailVerified'] ?? false,
      userType: json['businessApproved'] == true ? 'seller' : 'customer',
      isOrganization: json['isOrganization'] ?? false,
      organizationName: json['organizationName'] as String?,
      hideAddressTitle: json['hideAddressTitle'] ?? false,
      businessType: json['businessType'] as String?,
      businessPillar: json['businessPillar'] as String?,
      businessApproved: json['businessApproved'] == true,
      businessName: json['businessName'] as String?,
      cuisine: json['cuisine'] as String?,
      operatingSchedule: json['operatingSchedule'] as String?,
      nextAvailable: json['nextAvailable'] as String?,
      pickupMinutes: json['pickupMinutes'] as String?,
      acceptedPayments: (json['acceptedPayments'] as List?)?.map((e) => e.toString()).toList(),
      spokenLanguages: (json['spokenLanguages'] as List?)?.map((e) => e.toString()).toList(),
      isVerified: json['isVerified'] ?? false,
      isPremium: json['isPremium'] ?? false,
      ordersCompletedCount: (json['ordersCompletedCount'] is num) ? (json['ordersCompletedCount'] as num).toInt() : 0,
      rating: (json['rating'] is num) ? (json['rating'] as num).toDouble() : 5.0,
      reviewsCount: (json['reviewsCount'] is num) ? (json['reviewsCount'] as num).toInt() : 0,
    );
  }

  // Convert UserModel to Map
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'phone': phone,
      'uID': uID,
      'image': image,
      'cover': cover,
      'bio': bio,
      'isEmailVerified': isEmailVerified,
      'userType': userType,
      'isOrganization': isOrganization,
      'organizationName': organizationName,
      'hideAddressTitle': hideAddressTitle,
      'businessType': businessType,
      'businessName': businessName,
      'cuisine': cuisine,
      'operatingSchedule': operatingSchedule,
      'nextAvailable': nextAvailable,
      'pickupMinutes': pickupMinutes,
      'acceptedPayments': acceptedPayments,
      'spokenLanguages': spokenLanguages,
      'isVerified': isVerified,
      'isPremium': isPremium,
      'ordersCompletedCount': ordersCompletedCount,
      'rating': rating,
      'reviewsCount': reviewsCount,
    };
  }

  /// Approved business (Taste or Discover pillar).
  bool get isSeller => businessApproved;

  /// Display name: organization name if org, personal name otherwise
  String get displayName =>
      (isOrganization && organizationName != null && organizationName!.isNotEmpty)
          ? organizationName!
          : (name ?? 'User');
}