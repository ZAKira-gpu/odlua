// ─────────────────────────────────────────
// Widget: SignupHeader
// Description: Title and description at the top of the signup screen.
// Contains: Title text, subtitle text
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/utils/constants/image_strings.dart';

class SignupHeader extends StatelessWidget {
  const SignupHeader({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Center(
          child: SvgPicture.asset(
            NImages.logoWordmark,
            height: 64,
          ),
        ),
        const SizedBox(height: 24),
        Text(
          'signup_title'.tr(),
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 6),
        Text(
          'signup_context_header'.tr(),
          style: TextStyle(
            fontSize: 13.5,
            color: Colors.grey.shade600,
            height: 1.35,
          ),
        ),
      ],
    );
  }
}