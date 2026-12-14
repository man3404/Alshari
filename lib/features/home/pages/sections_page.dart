import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/portal_ui.dart';
import 'package:liver/features/home/data/app_sections.dart';
import 'package:liver/features/home/pages/home_page.dart';
import 'package:liver/features/notifications/data/due_alerts_counter.dart';
import 'package:liver/features/notifications/pages/notifications_page.dart';
import 'package:liver/features/settings/pages/app_support_page.dart';
import 'package:liver/features/settings/pages/delete_account_page.dart';
import 'package:liver/features/settings/pages/device_requests_page.dart';
import 'package:liver/features/settings/pages/privacy_policy_page.dart';
import 'package:liver/features/settings/widgets/subscription_banner.dart';

/// ═════════════════════════════════════════════════════════════
///  لوحة تحكم المالك / المكتب — تظهر مباشرة بعد تسجيل الدخول
///  اختيار قسم يفتح صفحته (العقارات تفتح نظام العقارات كاملاً)
/// ═════════════════════════════════════════════════════════════
class SectionsPage extends StatefulWidget {
  const SectionsPage({super.key});

  @override
  State<SectionsPage> createState() => _SectionsPageState();
}

class _SectionsPageState extends State<SectionsPage> {
  // كل Stream يُنشأ مرة واحدة (وليس مع كل build)
  late final Map<String, Stream<int>> _badges = {
    for (final s in appSections)
      if (s.badge != null) s.id: s.badge!(),
  };
  late final Stream<int> _alerts = DueAlertsCounter.watch();
  late final Stream<String> _userName = AppDb.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser?.uid ?? '_')
      .snapshots()
      .map((d) => (d.data()?['name'] ?? '').toString().trim());

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  void _onMenu(String v) {
    switch (v) {
      case 'support':
        _push(const AppSupportPage());
        break;
      case 'devices':
        _push(const DeviceRequestsPage());
        break;
      case 'privacy':
        _push(const PrivacyPolicyPage());
        break;
      case 'delete':
        _push(const DeleteAccountPage());
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return PortalDashboardScaffold(
      title: 'لوحة تحكم المالك / المكتب',
      onLogout: () => HomePage.of(context).confirmLogout(),
      header: StreamBuilder<String>(
        stream: _userName,
        builder: (context, s) => PortalGreeting(
          name: (s.data ?? '').isNotEmpty
              ? s.data!
              : FirebaseAuth.instance.currentUser?.displayName ?? '',
          hint: 'اختر القسم الذي تريد العمل عليه',
        ),
      ),
      actions: [
        StreamBuilder<int>(
          stream: _alerts,
          builder: (context, s) => PortalBarIcon(
            icon: Icons.notifications_none_rounded,
            count: s.data ?? 0,
            tooltip: 'الإشعارات',
            onPressed: () => _push(const NotificationsPage()),
          ),
        ),
        _menu(),
      ],
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          const SizedBox(height: 12),
          const SubscriptionBanner(),
          PageWidth(
            maxWidth: 1000,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
              child: PortalGrid(
                children: [
                  for (final s in appSections) _tile(s),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tile(AppSection s) {
    void open() => HomePage.of(context).openSection(s.id);
    final badge = _badges[s.id];
    if (badge == null) {
      return PortalTile(emoji: s.emoji, title: s.cardTitle, onTap: open);
    }
    return StreamBuilder<int>(
      stream: badge,
      builder: (context, snap) => PortalTile(
        emoji: s.emoji,
        title: s.cardTitle,
        badge: snap.data ?? 0,
        onTap: open,
      ),
    );
  }

  Widget _menu() {
    return PopupMenuButton<String>(
      tooltip: 'القائمة',
      icon: const Icon(Icons.more_vert_rounded, color: Colors.white),
      color: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: AppColors.tileBorder),
      ),
      onSelected: _onMenu,
      itemBuilder: (_) => [
        _menuItem('support', Icons.support_agent_rounded, 'الدعم الفني'),
        _menuItem('devices', Icons.devices_rounded, 'طلبات الأجهزة'),
        _menuItem('privacy', Icons.privacy_tip_outlined, 'سياسة الخصوصية'),
        _menuItem('delete', Icons.person_remove_outlined, 'حذف الحساب',
            color: Colors.red.shade600),
      ],
    );
  }

  PopupMenuItem<String> _menuItem(String value, IconData icon, String label,
      {Color? color}) {
    return PopupMenuItem<String>(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 20, color: color ?? AppColors.navyDark),
          const SizedBox(width: 10),
          Text(label,
              style: TextStyle(
                  color: color ?? AppColors.textDark,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
