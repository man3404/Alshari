import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:liver/main.dart' show AuthChecker, navigatorKey;
import 'package:liver/core/services/notification_service.dart';
import 'package:liver/core/services/activity_tracker.dart';
import 'package:liver/core/services/device_service.dart';
import 'package:liver/core/theme/app_colors.dart';

/// منطق الجلسة على مستوى التطبيق كله (وليس صفحة واحدة):
/// مهلة عدم النشاط، مهلة الخلفية، حفظ توكن FCM، مراقبة الحظر، تسجيل الخروج.
mixin SessionGuard<T extends StatefulWidget>
    on State<T>, WidgetsBindingObserver {
  static const Duration idleTimeout = Duration(minutes: 15);
  static const Duration idleWarningBefore = Duration(seconds: 60);
  static const Duration backgroundTimeout = Duration(minutes: 5);

  static const vapidKey =
      'BPizYM--thw6rwvJoNVKb2Wa63H87q6LPexEKmMgVDPLFA9kHwGdDriQpqdvGF8Kii-zaII1Rn0GSHJpZOs9u5c';

  final NotificationService _notificationService = NotificationService();

  Timer? _idleTimer;
  Timer? _bgTimer;
  bool _idleWarningShown = false;
  bool _leaving = false;

  /// وقت دخول التطبيق للخلفية — المؤقتات لا تعمل والتطبيق معلّق (خصوصاً iOS)
  /// لذلك نحسب المدة عند العودة بدل الاعتماد على Timer فقط
  DateTime? _pausedAt;

  StreamSubscription<void>? _activitySub;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _blockedSub;
  StreamSubscription<String>? _tokenRefreshSub;

  // ─────────────────────────────────────────────
  //  تشغيل / إيقاف
  // ─────────────────────────────────────────────
  void startSessionGuard() {
    WidgetsBinding.instance.addObserver(this);
    resetIdleTimer();
    _activitySub = ActivityTracker.onActivity.listen((_) => resetIdleTimer());
    _watchBlockedUser();
    _saveToken();
    _tokenRefreshSub =
        FirebaseMessaging.instance.onTokenRefresh.listen(_writeToken);
  }

  void stopSessionGuard() {
    _idleTimer?.cancel();
    _bgTimer?.cancel();
    _activitySub?.cancel();
    _blockedSub?.cancel();
    _tokenRefreshSub?.cancel();
    WidgetsBinding.instance.removeObserver(this);
  }

  // ─────────────────────────────────────────────
  //  عدم النشاط
  // ─────────────────────────────────────────────
  void resetIdleTimer() {
    if (_idleWarningShown) return;
    _idleTimer?.cancel();
    _idleTimer = Timer(idleTimeout - idleWarningBefore, _showIdleWarning);
  }

  Future<void> _showIdleWarning() async {
    if (!mounted || _idleWarningShown) return;
    _idleWarningShown = true;

    int secondsLeft = idleWarningBefore.inSeconds;
    Timer? countdown;
    bool loggedOut = false;

    final stay = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: false,
      builder: (dialogContext) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          countdown ??= Timer.periodic(const Duration(seconds: 1), (t) {
            secondsLeft--;
            if (secondsLeft <= 0) {
              t.cancel();
              loggedOut = true;
              Navigator.of(dialogContext).pop(false);
            } else if (ctx.mounted) {
              setDialogState(() {});
            }
          });

          return Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              icon: const Icon(Icons.timer_outlined,
                  size: 44, color: AppColors.goldPrimary),
              title: const Text('هل ما زلت هنا؟'),
              content: Text(
                'سيتم قفل التطبيق تلقائياً لعدم النشاط خلال\n$secondsLeft ثانية',
                textAlign: TextAlign.center,
                style: const TextStyle(height: 1.8),
              ),
              actionsAlignment: MainAxisAlignment.center,
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(false),
                  child: const Text('خروج'),
                ),
                FilledButton(
                  style: FilledButton.styleFrom(
                      backgroundColor: AppColors.goldPrimary),
                  onPressed: () => Navigator.of(dialogContext).pop(true),
                  child: const Text('متابعة العمل'),
                ),
              ],
            ),
          );
        },
      ),
    );

    countdown?.cancel();
    _idleWarningShown = false;

    if (!mounted) return;
    if (stay == true && !loggedOut) {
      resetIdleTimer();
    } else if (loggedOut) {
      lockApp();
    } else {
      logout();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    switch (state) {
      case AppLifecycleState.paused:
      case AppLifecycleState.hidden:
        _pausedAt ??= DateTime.now();
        _idleTimer?.cancel();
        _bgTimer?.cancel();
        _bgTimer = Timer(backgroundTimeout, lockApp);
        break;
      case AppLifecycleState.resumed:
        _bgTimer?.cancel();
        _bgTimer = null;
        final pausedAt = _pausedAt;
        _pausedAt = null;
        if (pausedAt != null &&
            DateTime.now().difference(pausedAt) >= backgroundTimeout) {
          lockApp();
        } else {
          resetIdleTimer();
        }
        break;
      default:
        break;
    }
  }

  // ─────────────────────────────────────────────
  //  القفل / تسجيل الخروج
  // ─────────────────────────────────────────────
  void _stopTimers() {
    _idleTimer?.cancel();
    _bgTimer?.cancel();
  }

  /// يرجع للجذر (AuthChecker) بحالة جديدة → فحص الاشتراك ثم البصمة.
  void _goToRoot() {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => AuthChecker(key: UniqueKey())),
      (route) => false,
    );
  }

  /// قفل الجلسة بعد عدم النشاط أو البقاء في الخلفية.
  /// الجوال: يطلب البصمة من جديد (بدون exit(0) الذي ترفضه Apple).
  /// الويب: لا توجد بصمة → تسجيل خروج.
  Future<void> lockApp() async {
    if (!mounted || _leaving) return;
    if (kIsWeb) return logout();
    _leaving = true;
    _stopTimers();
    _goToRoot();
  }

  /// تسجيل خروج حقيقي من الحساب
  Future<void> logout() async {
    if (!mounted || _leaving) return;
    _leaving = true;
    _stopTimers();

    await _notificationService.cancelAllNotifications();
    await FirebaseAuth.instance.signOut();
    _goToRoot();
  }

  Future<void> confirmLogout() async {
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: AppColors.whiteCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('تسجيل الخروج',
              style: TextStyle(
                  color: AppColors.textDark, fontWeight: FontWeight.bold)),
          content: const Text('هل تريد تسجيل الخروج؟',
              style: TextStyle(color: AppColors.textBody)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('إلغاء',
                  style: TextStyle(
                      color: AppColors.goldPrimary,
                      fontWeight: FontWeight.w700)),
            ),
            FilledButton(
              style:
                  FilledButton.styleFrom(backgroundColor: Colors.red.shade700),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('خروج'),
            ),
          ],
        ),
      ),
    );
    if (ok == true) logout();
  }

  // ─────────────────────────────────────────────
  //  الحظر
  // ─────────────────────────────────────────────
  void _watchBlockedUser() {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return;
    _blockedSub = AppDb.instance
        .collection('users')
        .doc(user.uid)
        .snapshots()
        .listen((doc) async {
      if (doc.data()?['isBlocked'] == true && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم حظر حسابك')),
        );
        await logout();
      }
    });
  }

  // ─────────────────────────────────────────────
  //  توكن الإشعارات
  // ─────────────────────────────────────────────
  Future<void> _saveToken() async {
    try {
      await FirebaseMessaging.instance.requestPermission();
      final token = kIsWeb
          ? await FirebaseMessaging.instance.getToken(vapidKey: vapidKey)
          : await FirebaseMessaging.instance.getToken();
      if (token != null) await _writeToken(token);
    } catch (e) {
      debugPrint('Save Token Error: $e');
    }
  }

  Future<void> _writeToken(String token) async {
    try {
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) return;

      String deviceName = 'جهاز غير معروف';
      String deviceId = 'unknown';
      try {
        deviceId = await DeviceService.getDeviceId();
        deviceName = await DeviceService.getDeviceName();
      } catch (e) {
        debugPrint('Device info error: $e');
      }

      await AppDb.instance
          .collection('users')
          .doc(user.uid)
          .collection('tokens')
          .doc(token)
          .set({
        'token': token,
        'deviceId': deviceId,
        'deviceName': deviceName,
        'email': user.email ?? '',
        'name': user.displayName ?? 'مستخدم',
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    } catch (e) {
      debugPrint('Write Token Error: $e');
    }
  }
}
