import 'dart:async';
import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:liver/core/data/app_db.dart';
import 'package:liver/core/services/notification_service.dart';
import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/firebase_options.dart';

/// أزرار المنبّه والتطبيق في الخلفية أو مغلق (يعمل في Isolate منفصل)
@pragma('vm:entry-point')
void taskAlarmBackgroundHandler(NotificationResponse response) {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  TaskAlarmService.handleResponse(response, background: true);
}

/// حالة صلاحيات المنبّه (لعرض تنبيه للمستخدم إذا كان شيء ناقص)
typedef AlarmHealth = ({bool notifications, bool exact});

/// ═════════════════════════════════════════════════════════════════════
///  منبّه المهام — TaskAlarmService
///
///  • يرن بصوت المنبّه (قناة alarm) ويتكرر الصوت حتى يتفاعل المستخدم
///  • يظهر بملء الشاشة فوق شاشة القفل
///  • زرّان: «تم الإنجاز» و «تأجيل» (مدة التأجيل قابلة للضبط)
///  • تكرار: مرة واحدة / يومياً / أسبوعياً / شهرياً / سنوياً
///      - اليومي والأسبوعي: تكرار من النظام نفسه
///      - الشهري والسنوي: موعدان قادمان محسوبان بدقة
///        (يحفظ يوم الشهر الأصلي: 31 → 28 فبراير → 31 مارس)
///  • تذكير مسبق هادئ قبل المنبّه (15 د / 30 د / ساعة / يوم)
///  • تجربة المنبّه بضغطة زر
///  • فحص الصلاحيات (الإشعارات + المنبّه الدقيق)
///  • المنبّهات محلية على الجهاز، وتُزامن من Firestore عند فتح التطبيق
///
///  الربط في main.dart:
///    TaskAlarmService.navigatorKey     = navigatorKey;
///    TaskAlarmService.alarmPageBuilder = (d) => TaskAlarmPage(data: d);
///    TaskAlarmService.onReminderTap    = (d) => ...فتح صفحة المهام...; // اختياري
///    TaskAlarmService.timeZoneResolver = ...;                          // اختياري
///    await TaskAlarmService.createChannel();
///    TaskAlarmService.startWatcher();   // بعد runApp
/// ═════════════════════════════════════════════════════════════════════
class TaskAlarmService {
  TaskAlarmService._();

  // ═══════════════════════════ الثوابت ═══════════════════════════

  /// قناة النغمة الافتراضية — مع نغمة مخصصة تصبح task_alarm_<رقم>
  /// (Android لا يسمح بتغيير صوت قناة بعد إنشائها)
  static const String _defaultChannelId = 'task_alarm_channel';
  static const String _reminderChannelId = 'task_reminder_channel';
  static const String channelName = 'منبّه المهام';
  static const String _channelDesc =
      'تنبيهات المهام بصوت المنبّه حتى تتفاعل معها';
  static const String _reminderChannelName = 'تذكير مسبق بالمهام';
  static const String _reminderChannelDesc = 'إشعار هادئ قبل موعد منبّه المهمة';

  static const String defaultToneUri = 'content://settings/system/alarm_alert';
  static const String defaultToneTitle = 'نغمة المنبّه الافتراضية';

  static const String categoryId = 'task_alarm';
  static const String actionDone = 'task_done';
  static const String actionSnooze = 'task_snooze';

  /// مدة التأجيل الافتراضية قبل أن يغيّرها المستخدم
  static const int snoozeMinutes = 10;

  /// خيارات التأجيل في نافذة المنبّه (بالدقائق)
  static const List<int> snoozeOptions = [5, 10, 15, 30];

  /// خيارات التذكير المسبق (بالدقائق) — 0 = بدون
  static const List<int> remindOptions = [15, 30, 60, 1440];

  /// معرّف مهمة التجربة
  static const String testTaskId = '__test__';

  static const String _typeAlarm = 'task_alarm';
  static const String _typeReminder = 'task_reminder';

  // مفاتيح الإعدادات المحفوظة
  static const String _kToneUri = 'task_alarm_tone_uri';
  static const String _kToneTitle = 'task_alarm_tone_title';
  static const String _kSnooze = 'task_alarm_snooze_minutes';
  static const String _kTzName = 'task_alarm_tz_name';

  static const MethodChannel _native = MethodChannel('my_smart_app/alarm_tone');

  static final Int64List _vibration =
      Int64List.fromList([0, 1000, 500, 1000, 500, 1000]);

  /// لون الإشعار (ذهبي الهوية)
  static const Color _accent = Color(0xFFC9A227);

  // ═══════════════════════════ الربط مع التطبيق ═══════════════════════════

  /// يُضبط من main.dart
  static GlobalKey<NavigatorState>? navigatorKey;
  static Widget Function(Map<String, dynamic> data)? alarmPageBuilder;

  /// عند الضغط على «التذكير المسبق» (مثلاً فتح صفحة المهام) — اختياري
  static void Function(Map<String, dynamic> data)? onReminderTap;

  /// يرجع اسم المنطقة الزمنية للجهاز مثل 'Asia/Riyadh' — اختياري
  /// مع الحزمة flutter_timezone:
  ///   TaskAlarmService.timeZoneResolver =
  ///       () async => (await FlutterTimezone.getLocalTimezone()).identifier;
  ///   (في الإصدارات القديمة من الحزمة: () => FlutterTimezone.getLocalTimezone())
  /// بدونه تُحسب المواعيد بتوقيت UTC (صحيح في السعودية لعدم وجود توقيت صيفي)
  static Future<String?> Function()? timeZoneResolver;

  // ═══════════════════════════ نطاقات المعرّفات ═══════════════════════════
  // نطاق خاص بالمهام حتى لا يتعارض مع إشعارات العقود (1000+)

  static const int _range = 100000000;
  static const int _alarmBase = 300000000; // الموعد القادم
  static const int _snoozeBase = 400000000; // الغفوة
  static const int _seriesBase = 500000000; // الموعد الذي يليه (شهري/سنوي)
  static const int _reminderBase = 600000000; // التذكير المسبق
  static const int _testId = 700000000; // تجربة المنبّه

  /// iOS يحتفظ بـ 64 إشعاراً مجدولاً فقط — نترك الباقي لإشعارات العقود
  static const int _iosBudget = 48;

  static final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get _isIOS =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// FNV-1a — ثابت بين التشغيلات (بخلاف String.hashCode)
  static int _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h % _range;
  }

  static int alarmId(String taskId) => _alarmBase + _hash(taskId);
  static int snoozeId(String taskId) => _snoozeBase + _hash(taskId);
  static int _seriesId(String taskId) => _seriesBase + _hash(taskId);
  static int _reminderId(String taskId) => _reminderBase + _hash(taskId);

  static bool _inRange(int id, int base) => id >= base && id < base + _range;

  /// إشعار يرن (منبّه / غفوة / موعد لاحق / تجربة)
  static bool _isRingingId(int id) =>
      _inRange(id, _alarmBase) ||
      _inRange(id, _snoozeBase) ||
      _inRange(id, _seriesBase) ||
      id == _testId;

  /// إشعار مجدول تملكه المهام (للتنظيف عند المزامنة)
  static bool _isScheduledTaskId(int id) =>
      _inRange(id, _alarmBase) ||
      _inRange(id, _seriesBase) ||
      _inRange(id, _reminderBase);

  // ═══════════════════════════ قفل التنفيذ ═══════════════════════════
  // الجدولة والإلغاء والمزامنة تُنفّذ بالتتابع حتى لا تتداخل
  // (مثلاً: تغيير النغمة + فتح التطبيق + تعديل مهمة في نفس اللحظة)

  static Future<void> _queue = Future<void>.value();

  static Future<T> _serial<T>(Future<T> Function() job) {
    final c = Completer<T>();
    _queue = _queue.then((_) async {
      try {
        c.complete(await job());
      } catch (e, s) {
        c.completeError(e, s);
      }
    });
    return c.future;
  }

  // ═══════════════════════════ الإعدادات ═══════════════════════════

  static String _toneUri = defaultToneUri;
  static String _toneTitle = defaultToneTitle;
  static int _snooze = snoozeMinutes;
  static bool _settingsLoaded = false;

  static String get toneTitle => _toneTitle;
  static bool get isDefaultTone => _toneUri == defaultToneUri;

  /// مدة التأجيل من زر الإشعار
  static int get snoozeDefault => _snooze;

  static String get channelId =>
      isDefaultTone ? _defaultChannelId : 'task_alarm_${_hash(_toneUri)}';

  /// تحميل الإعدادات (النغمة + مدة التأجيل) — آمن للاستدعاء المتكرر
  static Future<void> loadSettings() async {
    if (_settingsLoaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      _toneUri = p.getString(_kToneUri) ?? defaultToneUri;
      _toneTitle = p.getString(_kToneTitle) ?? defaultToneTitle;
      _snooze = p.getInt(_kSnooze) ?? snoozeMinutes;
    } catch (_) {}
    _settingsLoaded = true;
  }

  /// للتوافق مع الكود السابق
  static Future<void> loadTone() => loadSettings();

  /// تغيير مدة التأجيل الافتراضية
  /// بعدها أعد الجدولة (TasksRepository.syncAlarms) لتحديث نص زر الإشعار
  static Future<void> setSnoozeDefault(int minutes) async {
    await loadSettings();
    _snooze = minutes.clamp(1, 120);
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_kSnooze, _snooze);
    } catch (e) {
      debugPrint('خطأ حفظ مدة التأجيل: $e');
    }
  }

  // ─────────────── نغمة المنبّه ───────────────

  /// يفتح ملفات الجوال لاختيار ملف صوتي (دعاء، نغمة...)
  /// يرجع اسم النغمة، أو null إذا ألغى المستخدم
  static Future<String?> pickToneFromFiles() => _pickTone('pickFile');

  /// يفتح قائمة نغمات المنبّه في الجوال
  static Future<String?> pickToneFromPhone() => _pickTone('pickSystem');

  static Future<String?> _pickTone(String method) async {
    if (!_isAndroid) return null;
    await loadSettings();
    final res = await _native
        .invokeMapMethod<String, dynamic>(method, {'current': _toneUri});
    final uri = res?['uri'] as String?;
    if (uri == null || uri.isEmpty) return null;
    final title = (res?['title'] as String?)?.trim();
    await setTone(uri, (title == null || title.isEmpty) ? 'نغمة مخصصة' : title);
    return _toneTitle;
  }

  /// تغيير النغمة: قناة جديدة بالصوت الجديد وحذف القديمة
  /// بعدها يجب إعادة جدولة المنبّهات (TasksRepository.syncAlarms)
  static Future<void> setTone(String? uri, String? title) async {
    await loadSettings();
    final oldChannel = channelId;
    _toneUri = uri ?? defaultToneUri;
    _toneTitle = uri == null ? defaultToneTitle : (title ?? 'نغمة مخصصة');
    try {
      final p = await SharedPreferences.getInstance();
      if (uri == null) {
        await p.remove(_kToneUri);
        await p.remove(_kToneTitle);
      } else {
        await p.setString(_kToneUri, _toneUri);
        await p.setString(_kToneTitle, _toneTitle);
      }
      if (oldChannel != channelId) {
        await _android?.deleteNotificationChannel(oldChannel);
      }
    } catch (e) {
      debugPrint('خطأ حفظ نغمة المنبّه: $e');
    }
    await createChannel();
  }

  // ─────────────── المنطقة الزمنية ───────────────

  static Future<void>? _tzInit;

  static Future<void> _ensureTz() => _tzInit ??= _initTz();

  static Future<void> _initTz() async {
    tzdata.initializeTimeZones();
    tz.setLocalLocation(tz.UTC);
    try {
      final p = await SharedPreferences.getInstance();
      String? name;
      if (timeZoneResolver != null) {
        name = await timeZoneResolver!();
        // نحفظه حتى يستخدمه معالج الخلفية (لا يرى timeZoneResolver)
        if (name != null && name.isNotEmpty) await p.setString(_kTzName, name);
      }
      if (name == null || name.isEmpty) name = p.getString(_kTzName);
      if (name != null && name.isNotEmpty) {
        tz.setLocalLocation(tz.getLocation(name));
      }
    } catch (e) {
      debugPrint('تعذر تحديد المنطقة الزمنية، سيُستخدم UTC: $e');
    }
  }

  static Future<void> _prepare() async {
    await _ensureTz();
    await loadSettings();
  }

  // ═══════════════════════════ القنوات وتفاصيل الإشعار ═══════════════════════════

  /// فئة أزرار iOS — تُمرَّر في DarwinInitializationSettings
  /// (نص ثابت لأن iOS يسجّل الأزرار مرة واحدة عند التهيئة)
  static List<DarwinNotificationCategory> get darwinCategories => [
        DarwinNotificationCategory(
          categoryId,
          actions: [
            DarwinNotificationAction.plain(
              actionDone,
              'تم الإنجاز',
              options: {DarwinNotificationActionOption.foreground},
            ),
            DarwinNotificationAction.plain(actionSnooze, 'تأجيل'),
          ],
        ),
      ];

  /// إنشاء القنوات عند فتح التطبيق
  /// حتى تظهر في إعدادات الجوال ويمكن ضبطها قبل أول رنين
  static Future<void> createChannel() async {
    if (!_isAndroid) return;
    await loadSettings();
    try {
      final android = _android;
      await android?.createNotificationChannel(AndroidNotificationChannel(
        channelId,
        channelName,
        description: _channelDesc,
        importance: Importance.max,
        playSound: true,
        sound: UriAndroidNotificationSound(_toneUri),
        audioAttributesUsage: AudioAttributesUsage.alarm,
        enableVibration: true,
        vibrationPattern: _vibration,
      ));
      await android?.createNotificationChannel(const AndroidNotificationChannel(
        _reminderChannelId,
        _reminderChannelName,
        description: _reminderChannelDesc,
        importance: Importance.high,
        playSound: true,
        enableVibration: true,
      ));
    } catch (e) {
      debugPrint('خطأ إنشاء قنوات المنبّه: $e');
    }
  }

  /// نص الإشعار الموسّع بخط عريض (Android)
  static BigTextStyleInformation? _boldStyle(String? text) {
    if (text == null || text.isEmpty) return null;
    return BigTextStyleInformation(
      '<b>${_html(text)}</b>',
      htmlFormatBigText: true,
    );
  }

  /// تهريب رموز HTML في نص المستخدم
  static String _html(String s) => s
      .replaceAll('&', '&amp;')
      .replaceAll('<', '&lt;')
      .replaceAll('>', '&gt;')
      .replaceAll('\n', '<br>');

  /// تفاصيل إشعار المنبّه (يرن بإلحاح حتى التفاعل)
  static NotificationDetails _alarmDetails(
          {String? subText, String? bigText}) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: _channelDesc,
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          fullScreenIntent: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
          playSound: true,
          sound: UriAndroidNotificationSound(_toneUri),
          enableVibration: true,
          vibrationPattern: _vibration,
          // FLAG_INSISTENT = 4 → الصوت يتكرر حتى يتفاعل المستخدم
          additionalFlags: Int32List.fromList([4]),
          ongoing: true, // لا يُسحب جانباً — لازم تضغط زر
          autoCancel: false, // يستمر الرنين حتى تختار من النافذة
          visibility: NotificationVisibility.public,
          color: _accent,
          subText: subText,
          styleInformation: _boldStyle(bigText),
          ticker: 'منبّه مهمة',
          actions: [
            const AndroidNotificationAction(
              actionDone,
              'تم الإنجاز',
              showsUserInterface: true,
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              actionSnooze,
              'تأجيل ${minutesLabel(_snooze)}',
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
          interruptionLevel: InterruptionLevel.timeSensitive,
          categoryIdentifier: categoryId,
        ),
      );

  /// تفاصيل التذكير المسبق (إشعار عادي هادئ)
  static NotificationDetails _reminderDetails({String? bigText}) =>
      NotificationDetails(
        android: AndroidNotificationDetails(
          _reminderChannelId,
          _reminderChannelName,
          channelDescription: _reminderChannelDesc,
          importance: Importance.high,
          priority: Priority.high,
          category: AndroidNotificationCategory.reminder,
          autoCancel: true,
          color: _accent,
          styleInformation: _boldStyle(bigText),
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentBanner: true,
          presentList: true,
          presentSound: true,
        ),
      );

  // ═══════════════════════════ الصلاحيات ═══════════════════════════

  static bool _permissionsAsked = false;

  /// تُستدعى عند اختيار وقت منبّه: الإشعارات + المنبّه الدقيق + ملء الشاشة
  /// تُطلب مرة واحدة في الجلسة، إلا مع [force] (زر «تفعيل» من المستخدم)
  static Future<void> ensurePermissions({bool force = false}) async {
    if (kIsWeb) return;
    if (_permissionsAsked && !force) return;
    _permissionsAsked = true;
    try {
      final android = _android;
      if (android != null) {
        await android.requestNotificationsPermission();
        final exact = await android.canScheduleExactNotifications() ?? true;
        if (!exact) await android.requestExactAlarmsPermission();
        await android.requestFullScreenIntentPermission();
      }
      await _plugin
          .resolvePlatformSpecificImplementation<
              IOSFlutterLocalNotificationsPlugin>()
          ?.requestPermissions(alert: true, badge: true, sound: true);
    } catch (e) {
      debugPrint('خطأ صلاحيات المنبّه: $e');
    }
  }

  /// فحص الصلاحيات دون طلبها — لعرض تنبيه إذا كان المنبّه قد لا يرن
  static Future<AlarmHealth> checkHealth() async {
    if (!_isAndroid) return (notifications: true, exact: true);
    try {
      final android = _android;
      final n = await android?.areNotificationsEnabled() ?? true;
      final e = await android?.canScheduleExactNotifications() ?? true;
      return (notifications: n, exact: e);
    } catch (_) {
      return (notifications: true, exact: true);
    }
  }

  static Future<bool> _canExact() async {
    try {
      return await _android?.canScheduleExactNotifications() ?? true;
    } catch (_) {
      return true;
    }
  }

  // ═══════════════════════════ حساب المواعيد ═══════════════════════════

  /// مواعيد الرنين القادمة بالترتيب (فارغة = بدون منبّه أو مضى وغير مكرر)
  static Iterable<DateTime> _occurrences(TaskItem t, DateTime now) sync* {
    final at = t.alarmAt;
    if (at == null || t.isDone) return;
    if (!t.repeat.isRecurring) {
      if (at.isAfter(now)) yield at;
      return;
    }
    // مهمة مكررة لم تُنجز بعد → أول تكرار قادم بنفس الساعة
    var n = at;
    while (!n.isAfter(now)) {
      n = t.repeat.advance(n, anchorDay: t.repeatDay);
    }
    while (true) {
      yield n;
      n = t.repeat.advance(n, anchorDay: t.repeatDay);
    }
  }

  /// موعد الرنين القادم (null = لا يوجد)
  static DateTime? nextFire(TaskItem t, [DateTime? now]) {
    for (final d in _occurrences(t, now ?? DateTime.now())) {
      return d;
    }
    return null;
  }

  /// موعد التذكير المسبق القادم (null = لا يوجد)
  static DateTime? nextReminder(TaskItem t, [DateTime? now]) {
    if (t.remindBefore <= 0) return null;
    now ??= DateTime.now();
    final before = Duration(minutes: t.remindBefore);
    var tries = 0;
    for (final o in _occurrences(t, now)) {
      final r = o.subtract(before);
      if (r.isAfter(now)) return r;
      if (++tries >= 3) break;
    }
    return null;
  }

  /// كم موعداً نجدول مسبقاً لكل نوع تكرار
  static int _depth(TaskRepeat r) => switch (r) {
        TaskRepeat.monthly || TaskRepeat.yearly => 2,
        _ => 1,
      };

  /// التكرار من النظام نفسه (لليومي والأسبوعي فقط — الشهري يُحسب يدوياً
  /// لأن النظام يتخطى الأشهر التي لا تحوي يوم 31)
  static DateTimeComponents? _match(TaskRepeat r) => switch (r) {
        TaskRepeat.daily => DateTimeComponents.time,
        TaskRepeat.weekly => DateTimeComponents.dayOfWeekAndTime,
        _ => null,
      };

  // ═══════════════════════════ النصوص ═══════════════════════════

  /// «دقيقة / دقيقتين / 5 دقائق / 15 دقيقة»
  static String minutesLabel(int m) {
    if (m == 1) return 'دقيقة';
    if (m == 2) return 'دقيقتين';
    if (m >= 3 && m <= 10) return '$m دقائق';
    return '$m دقيقة';
  }

  /// وحدة العدد فقط: «دقائق» أو «دقيقة»
  static String minutesUnit(int m) => (m >= 3 && m <= 10) ? 'دقائق' : 'دقيقة';

  /// مدة مقروءة: «15 دقيقة / ساعة / ساعتين / يوم»
  static String durationLabel(int m) {
    if (m == 60) return 'ساعة';
    if (m == 120) return 'ساعتين';
    if (m == 1440) return 'يوم';
    if (m == 2880) return 'يومين';
    if (m % 1440 == 0) return '${m ~/ 1440} أيام';
    if (m % 60 == 0) return '${m ~/ 60} ساعات';
    return minutesLabel(m);
  }

  /// نص التذكير المسبق: «قبل 15 دقيقة / قبل ساعة / قبل يوم»
  static String remindLabel(int m) =>
      m <= 0 ? 'بدون' : 'قبل ${durationLabel(m)}';

  static String _body(TaskItem t) {
    final parts = <String>[
      if (t.details.isNotEmpty) t.details,
      if ((t.propertyName ?? '').isNotEmpty) '🏢 ${t.propertyName}',
    ];
    return parts.isEmpty ? 'حان موعد المهمة' : parts.join(' • ');
  }

  /// السطر الصغير في الإشعار: «أولوية عالية • يومياً»
  static String? _subText(TaskItem t) {
    final parts = <String>[
      if (t.priority == TaskPriority.high) 'أولوية ${t.priority.label}',
      if (t.repeat.isRecurring) t.repeat.adverb,
    ];
    return parts.isEmpty ? null : parts.join(' • ');
  }

  static Map<String, dynamic> _payloadMap(TaskItem t, String body) => {
        'type': _typeAlarm,
        'id': t.id,
        'title': t.title,
        'body': body,
        'details': t.details,
        'property': t.propertyName ?? '',
        'priority': t.priority.name,
        'repeat': t.repeat.name,
      };

  static Map<String, dynamic>? _decode(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final d = jsonDecode(payload);
      if (d is Map<String, dynamic> &&
          (d['type'] == _typeAlarm || d['type'] == _typeReminder)) {
        return d;
      }
    } catch (_) {}
    return null;
  }

  static bool isTest(Map<String, dynamic> data) => data['id'] == testTaskId;

  // ═══════════════════════════ الجدولة ═══════════════════════════

  static Future<void> _zoned({
    required int id,
    required String title,
    required String body,
    required DateTime at,
    required String payload,
    required NotificationDetails details,
    required bool exact,
    bool alarmClock = true,
    DateTimeComponents? match,
  }) async {
    await _plugin.zonedSchedule(
      id,
      title,
      body,
      tz.TZDateTime.from(at, tz.local),
      details,
      androidScheduleMode: !exact
          ? AndroidScheduleMode.inexactAllowWhileIdle
          : (alarmClock
              ? AndroidScheduleMode.alarmClock
              : AndroidScheduleMode.exactAllowWhileIdle),
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: match,
      payload: payload,
    );
  }

  /// يجدول منبّه المهمة وما يتبعه — يرجع عدد الإشعارات المجدولة
  /// (يُستدعى من داخل القفل فقط)
  static Future<int> _scheduleTask(
    TaskItem t, {
    required bool exact,
    int budget = 1 << 30,
    bool resetSnooze = false,
  }) async {
    if (resetSnooze) await _plugin.cancel(snoozeId(t.id));
    final now = DateTime.now();
    final occ = _occurrences(t, now).take(_depth(t.repeat)).toList();
    if (occ.isEmpty || budget <= 0) {
      await _cancelScheduled(t.id);
      return 0;
    }

    final body = _body(t);
    final title = '⏰ ${t.title}';
    final details = _alarmDetails(subText: _subText(t), bigText: body);
    final payload = jsonEncode(_payloadMap(t, body));
    var used = 0;

    // 1) الموعد القادم
    await _zoned(
      id: alarmId(t.id),
      title: title,
      body: body,
      at: occ.first,
      details: details,
      payload: payload,
      exact: exact,
      match: _match(t.repeat),
    );
    used++;

    // 2) الموعد الذي يليه (شهري/سنوي) — احتياط إن لم يُفتح التطبيق
    if (occ.length > 1 && used < budget) {
      await _zoned(
        id: _seriesId(t.id),
        title: title,
        body: body,
        at: occ[1],
        details: details,
        payload: payload,
        exact: exact,
      );
      used++;
    } else {
      await _plugin.cancel(_seriesId(t.id));
    }

    // 3) التذكير المسبق
    final remindAt = nextReminder(t, now);
    if (remindAt != null && used < budget) {
      await _zoned(
        id: _reminderId(t.id),
        title: '🔔 ${t.title}',
        body: 'تذكير: المنبّه يرن بعد ${durationLabel(t.remindBefore)}',
        at: remindAt,
        details: _reminderDetails(bigText: body),
        payload: jsonEncode({..._payloadMap(t, body), 'type': _typeReminder}),
        exact: exact,
        alarmClock: false,
        match: _match(t.repeat),
      );
      used++;
    } else {
      await _plugin.cancel(_reminderId(t.id));
    }
    return used;
  }

  static Future<void> _cancelScheduled(String taskId) async {
    await _plugin.cancel(alarmId(taskId));
    await _plugin.cancel(_seriesId(taskId));
    await _plugin.cancel(_reminderId(taskId));
  }

  /// جدولة منبّه مهمة (أو إلغاؤه إن لم يعد له موعد)
  static Future<void> schedule(TaskItem t, {bool resetSnooze = false}) {
    if (kIsWeb || t.id.isEmpty) return Future.value();
    return _serial(() async {
      try {
        await _prepare();
        await _scheduleTask(t,
            exact: await _canExact(), resetSnooze: resetSnooze);
      } catch (e) {
        debugPrint('خطأ جدولة منبّه المهمة: $e');
      }
    });
  }

  /// إلغاء منبّه مهمة وغفوتها وتذكيرها
  static Future<void> cancel(String taskId) {
    if (kIsWeb || taskId.isEmpty) return Future.value();
    return _serial(() async {
      try {
        await _cancelScheduled(taskId);
        await _plugin.cancel(snoozeId(taskId));
      } catch (e) {
        debugPrint('خطأ إلغاء منبّه المهمة: $e');
      }
    });
  }

  /// مزامنة كل المنبّهات مع قائمة المهام (عند فتح التطبيق / جهاز جديد /
  /// تغيير النغمة أو مدة التأجيل)
  static Future<void> syncAll(List<TaskItem> tasks) {
    if (kIsWeb) return Future.value();
    return _serial(() async {
      try {
        await _prepare();
        final exact = await _canExact();
        final now = DateTime.now();

        // الأقرب موعداً أولاً (مهم لحد iOS)
        final active = <(TaskItem, DateTime)>[
          for (final t in tasks)
            if (t.id.isNotEmpty)
              if (nextFire(t, now) case final at?) (t, at),
        ]..sort((a, b) => a.$2.compareTo(b.$2));

        var budget = _isIOS ? _iosBudget : 1 << 30;
        final keep = <int>{};
        for (final (t, _) in active) {
          if (budget <= 0) {
            await _cancelScheduled(t.id);
            continue;
          }
          budget -= await _scheduleTask(t, exact: exact, budget: budget);
          keep
            ..add(alarmId(t.id))
            ..add(_seriesId(t.id))
            ..add(_reminderId(t.id))
            ..add(snoozeId(t.id));
        }

        // تنظيف: منبّهات مهام محذوفة / منجزة / غفوات قديمة
        final pending = await _plugin.pendingNotificationRequests();
        for (final p in pending) {
          // أرقام منبهات المذكرات قد تقع داخل نطاق أرقام المهام،
          // فنتأكد من نوع الإشعار قبل حذفه حتى لا نلغي منبه مذكرة
          if (_decode(p.payload) == null) continue;
          final stale =
              (_isScheduledTaskId(p.id) || _inRange(p.id, _snoozeBase)) &&
                  !keep.contains(p.id);
          if (stale) await _plugin.cancel(p.id);
        }
      } catch (e) {
        debugPrint('خطأ مزامنة منبّهات المهام: $e');
      }
    });
  }

  /// تجربة المنبّه: يرن بعد [seconds] ثوانٍ بنفس النغمة والشكل
  static Future<void> testAlarm({int seconds = 5}) async {
    if (kIsWeb) return;
    await ensurePermissions();
    await _serial(() async {
      try {
        await _prepare();
        const body = 'هكذا سيرن منبّه مهامك — اضغط «تم الإنجاز» أو «تأجيل»';
        await _zoned(
          id: _testId,
          title: '⏰ تجربة المنبّه',
          body: body,
          at: DateTime.now().add(Duration(seconds: seconds)),
          details: _alarmDetails(subText: 'تجربة', bigText: body),
          payload: jsonEncode({
            'type': _typeAlarm,
            'id': testTaskId,
            'title': 'تجربة المنبّه',
            'body': body,
            'details': body,
            'property': '',
            'priority': TaskPriority.normal.name,
            'repeat': TaskRepeat.none.name,
          }),
          exact: await _canExact(),
        );
      } catch (e) {
        debugPrint('خطأ تجربة المنبّه: $e');
      }
    });
  }

  // ═══════════════════════════ التهيئة بسطر واحد ═══════════════════════════

  /// تهيئة كاملة للمنبّه — تُستدعى في main.dart قبل runApp:
  ///   await TaskAlarmService.setup(
  ///     navigatorKey: navigatorKey,
  ///     alarmPageBuilder: (d) => TaskAlarmPage(data: d),
  ///   );
  /// وبعد runApp:  TaskAlarmService.startWatcher();
  static Future<void> setup({
    required GlobalKey<NavigatorState> navigatorKey,
    required Widget Function(Map<String, dynamic> data) alarmPageBuilder,
    void Function(Map<String, dynamic> data)? onReminderTap,
  }) async {
    TaskAlarmService.navigatorKey = navigatorKey;
    TaskAlarmService.alarmPageBuilder = alarmPageBuilder;
    if (onReminderTap != null) TaskAlarmService.onReminderTap = onReminderTap;
    if (kIsWeb) return;
    await initPlugin();
    await createChannel();
  }

  /// تهيئة الإضافة مع ربط الضغط على الإشعار وأزراره بالمنبّه
  /// (الإضافة مشتركة: آخر initialize هو الذي يحدد من يستقبل الضغطات،
  ///  لذلك أي initialize آخر في التطبيق لازم يمرّر نفس المعالجات)
  static Future<void> initPlugin() async {
    if (kIsWeb) return;
    try {
      await _plugin.initialize(
        InitializationSettings(
          android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
            notificationCategories: darwinCategories,
          ),
        ),
        // نفس معالجات NotificationService حتى لا يتعطل منبه المذكرات
        onDidReceiveNotificationResponse: NotificationService.onNotificationTap,
        onDidReceiveBackgroundNotificationResponse:
            appNotificationBackgroundHandler,
      );
    } catch (e) {
      debugPrint('خطأ تهيئة المنبّه: $e');
    }
    await handleLaunch();
  }

  /// معالج الضغط والتطبيق مفتوح — مرّره في أي initialize آخر
  static void onForegroundResponse(NotificationResponse r) {
    handleResponse(r);
  }

  static bool _launchHandled = false;

  /// التطبيق انفتح بالضغط على المنبّه وهو مغلق تماماً → افتح نافذة المنبّه
  static Future<void> handleLaunch() async {
    if (kIsWeb || _launchHandled) return;
    _launchHandled = true;
    try {
      final launch = await _plugin.getNotificationAppLaunchDetails();
      final r = launch?.notificationResponse;
      if ((launch?.didNotificationLaunchApp ?? false) && r != null) {
        await handleResponse(r);
      }
    } catch (e) {
      debugPrint('خطأ فتح المنبّه عند التشغيل: $e');
    }
  }

  // ═══════════════════════════ أزرار الإشعار ═══════════════════════════

  /// يرجع true إذا كان الإشعار من المهام وتمت معالجته
  static Future<bool> handleResponse(
    NotificationResponse r, {
    bool background = false,
  }) async {
    final data = _decode(r.payload);
    if (data == null) return false;

    // التذكير المسبق → فتح التطبيق فقط
    if (data['type'] == _typeReminder) {
      if (!background) onReminderTap?.call(data);
      return true;
    }

    final taskId = (data['id'] ?? '').toString();
    if (taskId.isEmpty) return true;
    if (background) await _initInBackground();

    if (r.actionId == actionSnooze) {
      await loadSettings();
      await snooze(data, _snooze);
      // زر الإشعار قد يلغي التكرار اليومي/الأسبوعي مع الإشعار → نعيده
      if (!isTest(data) && data['repeat'] != TaskRepeat.none.name) {
        await _rescheduleFromDb(taskId);
      }
    } else if (r.actionId == actionDone) {
      if (isTest(data)) {
        await _plugin.cancel(_testId);
        await _plugin.cancel(snoozeId(testTaskId));
      } else {
        await _markDone(taskId);
      }
    } else if (!background) {
      // الضغط على المنبّه نفسه → نافذة المنبّه (تأجيل / تم)
      openAlarmPage({...data, '_nid': r.id});
    }
    return true;
  }

  static Future<void> _initInBackground() async {
    try {
      await _plugin.initialize(
        InitializationSettings(
          android: const AndroidInitializationSettings('@mipmap/ic_launcher'),
          iOS: DarwinInitializationSettings(
            requestAlertPermission: false,
            requestBadgePermission: false,
            requestSoundPermission: false,
            notificationCategories: darwinCategories,
          ),
        ),
        // المعالج المشترك (المذكرات + المهام) — لو مرّرنا معالج المهام وحده
        // يستبدل المعالج المحفوظ وتتعطل أزرار منبه المذكرات
        onDidReceiveBackgroundNotificationResponse:
            appNotificationBackgroundHandler,
      );
    } catch (e) {
      debugPrint('خطأ تهيئة المنبّه بالخلفية: $e');
    }
  }

  static Future<void> _ensureFirebase() async {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    }
  }

  /// كتابة Firestore بمهلة — بدون إنترنت تُحفظ محلياً وتُرفع لاحقاً
  static Future<void> _write(Future<void> f, String label) async {
    try {
      await f.timeout(const Duration(seconds: 8));
    } on TimeoutException {
      // محفوظة في الذاكرة المحلية لـ Firestore وستُرفع عند الاتصال
    } catch (e) {
      debugPrint('$label: $e');
    }
  }

  /// قراءة المهمة وإعادة جدولة منبّهها
  static Future<void> _rescheduleFromDb(String taskId) async {
    try {
      await _ensureFirebase();
      final doc = await AppDb.instance.collection('tasks').doc(taskId).get();
      if (!doc.exists) return;
      await schedule(TaskItem.fromDoc(doc));
    } catch (e) {
      debugPrint('خطأ إعادة جدولة المنبّه: $e');
    }
  }

  /// زر «تم الإنجاز» في الإشعار:
  /// المكررة تنتقل للموعد القادم، وغيرها تذهب إلى «المنجزة»
  static Future<void> _markDone(String taskId) async {
    try {
      await _plugin.cancel(snoozeId(taskId));
      await _ensureFirebase();
      final col = AppDb.instance.collection('tasks');
      final ref = col.doc(taskId);
      final doc = await ref.get();
      if (!doc.exists) {
        await cancel(taskId);
        return;
      }
      final t = TaskItem.fromDoc(doc);
      if (t.isRecurring) {
        await schedule(t.nextOccurrence());
        final userId = (doc.data()?['userId'] ?? '').toString();
        await _write(
          (AppDb.instance.batch()
                ..set(col.doc(), t.doneRecordMap(userId))
                ..update(ref, t.nextOccurrenceUpdate()))
              .commit(),
          'خطأ نقل المهمة المكررة',
        );
      } else {
        await cancel(taskId);
        await _write(
          ref.update({'isDone': true, 'doneAt': FieldValue.serverTimestamp()}),
          'خطأ إنهاء المهمة',
        );
      }
    } catch (e) {
      debugPrint('خطأ إنهاء المهمة: $e');
    }
  }

  // ═══════════════════════════ نافذة المنبّه ═══════════════════════════

  static Map<String, dynamic>? _pending;
  static bool _alarmOpen = false;
  static Timer? _ticker;
  static _AlarmWatcher? _watcher;

  /// فتح نافذة المنبّه (أو حفظها حتى يجهز التطبيق)
  static void openAlarmPage(Map<String, dynamic> data) {
    if (_alarmOpen) return;
    final nav = navigatorKey?.currentState;
    // التطبيق لم يجهز بعد → نحفظها وتُفتح من startWatcher
    if (nav == null || alarmPageBuilder == null) {
      _pending = data;
      return;
    }
    _pending = null;
    _alarmOpen = true;
    nav
        .push(MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => alarmPageBuilder!(data),
        ))
        .whenComplete(() => _alarmOpen = false);
  }

  /// يبدأ مراقبة المنبّهات الرانّة — يُستدعى مرة واحدة بعد runApp
  static void startWatcher() {
    if (kIsWeb || _watcher != null) return;
    _watcher = _AlarmWatcher();
    WidgetsBinding.instance.addObserver(_watcher!);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final p = _pending;
      if (p != null) openAlarmPage(p);
      checkRinging();
    });
    _startTicker();
  }

  static void _startTicker() {
    _ticker?.cancel();
    // منبّه رنّ والتطبيق مفتوح → تظهر النافذة خلال ثوانٍ
    _ticker =
        Timer.periodic(const Duration(seconds: 10), (_) => checkRinging());
  }

  static void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// يبحث عن منبّه مهمة يرن الآن (ملء الشاشة / التطبيق في الخلفية)
  static Future<void> checkRinging() async {
    if (_alarmOpen || !_isAndroid) return;
    try {
      final active = await _android?.getActiveNotifications() ?? const [];
      for (final n in active) {
        final id = n.id ?? -1;
        if (!_isRingingId(id)) continue;
        final data = _decode(n.payload);
        if (data == null || data['type'] != _typeAlarm) continue;
        openAlarmPage({...data, '_nid': id});
        return;
      }
    } catch (e) {
      debugPrint('خطأ فحص المنبّهات: $e');
    }
  }

  /// إيقاف الرنين (إزالة الإشعار المعروض)
  /// يرجع true إذا كان منبّهاً مكرراً ويحتاج إعادة جدولة
  static Future<bool> stopRinging(Map<String, dynamic> data) async {
    final taskId = (data['id'] ?? '').toString();
    if (kIsWeb || taskId.isEmpty) return false;
    try {
      await _plugin.cancel(snoozeId(taskId));
      final nid = data['_nid'];
      if (nid is int) {
        await _plugin.cancel(nid);
        final scheduled =
            _inRange(nid, _alarmBase) || _inRange(nid, _seriesBase);
        return scheduled &&
            !isTest(data) &&
            data['repeat'] != TaskRepeat.none.name;
      }
    } catch (e) {
      debugPrint('خطأ إيقاف المنبّه: $e');
    }
    return false;
  }

  /// تأجيل المنبّه [minutes] دقيقة
  static Future<void> snooze(Map<String, dynamic> data, int minutes) async {
    final taskId = (data['id'] ?? '').toString();
    if (kIsWeb || taskId.isEmpty) return;
    final clean = Map<String, dynamic>.from(data)
      ..remove('_nid')
      ..['snoozes'] = ((data['snoozes'] as num?)?.toInt() ?? 0) + 1;
    await _serial(() async {
      try {
        await _prepare();
        final body = (data['body'] ?? '').toString();
        await _zoned(
          id: snoozeId(taskId),
          title: '⏰ ${(data['title'] ?? '').toString()}',
          body: body,
          at: DateTime.now().add(Duration(minutes: minutes)),
          details: _alarmDetails(subText: 'مؤجّل', bigText: body),
          payload: jsonEncode(clean),
          exact: await _canExact(),
        );
      } catch (e) {
        debugPrint('خطأ الغفوة: $e');
      }
    });
  }
}

/// يفحص المنبّهات عند رجوع التطبيق للواجهة
class _AlarmWatcher with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      TaskAlarmService.checkRinging();
      TaskAlarmService._startTicker();
    } else if (state == AppLifecycleState.paused) {
      TaskAlarmService._stopTicker();
    }
  }
}
