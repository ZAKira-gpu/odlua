// ─────────────────────────────────────────
// Screen: SellerSharesScreen
// Description: Full list of surplus / free Share items posted by this
//              approved business, opened from "Your Shared Items" in the
//              dashboard's Offers & Promotion tab.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/layout/taste/taste_widgets.dart';

bool isSellerShareDoc(Map<String, dynamic> d) =>
    d['isEndOfDayBox'] != true &&
    (d['isSharing'] == true ||
        (d['category'] ?? '').toString().toLowerCase() == 'share' ||
        const {'donate', 'exchange'}.contains((d['availabilityType'] ?? '').toString().toLowerCase()));

class SellerSharesScreen extends StatelessWidget {
  final String uid;
  const SellerSharesScreen({super.key, required this.uid});

  Future<void> _setActive(BuildContext context, String id, bool active) async {
    await FirebaseFirestore.instance.collection('dishes').doc(id).update({
      'isAvailable': active,
      'isHidden': !active,
      if (active) 'autoDeactivatedAt': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text((active ? 'share_resumed' : 'share_stopped').tr())),
      );
    }
  }

  String _imageOf(Map<String, dynamic> d) {
    final urls = d['imageURLs'] ?? d['images'];
    if (urls is List) {
      for (final u in urls) {
        final s = u?.toString().trim() ?? '';
        if (s.startsWith('http')) return s;
      }
    }
    for (final k in const ['imageUrl', 'image', 'photoUrl']) {
      final s = d[k]?.toString().trim() ?? '';
      if (s.startsWith('http')) return s;
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: BoColors.bg,
      body: SafeArea(
        child: Column(
          children: [
            TsTopBar(title: 'ts_my_shares'.tr(), centerTitle: true),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('dishes')
                    .where('chefID', isEqualTo: uid)
                    .snapshots(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting && !snap.hasData) {
                    return const Center(child: CircularProgressIndicator(color: BoColors.green));
                  }
                  final docs = (snap.data?.docs ?? const [])
                      .where((d) => isSellerShareDoc(d.data()))
                      .toList()
                    ..sort((a, b) {
                      final ta = a.data()['createdAt'], tb = b.data()['createdAt'];
                      if (ta is Timestamp && tb is Timestamp) return tb.compareTo(ta);
                      return 0;
                    });
                  if (docs.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          'no_shares_yet'.tr(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontSize: 15, color: BoColors.muted),
                        ),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
                    itemCount: docs.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, i) => _card(context, docs[i].id, docs[i].data()),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _card(BuildContext context, String id, Map<String, dynamic> d) {
    final name = (d['name'] ?? d['title'] ?? '').toString();
    final stock = ((d['availableStock'] ?? d['stock'] ?? 0) as num).toInt();
    final exp = d['expirationDate'];
    final expired = exp is Timestamp && exp.toDate().isBefore(DateTime.now());
    final active = d['isAvailable'] != false && stock > 0 && !expired;
    final paused = d['isAvailable'] == false && stock > 0 && !expired;
    final status = active
        ? '$stock ${'portions_left'.tr()}'
        : paused
            ? 'share_stopped'.tr()
            : 'completed_or_expired'.tr();
    final img = _imageOf(d);

    return BoCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (img.isNotEmpty)
                TsImage(
                  url: img,
                  width: 56,
                  height: 56,
                  radius: BorderRadius.circular(12),
                  grey: !active,
                )
              else
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: active ? BoColors.discTint : BoColors.border.withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  alignment: Alignment.center,
                  child: Text(active ? '🍲' : '⌛', style: const TextStyle(fontSize: 22)),
                ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: BoColors.text),
                    ),
                    const SizedBox(height: 3),
                    Text(status, style: const TextStyle(fontSize: 12.5, color: BoColors.muted)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (active)
                TsOutlineButton(
                  label: 'stop_sharing'.tr(),
                  icon: Icons.stop_circle_outlined,
                  onTap: () => _setActive(context, id, false),
                )
              else if (paused)
                TsOutlineButton(
                  label: 'resume_listing'.tr(),
                  icon: Icons.play_arrow_rounded,
                  onTap: () => _setActive(context, id, true),
                ),
              TsOutlineButton(
                label: 'delete'.tr(),
                icon: Icons.delete_outline_rounded,
                fg: TsColors.red,
                onTap: () async {
                  final ok = await tsConfirm(
                    context,
                    title: 'delete'.tr(),
                    message: 'ts_share_delete_msg'.tr(args: [name]),
                    confirm: 'delete'.tr(),
                  );
                  if (ok) await FirebaseFirestore.instance.collection('dishes').doc(id).delete();
                },
              ),
            ],
          ),
        ],
      ),
    );
  }
}
