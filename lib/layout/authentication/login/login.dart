// ─────────────────────────────────────────
// Screen: LoginScreen
// Description: Email/password login with guest-mode option.
//              Creates a basic Firestore user record on first sign-in
//              and saves the FCM token for push notifications.
// Contains: Auth form, guest flow, error handling, cubit refresh
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:odlua/app.dart';
import 'package:odlua/layout/authentication/widgets/auth_widgets.dart';
import 'package:odlua/layout/authentication/widgets/saved_login.dart';
import 'package:odlua/layout/seller/seller_page/seller_page_data.dart';
import 'package:odlua/layout/authentication/signup/signup.dart';
import 'package:odlua/layout/authentication/forgot_password/forgot_password_screen.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/notifications/notificaions_services.dart';

import 'package:odlua/utils/cubit/cubit.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:odlua/utils/constants/image_strings.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _rememberMe = true;

  @override
  void initState() {
    super.initState();
    _restoreSavedLogin();
  }

  Future<void> _restoreSavedLogin() async {
    final (remember, email, password) = await SavedLogin.load();
    if (!mounted) return;
    setState(() {
      _rememberMe = remember;
      if (email.isNotEmpty) _emailController.text = email;
      if (password.isNotEmpty) _passwordController.text = password;
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _loginUser() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);

    try {
      final userCredential =
          await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      // Remember (or forget) the credentials on this device.
      TextInput.finishAutofillContext();
      await SavedLogin.save(
        remember: _rememberMe,
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
      );

      // Check if user exists in Firestore
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(userCredential.user!.uid)
          .get();

      // #Ref3: Refresh User Data in Cubit on Login
      if (mounted) {
        OdluaCubit.get(context).getUserData();
      }

      // Save FCM token for push notifications after successful login
      await NotificationService.instance.refreshFcmToken();

      if (userDoc.exists) {
        // For email login, we don't require phone verification
        // User can login directly with email/password
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const OdluaLayout()),
            (route) => false,
          );
        }
      } else {
        // User doesn't exist in Firestore but authenticated - create basic record
        await _createBasicUserRecord(userCredential.user!);

        // Refresh again after creating record to ensure we have the data
        if (mounted) {
          OdluaCubit.get(context).getUserData();
        }

        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (_) => const OdluaLayout()),
            (route) => false,
          );
        }
      }
    } on FirebaseAuthException catch (e) {
      _handleAuthError(e);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('login_error'.tr()),
          backgroundColor: SpColors.danger,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _createBasicUserRecord(User user) async {
    try {
      await FirebaseFirestore.instance.collection('users').doc(user.uid).set({
        'name': user.displayName ?? 'User'.tr(),
        'email': user.email,
        'phone': '',
        'phoneVerified': false,
        'userType': 'customer',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'accountStatus': 'active',
        'emailVerified': user.emailVerified,
      }, SetOptions(merge: true));
    } catch (e) {
      DebugHelper.log('Error creating user record: $e');
    }
  }

  void _handleAuthError(FirebaseAuthException e) {
    String errorMessage;
    switch (e.code) {
      case 'user-not-found':
        errorMessage = 'user_not_found'.tr();
        break;
      case 'wrong-password':
        errorMessage = 'wrong_password'.tr();
        break;
      case 'invalid-email':
        errorMessage = 'invalid_email'.tr();
        break;
      case 'user-disabled':
        errorMessage = 'account_disabled'.tr();
        break;
      case 'too-many-requests':
        errorMessage = 'too_many_attempts'.tr();
        break;
      default:
        errorMessage = 'login_failed'.tr();
    }

    // A remembered password that no longer works should not be refilled.
    if (e.code == 'wrong-password' || e.code == 'invalid-credential') {
      SavedLogin.forgetPassword();
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(errorMessage),
        backgroundColor: SpColors.danger,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _navigateToSignup() {
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => const SignupScreen()));
  }

  void _navigateToForgotPassword() {
    Navigator.push(context,
        MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SpColors.cream,
      body: AuthBackdrop(
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildHeader(),
                    const SizedBox(height: 28),
                    AuthCard(child: _buildEmailLoginForm()),
                    const SizedBox(height: 20),
                    AuthOutlineButton(
                      text: 'continue_as_guest'.tr(),
                      onPressed: _continueAsGuest,
                    ),
                    const SizedBox(height: 8),
                    AuthFooter(
                      text: 'dont_have_account'.tr(),
                      actionText: 'create_account'.tr(),
                      onActionPressed: _navigateToSignup,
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

  Widget _buildHeader() {
    return Column(
      children: [
        SvgPicture.asset(NImages.logoWordmark, height: 56),
        const SizedBox(height: 22),
        Text(
          'welcome_back'.tr(),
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
          'login_to_continue'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 15, color: SpColors.text2),
        ),
      ],
    );
  }

  Widget _buildEmailLoginForm() {
    return Form(
      key: _formKey,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            AuthTextField(
              label: 'email'.tr(),
              hintText: 'enter_email'.tr(),
              keyboardType: TextInputType.emailAddress,
              controller: _emailController,
              autofillHints: const [AutofillHints.email, AutofillHints.username],
              onSubmitted: (_) => _passwordFocus.requestFocus(),
              validator: (value) {
                final v = value?.trim() ?? '';
                if (v.isEmpty) return 'please_enter_email'.tr();
                if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(v)) {
                  return 'invalid_email'.tr();
                }
                return null;
              },
              prefixIcon: Icons.email_outlined,
            ),
            const SizedBox(height: 16),
            AuthTextField(
              label: 'password'.tr(),
              hintText: 'enter_password'.tr(),
              keyboardType: TextInputType.visiblePassword,
              controller: _passwordController,
              focusNode: _passwordFocus,
              obscureText: _obscurePassword,
              textInputAction: TextInputAction.done,
              autofillHints: const [AutofillHints.password],
              onSubmitted: (_) => _isLoading ? null : _loginUser(),
              validator: (value) {
                if (value?.isEmpty ?? true) return 'please_enter_password'.tr();
                if (value!.length < 6) return 'password_min_length'.tr();
                return null;
              },
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword
                      ? Icons.visibility_off_rounded
                      : Icons.visibility_rounded,
                  color: SpColors.text2,
                ),
                onPressed: () =>
                    setState(() => _obscurePassword = !_obscurePassword),
              ),
              prefixIcon: Icons.lock_outline_rounded,
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => setState(() => _rememberMe = !_rememberMe),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 44),
                      child: Row(
                        children: [
                          Checkbox(
                            value: _rememberMe,
                            onChanged: (v) =>
                                setState(() => _rememberMe = v ?? false),
                            activeColor: SpColors.green,
                            side: const BorderSide(
                                color: SpColors.text2, width: 1.4),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(5)),
                            visualDensity: VisualDensity.compact,
                          ),
                          Flexible(
                            child: Text(
                              'remember_me'.tr(),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                                color: SpColors.text2,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                TextButton(
                  onPressed: _navigateToForgotPassword,
                  style: TextButton.styleFrom(
                    foregroundColor: SpColors.green,
                    minimumSize: const Size(44, 44),
                  ),
                  child: Text(
                    'forgot_password'.tr(),
                    style: const TextStyle(
                        fontWeight: FontWeight.w700, fontSize: 13.5),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            AuthButton(
              text: 'login'.tr(),
              onPressed: _loginUser,
              isLoading: _isLoading,
            ),
          ],
        ),
      ),
    );
  }

  void _continueAsGuest() {
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const OdluaLayout()),
      (route) => false,
    );
  }
}
