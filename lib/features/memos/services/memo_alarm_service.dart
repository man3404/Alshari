import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' show DartPluginRegistrant;

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show MethodChannel;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:intl/intl.dart' show NumberFormat;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import 'package:liver/features/memos/data/memos_repository.dart';
import 'package:liver/features/memos/pages/memo_alarm_page.dart';
import 'package:liver/firebase_options.dart';

/// أزرار الإشعار
const memoActionSnooze = 'memo_snooze';
const memoActionDone = 'memo_done';

/// يفتح التطبيق على نافذة اختيار مدة التأجيل
const memoActionSnoozeOptions = 'memo_snooze_options';

/// ضغط زر في الإشعار والتطبيق مغلق / في الخلفية (يعمل في isolate منفصل)
/// يُمرَّر إلى onDidReceiveBackgroundNotificationResponse في NotificationService
@pragma('vm:entry-point')
Future<void> memoAlarmBackgroundHandler(NotificationResponse response) async {
  DartPluginRegistrant.ensureInitialized();
  // لتسجيل "تم / تأجيل" على المذكرة في Firestore
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
          options: DefaultFirebaseOptions.currentPlatform);
    }
  } catch (e) {
    debugPrint('MemoAlarm background Firebase error: $e');
  }
  await MemoAlarmService.handleAction(response);
}

/// بيانات المنبه المحفوظة داخل الإشعار (تكفي لعرض شاشة المنبه والتأجيل
/// بدون الرجوع لقاعدة البيانات)
class MemoAlarmPayload {
  const MemoAlarmPayload({
    required this.memoId,
    required this.title,
    required this.body,
    this.occurrence,
    this.fireAt,
  });

  final String memoId;
  final String title;
  final String body;

  /// لحظة الرنين (لفتح شاشة المنبه والتطبيق مفتوح)
  final DateTime? fireAt;

  MemoAlarmPayload withFireAt(DateTime at) => MemoAlarmPayload(
        memoId: memoId,
        title: title,
        body: body,
        occurrence: occurrence,
        fireAt: at,
      );

  /// موعد الدورة التي يرنّ لها المنبه (لحماية المهام المتكررة من الإنجاز المكرر)
  final DateTime? occurrence;

  static const _kind = 'memo_alarm';

  String encode() => jsonEncode({
        'kind': _kind,
        'id': memoId,
        'title': title,
        'body': body,
        'occ': occurrence?.millisecondsSinceEpoch,
        'at': fireAt?.millisecondsSinceEpoch,
      });

  static MemoAlarmPayload? decode(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final m = jsonDecode(raw);
      if (m is Map && m['kind'] == _kind) {
        return MemoAlarmPayload(
          memoId: '${m['id']}',
          title: '${m['title'] ?? ''}',
          body: '${m['body'] ?? ''}',
          occurrence: m['occ'] is int
              ? DateTime.fromMillisecondsSinceEpoch(m['occ'] as int)
              : null,
          fireAt: m['at'] is int
              ? DateTime.fromMillisecondsSinceEpoch(m['at'] as int)
              : null,
        );
      }
    } catch (_) {}
    return null;
  }
}

/// منبه المذكرات — تنبيه بملء الشاشة في موعد التذكير مع تأجيل 20 دقيقة / تم
/// (Android / iOS فقط — الويب لا يدعم التنبيهات المجدولة)
class MemoAlarmService {
  MemoAlarmService._();

  static final _plugin = FlutterLocalNotificationsPlugin();
  static bool _ready = false;

  /// يُضبط في main() حتى نفتح شاشة المنبه من أي مكان
  static GlobalKey<NavigatorState>? navigatorKey;

  /// قناة جديدة باسم جديد: إعدادات الصوت في أندرويد تُثبَّت عند إنشاء القناة
  /// النغمة الافتراضية → memo_alarm_v1، ونغمة مخصصة → memo_alarm_<رقم>
  static const _defaultChannelId = 'memo_alarm_v1';
  static const _channelName = 'منبه المذكرات';

  // ═══════════════════════════════════════════
  //  نغمة المنبه
  // ═══════════════════════════════════════════

  static const defaultToneUri = 'content://settings/system/alarm_alert';
  static const defaultToneTitle = 'نغمة المنبه الافتراضية';
  static const _kToneUri = 'memo_alarm_tone_uri';
  static const _kToneTitle = 'memo_alarm_tone_title';

  /// نفس القناة الأصلية في MainActivity.kt (اختيار الملف / نغمات الجوال)
  static const _native = MethodChannel('my_smart_app/alarm_tone');

  static String _toneUri = defaultToneUri;
  static String _toneTitle = defaultToneTitle;
  static bool _toneLoaded = false;

  static String get toneTitle => _toneTitle;
  static bool get isDefaultTone => _toneUri == defaultToneUri;

  static String get _channelId =>
      isDefaultTone ? _defaultChannelId : 'memo_alarm_${_hash(_toneUri)}';

  static Future<void> loadTone() async {
    if (_toneLoaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      _toneUri = p.getString(_kToneUri) ?? defaultToneUri;
      _toneTitle = p.getString(_kToneTitle) ?? defaultToneTitle;
    } catch (_) {}
    _toneLoaded = true;
  }

  /// ملفات الجوال (دعاء، تلاوة، أي ملف صوتي) — يرجع اسم النغمة أو null
  static Future<String?> pickToneFromFiles() => _pickTone('pickFile');

  /// قائمة نغمات المنبه في الجوال
  static Future<String?> pickToneFromPhone() => _pickTone('pickSystem');

  static Future<String?> _pickTone(String method) async {
    if (!supported || defaultTargetPlatform != TargetPlatform.android) {
      return null;
    }
    await loadTone();
    final res = await _native
        .invokeMapMethod<String, dynamic>(method, {'current': _toneUri});
    final uri = res?['uri'] as String?;
    if (uri == null || uri.isEmpty) return null;
    final title = (res?['title'] as String?)?.trim();
    await setTone(uri, (title == null || title.isEmpty) ? 'نغمة مخصصة' : title);
    return _toneTitle;
  }

  /// تغيير النغمة: قناة جديدة بالصوت الجديد + حذف القديمة
  /// + إعادة جدولة المنبهات القادمة بالنغمة الجديدة
  static Future<void> setTone(String? uri, String? title) async {
    await loadTone();
    final oldChannel = _channelId;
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
      if (oldChannel != _channelId) {
        await _android?.deleteNotificationChannel(oldChannel);
      }
      await _createChannel();
      await _rescheduleWithNewTone();
    } catch (e) {
      debugPrint('MemoAlarm tone error: $e');
    }
  }

  /// إنشاء قناة المنبه مسبقاً (تظهر في إعدادات الجوال قبل أول رنين)
  static Future<void> _createChannel() async {
    await _android?.createNotificationChannel(AndroidNotificationChannel(
      _channelId,
      _channelName,
      description: 'تنبيه بصوت المنبه عند موعد المذكرة',
      importance: Importance.max,
      playSound: true,
      sound: UriAndroidNotificationSound(_toneUri),
      audioAttributesUsage: AudioAttributesUsage.alarm,
      enableVibration: true,
      vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
    ));
  }

  /// المنبهات المجدولة تحفظ قناتها وصوتها → نعيد جدولتها من بياناتها
  static Future<void> _rescheduleWithNewTone() async {
    final pending = await _plugin.pendingNotificationRequests();
    final now = DateTime.now();
    for (final r in pending) {
      final p = MemoAlarmPayload.decode(r.payload);
      final at = p?.fireAt;
      if (p == null || at == null || !at.isAfter(now)) continue;
      await _zoned(r.id, p, at);
    }
  }

  /// الساعة الافتراضية عند اختيار تاريخ بدون وقت
  static const defaultHour = 9;

  /// مدة التأجيل
  static const snoozeDuration = Duration(minutes: 20);

  static bool get supported =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS);

  static AndroidFlutterLocalNotificationsPlugin? get _android =>
      _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();

  /// تُستدعى مرة في main() بعد _initNotifications
  ///
  /// ⚠️ لا نستدعي _plugin.initialize() هنا: المكتبة نسخة واحدة في كل التطبيق
  /// وتهيّئها NotificationService، وإعادة التهيئة تلغي معالج الضغط على إشعاراتها.
  static Future<void> init() async {
    if (_ready || !supported) return;
    tzdata.initializeTimeZones();
    _ready = true;
    await loadTone();
    if (navigatorKey != null) {
      // تظهر «منبه المذكرات» في إعدادات الإشعارات فوراً
      try {
        await _createChannel();
      } catch (_) {}
    }

    // الواجهة الرئيسية فقط (ليس الـ isolate الخلفي): مراقبة المواعيد والتطبيق مفتوح
    if (navigatorKey != null && _lifecycle == null) {
      _lifecycle = _AlarmLifecycle();
      WidgetsBinding.instance.addObserver(_lifecycle!);
      unawaited(_armForeground());
      // فُتح التطبيق من الأيقونة والمنبه يرن → شاشة المنبه
      WidgetsBinding.instance
          .addPostFrameCallback((_) => unawaited(checkRinging()));
      _startTicker();
    }
  }

  /// فحص كل 10 ثوانٍ والتطبيق مفتوح (نفس طريقة منبه المهام)
  /// احتياط إن لم يصل حدث الضغط أو لم يعمل مؤقت الموعد
  static Timer? _ticker;

  static void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(
        const Duration(seconds: 10), (_) => unawaited(checkRinging()));
  }

  static void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  /// منبه مذكرة يرن الآن (رنّ والتطبيق في الخلفية ثم رجع المستخدم له)
  /// → نفتح شاشة المنبه مثل منبه المهام
  static Future<void> checkRinging() async {
    if (_openAlarmId != null || navigatorKey == null) return;
    final android = _android;
    if (android == null) return;
    try {
      final active = await android.getActiveNotifications();
      for (final n in active) {
        final p = MemoAlarmPayload.decode(n.payload);
        if (p == null) continue;
        showAlarm(p);
        return;
      }
    } catch (e) {
      debugPrint('MemoAlarm ringing check error: $e');
    }
  }

  // ═══════════════════════════════════════════
  //  الأذونات
  // ═══════════════════════════════════════════

  /// طلب أذونات الإشعارات والمنبه الدقيق وملء الشاشة
  /// (صفحات الإعدادات تُفتح مرة واحدة فقط حتى لا تزعج المستخدم)
  static Future<void> requestPermissions() async {
    if (!supported) return;
    await init();

    final android = _android;
    if (android != null) {
      await android.requestNotificationsPermission(); // Android 13+

      final prefs = await SharedPreferences.getInstance();

      final exact = await android.canScheduleExactNotifications() ?? false;
      if (!exact && !(prefs.getBool('memo_alarm_exact_asked') ?? false)) {
        await prefs.setBool('memo_alarm_exact_asked', true);
        await android.requestExactAlarmsPermission(); // Android 12+
      }

      if (!(prefs.getBool('memo_alarm_fsi_asked') ?? false)) {
        await prefs.setBool('memo_alarm_fsi_asked', true);
        await android.requestFullScreenIntentPermission(); // Android 14+
      }
      return;
    }

    await _plugin
        .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>()
        ?.requestPermissions(alert: true, badge: true, sound: true);
  }

  // ═══════════════════════════════════════════
  //  شكل الإشعار
  // ═══════════════════════════════════════════
  static NotificationDetails get _details => NotificationDetails(
        android: AndroidNotificationDetails(
          _channelId,
          _channelName,
          channelDescription: 'تنبيه بصوت المنبه عند موعد المذكرة',
          icon: '@mipmap/ic_launcher',
          importance: Importance.max,
          priority: Priority.max,
          category: AndroidNotificationCategory.alarm,
          // يفتح شاشة المنبه بملء الشاشة والجوال مقفل
          fullScreenIntent: true,
          visibility: NotificationVisibility.public,
          // النغمة المختارة (افتراضياً صوت المنبه في الجوال) على مسار صوت المنبه
          sound: UriAndroidNotificationSound(_toneUri),
          audioAttributesUsage: AudioAttributesUsage.alarm,
          playSound: true,
          enableVibration: true,
          vibrationPattern: Int64List.fromList([0, 800, 400, 800, 400, 800]),
          // FLAG_INSISTENT: يستمر الرنين حتى يُضغط زر أو يُسحب الإشعار
          additionalFlags: Int32List.fromList([4]),
          ongoing: true,
          autoCancel: false,
          ticker: 'تذكير',
          actions: const [
            AndroidNotificationAction(
              memoActionDone,
              'تم',
              cancelNotification: true,
            ),
            AndroidNotificationAction(
              memoActionSnooze,
              'تأجيل 20 دقيقة',
              cancelNotification: true,
            ),
            // يفتح التطبيق على نافذة: ساعة / 3 ساعات / يوم / أسبوع...
            AndroidNotificationAction(
              memoActionSnoozeOptions,
              'تأجيل لمدة أخرى',
              showsUserInterface: true,
              cancelNotification: true,
            ),
          ],
        ),
        iOS: const DarwinNotificationDetails(
          presentAlert: true,
          presentSound: true,
          presentBadge: true,
        ),
      );

  // ═══════════════════════════════════════════
  //  أرقام الإشعارات
  // ═══════════════════════════════════════════

  /// رقم ثابت مشتق من نص (FNV-1a)
  static int _hash(String s) {
    var h = 0x811c9dc5;
    for (final c in s.codeUnits) {
      h ^= c;
      h = (h * 0x01000193) & 0xFFFFFFFF;
    }
    return h & 0x7FFFFFFF;
  }

  /// المنبه الأصلي للمذكرة
  static int _mainId(String memoId) => _hash(memoId);

  /// المنبه المؤجل (رقم مختلف حتى لا تلغيه إعادة الجدولة)
  static int _snoozeId(String memoId) => _hash('$memoId#snooze');

  /// التنبيه المسبق قبل الموعد بـ 3 أيام
  static int _preId(String memoId) => _hash('$memoId#pre');

  // ═══════════════════════════════════════════
  //  التنبيه المسبق (الشهري والسنوي)
  // ═══════════════════════════════════════════

  /// كم يوماً قبل الموعد
  static const preAlertDays = 3;

  static const _preChannelId = 'memo_pre_alert_v1';
  static const _preChannelName = 'تنبيه قبل موعد المذكرات';
  static const _preKind = 'memo_pre';

  /// التنبيه المسبق للمهام الشهرية والسنوية فقط
  static bool hasPreAlert(String repeat) =>
      repeat == MemoRepeat.monthly || repeat == MemoRepeat.yearly;

  static bool _isPrePayload(String? raw) {
    if (raw == null || raw.isEmpty) return false;
    try {
      final m = jsonDecode(raw);
      return m is Map && m['kind'] == _preKind;
    } catch (_) {
      return false;
    }
  }

  /// إشعار عادي بصوت الإشعارات (ليس منبهاً بملء الشاشة)
  static const _preDetails = NotificationDetails(
    android: AndroidNotificationDetails(
      _preChannelId,
      _preChannelName,
      channelDescription: 'تنبيه قبل موعد المهام الشهرية والسنوية',
      icon: '@mipmap/ic_launcher',
      importance: Importance.high,
      priority: Priority.high,
      category: AndroidNotificationCategory.reminder,
      visibility: NotificationVisibility.public,
    ),
    iOS: DarwinNotificationDetails(
      presentAlert: true,
      presentSound: true,
      presentBadge: true,
    ),
  );

  // ═══════════════════════════════════════════
  //  الجدولة
  // ═══════════════════════════════════════════

  /// موعد الرنين: الوقت المحدد، أو الساعة 9 صباحاً إن لم يُحدد وقت
  static DateTime? fireTime(DateTime? remindAt, bool hasTime) {
    if (remindAt == null) return null;
    return hasTime
        ? remindAt
        : DateTime(remindAt.year, remindAt.month, remindAt.day, defaultHour);
  }

  static String _money(double v) =>
      '${NumberFormat('#,##0.##', 'en').format(v)} ريال';

  static Future<void> _zoned(int id, MemoAlarmPayload p, DateTime at) async {
    await loadTone(); // الـ isolate الخلفي (التأجيل) يقرأ النغمة المحفوظة
    // بدون إذن المنبه الدقيق نستخدم تنبيهاً تقريبياً (قد يتأخر دقائق)
    final exact = await _android?.canScheduleExactNotifications() ?? true;

    await _plugin.zonedSchedule(
      id,
      p.title,
      p.body,
      // التوقيت المطلق للحظة الرنين — لا يحتاج معرفة المنطقة الزمنية للجهاز
      tz.TZDateTime.from(at, tz.UTC),
      _details,
      androidScheduleMode: exact
          ? AndroidScheduleMode.alarmClock
          : AndroidScheduleMode.inexactAllowWhileIdle,
      // مطلوب في الإصدار 17 (حُذف في 19 — احذف هذا السطر عند الترقية)
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      payload: p.withFireAt(at).encode(),
    );
    unawaited(_armForeground());
  }

  /// جدولة (أو إلغاء) المنبه الأصلي لمذكرة
  static Future<void> schedule({
    required String memoId,
    required String type,
    required double amount,
    required String content,
    required DateTime? remindAt,
    required bool hasTime,
    String repeat = MemoRepeat.none,
    String calendar = MemoCalendar.gregorian,
  }) async {
    if (!supported) return;
    await init();
    await _plugin.cancel(_mainId(memoId));
    await _plugin.cancel(_preId(memoId));

    final at = fireTime(remindAt, hasTime);
    if (at == null || !at.isAfter(DateTime.now())) {
      unawaited(_armForeground());
      return;
    }

    // ⏳ تنبيه قبل الموعد بـ 3 أيام في نفس الوقت
    final preAt = at.subtract(const Duration(days: preAlertDays));
    if (hasPreAlert(repeat) && preAt.isAfter(DateTime.now())) {
      final exact = await _android?.canScheduleExactNotifications() ?? true;
      final amountText = amount > 0 ? ' — المبلغ: ${_money(amount)}' : '';
      await _plugin.zonedSchedule(
        _preId(memoId),
        '⏳ بعد $preAlertDays أيام: $type',
        'موعدها ${MemoCalendar.formatBoth(at, calendar)}$amountText',
        tz.TZDateTime.from(preAt, tz.UTC),
        _preDetails,
        androidScheduleMode: exact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
        // مطلوب في الإصدار 17 (حُذف في 19 — احذف هذا السطر عند الترقية)
        uiLocalNotificationDateInterpretation:
            UILocalNotificationDateInterpretation.absoluteTime,
        payload: jsonEncode({'kind': _preKind, 'id': memoId}),
      );
    }

    final body = [
      if (amount > 0) 'المبلغ: ${_money(amount)}',
      if (content.trim().isNotEmpty) content.trim(),
    ].join(' — ');

    await _zoned(
      _mainId(memoId),
      MemoAlarmPayload(
        memoId: memoId,
        title: '⏰ تذكير: $type',
        body: body.isEmpty ? 'موعد المذكرة الآن' : body,
        occurrence: remindAt,
      ),
      at,
    );
  }

  static Future<void> scheduleMemo(Memo m) async {
    // مهمة منجزة (غير متكررة) → لا منبه
    // المتكررة المنجزة: تذكيرها انتقل للدورة القادمة فنجدوله عادي
    if (m.isDone && !m.isRecurring) {
      if (supported) {
        await init();
        await _plugin.cancel(_mainId(m.id));
        await _plugin.cancel(_preId(m.id));
      }
      return;
    }
    await _scheduleMemo(m);
  }

  static Future<void> _scheduleMemo(Memo m) => schedule(
        memoId: m.id,
        type: m.displayTitle,
        amount: m.amount,
        content: m.content,
        remindAt: m.remindAt,
        hasTime: m.hasRemindTime,
        repeat: m.repeat,
        calendar: m.calendar,
      );

  /// إلغاء كل منبهات المذكرة (الأصلي والمؤجل) — عند الحذف
  static Future<void> cancel(String memoId) async {
    if (!supported) return;
    await init();
    await _plugin.cancel(_mainId(memoId));
    await _plugin.cancel(_snoozeId(memoId));
    await _plugin.cancel(_preId(memoId));
    unawaited(_armForeground());
  }

  /// إعادة جدولة كل المنبهات (بعد تسجيل الدخول أو على جهاز جديد)
  /// لا تلمس المنبهات المؤجلة
  static Future<void> syncAll(List<Memo> memos) async {
    if (!supported) return;
    for (final m in memos) {
      try {
        await scheduleMemo(m);
      } catch (e) {
        debugPrint('MemoAlarm sync error (${m.id}): $e');
      }
    }
  }

  // ═══════════════════════════════════════════
  //  تأجيل / تم
  // ═══════════════════════════════════════════

  /// إيقاف الرنين + منبه جديد في [until] (افتراضياً بعد 20 دقيقة)
  /// + "تم تأجيل المهمة" على البطاقة
  static Future<void> snooze(MemoAlarmPayload p, {DateTime? until}) async {
    await init();
    final now = DateTime.now();
    final target = until ?? now.add(snoozeDuration);
    await _plugin.cancel(_mainId(p.memoId));
    await _plugin.cancel(_snoozeId(p.memoId));
    await _zoned(_snoozeId(p.memoId), p, target);
    await _recordStatus(p.memoId, MemoAlarmStatus.snoozed, now, until: target);
  }

  /// إيقاف الرنين نهائياً + "تم إنجاز المهمة" على البطاقة
  static Future<void> done(MemoAlarmPayload p) async {
    await init();
    await _plugin.cancel(_mainId(p.memoId));
    await _plugin.cancel(_snoozeId(p.memoId));
    unawaited(_armForeground());
    await _recordStatus(p.memoId, MemoAlarmStatus.done, DateTime.now(),
        occurrence: p.occurrence);
  }

  // ═══════════════════════════════════════════
  //  ملء الشاشة والتطبيق مفتوح
  // ═══════════════════════════════════════════
  // أندرويد لا يفتح شاشة المنبه والتطبيق مفتوح (يكتفي بإشعار منبثق)،
  // فنراقب المواعيد المجدولة بمؤقتات داخل التطبيق ونفتح الشاشة بأنفسنا.

  static final Map<int, Timer> _fgTimers = {};
  static _AlarmLifecycle? _lifecycle;

  static Future<void> _armForeground() async {
    if (navigatorKey == null || !supported) return;
    try {
      final pending = await _plugin.pendingNotificationRequests();
      for (final t in _fgTimers.values) {
        t.cancel();
      }
      _fgTimers.clear();

      final now = DateTime.now();
      for (final r in pending) {
        final p = MemoAlarmPayload.decode(r.payload);
        final at = p?.fireAt;
        if (p == null || at == null) continue;
        final wait = at.difference(now);
        if (wait.isNegative || wait > const Duration(days: 7)) continue;
        _fgTimers[r.id] = Timer(wait, () {
          _fgTimers.remove(r.id);
          _fireForeground(p);
        });
      }
    } catch (e) {
      debugPrint('MemoAlarm foreground arm error: $e');
    }
  }

  static void _fireForeground(MemoAlarmPayload p) {
    // في الخلفية يتولى الإشعار نفسه (ملء الشاشة على القفل)
    final state = WidgetsBinding.instance.lifecycleState;
    if (state != null && state != AppLifecycleState.resumed) return;
    showAlarm(p);
  }

  // ═══════════════════════════════════════════
  //  تسجيل الحالة في Firestore (مع طابور احتياطي بدون إنترنت)
  // ═══════════════════════════════════════════
  static const _queueKey = 'memo_alarm_status_queue';

  /// "تم" → إنجاز الدورة (والمتكررة تنتقل للشهر/السنة التالية)
  /// "تأجيل" → تسجيل التأجيل فقط
  static Future<void> _apply(String memoId, String status, DateTime at,
      {DateTime? until, DateTime? occurrence}) {
    if (status == MemoAlarmStatus.done) {
      return MemosRepository.completeOccurrence(memoId,
          occurrence: occurrence, at: at);
    }
    return MemosRepository.setAlarmStatus(memoId,
        status: status, at: at, snoozedUntil: until);
  }

  static Future<void> _recordStatus(String memoId, String status, DateTime at,
      {DateTime? until, DateTime? occurrence}) async {
    try {
      await _apply(memoId, status, at, until: until, occurrence: occurrence)
          .timeout(const Duration(seconds: 15));
      // نجحت → نحذف أي حالة أقدم لنفس المذكرة من الطابور حتى لا تطغى عليها
      try {
        final prefs = await SharedPreferences.getInstance();
        final list = prefs.getStringList(_queueKey);
        if (list != null && list.isNotEmpty) {
          await prefs.setStringList(
            _queueKey,
            list.where((raw) => !raw.contains('"id":"$memoId"')).toList(),
          );
        }
      } catch (_) {}
    } catch (e) {
      // لا إنترنت / التطبيق مغلق → نحفظها ونرسلها عند فتح المذكرات
      debugPrint('MemoAlarm status queued ($memoId): $e');
      try {
        final prefs = await SharedPreferences.getInstance();
        final list = prefs.getStringList(_queueKey) ?? <String>[];
        list.add(jsonEncode({
          'id': memoId,
          'status': status,
          'at': at.millisecondsSinceEpoch,
          'until': until?.millisecondsSinceEpoch,
          'occ': occurrence?.millisecondsSinceEpoch,
        }));
        await prefs.setStringList(_queueKey, list);
      } catch (_) {}
    }
  }

  /// إرسال الحالات المحفوظة (يُستدعى عند فتح صفحة المذكرات)
  static Future<void> flushStatusQueue() async {
    if (!supported) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      // reload: قد تكون كُتبت من الـ isolate الخلفي
      await prefs.reload();
      final list = prefs.getStringList(_queueKey) ?? <String>[];
      if (list.isEmpty) return;

      final failed = <String>[];
      for (final raw in list) {
        try {
          final m = jsonDecode(raw) as Map;
          DateTime? ms(dynamic v) =>
              v is int ? DateTime.fromMillisecondsSinceEpoch(v) : null;
          await _apply(
            '${m['id']}',
            '${m['status']}',
            ms(m['at']) ?? DateTime.now(),
            until: ms(m['until']),
            occurrence: ms(m['occ']),
          ).timeout(const Duration(seconds: 15));
        } on FirebaseException catch (e) {
          // مذكرة محذوفة → نتجاهلها
          if (e.code != 'not-found') failed.add(raw);
        } catch (_) {
          failed.add(raw);
        }
      }
      await prefs.setStringList(_queueKey, failed);
    } catch (e) {
      debugPrint('MemoAlarm flush error: $e');
    }
  }

  /// تنفيذ زر الإشعار (من الواجهة أو من الخلفية)
  static Future<void> handleAction(NotificationResponse r) async {
    final p = MemoAlarmPayload.decode(r.payload);
    if (p == null) return;
    try {
      if (r.actionId == memoActionSnooze) {
        await snooze(p);
      } else if (r.actionId == memoActionDone) {
        await done(p);
      }
    } catch (e) {
      debugPrint('MemoAlarm action error: $e');
    }
  }

  // ═══════════════════════════════════════════
  //  شاشة المنبه
  // ═══════════════════════════════════════════

  static MemoAlarmPayload? _pending;
  static bool _pendingPick = false;
  static String? _openAlarmId;

  /// يُستدعى من onDidReceiveNotificationResponse في NotificationService
  /// يرجع true إذا كان الإشعار منبه مذكرة (تمت معالجته هنا)
  static bool handleResponse(NotificationResponse r) {
    // التنبيه المسبق: يكفي أنه فتح التطبيق
    if (_isPrePayload(r.payload)) return true;

    final p = MemoAlarmPayload.decode(r.payload);
    if (p == null) return false;

    if (r.actionId == memoActionSnooze || r.actionId == memoActionDone) {
      handleAction(r);
    } else {
      // ملء الشاشة / ضغط الإشعار / "تأجيل لمدة أخرى" → شاشة المنبه
      showAlarm(p, pickSnooze: r.actionId == memoActionSnoozeOptions);
    }
    return true;
  }

  /// فتح التطبيق وهو مغلق تماماً من المنبه (ملء الشاشة أو ضغط الإشعار)
  /// يُستدعى في main() قبل runApp
  static Future<void> checkLaunch() async {
    if (!supported) return;
    try {
      final details = await _plugin.getNotificationAppLaunchDetails();
      final r = details?.notificationResponse;
      if (details?.didNotificationLaunchApp != true || r == null) return;
      final p = MemoAlarmPayload.decode(r.payload);
      if (p == null) return;

      if (r.actionId == memoActionSnooze || r.actionId == memoActionDone) {
        await handleAction(r);
      } else {
        _pending = p;
        _pendingPick = r.actionId == memoActionSnoozeOptions;
        // بعد أول إطار حتى يكون الـ Navigator جاهزاً
        WidgetsBinding.instance.addPostFrameCallback((_) => _showPending());
      }
    } catch (e) {
      debugPrint('MemoAlarm launch check error: $e');
    }
  }

  static void _showPending() {
    final p = _pending;
    if (p == null) return;
    if (navigatorKey?.currentState == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showPending());
      return;
    }
    final pick = _pendingPick;
    _pending = null;
    _pendingPick = false;
    showAlarm(p, pickSnooze: pick);
  }

  /// [pickSnooze]: تُفتح نافذة اختيار مدة التأجيل مباشرة
  static void showAlarm(MemoAlarmPayload p, {bool pickSnooze = false}) {
    final nav = navigatorKey?.currentState;
    if (nav == null) {
      _pending = p;
      _pendingPick = pickSnooze;
      WidgetsBinding.instance.addPostFrameCallback((_) => _showPending());
      return;
    }
    if (_openAlarmId == p.memoId) return; // الشاشة مفتوحة أصلاً
    _openAlarmId = p.memoId;
    nav
        .push(MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) =>
              MemoAlarmPage(payload: p, openSnoozePicker: pickSnooze),
        ))
        .whenComplete(() => _openAlarmId = null);
  }
}

/// إعادة تشغيل مؤقتات المنبه عند الرجوع للتطبيق
class _AlarmLifecycle with WidgetsBindingObserver {
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(MemoAlarmService._armForeground());
      unawaited(MemoAlarmService.checkRinging());
      MemoAlarmService._startTicker();
    } else if (state == AppLifecycleState.paused) {
      MemoAlarmService._stopTicker();
    }
  }
}
