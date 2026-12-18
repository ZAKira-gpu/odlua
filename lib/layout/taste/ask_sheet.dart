// ─────────────────────────────────────────
// Ask sheet: "Ask" on a seller page → Call or Chat.
// Phone: users/{sellerId}.publicPhone — only a number the seller chose to
// show in "Edit business profile" (the account phone stays private).
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/chat/chat_conversation/chat_conversation_screen.dart';
import 'package:odlua/layout/seller/business_onboarding/bo_widgets.dart';
import 'package:odlua/utils/services/chat_repository.dart';
import 'package:url_launcher/url_launcher.dart';

Future<void> showAskSheet(
  BuildContext context, {
  required String sellerId,
  required String name,
  String image = '',
}) async {
  final me = FirebaseAuth.instance.currentUser?.uid ?? '';
  if (me.isEmpty) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => const LoginScreen()));
    return;
  }
  if (me == sellerId) return;

  String phone = '';
  try {
    final d = (await FirebaseFirestore.instance.collection('users').doc(sellerId).get()).data();
    phone = (d?['publicPhone'] ?? '').toString().trim();
  } catch (_) {}
  if (!context.mounted) return;

  void openChat() {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatConversationScreen(
          chatId: ChatRepository().generateChatId(me, sellerId),
          recipientId: sellerId,
          recipientName: name,
          recipientImage: image,
        ),
      ),
    );
  }

  await showModalBottomSheet(
    context: context,
    backgroundColor: BoColors.card,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: BoColors.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              '${'ts_ask'.tr()} $name',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: BoColors.text),
            ),
            const SizedBox(height: 14),
            _AskOption(
              icon: Icons.call_rounded,
              title: 'ask_call'.tr(),
              subtitle: phone.isNotEmpty ? 'ask_call_sub'.tr() : 'ask_no_phone'.tr(),
              enabled: phone.isNotEmpty,
              onTap: () async {
                Navigator.pop(ctx);
                final uri = Uri(scheme: 'tel', path: phone.replaceAll(RegExp(r'[^0-9+]'), ''));
                if (!await launchUrl(uri) && context.mounted) {
                  boSnack(context, 'ask_call_failed'.tr());
                }
              },
            ),
            const SizedBox(height: 10),
            _AskOption(
              icon: Icons.chat_bubble_outline_rounded,
              title: 'ask_chat'.tr(),
              subtitle: 'ask_chat_sub'.tr(),
              onTap: () {
                Navigator.pop(ctx);
                openChat();
              },
            ),
          ],
        ),
      ),
    ),
  );
}

class _AskOption extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  final bool enabled;

  const _AskOption({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: enabled ? 1 : 0.5,
      child: BoCard(
        onTap: enabled ? onTap : null,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: const BoxDecoration(color: BoColors.discTint, shape: BoxShape.circle),
              child: Icon(icon, color: BoColors.green),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(
                          fontSize: 15, fontWeight: FontWeight.w800, color: BoColors.text)),
                  Text(subtitle,
                      style: const TextStyle(fontSize: 12, color: BoColors.muted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
