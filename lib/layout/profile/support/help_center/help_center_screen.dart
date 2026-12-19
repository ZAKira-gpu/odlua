// ─────────────────────────────────────────
// Screen: HelpCenterScreen
// Description: FAQ screen with the 14 v2.0 questions and inline links.
// ─────────────────────────────────────────

import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:flutter/material.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class HelpCenterScreen extends StatelessWidget {
  const HelpCenterScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final faqItems = List.generate(14, (i) {
      final num = i + 1;
      return (
        number: num,
        questionKey: 'faq_v2_q$num',
        answerKey: 'faq_v2_a$num',
      );
    });

    return Scaffold(
      appBar: AppBar(
        title: Text('help_center'.tr()),
        centerTitle: true,
        backgroundColor: backgroundColor,
        elevation: 0.5,
      ),
      backgroundColor: backgroundColor,
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: faqItems.length,
        itemBuilder: (context, index) {
          final item = faqItems[index];
          return _buildFAQCard(
            context,
            number: item.number,
            questionKey: item.questionKey,
            answerKey: item.answerKey,
          );
        },
      ),
    );
  }

  Widget _buildFAQCard(
    BuildContext context, {
    required int number,
    required String questionKey,
    required String answerKey,
  }) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      decoration: BoxDecoration(
        color: SpColors.paper,
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: SpColors.verified.withValues(alpha: 0.08),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ExpansionTile(
        tilePadding: EdgeInsets.zero,
        childrenPadding: const EdgeInsets.only(top: 8, bottom: 12),
        iconColor: mainColor,
        collapsedIconColor: Color(0xFF6B7A73),
        title: Text(
          questionKey.tr(),
          style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 16),
        ),
        children: [
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              answerKey.tr(),
              style: const TextStyle(
                fontSize: 14,
                color: SpColors.verified,
                height: 1.45,
              ),
            ),
          ),
          if (number == 4)
            _buildInlineActionLink(
              label: 'share_rules_all_link'.tr(),
              onTap: () => LegalLinksHelper.showShareRulesDialog(context),
            ),
          if (number == 12)
            _buildInlineActionLink(
              label: 'legal_menu_privacy'.tr(),
              onTap: () => LegalLinksHelper.openInAppUrl(
                LegalLinksHelper.privacyUrl,
              ),
            ),
          if (number == 13)
            _buildInlineActionLink(
              label: 'legal_menu_delete_account'.tr(),
              onTap: () => LegalLinksHelper.openInAppUrl(
                LegalLinksHelper.deleteAccountUrl,
              ),
            ),
          if (number == 10 || number == 14)
            _buildInlineActionLink(
              label: 'support@odlua.com',
              onTap: () =>
                  LegalLinksHelper.openInAppUrl('mailto:support@odlua.com'),
            ),
        ],
      ),
    );
  }

  Widget _buildInlineActionLink({
    required String label,
    required VoidCallback onTap,
  }) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: Padding(
        padding: const EdgeInsets.only(top: 10),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(8),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.open_in_new_rounded, size: 15, color: mainColor),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: mainColor,
                  decoration: TextDecoration.underline,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
