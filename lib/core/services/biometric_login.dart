import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:local_auth/local_auth.dart';

/// الدخول بالبصمة بعد تسجيل الخروج.
/// يحفظ بيانات آخر دخول ناجح في التخزين الآمن للجهاز
/// (Keychain في iOS و Keystore في Android) ولا تُقرأ إلا بعد نجاح البصمة.
class BiometricLogin {
  BiometricLogin._();

  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );
  static const _kEmail = 'bio_email';
  static const _kPassword = 'bio_password';

  static final LocalAuthentication _auth = LocalAuthentication();

  // دخول يدوي للتو (كلمة مرور أو بصمة) → لا تُطلب البصمة مرة ثانية في AuthChecker.
  // يُسجَّل قبل signIn بالبريد حتى يقرأه أي AuthChecker يستقبل تغيّر الحالة.
  static String? _freshEmail;
  static DateTime? _freshAt;

  static void markFreshLogin(String email) {
    _freshEmail = email.trim().toLowerCase();
    _freshAt = DateTime.now();
  }

  static void clearFreshLogin() {
    _freshEmail = null;
    _freshAt = null;
  }

  static bool isFreshLogin(String? email) {
    if (email == null || _freshEmail == null || _freshAt == null) return false;
    return email.toLowerCase() == _freshEmail &&
        DateTime.now().difference(_freshAt!) < const Duration(minutes: 1);
  }

  /// هل الجهاز يدعم البصمة/الوجه
  static Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      return await _auth.isDeviceSupported() &&
          await _auth.canCheckBiometrics;
    } catch (_) {
      return false;
    }
  }

  /// البريد المحفوظ للدخول بالبصمة (null إذا لا يوجد)
  static Future<String?> savedEmail() async {
    if (kIsWeb) return null;
    try {
      final email = await _storage.read(key: _kEmail);
      final pass = await _storage.read(key: _kPassword);
      if (email == null || pass == null) return null;
      return email;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String email, String password) async {
    if (kIsWeb || !await isAvailable()) return;
    try {
      await _storage.write(key: _kEmail, value: email);
      await _storage.write(key: _kPassword, value: password);
    } catch (e) {
      debugPrint('BiometricLogin.save error: $e');
    }
  }

  static Future<void> clear() async {
    if (kIsWeb) return;
    try {
      await _storage.delete(key: _kEmail);
      await _storage.delete(key: _kPassword);
    } catch (_) {}
  }

  /// يطلب البصمة ثم يرجع (البريد، كلمة المرور). null إذا فشل أو أُلغي.
  static Future<(String, String)?> authenticate() async {
    if (kIsWeb) return null;
    final ok = await _auth.authenticate(
      localizedReason: 'استخدم البصمة لتسجيل الدخول إلى Livora',
      options: const AuthenticationOptions(
        biometricOnly: false,
        stickyAuth: true,
      ),
    );
    if (!ok) return null;
    final email = await _storage.read(key: _kEmail);
    final pass = await _storage.read(key: _kPassword);
    if (email == null || pass == null) return null;
    return (email, pass);
  }
}
