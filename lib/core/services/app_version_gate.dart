import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:universal_html/html.dart' as html;
import 'package:url_launcher/url_launcher.dart';

import 'package:liver/core/data/app_db.dart';
import 'package:liver/core/theme/app_colors.dart';

/// رقم هذا البناء — زِده 1 مع كل إصدار جديد ترفعه للمتاجر أو الويب.
const int kAppBuild = 1;

/// التحديث الإجباري.
///
/// مستند `app_config/version` في Firestore:
///   minBuild   (رقم) أقل رقم بناء مسموح له بالعمل
///   androidUrl (نص)  رابط التطبيق في Google Play
///   iosUrl     (نص)  رابط التطبيق في App Store
///
/// إذا كان [kAppBuild] أقل من minBuild تظهر شاشة "يلزم التحديث" بدل التطبيق.
class AppVersionGate {
  AppVersionGate._();

  static String androidUrl = '';
  static String iosUrl = '';

  /// لا يرمي خطأ أبداً: عند الفشل أو انقطاع الإنترنت يسمح بالدخول.
  static Future<bool> isUpdateRequired() async {
    try {
      final doc = await AppDb.instance
          .collection('app_config')
          .doc('version')
          .get()
          .timeout(const Duration(seconds: 6));
      final data = doc.data();
      if (data == null) return false;

      androidUrl = (data['androidUrl'] ?? '').toString();
      iosUrl = (data['iosUrl'] ?? '').toString();

      final minBuild = data['minBuild'];
      return minBuild is num && kAppBuild < minBuild;
    } catch (e) {
      debugPrint('⚠️ Version check skipped: $e');
      return false;
    }
  }
}

/// شاشة "يلزم التحديث" — تمنع استخدام نسخة قديمة من التطبيق.
class UpdateRequiredPage extends StatelessWidget {
  const UpdateRequiredPage({super.key});

  Future<void> _update() async {
    if (kIsWeb) {
      html.window.location.reload();
      return;
    }
    final url = defaultTargetPlatform == TargetPlatform.iOS
        ? AppVersionGate.iosUrl
        : AppVersionGate.androidUrl;
    if (url.isEmpty) return;
    try {
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (e) {
      debugPrint('⚠️ Store launch error: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.navyDark,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.system_update_rounded,
                      size: 72, color: AppColors.goldPrimary),
                  const SizedBox(height: 20),
                  const Text(
                    'يلزم تحديث التطبيق',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    kIsWeb
                        ? 'صدرت نسخة جديدة. أعد تحميل الصفحة للمتابعة.'
                        : 'صدرت نسخة جديدة وأسرع من التطبيق. حدّث التطبيق للمتابعة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                  const SizedBox(height: 28),
                  ElevatedButton.icon(
                    onPressed: _update,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.goldPrimary,
                      foregroundColor: AppColors.navyDark,
                      padding: const EdgeInsets.symmetric(
                          horizontal: 28, vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text(
                      kIsWeb ? 'إعادة تحميل الصفحة' : 'تحديث الآن',
                      style: TextStyle(
                          fontSize: 16, fontWeight: FontWeight.bold),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
