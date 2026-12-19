// ─────────────────────────────────────────
// Model: ChefStory
// Description: Instagram-style 24-hour daily story for chefs and restaurants.
// Contains: fromFirestore, toMap, expiration checks
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';

class ChefStory {
  final String id;
  final String chefId;
  final String chefName;
  final String chefAvatar;
  final String cuisine;
  final String category;
  final String mediaUrl;
  final String caption;
  final Timestamp createdAt;
  final Timestamp expiresAt;
  final int likesCount;
  final List<String> viewedBy;

  ChefStory({
    required this.id,
    required this.chefId,
    required this.chefName,
    required this.chefAvatar,
    this.cuisine = '',
    this.category = '',
    required this.mediaUrl,
    this.caption = '',
    required this.createdAt,
    required this.expiresAt,
    this.likesCount = 0,
    this.viewedBy = const [],
  });

  bool get isLocalMedia => mediaUrl.startsWith('assets/');

  bool get isVideo {
    final path = Uri.tryParse(mediaUrl)?.path.toLowerCase() ??
        mediaUrl.toLowerCase();
    return path.endsWith('.mp4') ||
        path.endsWith('.mov') ||
        path.endsWith('.m4v') ||
        path.endsWith('.webm');
  }

  bool get isShowcaseStory => chefId.trim().isEmpty && category.isNotEmpty;

  /// Check if story is still active (within 24 hours)
  bool get isExpired => DateTime.now().isAfter(expiresAt.toDate());

  /// Time ago formatted string (e.g. "2h ago")
  String get timeAgo {
    final diff = DateTime.now().difference(createdAt.toDate());
    if (diff.inMinutes < 60) {
      return '${diff.inMinutes}m ago';
    } else if (diff.inHours < 24) {
      return '${diff.inHours}h ago';
    } else {
      return '${diff.inDays}d ago';
    }
  }

  factory ChefStory.fromFirestore(DocumentSnapshot doc) {
    final data = doc.data() as Map<String, dynamic>? ?? {};
    final created = data['createdAt'] is Timestamp
        ? data['createdAt'] as Timestamp
        : Timestamp.now();
    final expires = data['expiresAt'] is Timestamp
        ? data['expiresAt'] as Timestamp
        : Timestamp.fromDate(created.toDate().add(const Duration(hours: 24)));

    return ChefStory(
      id: doc.id,
      chefId: data['chefId']?.toString() ?? '',
      chefName: data['chefName']?.toString() ?? 'Chef',
      chefAvatar: data['chefAvatar']?.toString() ?? '',
      cuisine: data['cuisine']?.toString() ?? '',
      category: data['category']?.toString() ?? '',
      mediaUrl: data['mediaUrl']?.toString() ?? '',
      caption: data['caption']?.toString() ?? '',
      createdAt: created,
      expiresAt: expires,
      likesCount: (data['likesCount'] is num) ? (data['likesCount'] as num).toInt() : 0,
      viewedBy: (data['viewedBy'] is List)
          ? (data['viewedBy'] as List).map((e) => e.toString()).toList()
          : [],
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'chefId': chefId,
      'chefName': chefName,
      'chefAvatar': chefAvatar,
      'cuisine': cuisine,
      'category': category,
      'mediaUrl': mediaUrl,
      'caption': caption,
      'createdAt': createdAt,
      'expiresAt': expiresAt,
      'likesCount': likesCount,
      'viewedBy': viewedBy,
    };
  }
}
