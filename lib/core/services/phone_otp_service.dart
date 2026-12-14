import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:liver/core/utils/phone_utils.dart';

/// ═════════════════════════════════════════════════════════════
///  التحقق برقم الجوال (OTP) عبر Firebase Phone Auth
///  - الجوال: verifyPhoneNumber (+ القراءة التلقائية للرمز في أندرويد)
///  - الويب: signInWithPhoneNumber (reCAPTCHA غير مرئي تلقائياً)
///  نسخة لكل صفحة دخول (تحفظ معرّف التحقق وتوكن إعادة الإرسال)
/// ═════════════════════════════════════════════════════════════
class PhoneOtpService {
  String? _verificationId;
  int? _resendToken;
  ConfirmationResult? _webConfirmation;

  /// يرسل رمز التحقق إلى الرقم.
  /// يرجع true إذا تم الدخول مباشرة بدون إدخال الرمز (تحقق تلقائي في أندرويد).
  /// [onAutoSignedIn] يُستدعى إذا تم التحقق التلقائي بعد ظهور شاشة الرمز.
  Future<bool> sendCode(String phone, {VoidCallback? onAutoSignedIn}) async {
    final auth = FirebaseAuth.instance;
    final e164 = PhoneUtils.toE164(phone);

    if (kIsWeb) {
      _webConfirmation = await auth.signInWithPhoneNumber(e164);
      return false;
    }

    final completer = Completer<bool>();
    await auth.verifyPhoneNumber(
      phoneNumber: e164,
      forceResendingToken: _resendToken,
      timeout: const Duration(seconds: 60),
      verificationCompleted: (credential) async {
        try {
          await auth.signInWithCredential(credential);
          if (!completer.isCompleted) {
            completer.complete(true);
          } else {
            onAutoSignedIn?.call();
          }
        } catch (e) {
          if (!completer.isCompleted) completer.completeError(e);
        }
      },
      verificationFailed: (e) {
        if (!completer.isCompleted) completer.completeError(e);
      },
      codeSent: (verificationId, resendToken) {
        _verificationId = verificationId;
        _resendToken = resendToken;
        if (!completer.isCompleted) completer.complete(false);
      },
      codeAutoRetrievalTimeout: (verificationId) {
        _verificationId = verificationId;
      },
    );
    return completer.future.timeout(const Duration(seconds: 90));
  }

  /// التحقق من الرمز وتسجيل الدخول
  Future<UserCredential> verify(String code) async {
    final smsCode = PhoneUtils.latinDigits(code).trim();
    if (kIsWeb) {
      final confirmation = _webConfirmation;
      if (confirmation == null) {
        throw FirebaseAuthException(code: 'session-expired');
      }
      return confirmation.confirm(smsCode);
    }
    final id = _verificationId;
    if (id == null) throw FirebaseAuthException(code: 'session-expired');
    return FirebaseAuth.instance.signInWithCredential(
      PhoneAuthProvider.credential(verificationId: id, smsCode: smsCode),
    );
  }

  /// رسالة عربية واضحة لأخطاء الإرسال والتحقق
  static String errorMessage(Object e, {required String fallback}) {
    if (e is TimeoutException) return 'انتهت مهلة الإرسال، حاول مرة أخرى';
    if (e is FirebaseAuthException) {
      switch (e.code) {
        case 'invalid-phone-number':
          return 'رقم الجوال غير صحيح';
        case 'invalid-verification-code':
          return 'رمز التحقق غير صحيح';
        case 'session-expired':
        case 'code-expired':
        case 'invalid-verification-id':
          return 'انتهت صلاحية الرمز، أعد الإرسال';
        case 'too-many-requests':
          return 'محاولات كثيرة، حاول بعد قليل';
        case 'quota-exceeded':
          return 'تم تجاوز حد الرسائل المسموح، حاول لاحقاً';
        case 'network-request-failed':
          return 'تحقق من اتصالك بالإنترنت';
        case 'operation-not-allowed':
          return 'الدخول برقم الجوال غير مفعّل حالياً، تواصل مع الدعم الفني';
        case 'captcha-check-failed':
          return 'تعذر التحقق الأمني، أعد المحاولة';
        case 'app-not-authorized':
        case 'missing-client-identifier':
          return 'التطبيق غير مهيأ للتحقق برقم الجوال';
        case 'user-disabled':
          return 'هذا الحساب موقوف';
      }
    }
    return fallback;
  }
}
