// ─────────────────────────────────────────
// Widget: SignupForm
// Description: Registration form matching v2.0 spec — Display name,
//              Email, email confirmation notice, Mobile number (SMS),
//              Password (min 8 chars), single 18+/Terms/Privacy checkbox,
//              inline errors after tap, then SMS OTP -> Verify Email.
// ─────────────────────────────────────────

import 'dart:ui' as ui;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import '../../email_verification_screen.dart';
import '../../otp_verification_screen.dart';
import '../../widgets/auth_widgets.dart';

class SignupForm extends StatefulWidget {
  const SignupForm({super.key});

  @override
  State<SignupForm> createState() => _SignupFormState();
}

class _SignupFormState extends State<SignupForm> {
  final _formKey = GlobalKey<FormState>();
  String _completePhoneNumber = '';
  bool _phoneValid = false;

  final _nameController = TextEditingController();
  final _passwordController = TextEditingController();
  final _emailController = TextEditingController();

  final _nameFocus = FocusNode();
  final _emailFocus = FocusNode();
  final _passwordFocus = FocusNode();

  final _basicInfoKey = GlobalKey();
  final _termsKey = GlobalKey();

  bool _obscurePassword = true;
  bool _agreeToTerms = false;
  bool _isLoading = false;
  bool _submitted = false;

  String? _emailServerError;
  String? _phoneErrorText;
  String? _networkErrorText;

  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final FirebaseAuth _auth = FirebaseAuth.instance;

  @override
  void dispose() {
    _nameController.dispose();
    _passwordController.dispose();
    _emailController.dispose();
    _nameFocus.dispose();
    _emailFocus.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _scrollToAndFocus(GlobalKey key, [FocusNode? focusNode]) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final context = key.currentContext;
      if (context != null) {
        Scrollable.ensureVisible(
          context,
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeInOut,
          alignment: 0.25,
        );
      }
      focusNode?.requestFocus();
    });
  }

  bool _validateForm() {
    setState(() {
      _submitted = true;
      _emailServerError = null;
      _networkErrorText = null;
      _phoneErrorText = (!_phoneValid || _completePhoneNumber.trim().isEmpty)
          ? 'signup_err_phone_invalid'.tr()
          : null;
    });

    final formValid = _formKey.currentState?.validate() ?? false;
    if (_nameController.text.trim().isEmpty) {
      _scrollToAndFocus(_basicInfoKey, _nameFocus);
      return false;
    }
    if (!formValid) {
      if (_emailController.text.trim().isEmpty ||
          !RegExp(r'^[^@]+@[^@]+\.[^@]+')
              .hasMatch(_emailController.text.trim())) {
        _scrollToAndFocus(_basicInfoKey, _emailFocus);
      } else {
        _scrollToAndFocus(_basicInfoKey, _passwordFocus);
      }
      return false;
    }
    if (_phoneErrorText != null) {
      _scrollToAndFocus(_basicInfoKey);
      return false;
    }
    if (!_agreeToTerms) {
      _scrollToAndFocus(_termsKey);
      return false;
    }
    return true;
  }

  Future<void> _registerUser() async {
    if (!_validateForm()) return;

    setState(() {
      _isLoading = true;
      _networkErrorText = null;
    });

    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();
    final phone = _completePhoneNumber.trim();
    final langCode = context.locale.languageCode;

    await LegalLinksHelper.syncFirebaseAuthLanguage(langCode);

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          await _handleAutoVerifiedSignup(
            credential: credential,
            name: name,
            email: email,
            password: password,
            phone: phone,
            langCode: langCode,
          );
        },
        verificationFailed: (FirebaseAuthException e) {
          DebugHelper.logError(
            'Signup verifyPhoneNumber failed: code=${e.code}, msg=${e.message}',
          );
          if (!mounted) return;
          setState(() {
            _isLoading = false;
            switch (e.code) {
              case 'invalid-phone-number':
                _phoneErrorText = 'signup_err_phone_invalid'.tr();
                break;
              case 'credential-already-in-use':
                _phoneErrorText = 'signup_err_phone_taken'.tr();
                break;
              case 'network-request-failed':
                _networkErrorText = 'signup_err_no_internet'.tr();
                break;
              case 'too-many-requests':
                _phoneErrorText = 'too_many_attempts_blocked'.tr();
                break;
              default:
                final msg = (e.message ?? '').toLowerCase();
                if (e.code == 'unknown' ||
                    e.code == 'internal-error' ||
                    msg.contains('internal error') ||
                    msg.contains('error code:39') ||
                    msg.contains('17499')) {
                  _phoneErrorText = 'phone_sms_unavailable'.tr();
                } else {
                  _phoneErrorText =
                      e.message ?? 'signup_err_phone_invalid'.tr();
                }
            }
          });
        },
        codeSent: (String verificationId, int? resendToken) async {
          if (!mounted) return;
          setState(() => _isLoading = false);

          final result = await Navigator.push<String>(
            context,
            MaterialPageRoute(
              builder: (_) => OtpVerificationScreen(
                phone: phone,
                verificationId: verificationId,
                resendToken: resendToken,
                popOnChangeNumber: true,
                signupData: {
                  'name': name,
                  'email': email,
                  'password': password,
                  'termsVersion': LegalLinksHelper.activeTermsVersion,
                },
              ),
            ),
          );

          if (!mounted || result == null) return;
          setState(() {
            if (result == 'email-already-in-use') {
              _emailServerError = 'signup_err_email_taken'.tr();
              _scrollToAndFocus(_basicInfoKey, _emailFocus);
            } else if (result == 'credential-already-in-use') {
              _phoneErrorText = 'signup_err_phone_taken'.tr();
              _scrollToAndFocus(_basicInfoKey);
            } else if (result == 'network-request-failed') {
              _networkErrorText = 'signup_err_no_internet'.tr();
            }
          });
        },
        codeAutoRetrievalTimeout: (_) {
          if (mounted && _isLoading) {
            setState(() => _isLoading = false);
          }
        },
      );
    } catch (e, stack) {
      DebugHelper.log('Signup initiation error: $e\n$stack');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _networkErrorText = 'signup_err_no_internet'.tr();
        });
      }
    }
  }

  Future<void> _handleAutoVerifiedSignup({
    required PhoneAuthCredential credential,
    required String name,
    required String email,
    required String password,
    required String phone,
    required String langCode,
  }) async {
    User? createdUser;
    try {
      final UserCredential emailCred =
          await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      createdUser = emailCred.user!;
      await createdUser.linkWithCredential(credential);

      final firstName = name.isNotEmpty ? name.split(' ').first : '';
      final timestamp = FieldValue.serverTimestamp();

      await createdUser.updateDisplayName(name);
      await _firestore.collection('users').doc(createdUser.uid).set({
        'uid': createdUser.uid,
        'name': name,
        'firstName': firstName,
        'displayName': name,
        'email': email,
        'phone': phone,
        'photoURL': null,
        'userType': 'customer',
        'isChef': false,
        'isHumanVerified': true,
        'termsAcceptedAt': timestamp,
        'termsVersion': LegalLinksHelper.activeTermsVersion,
        'createdAt': timestamp,
        'updatedAt': timestamp,
        'lastLogin': timestamp,
        'accountStatus': 'active',
        'emailVerified': false,
        'requiresEmailVerification': true,
        'phoneVerified': true,
        'phoneVerifiedAt': timestamp,
        'profileCompleted': true,
        'authProviders': ['email', 'phone'],
      }, SetOptions(merge: true));

      await LegalLinksHelper.syncFirebaseAuthLanguage(langCode);
      try {
        await createdUser.sendEmailVerification();
      } catch (e) {
        DebugHelper.log('Initial verification email send failed: $e');
      }

      if (!mounted) return;
      setState(() => _isLoading = false);
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => EmailVerificationScreen(
            email: email,
            user: createdUser!,
            phoneNumber: phone,
          ),
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (createdUser != null &&
          e.code != 'email-already-in-use') {
        try {
          await createdUser.delete();
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        if (e.code == 'email-already-in-use') {
          _emailServerError = 'signup_err_email_taken'.tr();
        } else if (e.code == 'credential-already-in-use') {
          _phoneErrorText = 'signup_err_phone_taken'.tr();
        } else if (e.code == 'network-request-failed') {
          _networkErrorText = 'signup_err_no_internet'.tr();
        } else {
          _networkErrorText = e.message ?? 'signup_err_no_internet'.tr();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isRtl = Directionality.of(context) == ui.TextDirection.rtl;

    return Form(
      key: _formKey,
      autovalidateMode: _submitted
          ? AutovalidateMode.onUserInteraction
          : AutovalidateMode.disabled,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            key: _basicInfoKey,
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.08),
                  blurRadius: 20,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 1. Display name
                AuthTextField(
                  label: 'full_name'.tr(),
                  hintText: 'enter_full_name'.tr(),
                  controller: _nameController,
                  focusNode: _nameFocus,
                  validator: (value) {
                    if (value == null || value.trim().isEmpty) {
                      return 'signup_err_name'.tr();
                    }
                    return null;
                  },
                  prefixIcon: Icons.person_outline,
                ),
                const SizedBox(height: 20),

                // 2. Email
                AuthTextField(
                  label: 'email'.tr(),
                  hintText: 'enter_email'.tr(),
                  keyboardType: TextInputType.emailAddress,
                  controller: _emailController,
                  focusNode: _emailFocus,
                  onChanged: (_) {
                    if (_emailServerError != null) {
                      setState(() => _emailServerError = null);
                    }
                  },
                  validator: (value) {
                    if (_emailServerError != null) {
                      return _emailServerError;
                    }
                    final v = value?.trim() ?? '';
                    if (v.isEmpty ||
                        !RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(v)) {
                      return 'signup_err_email_invalid'.tr();
                    }
                    return null;
                  },
                  prefixIcon: Icons.email_outlined,
                ),
                const SizedBox(height: 14),

                // 3. Blue info box (email link notice)
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: Colors.blue.shade50,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: Colors.blue.shade200),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.mark_email_read_outlined,
                          color: Colors.blue.shade700, size: 18),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'email_verification_will_be_sent'.tr(),
                          style: TextStyle(
                            fontSize: 12.5,
                            color: Colors.blue.shade700,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // 4. Mobile number (confirmed by SMS) — always LTR for number entry
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'phone_sms_label'.tr(),
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: Colors.grey.shade700,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Directionality(
                      textDirection: ui.TextDirection.ltr,
                      child: IntlPhoneField(
                        initialCountryCode: 'DE',
                        keyboardType: TextInputType.phone,
                        disableLengthCheck: false,
                        textAlign: isRtl ? TextAlign.left : TextAlign.start,
                        style: const TextStyle(
                          color: Colors.black87,
                          fontSize: 16,
                          fontWeight: FontWeight.w500,
                        ),
                        decoration: InputDecoration(
                          hintText: '170 1234567',
                          hintStyle: TextStyle(color: Colors.grey.shade400),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(
                              color: (_submitted && _phoneErrorText != null)
                                  ? Colors.red
                                  : Colors.grey.shade300,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: BorderSide(color: mainColor, width: 2),
                          ),
                          errorBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide:
                                const BorderSide(color: Colors.red, width: 1.5),
                          ),
                          filled: true,
                          fillColor: Colors.grey.shade50,
                          contentPadding: const EdgeInsets.symmetric(
                              vertical: 16, horizontal: 16),
                          counterText: '',
                        ),
                        onChanged: (phone) {
                          bool valid = false;
                          try {
                            valid = phone.isValidNumber();
                          } catch (_) {
                            valid = phone.number.trim().length >= 6;
                          }
                          setState(() {
                            _completePhoneNumber = phone.completeNumber;
                            _phoneValid = valid;
                            if (_submitted) {
                              _phoneErrorText =
                                  valid ? null : 'signup_err_phone_invalid'.tr();
                            }
                          });
                        },
                        onCountryChanged: (_) {
                          setState(() {
                            _completePhoneNumber = '';
                            _phoneValid = false;
                            if (_submitted) {
                              _phoneErrorText = 'signup_err_phone_invalid'.tr();
                            }
                          });
                        },
                        invalidNumberMessage: 'signup_err_phone_invalid'.tr(),
                        dropdownIconPosition: IconPosition.trailing,
                        dropdownIcon: Icon(Icons.arrow_drop_down,
                            color: Colors.grey.shade600),
                        showDropdownIcon: true,
                        flagsButtonPadding: const EdgeInsets.only(left: 12),
                        dropdownDecoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                    if (_submitted && _phoneErrorText != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 6, left: 4, right: 4),
                        child: Text(
                          _phoneErrorText!,
                          style: const TextStyle(
                            color: Colors.red,
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 20),

                // 5. Password (min 8 chars)
                AuthTextField(
                  label: 'password'.tr(),
                  hintText: 'enter_password'.tr(),
                  keyboardType: TextInputType.visiblePassword,
                  controller: _passwordController,
                  focusNode: _passwordFocus,
                  obscureText: _obscurePassword,
                  validator: (value) {
                    if (value == null || value.trim().length < 8) {
                      return 'signup_err_password_short'.tr();
                    }
                    return null;
                  },
                  suffixIcon: IconButton(
                    icon: Icon(
                      _obscurePassword
                          ? Icons.visibility_off_rounded
                          : Icons.visibility_rounded,
                      color: Colors.grey,
                    ),
                    onPressed: () {
                      setState(() {
                        _obscurePassword = !_obscurePassword;
                      });
                    },
                  ),
                  prefixIcon: Icons.lock_outline_rounded,
                ),
                const SizedBox(height: 8),
                Text(
                  'password_min_hint'.tr(),
                  style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // 6. Single mandatory unchecked checkbox (18+, Terms of Use, Privacy Policy)
          Container(
            key: _termsKey,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: (_submitted && !_agreeToTerms)
                    ? Colors.red
                    : (_agreeToTerms
                        ? mainColor.withValues(alpha: 0.35)
                        : Colors.grey.shade300),
                width: 1.5,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Checkbox(
                      value: _agreeToTerms,
                      onChanged: (value) {
                        setState(() {
                          _agreeToTerms = value ?? false;
                        });
                      },
                      activeColor: mainColor,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(5),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: RichText(
                          text: TextSpan(
                            style: const TextStyle(
                              color: Colors.black87,
                              fontSize: 13.5,
                              height: 1.55,
                              fontWeight: FontWeight.w500,
                            ),
                            children: [
                              TextSpan(text: 'signup_checkbox_prefix'.tr()),
                              TextSpan(
                                text: 'terms_of_use'.tr(),
                                style: TextStyle(
                                  color: mainColor,
                                  fontWeight: FontWeight.bold,
                                  decoration: TextDecoration.underline,
                                ),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () => LegalLinksHelper.openInAppUrl(
                                        LegalLinksHelper.termsUrl,
                                      ),
                              ),
                              TextSpan(text: 'signup_checkbox_middle'.tr()),
                              TextSpan(
                                text: 'privacy_policy'.tr(),
                                style: TextStyle(
                                  color: mainColor,
                                  fontWeight: FontWeight.bold,
                                  decoration: TextDecoration.underline,
                                ),
                                recognizer: TapGestureRecognizer()
                                  ..onTap = () => LegalLinksHelper.openInAppUrl(
                                        LegalLinksHelper.privacyUrl,
                                      ),
                              ),
                              TextSpan(text: 'signup_checkbox_suffix'.tr()),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                if (_submitted && !_agreeToTerms)
                  Padding(
                    padding: const EdgeInsets.only(top: 6, left: 48, right: 12),
                    child: Text(
                      'signup_err_checkbox'.tr(),
                      style: const TextStyle(
                        color: Colors.red,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),

          if (_networkErrorText != null) ...[
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.red.shade50,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.red.shade200),
              ),
              child: Text(
                _networkErrorText!,
                style: TextStyle(
                  color: Colors.red.shade700,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ],

          const SizedBox(height: 24),

          // 7. Sign up button
          AuthButton(
            text: 'register'.tr(),
            onPressed: _registerUser,
            isLoading: _isLoading,
          ),
          const SizedBox(height: 16),
        ],
      ),
    );
  }
}
