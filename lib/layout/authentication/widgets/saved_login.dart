// ─────────────────────────────────────────
// Service: SavedLogin
// Description: "Remember me" for the email login. Email and password are
//              kept in the platform's secure storage (Android Keystore /
//              iOS Keychain), never in plain preferences or Firestore.
// ─────────────────────────────────────────

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:odlua/utils/helpers/debug_helper.dart';

class SavedLogin {
  SavedLogin._();

  static const _storage = FlutterSecureStorage();
  static const _kEmail = 'login_email';
  static const _kPassword = 'login_password';
  static const _kRemember = 'login_remember';

  /// Returns (remember, email, password). Missing values are empty.
  static Future<(bool, String, String)> load() async {
    try {
      final remember = await _storage.read(key: _kRemember);
      if (remember == 'false') return (false, '', '');
      final email = await _storage.read(key: _kEmail) ?? '';
      final pass = await _storage.read(key: _kPassword) ?? '';
      return (true, email, pass);
    } catch (e) {
      DebugHelper.logError('SavedLogin.load failed: $e');
      return (true, '', '');
    }
  }

  static Future<void> save({
    required bool remember,
    required String email,
    required String password,
  }) async {
    try {
      await _storage.write(key: _kRemember, value: remember.toString());
      if (remember) {
        await _storage.write(key: _kEmail, value: email);
        await _storage.write(key: _kPassword, value: password);
      } else {
        await _storage.delete(key: _kEmail);
        await _storage.delete(key: _kPassword);
      }
    } catch (e) {
      DebugHelper.logError('SavedLogin.save failed: $e');
    }
  }

  /// Keeps the email (handy) but forgets the password, e.g. after a
  /// password reset or a failed login with stale credentials.
  static Future<void> forgetPassword() async {
    try {
      await _storage.delete(key: _kPassword);
    } catch (_) {}
  }
}
