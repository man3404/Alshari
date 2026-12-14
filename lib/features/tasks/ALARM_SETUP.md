# إعداد منبّه المهام

## 1) main.dart  ← بدون هذا لا تظهر نافذة (تم / تأجيل)

```dart
import 'package:liver/features/tasks/pages/task_alarm_page.dart';
import 'package:liver/features/tasks/services/task_alarm_service.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  await NotificationService().initialize();   // إن كان موجوداً عندك

  await TaskAlarmService.setup(
    navigatorKey: navigatorKey,
    alarmPageBuilder: (d) => TaskAlarmPage(data: d),
  );

  runApp(const MyApp());

  TaskAlarmService.startWatcher();
  TasksRepository.syncAlarms();
}

// وفي MaterialApp:
MaterialApp(
  navigatorKey: navigatorKey,   // ← ضروري
  ...
)
```

> أي `initialize` آخر للإضافة في التطبيق لازم يمرّر:
> `onDidReceiveNotificationResponse: TaskAlarmService.onForegroundResponse`
> `onDidReceiveBackgroundNotificationResponse: taskAlarmBackgroundHandler`
> (آخر initialize هو الذي يستقبل الضغطات).

اختياري:

```dart
TaskAlarmService.onReminderTap = (d) =>
    navigatorKey.currentState?.pushNamed('/tasks');
// flutter pub add flutter_timezone
TaskAlarmService.timeZoneResolver =
    () async => (await FlutterTimezone.getLocalTimezone()).identifier;
```

> iOS: `TaskAlarmService.darwinCategories` تُمرَّر في `DarwinInitializationSettings(notificationCategories: ...)`

## 2) android/app/src/main/AndroidManifest.xml

داخل `<manifest>`:

```xml
<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>
<uses-permission android:name="android.permission.SCHEDULE_EXACT_ALARM"/>
<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>
<uses-permission android:name="android.permission.RECEIVE_BOOT_COMPLETED"/>
<uses-permission android:name="android.permission.VIBRATE"/>
<uses-permission android:name="android.permission.WAKE_LOCK"/>
```

على الـ `<activity android:name=".MainActivity" ...>` (حتى تظهر النافذة فوق شاشة القفل):

```xml
android:showWhenLocked="true"
android:turnScreenOn="true"
```

داخل `<application>` (حتى ترجع المنبّهات بعد إعادة تشغيل الجوال):

```xml
<receiver android:exported="false"
    android:name="com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver"/>
<receiver android:exported="false"
    android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"/>
<receiver android:exported="false"
    android:name="com.dexterous.flutterlocalnotifications.ScheduledNotificationBootReceiver">
    <intent-filter>
        <action android:name="android.intent.action.BOOT_COMPLETED"/>
        <action android:name="android.intent.action.MY_PACKAGE_REPLACED"/>
        <action android:name="android.intent.action.QUICKBOOT_POWERON"/>
        <action android:name="com.htc.intent.action.QUICKBOOT_POWERON"/>
    </intent-filter>
</receiver>
```

## 3) Firestore

حقل جديد اختياري في `tasks`: `remindBefore` (عدد الدقائق، 0 = بدون).
المهام القديمة تعمل بدون أي ترحيل للبيانات.
