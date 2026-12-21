// ─────────────────────────────────────────
// Screen: FollowListScreen
// Description: People connected through follows/{followerId_sellerId}.
//   • FollowListMode.following – sellers the current user follows
//     (customer side, with Unfollow).
//   • FollowListMode.followers – customers who follow the current seller
//     (seller dashboard, with Message).
// ─────────────────────────────────────────

import 'package:cached_network_image/cached_network_image.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/layout/seller/seller_profile_screen.dart';
import 'package:odlua/utils/services/chat_service.dart';

enum FollowListMode { following, followers }

class FollowListScreen extends StatefulWidget {
  final FollowListMode mode;
  const FollowListScreen({super.key, this.mode = FollowListMode.following});

  @override
  State<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends State<FollowListScreen> {
  final _db = FirebaseFirestore.instance;
  final _uid = FirebaseAuth.instance.currentUser?.uid;
  final Map<String, Map<String, dynamic>> _people = {};

  bool get _followers => widget.mode == FollowListMode.followers;

  late final Stream<QuerySnapshot<Map<String, dynamic>>>? _stream = _uid == null
      ? null
      : _db
          .collection('follows')
          .where(_followers ? 'sellerId' : 'followerId', isEqualTo: _uid)
          .snapshots();

  Future<void> _loadPeople(List<String> ids) async {
    final missing = ids.where((id) => !_people.containsKey(id)).toList();
    for (var i = 0; i < missing.length; i += 30) {
      final chunk = missing.sublist(i, (i + 30).clamp(0, missing.length));
      try {
        final s = await _db.collection('users').where(FieldPath.documentId, whereIn: chunk).get();
        for (final d in s.docs) {
          _people[d.id] = d.data();
        }
        for (final id in chunk) {
          _people.putIfAbsent(id, () => const {});
        }
      } catch (_) {
        for (final id in chunk) {
          _people.putIfAbsent(id, () => const {});
        }
      }
    }
    if (missing.isNotEmpty && mounted) setState(() {});
  }

  String _str(dynamic v) => (v ?? '').toString().trim();

  String _name(Map<String, dynamic> d) {
    final keys = _followers ? ['displayName', 'name'] : ['businessName', 'displayName', 'name'];
    for (final k in keys) {
      final v = _str(d[k]);
      if (v.isNotEmpty) return v;
    }
    return 'Odlua';
  }

  String _image(Map<String, dynamic> d) {
    for (final k in ['image', 'photoURL', 'profileImage']) {
      final v = _str(d[k]);
      if (v.isNotEmpty && v.startsWith('http')) return v;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final title = _followers ? 'my_followers'.tr() : 'following_tab'.tr();
    return Scaffold(
      backgroundColor: SpColors.cream,
      appBar: AppBar(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 20, color: SpColors.green)),
        centerTitle: true,
        backgroundColor: SpColors.cream,
        foregroundColor: SpColors.green,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: _stream == null
          ? _empty('sign_in_for_favorites'.tr(), Icons.lock_outline_rounded)
          : StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _stream,
              builder: (context, snap) {
                if (snap.hasError) return _empty('error_loading_favorites'.tr(), Icons.error_outline_rounded);
                if (!snap.hasData) {
                  return const Center(child: CircularProgressIndicator(color: SpColors.green, strokeWidth: 2.5));
                }
                final docs = snap.data!.docs.toList()
                  ..sort((a, b) {
                    final ta = a.data()['createdAt'], tb = b.data()['createdAt'];
                    if (ta is Timestamp && tb is Timestamp) return tb.compareTo(ta);
                    return 0;
                  });
                final ids = docs
                    .map((d) => _str(d.data()[_followers ? 'followerId' : 'sellerId']))
                    .where((id) => id.isNotEmpty)
                    .toList();
                if (ids.isEmpty) {
                  return _empty(
                    _followers ? 'no_followers'.tr() : 'no_following'.tr(),
                    _followers ? Icons.people_outline_rounded : Icons.person_add_alt_1_rounded,
                  );
                }
                _loadPeople(ids);
                return Column(
                  children: [
                    Padding(
                      padding: const EdgeInsetsDirectional.fromSTEB(20, 4, 20, 8),
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          _followers
                              ? 'slr_followers'.plural(ids.length, args: ['${ids.length}'])
                              : 'following_count'.plural(ids.length, args: ['${ids.length}']),
                          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w800, color: SpColors.text2),
                        ),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                        itemCount: ids.length,
                        itemBuilder: (_, i) => _row(ids[i], _people[ids[i]]),
                      ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _row(String id, Map<String, dynamic>? d) {
    final data = d ?? const <String, dynamic>{};
    final name = d == null ? '…' : _name(data);
    final image = _image(data);
    final pillar = _str(data['businessPillar']);
    final tint = SpTint.of(_followers || pillar.isEmpty ? 'share' : pillar);
    final verified = data['isVerified'] == true || data['verified'] == true;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: SpColors.paper,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: SpColors.line),
      ),
      child: Row(
        children: [
          InkWell(
            customBorder: const CircleBorder(),
            onTap: _followers ? null : () => _openSeller(id),
            child: Container(
              padding: const EdgeInsets.all(2),
              decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: tint.dot, width: 2)),
              child: CircleAvatar(
                radius: 22,
                backgroundColor: tint.bg,
                backgroundImage: image.isNotEmpty ? CachedNetworkImageProvider(image, maxWidth: 160) : null,
                child: image.isEmpty
                    ? Text(name.characters.first.toUpperCase(),
                        style: const TextStyle(fontWeight: FontWeight.w900, color: SpColors.green, fontSize: 16))
                    : null,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: InkWell(
              onTap: _followers ? null : () => _openSeller(id),
              child: Row(children: [
                Flexible(
                  child: Text(name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15.5, color: SpColors.green)),
                ),
                if (verified && !_followers) ...[
                  const SizedBox(width: 4),
                  const Icon(Icons.verified_rounded, color: SpColors.verified, size: 16),
                ],
              ]),
            ),
          ),
          const SizedBox(width: 8),
          if (_followers)
            _pill(
              icon: Icons.chat_bubble_outline_rounded,
              label: 'message'.tr(),
              filled: true,
              onTap: () => ChatService.navigateToChat(
                context: context,
                recipientId: id,
                recipientName: name,
                recipientImage: image.isEmpty ? null : image,
              ),
            )
          else
            _pill(
              icon: Icons.check_rounded,
              label: 'slr_following'.tr(),
              filled: false,
              onTap: () => _confirmUnfollow(id, name),
            ),
        ],
      ),
    );
  }

  void _openSeller(String id) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => ChefProfileScreen(chefId: id)));

  Future<void> _confirmUnfollow(String id, String name) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: SpColors.paper,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('unfollow_q'.tr(args: [name]),
            style: const TextStyle(fontWeight: FontWeight.w800, color: SpColors.green, fontSize: 18)),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: Text('cancel'.tr())),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text('unfollow'.tr(), style: const TextStyle(color: SpColors.danger, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (ok == true) await SellerService.instance.setFollow(id, false);
  }

  Widget _pill({required IconData icon, required String label, required bool filled, required VoidCallback onTap}) {
    return SizedBox(
      height: 44,
      child: Material(
        color: filled ? SpColors.green : SpColors.cream,
        shape: StadiumBorder(side: BorderSide(color: filled ? SpColors.green : SpColors.line, width: 1.4)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, size: 16, color: filled ? Colors.white : SpColors.green),
              const SizedBox(width: 6),
              Text(label,
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 13, color: filled ? Colors.white : SpColors.green)),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _empty(String message, IconData icon) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: SpColors.shareBg,
                shape: BoxShape.circle,
                border: Border.all(color: SpColors.line),
              ),
              child: Icon(icon, size: 38, color: SpColors.green),
            ),
            const SizedBox(height: 16),
            Text(message,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: SpColors.text2, height: 1.4)),
          ],
        ),
      ),
    );
  }
}
