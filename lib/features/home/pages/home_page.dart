import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:liver/core/services/session_guard.dart';
import 'package:liver/features/home/data/app_sections.dart';
import 'package:liver/features/home/pages/sections_page.dart';
import 'package:liver/main.dart' show appShellActive, openPendingNotification;

/// ═════════════════════════════════════════════════════════════
///  HomePage — أول ما يظهر بعد تسجيل الدخول والبصمة
///
///  - تحتوي Navigator خاص بالأقسام: الجذر = صفحة الأقسام،
///    واختيار قسم يفتح صفحته فوقها (مع زر رجوع للأقسام).
///  - منطق الجلسة كله هنا (SessionGuard): مهلة عدم النشاط، مهلة الخلفية،
///    حفظ توكن الإشعارات، مراقبة الحظر، تسجيل الخروج
///    → يعمل في كل الأقسام وليس في العقارات فقط.
///  - يبقى اسمها HomePage حتى لا تتغير main.dart و login_page.dart
/// ═════════════════════════════════════════════════════════════
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  /// للوصول من أي صفحة داخل الأقسام: HomePage.of(context).openSection('maintenance')
  static HomePageState of(BuildContext context) =>
      context.findAncestorStateOfType<HomePageState>()!;

  @override
  State<HomePage> createState() => HomePageState();
}

class HomePageState extends State<HomePage>
    with WidgetsBindingObserver, SessionGuard<HomePage> {
  final GlobalKey<NavigatorState> _sectionsNav = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    startSessionGuard();
    appShellActive = true;
    // إشعار فُتح منه التطبيق وهو مغلق → نفتحه الآن بعد تجاوز البصمة
    WidgetsBinding.instance
        .addPostFrameCallback((_) => openPendingNotification());
  }

  @override
  void dispose() {
    appShellActive = false;
    stopSessionGuard();
    super.dispose();
  }

  /// فتح قسم بمعرّفه (properties / expenses / maintenance / tasks)
  void openSection(String id) {
    final nav = _sectionsNav.currentState;
    if (nav == null) return;
    for (final section in appSections) {
      if (section.id != id) continue;
      nav.popUntil((r) => r.isFirst);
      nav.push(MaterialPageRoute(builder: section.builder));
      return;
    }
  }

  /// الرجوع لصفحة الأقسام من أي مكان
  void backToSections() =>
      _sectionsNav.currentState?.popUntil((r) => r.isFirst);

  /// زر الرجوع في أندرويد / المتصفح:
  /// يُمرَّر للصفحة المفتوحة داخل الأقسام، وفي صفحة الأقسام نفسها يُغلق التطبيق
  Future<void> _handleBack() async {
    final nav = _sectionsNav.currentState;
    if (nav == null) return;
    final handled = await nav.maybePop();
    if (!handled) SystemNavigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBack();
      },
      child: Navigator(
        key: _sectionsNav,
        onGenerateRoute: (_) =>
            MaterialPageRoute(builder: (_) => const SectionsPage()),
      ),
    );
  }
}
