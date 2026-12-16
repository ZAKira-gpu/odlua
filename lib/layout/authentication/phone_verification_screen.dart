// ─────────────────────────────────────────
// Screen: PhoneVerificationScreen
// Description: Allows signed-in users (post-signup or from Profile/Account)
//              to enter/confirm their phone number and trigger Firebase SMS OTP
//              verification via OtpVerificationScreen.
// ─────────────────────────────────────────

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:intl_phone_field/intl_phone_field.dart';
import 'package:odlua/layout/authentication/login/login.dart';
import 'package:odlua/layout/authentication/otp_verification_screen.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/notifications/notificaions_services.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';

class PhoneVerificationScreen extends StatefulWidget {
  final String initialPhone;
  final bool isPostSignup;

  const PhoneVerificationScreen({
    super.key,
    this.initialPhone = '',
    this.isPostSignup = false,
  });

  @override
  State<PhoneVerificationScreen> createState() =>
      _PhoneVerificationScreenState();
}

class _PhoneVerificationScreenState extends State<PhoneVerificationScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late String _initialCountryCode;
  late String _initialLocalNumber;
  String _completePhoneNumber = '';
  bool _phoneValid = false;
  bool _isSending = false;
  String _errorMessage = '';

  static const List<({String dial, String iso})> _dialCodes = [
    (dial: '+213', iso: 'DZ'),
    (dial: '+212', iso: 'MA'),
    (dial: '+216', iso: 'TN'),
    (dial: '+49', iso: 'DE'),
    (dial: '+33', iso: 'FR'),
    (dial: '+43', iso: 'AT'),
    (dial: '+41', iso: 'CH'),
    (dial: '+32', iso: 'BE'),
    (dial: '+31', iso: 'NL'),
    (dial: '+44', iso: 'GB'),
    (dial: '+34', iso: 'ES'),
    (dial: '+39', iso: 'IT'),
    (dial: '+90', iso: 'TR'),
    (dial: '+1', iso: 'US'),
  ];

  @override
  void initState() {
    super.initState();
    _parseInitialPhone(widget.initialPhone);
  }

  void _parseInitialPhone(String raw) {
    final clean = raw.replaceAll(RegExp(r'\s+'), '');
    if (clean.isEmpty) {
      _initialCountryCode = 'DE';
      _initialLocalNumber = '';
      _completePhoneNumber = '';
      _phoneValid = false;
      return;
    }

    for (final entry in _dialCodes) {
      if (clean.startsWith(entry.dial)) {
        _initialCountryCode = entry.iso;
        _initialLocalNumber = clean.substring(entry.dial.length);
        _completePhoneNumber = clean;
        _phoneValid = _initialLocalNumber.length >= 6;
        return;
      }
    }

    _initialCountryCode = 'DE';
    _initialLocalNumber = clean.startsWith('+') ? clean.substring(1) : clean;
    _completePhoneNumber = clean.startsWith('+') ? clean : '+49$_initialLocalNumber';
    _phoneValid = _initialLocalNumber.length >= 6;
  }

  Future<void> _sendVerificationCode() async {
    final targetPhone = _completePhoneNumber.trim();
    if (!_phoneValid || targetPhone.isEmpty) {
      setState(() => _errorMessage = 'please_enter_valid_phone'.tr());
      return;
    }

    setState(() {
      _isSending = true;
      _errorMessage = '';
    });

    try {
      await LegalLinksHelper.syncFirebaseAuthLanguage(
        context.locale.languageCode,
      );
      await _auth.verifyPhoneNumber(
        phoneNumber: targetPhone,
        timeout: const Duration(seconds: 60),
        verificationCompleted: (PhoneAuthCredential credential) async {
          await _completeDirectVerification(credential, targetPhone);
        },
        verificationFailed: (FirebaseAuthException e) {
          DebugHelper.logError(
            'verifyPhoneNumber failed: code=${e.code}, msg=${e.message}',
          );
          if (!mounted) return;
          setState(() {
            _isSending = false;
            _errorMessage = _mapVerifyError(e);
          });
        },
        codeSent: (String verificationId, int? resendToken) async {
          if (!mounted) return;
          setState(() => _isSending = false);

          final verified = await Navigator.push<bool>(
            context,
            MaterialPageRoute(
              builder: (_) => OtpVerificationScreen(
                phone: targetPhone,
                verificationId: verificationId,
                resendToken: resendToken,
                signupData: const {},
                linkCurrentUser: true,
                popOnSuccess: !widget.isPostSignup,
              ),
            ),
          );

          if (verified == true && mounted) {
            Navigator.of(context).pop(true);
          }
        },
        codeAutoRetrievalTimeout: (_) {
          if (mounted) {
            setState(() => _isSending = false);
          }
        },
      );
    } catch (e) {
      DebugHelper.logError('Phone verification initiation error: $e');
      if (mounted) {
        setState(() {
          _isSending = false;
          _errorMessage = 'unexpected_error_occurred'.tr();
        });
      }
    }
  }

  Future<void> _completeDirectVerification(
    PhoneAuthCredential credential,
    String phone,
  ) async {
    try {
      final user = _auth.currentUser;
      if (user == null) {
        if (mounted) {
          setState(() {
            _isSending = false;
            _errorMessage = 'unexpected_error_occurred'.tr();
          });
        }
        return;
      }

      try {
        await user.linkWithCredential(credential);
      } on FirebaseAuthException catch (e) {
        if (e.code == 'provider-already-linked') {
          await user.updatePhoneNumber(credential);
        } else {
          rethrow;
        }
      }

      await _firestore.collection('users').doc(user.uid).set({
        'phone': phone,
        'phoneVerified': true,
        'phoneVerifiedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
        'authProviders': FieldValue.arrayUnion(['phone']),
      }, SetOptions(merge: true));

      await NotificationService.instance.refreshFcmToken();
      if (!mounted) return;

      try {
        OdluaCubit.get(context).getUserData();
      } catch (_) {}

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('phone_verified_success'.tr()),
          backgroundColor: Colors.green,
        ),
      );

      if (widget.isPostSignup) {
        Navigator.of(context).pushNamedAndRemoveUntil('/home', (route) => false);
      } else {
        Navigator.of(context).pop(true);
      }
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _errorMessage = _mapVerifyError(e);
      });
    } catch (e) {
      DebugHelper.logError('Direct phone verification error: $e');
      if (!mounted) return;
      setState(() {
        _isSending = false;
        _errorMessage = 'unexpected_error_occurred'.tr();
      });
    }
  }

  String _mapVerifyError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-phone-number':
        return 'invalid_phone_number_format'.tr();
      case 'too-many-requests':
        return 'too_many_attempts_blocked'.tr();
      case 'quota-exceeded':
        return 'sms_quota_exceeded'.tr();
      case 'credential-already-in-use':
        return 'phone_already_used_by_another_account'.tr();
      case 'requires-recent-login':
        return 'requires_recent_login_phone'.tr();
      case 'app-not-authorized':
      case 'missing-client-identifier':
      case 'captcha-check-failed':
        return 'phone_verification_not_authorized'.tr();
      case 'network-request-failed':
        return 'network_error'.tr();
      default:
        final msg = (e.message ?? '').toLowerCase();
        if (e.code == 'unknown' ||
            e.code == 'internal-error' ||
            msg.contains('internal error') ||
            msg.contains('error code:39') ||
            msg.contains('17499')) {
          return 'phone_sms_unavailable'.tr();
        }
        return e.message ?? 'verification_failed'.tr();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              color: Colors.black87, size: 20),
          onPressed: () async {
            if (widget.isPostSignup) {
              await _auth.signOut();
              if (!context.mounted) return;
              Navigator.pushReplacement(
                context,
                MaterialPageRoute(builder: (_) => const LoginScreen()),
              );
            } else {
              Navigator.of(context).pop(false);
            }
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 12),
              Container(
                width: 88,
                height: 88,
                decoration: BoxDecoration(
                  color: mainColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.phonelink_lock_rounded,
                  size: 44,
                  color: mainColor,
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'verify_your_phone'.tr(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A1A1A),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Text(
                'verify_phone_description'.tr(),
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey.shade600,
                  height: 1.45,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              IntlPhoneField(
                initialCountryCode: _initialCountryCode,
                initialValue: _initialLocalNumber,
                keyboardType: TextInputType.phone,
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
                    borderSide: BorderSide(color: Colors.grey.shade300),
                  ),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(16),
                    borderSide: BorderSide(color: mainColor, width: 2),
                  ),
                  filled: true,
                  fillColor: Colors.grey.shade50,
                  contentPadding:
                      const EdgeInsets.symmetric(vertical: 16, horizontal: 16),
                  counterText: '',
                ),
                onChanged: (phone) {
                  setState(() {
                    _completePhoneNumber = phone.completeNumber;
                    _phoneValid = phone.isValidNumber();
                    if (_errorMessage.isNotEmpty) _errorMessage = '';
                  });
                },
                onCountryChanged: (_) {
                  setState(() {
                    _completePhoneNumber = '';
                    _phoneValid = false;
                  });
                },
                invalidNumberMessage: 'invalid_phone_number'.tr(),
                dropdownIconPosition: IconPosition.trailing,
                showDropdownIcon: true,
                flagsButtonPadding: const EdgeInsets.only(left: 12),
              ),
              if (_errorMessage.isNotEmpty) ...[
                const SizedBox(height: 14),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.red.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                    border:
                        Border.all(color: Colors.red.withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.error_outline,
                          color: Colors.red.shade700, size: 20),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _errorMessage,
                          style: TextStyle(
                            color: Colors.red.shade700,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed: _isSending ? null : _sendVerificationCode,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: mainColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 2,
                  ),
                  child: _isSending
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(Colors.white),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'sending_code'.tr(),
                              style: const TextStyle(
                                fontSize: 15.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        )
                      : FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text(
                            'send_verification_code'.tr(),
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                ),
              ),
              if (widget.isPostSignup) ...[
                const SizedBox(height: 16),
                TextButton(
                  onPressed: () async {
                    await _auth.signOut();
                    if (!context.mounted) return;
                    Navigator.pushReplacement(
                      context,
                      MaterialPageRoute(builder: (_) => const LoginScreen()),
                    );
                  },
                  child: Text(
                    'sign_in_with_another_account'.tr(),
                    style: TextStyle(
                      fontSize: 14,
                      color: Colors.grey.shade600,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
