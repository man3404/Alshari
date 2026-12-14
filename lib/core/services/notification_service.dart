import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:liver/core/utils/contract_dates.dart';
import 'package:liver/features/memos/services/memo_alarm_service.dart';
import 'package:liver/features/tasks/services/task_alarm_service.dart';

/// معالج واحد لأزرار الإشعارات والتطبيق في الخلفية أو مغلق (Isolate منفصل)
/// المكتبة تحفظ معالج خلفية واحد فقط للتطبيق كله، فنوزّع منه على
/// منبه المذكرات ومنبه المهام حسب نوع الإشعار.
@pragma('vm:entry-point')
Future<void> appNotificationBackgroundHandler(NotificationResponse r) async {
  // منبه مذكرة → تأجيل / تم
  if (MemoAlarmPayload.decode(r.payload) != null) {
    await memoAlarmBackgroundHandler(r);
    return;
  }
  // منبه مهمة → تأجيل / تم الإنجاز
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  await TaskAlarmService.handleResponse(r, background: true);
}

class NotificationService {
  static final NotificationService _instance = NotificationService._internal();

  factory NotificationService() => _instance;

  NotificationService._internal();

  final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
      FlutterLocalNotificationsPlugin();

  // ✅ تتبع حالة التهيئة
  bool _isInitialized = false;

  /// نافذة التنبيه: الأقساط المستحقة خلال هذا العدد من الأيام (أو المتأخرة)
  static const int reminderWindowDays = 10;

  /// نص الأيام بالعربي: يوم / يومان / 3 أيام / 11 يوماً
  static String daysText(int n) {
    if (n == 1) return 'يوم واحد';
    if (n == 2) return 'يومان';
    if (n >= 3 && n <= 10) return '$n أيام';
    return '$n يوماً';
  }

  // ================== تهيئة الإشعارات ==================

  Future<void> initialize() async {
    // منع التهيئة المزدوجة

    if (_isInitialized) return;

    _isInitialized = true;

    const AndroidInitializationSettings initializationSettingsAndroid =
        AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );

    final DarwinInitializationSettings initializationSettingsIOS =
        DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
      defaultPresentAlert: true,
      defaultPresentSound: true,
      defaultPresentBadge: true,
      // أزرار منبه المهام (تم الإنجاز / تأجيل) على آيفون
      notificationCategories: TaskAlarmService.darwinCategories,
    );

    final InitializationSettings initializationSettings =
        InitializationSettings(
      android: initializationSettingsAndroid,
      iOS: initializationSettingsIOS,
    );

    try {
      // ⚠️ هذا هو الـ initialize الوحيد في التطبيق — هو الذي يستقبل الضغطات.
      // بدون هذين المعالجين لا تُفتح شاشة المنبه عند الرنين أو الضغط على الإشعار.
      await flutterLocalNotificationsPlugin.initialize(
        initializationSettings,
        onDidReceiveNotificationResponse: onNotificationTap,
        onDidReceiveBackgroundNotificationResponse:
            appNotificationBackgroundHandler,
      );
    } catch (e) {
      debugPrint(
        'خطأ تهيئة الإشعارات: $e',
      );
    }
  }

  /// الضغط على إشعار أو أحد أزراره والتطبيق مفتوح أو في الخلفية،
  /// وكذلك فتح المنبه بملء الشاشة والتطبيق يعمل في الخلفية.
  static void onNotificationTap(NotificationResponse r) {
    // منبه المذكرات → شاشة المنبه أو تنفيذ (تأجيل / تم)
    if (MemoAlarmService.handleResponse(r)) return;
    // منبه المهام → نافذة (تم / تأجيل) أو تنفيذ الزر
    TaskAlarmService.handleResponse(r);
  }

  // ================== طلب صلاحيات الإشعارات ==================

  Future<void> requestPermissions() async {
    // WEB لا يدعم flutter_local_notifications

    if (kIsWeb) return;

    try {
      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
    } catch (e) {
      debugPrint(
        'خطأ صلاحيات الإشعارات: $e',
      );
    }
  }

  // ================== إظهار إشعار ==================

  Future<void> showNotificationWithSound({
    required int id,
    required String title,
    required String body,
  }) async {
    // WEB لا يدعم flutter_local_notifications

    if (kIsWeb) return;

    try {
      final AndroidNotificationDetails androidPlatformChannelSpecifics =
          AndroidNotificationDetails(
        'rent_notifications_channel_v2',
        'إشعارات الإيجار',
        channelDescription: 'تنبيهات مواعيد استحقاق الإيجار',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        vibrationPattern: Int64List.fromList([
          0,
          500,
          1000,
          500,
        ]),
      );

      const DarwinNotificationDetails iOSPlatformChannelSpecifics =
          DarwinNotificationDetails(
        presentAlert: true,
        presentSound: true,
        presentBadge: true,
      );

      final NotificationDetails platformChannelSpecifics = NotificationDetails(
        android: androidPlatformChannelSpecifics,
        iOS: iOSPlatformChannelSpecifics,
      );

      await flutterLocalNotificationsPlugin.show(
        id,
        title,
        body,
        platformChannelSpecifics,
      );
    } catch (e) {
      debugPrint(
        'خطأ إظهار الإشعار: $e',
      );
    }
  }

  // ================== إرسال إشعارات العقود ==================

  /// أكثر من هذا العدد → إشعار ملخّص واحد بدل سيل من الإشعارات عند كل دخول
  static const int _maxSeparateNotifications = 3;

  // ================== التحكم بظهور الإشعارات عند فتح التطبيق ==================

  static const String _kEnabledKey = 'rent_notifications_enabled';
  static const String _kLastSentKey = 'rent_notifications_last_sent';

  /// هل تنبيهات الإيجار مفعّلة؟ (افتراضياً: نعم)
  static Future<bool> isEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kEnabledKey) ?? true;
  }

  /// تشغيل/إيقاف تنبيهات الإيجار (لزر في صفحة الإعدادات مثلاً)
  static Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kEnabledKey, value);
  }

  static String _todayKey() {
    final now = DateTime.now();
    return '${now.year}-${now.month}-${now.day}';
  }

  /// [force] = true يتجاوز قيد "مرة واحدة يومياً" (للزر اليدوي مثلاً)
  Future<void> sendDueDateNotifications(
    List<Map<String, dynamic>> contracts, {
    bool force = false,
  }) async {
    if (contracts.isEmpty) return;

    final prefs = await SharedPreferences.getInstance();

    // الإشعارات موقوفة من المستخدم
    if (!(prefs.getBool(_kEnabledKey) ?? true)) return;

    // أُرسلت اليوم مسبقاً → فتح التطبيق للتصفح فقط بدون إشعارات
    if (!force && prefs.getString(_kLastSentKey) == _todayKey()) return;

    await prefs.setString(_kLastSentKey, _todayKey());

    if (contracts.length > _maxSeparateNotifications) {
      final overdue =
          contracts.where((c) => (c['daysRemaining'] as int) < 0).length;
      final today =
          contracts.where((c) => (c['daysRemaining'] as int) == 0).length;
      final soon = contracts.length - overdue - today;

      final parts = <String>[
        if (overdue > 0) '$overdue متأخرة',
        if (today > 0) '$today مستحقة اليوم',
        if (soon > 0) '$soon قريبة',
      ];

      await showNotificationWithSound(
        id: 1000,
        title: overdue > 0 ? '⚠️ لديك دفعات متأخرة' : '⏰ دفعات مستحقة قريباً',
        body: 'الأقساط: ${parts.join(' • ')}',
      );
      return;
    }

    for (int i = 0; i < contracts.length; i++) {
      final contract = contracts[i];

      final daysRemaining = contract['daysRemaining'] as int;

      String title;

      String body;

      final apt = (contract['apartmentNumber'] ?? '').toString();
      final who = apt.isEmpty
          ? '${contract['tenantName']}'
          : '${contract['tenantName']} • شقة $apt';

      if (daysRemaining < 0) {
        title = '⚠️ دفعة متأخرة';

        body = '$who - متأخر ${daysText(-daysRemaining)}';
      } else if (daysRemaining == 0) {
        title = '📅 موعد السداد اليوم';

        body = '$who - يجب السداد اليوم';
      } else {
        title = '⏰ تذكير: موعد سداد قريب';

        body = '$who - متبقي ${daysText(daysRemaining)}';
      }

      await showNotificationWithSound(
        id: i + 1000,
        title: title,
        body: body,
      );

      await Future.delayed(
        const Duration(
          seconds: 1,
        ),
      );
    }
  }

  // ================== إرسال إشعارات بالخلفية ==================

  Future<void> sendBackgroundNotifications() async {
    try {
      final userId = FirebaseAuth.instance.currentUser?.uid;

      if (userId == null || userId.isEmpty) {
        return;
      }

      final contracts = await fetchDueContracts(
        userId,
      );

      if (contracts.isEmpty) {
        return;
      }

      await sendDueDateNotifications(
        contracts,
      );
    } catch (e) {
      debugPrint(
        'خطأ في إرسال الإشعارات الخلفية: $e',
      );
    }
  }

  // ================== جلب العقود المستحقة ==================
  // يقرأ الأقساط (هجري أو ميلادي) ويرجع غير المسددة القريبة أو المتأخرة

  Future<List<Map<String, dynamic>>> fetchDueContracts(
    String userId,
  ) async {
    final List<Map<String, dynamic>> dueContracts = [];

    try {
      final contractsSnapshot = await AppDb.instance
          .collection('contracts')
          .where('userId', isEqualTo: userId)
          .get();

      for (final doc in contractsSnapshot.docs) {
        final data = doc.data();
        final tenantName = data['tenantName']?.toString() ?? 'مستأجر';
        final apartmentNumber = data['apartmentNumber']?.toString() ?? '';

        void addIfDue(dynamic rawDate, String type) {
          final dueDate = ContractDates.parse(rawDate);
          if (dueDate == null)
            return; // تاريخ غير صالح → تجاهل بدل اعتباره اليوم
          final daysRemaining = ContractDates.daysUntil(dueDate);
          if (daysRemaining <= reminderWindowDays) {
            dueContracts.add({
              'contractId': doc.id,
              'tenantName': tenantName,
              'apartmentNumber': apartmentNumber,
              'daysRemaining': daysRemaining,
              'dueDate': dueDate,
              'type': type,
            });
          }
        }

        final installments = data['installments'];
        if (installments is List && installments.isNotEmpty) {
          for (int i = 0; i < installments.length; i++) {
            final inst = installments[i];
            if (inst is! Map || inst['isPaid'] == true) continue;
            addIfDue(inst['dueDate'], 'قسط رقم ${i + 1}');
          }
        } else if (data['dueDate'] != null && data['isPaid'] != true) {
          // عقود قديمة بتاريخ استحقاق واحد
          addIfDue(data['dueDate'], 'الدفعة المستحقة');
        }
      }

      dueContracts.sort((a, b) =>
          (a['daysRemaining'] as int).compareTo(b['daysRemaining'] as int));
    } catch (e) {
      debugPrint('خطأ في جلب العقود: $e');
    }

    return dueContracts;
  }

  // ================== حذف جميع الإشعارات ==================

  Future<void> cancelAllNotifications() async {
    // WEB لا يدعم flutter_local_notifications

    if (kIsWeb) return;

    try {
      await flutterLocalNotificationsPlugin.cancelAll();
    } catch (e) {
      debugPrint(
        'خطأ إلغاء الإشعارات: $e',
      );
    }
  }
}
