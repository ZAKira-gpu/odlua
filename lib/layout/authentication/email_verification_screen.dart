// ─────────────────────────────────────────
// Screen: EmailVerificationScreen
// Description: "Almost done!" email confirmation screen after SMS OTP.
//              60s resend link cooldown, change email address dialog,
//              and auto/manual check advancing into the app.
// ─────────────────────────────────────────

import 'dart:async';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:odlua/utils/cubit/cubit.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';
import 'package:odlua/utils/helpers/legal_links_helper.dart';
import 'package:odlua/utils/theme/custom_themes/main_colors.dart';
import 'login/login.dart';
import 'phone_verification_screen.dart';

class EmailVerificationScreen extends StatefulWidget {
  final String email;
  final User user;
  final String? phoneNumber;
  final bool emailAlreadySent;

  const EmailVerificationScreen({
    super.key,
    required this.email,
    required this.user,
    this.phoneNumber,
    this.emailAlreadySent = false,
  });

  @override
  State<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState extends State<EmailVerificationScreen> {
  final FirebaseAuth _auth = FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late String _currentEmail;
  bool _isChecking = false;
  bool _isResending = false;
  int _resendCountdown = 60;
  Timer? _resendTimer;
  Timer? _autoCheckTimer;

  @override
  void initState() {
    super.initState();
    _currentEmail = widget.email;
    if (!widget.emailAlreadySent) {
      _sendInitialVerificationEmail();
    } else {
      _startResendTimer();
    }
    _autoCheckTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      _checkVerificationStatus(silent: true);
    });
  }

  Future<void> _sendInitialVerificationEmail() async {
    try {
      final user = _auth.currentUser ?? widget.user;
      if (!user.emailVerified) {
        final langCode =
            WidgetsBinding.instance.platformDispatcher.locale.languageCode;
        await LegalLinksHelper.syncFirebaseAuthLanguage(langCode);
        await user.sendEmailVerification();
        DebugHelper.logSuccess('Verification email sent from screen init');
      }
    } catch (e) {
      DebugHelper.log('Error sending verification email in screen init: $e');
    } finally {
      if (mounted) {
        _startResendTimer();
      }
    }
  }

  @override
  void dispose() {
    _resendTimer?.cancel();
    _autoCheckTimer?.cancel();
    super.dispose();
  }

  void _startResendTimer() {
    setState(() => _resendCountdown = 60);
    _resendTimer?.cancel();
    _resendTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (_resendCountdown > 0) {
        if (mounted) setState(() => _resendCountdown--);
      } else {
        timer.cancel();
      }
    });
  }

  Future<void> _checkVerificationStatus({bool silent = false}) async {
    if (_isChecking && !silent) return;
    if (!silent) setState(() => _isChecking = true);

    try {
      final currentUser = _auth.currentUser;
      if (currentUser != null) {
        await currentUser.reload();
        if (currentUser.emailVerified) {
          _autoCheckTimer?.cancel();

          await _firestore.collection('users').doc(currentUser.uid).set({
            'emailVerified': true,
            'requiresEmailVerification': false,
          }, SetOptions(merge: true));

          final userSnap = await _firestore
              .collection('users')
              .doc(currentUser.uid)
              .get();
          final docData = userSnap.data();
          final isPhoneVerified = docData?['phoneVerified'] == true ||
              (currentUser.phoneNumber?.isNotEmpty == true);
          final initialPhone = (widget.phoneNumber?.isNotEmpty == true)
              ? widget.phoneNumber!
              : (docData?['phone']?.toString() ?? '');

          if (!mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('email_verified_success'.tr()),
              backgroundColor: Colors.green,
            ),
          );

          OdluaCubit.get(context).getUserData();
          if (!isPhoneVerified) {
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(
                builder: (_) => PhoneVerificationScreen(
                  initialPhone: initialPhone,
                  isPostSignup: true,
                ),
              ),
            );
          } else {
            Navigator.of(context)
                .pushNamedAndRemoveUntil('/home', (route) => false);
          }
          return;
        }
      }
    } catch (e) {
      DebugHelper.logError('Error checking email verification: $e');
    }

    if (mounted && !silent) {
      setState(() => _isChecking = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('email_not_yet_verified'.tr()),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 3),
        ),
      );
    }
  }

  Future<void> _resendVerificationEmail() async {
    if (_resendCountdown > 0 || _isResending) return;
    setState(() => _isResending = true);
    try {
      await LegalLinksHelper.syncFirebaseAuthLanguage(
        context.locale.languageCode,
      );
      final currentUser = _auth.currentUser ?? widget.user;
      await currentUser.sendEmailVerification();
      _startResendTimer();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('verification_email_sent'.tr()),
            backgroundColor: Colors.green,
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('failed_to_send_email'.tr()),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isResending = false);
    }
  }

  Future<void> _showChangeEmailDialog() async {
    final controller = TextEditingController(text: _currentEmail);
    String? errorMsg;

    final newEmail = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          return AlertDialog(
            backgroundColor: Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            title: Text(
              'verify_email_change'.tr(),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: controller,
                  keyboardType: TextInputType.emailAddress,
                  decoration: InputDecoration(
                    labelText: 'email'.tr(),
                    hintText: 'enter_email'.tr(),
                    errorText: errorMsg,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text('cancel'.tr()),
              ),
              ElevatedButton(
                onPressed: () {
                  final val = controller.text.trim();
                  if (!RegExp(r'^[^@]+@[^@]+\.[^@]+').hasMatch(val)) {
                    setModalState(() {
                      errorMsg = 'signup_err_email_invalid'.tr();
                    });
                    return;
                  }
                  Navigator.pop(ctx, val);
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: mainColor,
                  foregroundColor: Colors.white,
                ),
                child: Text('otp_confirm_button'.tr()),
              ),
            ],
          );
        },
      ),
    );
    controller.dispose();

    if (newEmail == null || newEmail == _currentEmail || !mounted) return;

    try {
      await LegalLinksHelper.syncFirebaseAuthLanguage(
        context.locale.languageCode,
      );
      final currentUser = _auth.currentUser ?? widget.user;
      await currentUser.verifyBeforeUpdateEmail(newEmail);
      await _firestore.collection('users').doc(currentUser.uid).set({
        'email': newEmail,
      }, SetOptions(merge: true));
      if (!mounted) return;
      setState(() {
        _currentEmail = newEmail;
      });
      _startResendTimer();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('verification_email_sent'.tr()),
          backgroundColor: Colors.green,
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      final msg = e.code == 'email-already-in-use'
          ? 'signup_err_email_taken'.tr()
          : (e.code == 'network-request-failed'
              ? 'signup_err_no_internet'.tr()
              : (e.message ?? 'failed_to_send_email'.tr()));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(msg), backgroundColor: Colors.red),
      );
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
          icon: const Icon(Icons.arrow_back_rounded, color: Colors.black87),
          onPressed: () async {
            await _auth.signOut();
            if (!context.mounted) return;
            Navigator.pushReplacement(
              context,
              MaterialPageRoute(builder: (_) => const LoginScreen()),
            );
          },
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              const SizedBox(height: 20),
              Container(
                width: 90,
                height: 90,
                decoration: BoxDecoration(
                  color: mainColor.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.mark_email_read_rounded,
                  size: 48,
                  color: mainColor,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                'verify_email_title'.tr(),
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF1A1A1A),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 12),
              Text(
                'verification_email_description'.tr(),
                style: TextStyle(
                  fontSize: 15,
                  color: Colors.grey.shade600,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.grey.shade100,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: Colors.grey.shade300),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.email_outlined,
                        size: 16, color: Colors.grey.shade700),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        _currentEmail,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.black87,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 36),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton(
                  onPressed:
                      _isChecking ? null : () => _checkVerificationStatus(),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: mainColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 2,
                  ),
                  child: _isChecking
                      ? const SizedBox(
                          width: 22,
                          height: 22,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.5,
                            valueColor:
                                AlwaysStoppedAnimation<Color>(Colors.white),
                          ),
                        )
                      : Text(
                          'check_verification_status'.tr(),
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: OutlinedButton.icon(
                  onPressed: _resendCountdown == 0 && !_isResending
                      ? _resendVerificationEmail
                      : null,
                  icon: _isResending
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded, size: 20),
                  label: Text(
                    _resendCountdown > 0
                        ? 'resend_email_in'.tr(args: ['$_resendCountdown'])
                        : 'resend_email_link'.tr(),
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: mainColor,
                    side: BorderSide(
                      color: _resendCountdown == 0
                          ? mainColor
                          : Colors.grey.shade300,
                      width: 1.5,
                    ),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              TextButton(
                onPressed: _showChangeEmailDialog,
                child: Text(
                  'verify_email_change'.tr(),
                  style: TextStyle(
                    fontSize: 14.5,
                    color: mainColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 8),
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
          ),
        ),
      ),
    );
  }
}
