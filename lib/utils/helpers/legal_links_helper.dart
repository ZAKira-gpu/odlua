import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:odlua/app.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class LegalLinksHelper {
  LegalLinksHelper._();

  static const String activeTermsVersion = '2.1';

  static const String impressumUrl = 'https://odlua.com/?p=impressum';
  static const String privacyUrl = 'https://odlua.com/?p=datenschutz';
  static const String termsUrl = 'https://odlua.com/?p=nutzungsbedingungen';
  static const String purchasesUrl = 'https://odlua.com/?p=marktplatz';
  static const String sellersUrl = 'https://odlua.com/?p=verkaeufer';
  static const String contactUrl = 'https://odlua.com/?p=kontakt';
  static const String waitlistUrl = 'https://odlua.com/?to=waitlist';
  static const String howUrl = 'https://odlua.com/?to=how';
  static const String sellersSectionUrl = 'https://odlua.com/?to=sellers';
  static const String deleteAccountUrl = 'https://odlua.com/?p=konto-loeschen';

  static String _resolveLang({BuildContext? context, String? languageCode}) {
    const supported = {'de', 'en', 'fr', 'ar'};
    final ctx = context ?? navigatorKey.currentContext;
    final raw = languageCode ?? ctx?.locale.languageCode ?? 'de';
    return supported.contains(raw) ? raw : 'de';
  }

  /// Appends `&lang=<code>` (or `?lang=<code>`) for odlua.com URLs.
  static String withLanguage(
    String url, {
    BuildContext? context,
    String? languageCode,
  }) {
    final uri = Uri.tryParse(url);
    if (uri == null ||
        uri.scheme != 'https' ||
        !(uri.host == 'odlua.com' || uri.host.endsWith('.odlua.com')) ||
        uri.queryParameters.containsKey('lang')) {
      return url;
    }
    final lang = _resolveLang(context: context, languageCode: languageCode);
    final updatedParams = Map<String, String>.from(uri.queryParameters)
      ..['lang'] = lang;
    return uri.replace(queryParameters: updatedParams).toString();
  }

  static Future<void> openInAppUrl(
    String url, {
    BuildContext? context,
    String? languageCode,
  }) async {
    final resolvedUrl = withLanguage(
      url,
      context: context,
      languageCode: languageCode,
    );
    final uri = Uri.parse(resolvedUrl);
    try {
      final launched = await launchUrl(
        uri,
        mode: LaunchMode.inAppBrowserView,
      );
      if (!launched) {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      }
    } catch (_) {
      try {
        await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {}
    }
  }

  static Future<void> syncFirebaseAuthLanguage(String languageCode) async {
    const supported = {'de', 'en', 'fr', 'ar'};
    final code = supported.contains(languageCode) ? languageCode : 'de';
    try {
      await FirebaseAuth.instance.setLanguageCode(code);
    } catch (_) {}
  }

  /// Checks whether the user has accepted Share rules. Shows the "How Share works"
  /// dialog if needed and stores acceptance timestamp on confirmation.
  static Future<bool> ensureShareRulesAccepted(BuildContext context) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return false;

    final prefs = await SharedPreferences.getInstance();
    final prefKey = 'share_rules_accepted_${user.uid}';
    if (prefs.getBool(prefKey) == true) {
      return true;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final data = doc.data();
      if (data != null && data['shareRulesAcceptedAt'] != null) {
        await prefs.setBool(prefKey, true);
        return true;
      }
    } catch (_) {}

    if (!context.mounted) return false;
    final accepted = await showShareRulesDialog(
      context,
      requireAcceptance: true,
    );
    if (accepted == true) {
      await prefs.setBool(prefKey, true);
      try {
        await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
          'shareRulesAcceptedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      } catch (_) {}
      return true;
    }
    return false;
  }

  static Future<bool?> showShareRulesDialog(
    BuildContext context, {
    bool requireAcceptance = false,
  }) {
    bool checked = false;
    return showDialog<bool>(
      context: context,
      barrierDismissible: !requireAcceptance,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'share_rules_title'.tr(),
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 19,
                color: Color(0xFF173B2F),
              ),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildRulePoint('1', 'share_rules_p1'.tr()),
                  const SizedBox(height: 10),
                  _buildRulePoint('2', 'share_rules_p2'.tr()),
                  const SizedBox(height: 10),
                  _buildRulePoint('3', 'share_rules_p3'.tr()),
                  const SizedBox(height: 10),
                  _buildRulePoint('4', 'share_rules_p4'.tr()),
                  const SizedBox(height: 10),
                  _buildRulePoint('5', 'share_rules_p5'.tr()),
                  const SizedBox(height: 14),
                  InkWell(
                    onTap: () => openInAppUrl(termsUrl, context: context),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.open_in_new_rounded,
                            size: 16,
                            color: mainColor,
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'share_rules_all_link'.tr(),
                              style: TextStyle(
                                color: mainColor,
                                fontWeight: FontWeight.w700,
                                decoration: TextDecoration.underline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (requireAcceptance) ...[
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: () => setModalState(() => checked = !checked),
                      borderRadius: BorderRadius.circular(10),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Checkbox(
                              value: checked,
                              activeColor: mainColor,
                              onChanged: (v) =>
                                  setModalState(() => checked = v ?? false),
                            ),
                            Expanded(
                              child: Text(
                                'share_rules_checkbox'.tr(),
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              if (requireAcceptance)
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text('cancel'.tr()),
                ),
              ElevatedButton(
                onPressed: (!requireAcceptance || checked)
                    ? () => Navigator.pop(ctx, true)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: mainColor,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  requireAcceptance
                      ? 'share_rules_continue'.tr()
                      : 'close'.tr(),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static Widget _buildRulePoint(String numLabel, String text) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: Color(0xFFFBEFD6),
            shape: BoxShape.circle,
          ),
          child: Text(
            numLabel,
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
              color: Color(0xFF173B2F),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              height: 1.4,
              color: Colors.black87,
            ),
          ),
        ),
      ],
    );
  }
}
