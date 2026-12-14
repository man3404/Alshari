import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

class AppSupportPage extends StatelessWidget {
  const AppSupportPage({super.key});

  static const Color _goldPrimary = Color(0xFF1A2744);
  static const Color _goldLight = Color(0xFF35496E);
  static const Color _goldShine = Color(0xFF6883AC);
  static const Color _goldBorder = Color(0xFF425977);
  static const Color _marbleWhite = Color(0xFFF2F4F7);
  static const Color _cardBg = Color(0xFFFCFDFE);
  static const Color _textDark = Color(0xFF101A2A);
  static const Color _textSub = Color(0xFF4A5A70);

  // عدل هذه البيانات حسب بياناتك
  static const String supportPhone = "966570696750";
  static const String supportEmail = "support@livora.app";
  static const String whatsappMessage =
      "مرحباً، أحتاج دعم فني بخصوص تطبيق Livora";

  Future<void> _openWhatsApp(BuildContext context) async {
    final uri = Uri.parse(
      "https://wa.me/$supportPhone?text=${Uri.encodeComponent(whatsappMessage)}",
    );

    // canLaunchUrl تُرجع false على أندرويد 11+ بدون <queries> في الـ Manifest
    final ok = await _launch(uri, LaunchMode.externalApplication);
    if (!ok && context.mounted) _showSnack(context, "تعذر فتح واتساب");
  }

  Future<void> _callPhone(BuildContext context) async {
    final uri = Uri.parse("tel:+$supportPhone");

    final ok = await _launch(uri, LaunchMode.externalApplication);
    if (!ok && context.mounted) _showSnack(context, "تعذر إجراء الاتصال");
  }

  Future<void> _sendEmail(BuildContext context) async {
    final uri = Uri(
      scheme: "mailto",
      path: supportEmail,
      query: 'subject=${Uri.encodeComponent("دعم فني - Livora")}',
    );

    final ok = await _launch(uri, LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      _showSnack(context, "تعذر فتح البريد الإلكتروني");
    }
  }

  Future<bool> _launch(Uri uri, LaunchMode mode) async {
    try {
      return await launchUrl(uri, mode: mode);
    } catch (_) {
      return false;
    }
  }

  void _showSnack(BuildContext context, String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _marbleWhite,
      appBar: AppBar(
        backgroundColor: _cardBg,
        foregroundColor: _textDark,
        elevation: 0,
        centerTitle: true,
        title: const Text(
          "الدعم الفني",
          style: TextStyle(fontWeight: FontWeight.w800),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Container(
            constraints: const BoxConstraints(maxWidth: 760),
            padding: const EdgeInsets.all(26),
            decoration: BoxDecoration(
              color: _cardBg.withValues(alpha: 0.92),
              borderRadius: BorderRadius.circular(28),
              border: Border.all(color: _goldBorder.withValues(alpha: 0.35)),
              boxShadow: [
                BoxShadow(
                  color: _goldPrimary.withValues(alpha: 0.08),
                  blurRadius: 30,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 92,
                    height: 92,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [_goldShine, _goldLight, _goldPrimary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      borderRadius: BorderRadius.circular(24),
                    ),
                    child: const Icon(
                      Icons.support_agent_rounded,
                      color: Colors.white,
                      size: 42,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  "الدعم الفني",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w900,
                    color: _textDark,
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  "إذا واجهتك أي مشكلة في التطبيق أو لديك استفسار، يمكنك التواصل معنا عبر إحدى الوسائل التالية:",
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _textSub,
                    fontSize: 15.5,
                    height: 1.8,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 26),
                _supportTile(
                  icon: Icons.chat_rounded,
                  title: "واتساب",
                  subtitle: "+$supportPhone",
                  onTap: () => _openWhatsApp(context),
                ),
                const SizedBox(height: 14),
                _supportTile(
                  icon: Icons.call_rounded,
                  title: "اتصال مباشر",
                  subtitle: "+$supportPhone",
                  onTap: () => _callPhone(context),
                ),
                const SizedBox(height: 14),
                _supportTile(
                  icon: Icons.email_rounded,
                  title: "البريد الإلكتروني",
                  subtitle: supportEmail,
                  onTap: () => _sendEmail(context),
                ),
                const SizedBox(height: 28),
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: _goldPrimary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: _goldBorder.withValues(alpha: 0.25)),
                  ),
                  child: const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        "ملاحظات مهمة",
                        style: TextStyle(
                          color: _textDark,
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      SizedBox(height: 10),
                      Text(
                        "• عند التواصل معنا، حاول ذكر المشكلة بشكل واضح.\n"
                        "• إذا ظهرت رسالة خطأ، أرسل نص الرسالة أو صورة لها.\n"
                        "• اذكر نوع الجهاز أو المنصة المستخدمة (Android / iPhone / Web).",
                        style: TextStyle(
                          color: _textSub,
                          fontSize: 14.5,
                          height: 1.9,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _supportTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.9),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: _goldBorder.withValues(alpha: 0.25)),
          boxShadow: [
            BoxShadow(
              color: _goldPrimary.withValues(alpha: 0.06),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: _goldPrimary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Icon(icon, color: _goldPrimary, size: 26),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: _textDark,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: _textSub,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
            const Icon(
              Icons.arrow_forward_ios_rounded,
              size: 18,
              color: _goldPrimary,
            ),
          ],
        ),
      ),
    );
  }
}
