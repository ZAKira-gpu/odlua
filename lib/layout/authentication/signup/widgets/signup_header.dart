// ─────────────────────────────────────────
// Widget: SignupHeader
// Description: Logo, title and description at the top of the signup screen.
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/utils/constants/image_strings.dart';

class SignupHeader extends StatelessWidget {
  const SignupHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        SvgPicture.asset(NImages.logoWordmark, height: 52),
        const SizedBox(height: 20),
        Text(
          'signup_title'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.w900,
            color: SpColors.green,
            letterSpacing: -0.5,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'signup_context_header'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 14.5,
            color: SpColors.text2,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}
