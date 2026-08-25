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
import '../login/login.dart';

class SignupScreen extends StatelessWidget {
  const SignupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SignupHeader(),
              const SizedBox(height: 32),
              const SignupForm(),
              const SizedBox(height: 24),
              AuthFooter(
                text: 'already_have_account'.tr(),
                actionText: 'sign_in'.tr(),
                onActionPressed: () {
                  Navigator.push(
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
    );
  }
}
