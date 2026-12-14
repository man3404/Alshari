import 'package:url_launcher/url_launcher.dart';

/// فتح الاتصال وواتساب بأرقام سعودية بأي صيغة (05xxxxxxxx / 5xxxxxxxx / 9665...)
class ContactLauncher {
  ContactLauncher._();

  /// يحوّل الرقم لصيغة دولية بدون + (مثال: 966501234567)
  static String normalize(String raw) {
    var digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('05') && digits.length == 10) {
      digits = '966${digits.substring(1)}';
    } else if (digits.startsWith('5') && digits.length == 9) {
      digits = '966$digits';
    }
    return digits;
  }

  static bool isValid(String raw) => normalize(raw).length >= 9;

  static Future<bool> call(String phone) async {
    final digits = normalize(phone);
    if (digits.isEmpty) return false;
    return _launch(Uri.parse('tel:+$digits'));
  }

  static Future<bool> whatsApp(String phone, {String? message}) async {
    final digits = normalize(phone);
    if (digits.isEmpty) return false;
    final text = message == null || message.isEmpty
        ? ''
        : '?text=${Uri.encodeComponent(message)}';
    return _launch(Uri.parse('https://wa.me/$digits$text'));
  }

  // canLaunchUrl تُرجع false على أندرويد 11+ بدون <queries> لذلك نجرب مباشرة
  static Future<bool> _launch(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }
}
