import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DeviceService {
  static final FirebaseFirestore _firestore = AppDb.instance;

  static final FirebaseAuth _auth = FirebaseAuth.instance;

  static const String _deviceIdKey = 'livora_device_id';

  static String? _cachedDeviceId;
  static String? _cachedDeviceName;

  // ================== جلب ID الجهاز ==================
  // معرّف فريد لكل جهاز/متصفح يُنشأ مرة واحدة ويُحفظ محلياً
  // (android.id يرجّع رقم إصدار النظام مثل BP4A.251205.006 وليس فريداً،
  //  والويب كان كله WEB_DEVICE)

  static Future<String> getDeviceId() async {
    if (_cachedDeviceId != null) return _cachedDeviceId!;

    final prefs = await SharedPreferences.getInstance();
    var id = prefs.getString(_deviceIdKey);

    if (id == null || id.isEmpty) {
      final prefix = kIsWeb ? 'WEB' : _platformName().toUpperCase();
      id = '${prefix}_${_randomId()}';
      await prefs.setString(_deviceIdKey, id);
    }

    _cachedDeviceId = id;
    return id;
  }

  // المعرّف القديم (للترحيل فقط)
  static Future<String> _getLegacyDeviceId() async {
    if (kIsWeb) return 'WEB_DEVICE';
    try {
      final deviceInfo = DeviceInfoPlugin();
      if (Platform.isAndroid) {
        return (await deviceInfo.androidInfo).id;
      } else if (Platform.isIOS) {
        return (await deviceInfo.iosInfo).identifierForVendor ?? '';
      }
    } catch (_) {}
    return '';
  }

  static String _randomId() {
    final r = Random.secure();
    return List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  static String _platformName() {
    if (kIsWeb) return 'web';
    return Platform.operatingSystem;
  }

  // ================== جلب اسم الجهاز ==================

  static Future<String> getDeviceName() async {
    if (_cachedDeviceName != null) return _cachedDeviceName!;

    final deviceInfo = DeviceInfoPlugin();
    String name = 'جهاز غير معروف';

    try {
      if (kIsWeb) {
        final web = await deviceInfo.webBrowserInfo;
        final browser = _browserName(web.browserName);
        final os = _webOs(web.userAgent ?? web.platform ?? '');
        name = '$browser - $os';
      } else if (Platform.isAndroid) {
        final a = await deviceInfo.androidInfo;
        final brand = _capitalize(a.manufacturer.isNotEmpty ? a.manufacturer : a.brand);
        final model = a.model;
        name = model.toLowerCase().startsWith(brand.toLowerCase())
            ? model
            : '$brand $model';
      } else if (Platform.isIOS) {
        final i = await deviceInfo.iosInfo;
        // مثال: "iPhone منصور (iPhone15,3)"
        name = '${i.name} (${i.utsname.machine})';
      } else if (Platform.isWindows) {
        final w = await deviceInfo.windowsInfo;
        name = 'Windows - ${w.computerName}';
      } else if (Platform.isMacOS) {
        final m = await deviceInfo.macOsInfo;
        name = '${m.computerName} (${m.model})';
      } else if (Platform.isLinux) {
        final l = await deviceInfo.linuxInfo;
        name = 'Linux - ${l.prettyName}';
      }
    } catch (e) {
      debugPrint('getDeviceName error: $e');
    }

    _cachedDeviceName = name;
    return name;
  }

  static String _browserName(BrowserName b) {
    switch (b) {
      case BrowserName.chrome:
        return 'Chrome';
      case BrowserName.edge:
        return 'Edge';
      case BrowserName.firefox:
        return 'Firefox';
      case BrowserName.safari:
        return 'Safari';
      case BrowserName.opera:
        return 'Opera';
      case BrowserName.samsungInternet:
        return 'Samsung Internet';
      case BrowserName.msie:
        return 'Internet Explorer';
      default:
        return 'متصفح';
    }
  }

  static String _webOs(String ua) {
    final u = ua.toLowerCase();
    if (u.contains('android')) return 'Android';
    if (u.contains('iphone')) return 'iPhone';
    if (u.contains('ipad')) return 'iPad';
    if (u.contains('windows')) return 'Windows';
    if (u.contains('mac')) return 'Mac';
    if (u.contains('linux')) return 'Linux';
    return 'Web';
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // ================== ترحيل المستند القديم للمعرّف الجديد ==================

  static Future<void> _migrateLegacyDevice(
    CollectionReference<Map<String, dynamic>> devicesCollection,
    String deviceId,
  ) async {
    final legacyId = await _getLegacyDeviceId();
    if (legacyId.isEmpty || legacyId == deviceId) return;

    final legacyDoc = await devicesCollection.doc(legacyId).get();
    if (!legacyDoc.exists) return;

    final data = Map<String, dynamic>.from(legacyDoc.data() ?? {});
    data['deviceId'] = deviceId;

    await devicesCollection.doc(deviceId).set(data);
    await devicesCollection.doc(legacyId).delete();
  }

  // ================== فحص موافقة الجهاز ==================

  static Future<bool> checkDeviceApproval() async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) return false;

    final deviceId = await getDeviceId();

    final devicesCollection =
        _firestore.collection('users').doc(uid).collection('trusted_devices');

    var doc = await devicesCollection.doc(deviceId).get();

    if (!doc.exists) {
      await _migrateLegacyDevice(devicesCollection, deviceId);
      doc = await devicesCollection.doc(deviceId).get();
    }

    final deviceName = await getDeviceName();

    // ================== الجهاز موجود مسبقاً ==================

    if (doc.exists) {
      final data = doc.data();

      if (data == null) {
        await _auth.signOut();

        return false;
      }

      // ================== الجهاز محظور ==================

      if (data['blocked'] == true) {
        await _auth.signOut();

        return false;
      }

      // ================== الجهاز غير موافق عليه ==================

      if (data['approved'] != true) {
        // زيادة عدد المحاولات

        await devicesCollection.doc(deviceId).update({
          'deviceName': deviceName,
          'failedAttempts': FieldValue.increment(1),
        });

        final updatedDoc = await devicesCollection.doc(deviceId).get();

        final attempts = updatedDoc.data()?['failedAttempts'] ?? 0;

        // حظر تلقائي بعد 5 محاولات

        if (attempts >= 5) {
          await devicesCollection.doc(deviceId).update({
            'blocked': true,
          });

          await _auth.signOut();
        }

        // ينتظر الموافقة
        return false;
      }

      // ================== تحديث آخر دخول ==================
      // بدون انتظار: الكتابة تُرسل في الخلفية ولا تؤخر فتح التطبيق.
      // (انتظار كتابة Firestore بدون إنترنت لا ينتهي → كان التطبيق يعلق)

      unawaited(devicesCollection.doc(deviceId).update({
        'deviceName': deviceName,
        'platform': _platformName(),
        'lastLogin': FieldValue.serverTimestamp(),
        'failedAttempts': 0,
      }).catchError((Object e) {
        debugPrint('⚠️ lastLogin update failed: $e');
      }));

      return true;
    }

    // ================== أول جهاز بالحساب ==================

    final allDevices = await devicesCollection.get();

    final isFirstDevice = allDevices.docs.isEmpty;

    // ================== أول جهاز = أساسي ==================

    if (isFirstDevice) {
      await devicesCollection.doc(deviceId).set({
        'deviceId': deviceId,

        'deviceName': deviceName,

        // الإيميل

        'email': _auth.currentUser?.email ?? '',

        // موافقة تلقائية

        'approved': true,

        // الجهاز الأساسي

        'isPrimary': true,

        // إدارة الأجهزة

        'canApproveDevices': true,

        // غير محظور

        'blocked': false,

        // عداد المحاولات

        'failedAttempts': 0,

        // نوع النظام

        'platform': _platformName(),

        // تواريخ

        'createdAt': FieldValue.serverTimestamp(),

        'approvedAt': FieldValue.serverTimestamp(),

        'lastLogin': FieldValue.serverTimestamp(),
      });

      return true;
    }

    // ================== جهاز إضافي يحتاج موافقة ==================

    await devicesCollection.doc(deviceId).set({
      'deviceId': deviceId,

      'deviceName': deviceName,

      // الإيميل

      'email': _auth.currentUser?.email ?? '',

      // غير معتمد

      'approved': false,

      // ليس أساسي

      'isPrimary': false,

      // لا يملك صلاحيات

      'canApproveDevices': false,

      // غير محظور

      'blocked': false,

      // عداد المحاولات

      'failedAttempts': 1,

      // نوع النظام

      'platform': _platformName(),

      // تواريخ

      'createdAt': FieldValue.serverTimestamp(),

      'lastLogin': FieldValue.serverTimestamp(),
    });

    // ================== إنشاء طلب موافقة ==================

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('device_requests')
        .add({
      'deviceId': deviceId,

      'deviceName': deviceName,

      // الإيميل

      'email': _auth.currentUser?.email ?? '',

      'platform': _platformName(),

      'status': 'pending',

      'createdAt': FieldValue.serverTimestamp(),
    });

    // الجهاز يبقى بصفحة الانتظار

    return false;
  }

  // ================== تعيين جهاز كأساسي ==================

  static Future<void> setPrimaryDevice(
    String newPrimaryDeviceId,
  ) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) return;

    final devicesCollection =
        _firestore.collection('users').doc(uid).collection('trusted_devices');

    final devices = await devicesCollection.get();

    // إزالة الأساسية من الجميع

    for (var doc in devices.docs) {
      await doc.reference.update({
        'isPrimary': false,
        'canApproveDevices': false,
      });
    }

    // تعيين الجهاز الجديد كأساسي

    await devicesCollection.doc(newPrimaryDeviceId).update({
      'isPrimary': true,
      'approved': true,
      'blocked': false,
      'canApproveDevices': true,
      'failedAttempts': 0,
      'approvedAt': FieldValue.serverTimestamp(),
      'lastLogin': FieldValue.serverTimestamp(),
    });
  }

  // ================== حذف جهاز ==================
  static Future<void> removeDevice(
    String deviceId,
  ) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) return;

    final userRef = _firestore.collection('users').doc(uid);

    final deviceRef = userRef.collection('trusted_devices').doc(deviceId);

    final doc = await deviceRef.get();

    if (!doc.exists) return;

    final data = doc.data();

    if (data == null) return;

    // منع حذف الجهاز الأساسي
    if (data['isPrimary'] == true) {
      throw Exception(
        'لا يمكن حذف الجهاز الأساسي',
      );
    }

    // حذف الجهاز
    await deviceRef.delete();

    // حذف التوكنات المرتبطة بالجهاز
    final tokenDocs = await userRef
        .collection('tokens')
        .where('deviceId', isEqualTo: deviceId)
        .get();

    for (final tokenDoc in tokenDocs.docs) {
      await tokenDoc.reference.delete();
    }
  }

  // ================== حظر جهاز ==================

  static Future<void> blockDevice(
    String deviceId,
  ) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) return;

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('trusted_devices')
        .doc(deviceId)
        .update({
      'blocked': true,
    });
  }

  // ================== إلغاء حظر جهاز ==================

  static Future<void> unblockDevice(
    String deviceId,
  ) async {
    final uid = _auth.currentUser?.uid;

    if (uid == null) return;

    await _firestore
        .collection('users')
        .doc(uid)
        .collection('trusted_devices')
        .doc(deviceId)
        .update({
      'blocked': false,
      'approved': true,
    });
  }
}
