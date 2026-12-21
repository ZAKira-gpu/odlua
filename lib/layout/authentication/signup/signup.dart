// ─────────────────────────────────────────
// Screen: SignupScreen
// Description: Registration container — delegates to SignupForm and
//              SignupHeader widgets. Footer links back to login.
// Contains: SignupHeader, SignupForm, AuthFooter
// ─────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/layout/authentication/signup/widgets/signup_form.dart';
import 'package:odlua/layout/authentication/signup/widgets/signup_header.dart';
import 'package:odlua/layout/authentication/widgets/auth_widgets.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import '../login/login.dart';

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SpColors.cream,
      body: AuthBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (Navigator.of(context).canPop())
                      Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: IconButton(
                          onPressed: () => Navigator.of(context).maybePop(),
                          style: IconButton.styleFrom(
                            backgroundColor: SpColors.paper,
                            side: const BorderSide(color: SpColors.line),
                            fixedSize: const Size(44, 44),
                          ),
                          icon: const Icon(Icons.arrow_back_rounded,
                              color: SpColors.green),
                        ),
                      ),
                    const SignupHeader(),
                    const SizedBox(height: 24),
                    const SignupForm(),
                    const SizedBox(height: 8),
                    AuthFooter(
                      text: 'already_have_account'.tr(),
                      actionText: 'sign_in'.tr(),
                      onActionPressed: () {
                        if (Navigator.of(context).canPop()) {
                          Navigator.of(context).pop();
                          return;
                        }
                        Navigator.pushReplacement(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const LoginScreen(),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
