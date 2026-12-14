import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' show Settings;
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'package:liver/features/auth/pages/biometric_page.dart';
import 'package:liver/firebase_options.dart';
import 'package:liver/features/home/pages/home_page.dart';
import 'package:liver/features/maintenance/pages/chat_page.dart';
import 'package:liver/features/auth/pages/welcome_page.dart';
import 'package:liver/features/maintenance/pages/pro_portal_page.dart';
import 'package:liver/features/tenant_portal/pages/tenant_portal_page.dart';
import 'package:liver/core/services/portal_session.dart';
import 'package:liver/core/services/notification_service.dart';
import 'package:liver/features/memos/services/memo_alarm_service.dart';
import 'package:liver/features/notifications/pages/notifications_page.dart';
import 'package:liver/features/settings/pages/privacy_policy_page.dart';
import 'package:liver/core/services/access_service.dart';
import 'package:liver/core/services/app_version_gate.dart';
import 'package:liver/core/services/activity_tracker.dart';
import 'package:liver/core/services/biometric_login.dart';
import 'package:liver/features/auth/pages/subscription_expired_page.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/features/auth/pages/waiting_approval_page.dart';
import 'package:liver/features/tasks/pages/task_alarm_page.dart';
import 'package:liver/features/tasks/services/task_alarm_service.dart';

const String appName = 'Livora - إدارة العقارات';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();

final FlutterLocalNotificationsPlugin flutterLocalNotificationsPlugin =
    FlutterLocalNotificationsPlugin();

const AndroidNotificationChannel channel = AndroidNotificationChannel(
  'high_importance_channel',
  'High Importance Notifications',
  description: 'This channel is used for important notifications.',
  importance: Importance.high,
);

/// إشعار فُتح منه التطبيق وهو مغلق تماماً.
/// لا نفتحه مباشرة حتى لا نتجاوز البصمة؛ تُستدعى openPendingNotification من HomePage.
RemoteMessage? pendingNotificationMessage;

/// true عندما تكون الواجهة الرئيسية بعد الدخول معروضة
/// (لوحة المالك بعد البصمة، أو بوابة المستأجر / مزود الخدمة)
bool appShellActive = false;

void openPendingNotification() {
  final message = pendingNotificationMessage;
  if (message == null || !appShellActive) return;
  pendingNotificationMessage = null;

  // إشعار رسالة صيانة → يفتح المحادثة مباشرة
  final conversationId = message.data['conversationId'];
  if (conversationId is String && conversationId.isNotEmpty) {
    navigatorKey.currentState?.push(MaterialPageRoute(
        builder: (_) => ChatPage(conversationId: conversationId)));
    return;
  }
  navigatorKey.currentState?.pushNamed('/notifications');
}

// ✅ استقبال الإشعارات والتطبيق في الخلفية أو مغلق
@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  debugPrint('📩 Background message: ${message.messageId}');
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  bool firebaseReady = false;

  try {
    await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform);
    firebaseReady = true;
    debugPrint('✅ Firebase initialized successfully');

    // تخزين مؤقت على الجهاز: البيانات تظهر فوراً من الكاش ثم تتحدث من السيرفر.
    // مفعّل افتراضياً على الجوال، لكنه مطفأ افتراضياً على الويب.
    // يجب ضبطه قبل أي استخدام لـ Firestore.
    try {
      AppDb.instance.settings = const Settings(persistenceEnabled: true);
    } catch (e) {
      debugPrint('⚠️ Firestore cache settings error: $e');
    }
  } catch (e) {
    debugPrint('❌ Firebase initialization error: $e');
  }

  if (firebaseReady && !kIsWeb) {
    _initCrashlytics();
    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);
  }

  // تهيئة الإشعارات المحلية ومعالج الضغط عليها (شاشة منبه المذكرات والمهام)
  // مستقلة عن Firebase حتى يعمل المنبه حتى لو فشل الاتصال
  try {
    await NotificationService().initialize();
  } catch (e) {
    debugPrint('❌ Local notifications init error: $e');
  }

  if (firebaseReady) {
    await _initNotifications();
  }

  // منبه المذكرات (بعد _initNotifications لأنها تهيّئ مكتبة الإشعارات)
  try {
    MemoAlarmService.navigatorKey = navigatorKey;
    await MemoAlarmService.init();
    // فُتح التطبيق من المنبه وهو مغلق → شاشة المنبه بعد أول إطار
    await MemoAlarmService.checkLaunch();
  } catch (e) {
    debugPrint('❌ MemoAlarm init error: $e');
  }

  // منبّه المهام: نافذة (تم / تأجيل) تفتح فوق أي صفحة عند الرنين
  // لا نستدعي TaskAlarmService.setup هنا حتى لا نلغي ربط منبّه المذكرات
  try {
    TaskAlarmService.navigatorKey = navigatorKey;
    TaskAlarmService.alarmPageBuilder = (data) => TaskAlarmPage(data: data);
    await TaskAlarmService.createChannel();
    // فُتح التطبيق من منبّه مهمة وهو مغلق → النافذة بعد أول إطار
    await TaskAlarmService.handleLaunch();
  } catch (e) {
    debugPrint('❌ TaskAlarm init error: $e');
  }

  ActivityTracker.init();

  // نوع بوابة الدخول برقم الجوال (مستأجر / مزود خدمة) إن وُجدت جلسة سابقة
  await PortalSession.load();

  runApp(const MyApp());

  // يراقب منبّه المهام الرانّ ويفتح نافذته (عند الفتح والرجوع للتطبيق)
  TaskAlarmService.startWatcher();
}

void _initCrashlytics() {
  try {
    FirebaseCrashlytics.instance.setCrashlyticsCollectionEnabled(!kDebugMode);

    FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;

    PlatformDispatcher.instance.onError = (error, stack) {
      FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
      return true;
    };
  } catch (e) {
    debugPrint('❌ Crashlytics error: $e');
  }
}

Future<void> _initNotifications() async {
  try {
    final notificationService = NotificationService();
    await notificationService.initialize();
    await notificationService.requestPermissions();

    // iOS: إظهار الإشعار والتطبيق مفتوح (بدونها لا يظهر شيء على آيفون)
    await FirebaseMessaging.instance
        .setForegroundNotificationPresentationOptions(
      alert: true,
      badge: true,
      sound: true,
    );

    if (!kIsWeb) {
      await flutterLocalNotificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>()
          ?.createNotificationChannel(channel);
    }

    // ✅ إشعار أثناء فتح التطبيق
    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      final android = message.notification?.android;

      if (!kIsWeb && notification != null && android != null) {
        flutterLocalNotificationsPlugin.show(
          notification.hashCode,
          notification.title,
          notification.body,
          NotificationDetails(
            android: AndroidNotificationDetails(
              channel.id,
              channel.name,
              channelDescription: channel.description,
              importance: Importance.high,
              priority: Priority.high,
            ),
          ),
        );
      }
    });

    // ✅ الضغط على إشعار والتطبيق في الخلفية
    // لا نفتح الصفحة إلا إذا كان التطبيق مفتوحاً بعد البصمة (حتى لا نتجاوز القفل)
    FirebaseMessaging.onMessageOpenedApp.listen((message) {
      pendingNotificationMessage = message;
      openPendingNotification();
    });

    // ✅ الضغط على إشعار والتطبيق مغلق تماماً
    pendingNotificationMessage =
        await FirebaseMessaging.instance.getInitialMessage();

    debugPrint('✅ Notifications initialized successfully');
  } catch (e) {
    debugPrint('❌ Notifications error: $e');
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  static ThemeData _theme() {
    final scheme = ColorScheme.fromSeed(
      seedColor: AppColors.navyDark,
      primary: AppColors.navyDark,
      secondary: AppColors.goldPrimary,
      surface: AppColors.whiteCard,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Cairo',
      colorScheme: scheme,
      scaffoldBackgroundColor: AppColors.whiteBg,
      appBarTheme: const AppBarTheme(
        backgroundColor: AppColors.navyDark,
        foregroundColor: Colors.white,
        centerTitle: true,
        elevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'Cairo',
          color: Colors.white,
          fontSize: 18,
          fontWeight: FontWeight.w800,
        ),
      ),
      progressIndicatorTheme:
          const ProgressIndicatorThemeData(color: AppColors.goldPrimary),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        contentTextStyle:
            const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w700),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: AppColors.navyDark,
          foregroundColor: Colors.white,
          textStyle:
              const TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.w800),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: AppColors.navyDark),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: AppColors.whiteCard,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderGray),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(color: AppColors.borderGray),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide:
              const BorderSide(color: AppColors.goldPrimary, width: 1.6),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      navigatorKey: navigatorKey,
      debugShowCheckedModeBanner: false,
      title: appName,
      theme: _theme(),
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('ar', 'SA')],
      locale: const Locale('ar', 'SA'),
      // ✅ رصد اللمس في كل الصفحات (لمنع الخروج التلقائي أثناء العمل)
      builder: (context, child) => Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) => ActivityTracker.ping(),
        onPointerMove: (_) => ActivityTracker.ping(),
        onPointerSignal: (_) => ActivityTracker.ping(),
        child: child,
      ),
      home: const AuthChecker(),
      routes: {
        '/notifications': (context) => const NotificationsPage(),
        '/privacy': (context) => const PrivacyPolicyPage(),
      },
    );
  }
}

class AuthChecker extends StatefulWidget {
  const AuthChecker({super.key});

  @override
  State<AuthChecker> createState() => _AuthCheckerState();
}

class _AuthCheckerState extends State<AuthChecker> {
  StreamSubscription<User?>? _authSub;
  User? _user;
  bool _authReady = false;

  /// فُتح القفل بالبصمة (يُعاد للقفل عند تغيّر المستخدم)
  bool _unlocked = false;

  /// يُنشأ مرة واحدة لكل مستخدم، ولا يتكرر مع إعادة البناء
  Future<AccessResult>? _accessFuture;

  /// نسخة قديمة أوقفتها الإدارة من app_config/version → شاشة التحديث
  bool _updateRequired = false;

  @override
  void initState() {
    super.initState();

    // فحص التحديث الإجباري بالخلفية (لا يؤخر فتح التطبيق)
    AppVersionGate.isUpdateRequired().then((needed) {
      if (needed && mounted) setState(() => _updateRequired = true);
    });

    _authSub = FirebaseAuth.instance.authStateChanges().listen((user) {
      if (!mounted) return;
      setState(() {
        final changed = !_authReady || user?.uid != _user?.uid;
        _authReady = true;
        _user = user;
        if (changed) {
          // دخل للتو بكلمة المرور أو البصمة → لا نقفل مرة ثانية
          _unlocked = BiometricLogin.isFreshLogin(user?.email);
          // فحص الجهاز والاشتراك لحسابات المالك فقط (وليس بوابات الجوال)
          _accessFuture = (user == null || PortalSession.isPhoneAccount(user))
              ? null
              : AccessService.check(user);
        }
      });
    });
  }

  @override
  void dispose() {
    _authSub?.cancel();
    super.dispose();
  }

  Future<void> _retry() async {
    final user = _user;
    if (user == null || PortalSession.isPhoneAccount(user)) return;

    final future = AccessService.check(user);
    setState(() {
      _accessFuture = future;
    });

    try {
      await future;
    } catch (_) {}
  }

  Widget _loading() {
    return const Scaffold(
      backgroundColor: AppColors.navyDark,
      body: Center(
        child: CircularProgressIndicator(color: AppColors.goldPrimary),
      ),
    );
  }

  Widget _error() {
    return Scaffold(
      backgroundColor: AppColors.navyDark,
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.wifi_off_rounded,
                  size: 64, color: Colors.white54),
              const SizedBox(height: 16),
              const Text(
                'تعذر الاتصال بالخادم',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'تأكد من اتصالك بالإنترنت ثم حاول مرة أخرى',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white70),
              ),
              const SizedBox(height: 24),
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.goldPrimary,
                  foregroundColor: AppColors.navyDark,
                ),
                onPressed: _retry,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              ),
              TextButton(
                onPressed: () => FirebaseAuth.instance.signOut(),
                child: const Text('تسجيل الخروج',
                    style: TextStyle(color: Colors.white54)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    // 🔄 نسخة قديمة → يلزم التحديث قبل أي شيء
    if (_updateRequired) return const UpdateRequiredPage();

    // ⏳ انتظار حالة الدخول
    if (!_authReady) return _loading();

    final user = _user;

    // ❌ غير مسجل دخول → صفحة الترحيب (اختيار نوع الدخول)
    if (user == null) return const WelcomePage();

    // 📱 دخول برقم الجوال (OTP) → بوابة المستأجر أو مزود الخدمة
    if (PortalSession.isPhoneAccount(user)) {
      switch (PortalSession.role) {
        case PortalRole.tenant:
          return const TenantPortalPage();
        case PortalRole.professional:
          return const ProPortalPage();
        case null:
          // جلسة جوال بدون نوع بوابة معروف → خروج والعودة للترحيب
          WidgetsBinding.instance
              .addPostFrameCallback((_) => FirebaseAuth.instance.signOut());
          return _loading();
      }
    }

    return FutureBuilder<AccessResult>(
      future: _accessFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return _loading();
        }

        if (snapshot.hasError || !snapshot.hasData) {
          debugPrint('❌ Access check error: ${snapshot.error}');
          return _error();
        }

        final result = snapshot.data!;

        switch (result.status) {
          case AccessStatus.deviceNotApproved:
            return WaitingApprovalPage(onApproved: _retry);

          case AccessStatus.active:
            // الواجهة تبقى داخل AuthChecker → أي تسجيل خروج/حظر يرجع لصفحة الدخول تلقائياً
            if (kIsWeb || _unlocked) return const HomePage();
            return BiometricPage(
              onUnlocked: () {
                if (mounted) setState(() => _unlocked = true);
              },
            );

          case AccessStatus.blocked:
          case AccessStatus.noSubscription:
          case AccessStatus.inactive:
          case AccessStatus.expired:
            return SubscriptionExpiredPage(
              status: result.status,
              subscriptionEnd: result.subscriptionEnd,
              onRetry: _retry,
            );
        }
      },
    );
  }
}
