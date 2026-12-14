import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:liver/core/services/device_service.dart';
import 'package:liver/core/services/session_guard.dart';
import 'package:liver/core/utils/phone_utils.dart';

/// نوع بوابة الدخول برقم الجوال
enum PortalRole { tenant, professional }

/// ═════════════════════════════════════════════════════════════
///  جلسة البوابات (المستأجر / مزود الخدمة)
///  - الدخول يتم برقم الجوال + رمز تحقق (حساب Firebase بدون بريد)
///  - نوع البوابة يُحفظ قبل التحقق حتى يعرف AuthChecker أي صفحة يفتح
///  - حسابات المالك (بريد + كلمة مرور) لا تمر من هنا إطلاقاً
/// ═════════════════════════════════════════════════════════════
class PortalSession {
  PortalSession._();

  static const _key = 'portal_role';
  static PortalRole? _role;

  /// البوابة الحالية (null = لا توجد جلسة بوابة)
  static PortalRole? get role => _role;

  /// يُستدعى مرة واحدة في main قبل runApp
  static Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      _role = _parse(prefs.getString(_key));
    } catch (e) {
      debugPrint('PortalSession.load: $e');
    }
  }

  static PortalRole? _parse(String? v) => switch (v) {
        'tenant' => PortalRole.tenant,
        'professional' => PortalRole.professional,
        _ => null,
      };

  /// تُحدَّث الذاكرة فوراً (قبل الحفظ) حتى يقرأها AuthChecker عند الدخول
  static Future<void> setRole(PortalRole role) async {
    _role = role;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, role.name);
    } catch (e) {
      debugPrint('PortalSession.setRole: $e');
    }
  }

  static Future<void> clear() async {
    _role = null;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_key);
    } catch (_) {}
  }

  /// حساب دخل برقم الجوال (وليس بريد المالك)
  static bool isPhoneAccount(User user) =>
      (user.email ?? '').isEmpty && (user.phoneNumber ?? '').isNotEmpty;

  /// رقم الجوال الموثّق للمستخدم الحالي بصيغة 05xxxxxxxx
  static String get verifiedPhone =>
      PhoneUtils.fromE164(FirebaseAuth.instance.currentUser?.phoneNumber);

  /// تسجيل خروج من البوابة → AuthChecker يعرض صفحة الترحيب
  static Future<void> signOut() async {
    await clear();
    await FirebaseAuth.instance.signOut();
  }

  /// اسم يظهر للطرف الآخر في المحادثات (ChatRepository يقرأ displayName)
  static Future<void> setDisplayName(String name) async {
    final user = FirebaseAuth.instance.currentUser;
    final n = name.trim();
    if (user == null || n.isEmpty || user.displayName == n) return;
    try {
      await user.updateDisplayName(n);
    } catch (e) {
      debugPrint('updateDisplayName: $e');
    }
  }

  /// حفظ توكن الإشعارات (نفس مكان حسابات المالك: users/{uid}/tokens)
  /// حتى تصل إشعارات الرسائل الجديدة للمستأجر ومزود الخدمة
  static Future<void> registerPushToken() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    try {
      await FirebaseMessaging.instance.requestPermission();
      final token = kIsWeb
          ? await FirebaseMessaging.instance
              .getToken(vapidKey: SessionGuard.vapidKey)
          : await FirebaseMessaging.instance.getToken();
      if (token == null) return;

      String deviceId = 'unknown', deviceName = 'جهاز غير معروف';
      try {
        deviceId = await DeviceService.getDeviceId();
        deviceName = await DeviceService.getDeviceName();
      } catch (_) {}

      await AppDb.instance
          .collection('users')
          .doc(user.uid)
          .collection('tokens')
          .doc(token)
          .set({
        'token': token,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'phone': user.phoneNumber ?? '',
        'name': user.displayName ?? '',
        'portal': _role?.name ?? '',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Portal push token: $e');
    }
  }
}
