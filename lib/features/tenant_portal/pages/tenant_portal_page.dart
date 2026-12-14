import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/services/portal_session.dart';
import 'package:liver/core/widgets/portal_ui.dart';
import 'package:liver/features/maintenance/pages/maintenance_page.dart';
import 'package:liver/features/tenant_portal/data/tenant_contracts_repository.dart';
import 'package:liver/features/tenant_portal/pages/tenant_contracts_page.dart';
import 'package:liver/features/tenant_portal/pages/tenant_home_page.dart';
import 'package:liver/main.dart' show appShellActive, openPendingNotification;

/// ═════════════════════════════════════════════════════════════
///  بوابة المستأجر — بعد التحقق برقم الجوال
///  قسم العقود (عقوده المسجّلة برقمه) + قسم الصيانة (أصحاب المهن والمراسلة)
/// ═════════════════════════════════════════════════════════════
class TenantPortalPage extends StatefulWidget {
  const TenantPortalPage({super.key});

  @override
  State<TenantPortalPage> createState() => _TenantPortalPageState();
}

class _TenantPortalPageState extends State<TenantPortalPage> {
  late Future<List<Map<String, dynamic>>> _contracts;

  @override
  void initState() {
    super.initState();
    _contracts = _load();
    PortalSession.registerPushToken();
    appShellActive = true;
    // إشعار رسالة صيانة فُتح منه التطبيق → يفتح المحادثة بعد الدخول
    WidgetsBinding.instance
        .addPostFrameCallback((_) => openPendingNotification());
  }

  @override
  void dispose() {
    appShellActive = false;
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final list =
        await TenantContractsRepository.findByPhone(PortalSession.verifiedPhone);
    // اسم المستأجر يظهر لأصحاب المهن في المحادثات
    final name = list.isEmpty ? '' : '${list.first['name']}';
    if (name.trim().isNotEmpty) PortalSession.setDisplayName(name);
    return list;
  }

  void _retry() => setState(() => _contracts = _load());

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  Future<void> _openContracts() async {
    List<Map<String, dynamic>> list;
    try {
      list = await _contracts;
    } catch (e) {
      if (!mounted) return;
      showPortalSnack(context, _errorText(e), error: true);
      _retry();
      return;
    }
    if (!mounted) return;
    if (list.isEmpty) {
      showPortalSnack(context, 'لا توجد عقود مسجّلة برقم جوالك', error: true);
    } else if (list.length == 1) {
      _push(TenantHomePage(tenantData: list.first));
    } else {
      _push(TenantContractsPage(contracts: list));
    }
  }

  Future<void> _logout() async {
    if (!await confirmPortalLogout(context)) return;
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await PortalSession.signOut();
  }

  static String _errorText(Object e) {
    if (e is FirebaseException && e.code == 'permission-denied') {
      return 'خدمة بوابة المستأجر غير مفعّلة حالياً';
    }
    return 'تعذر تحميل العقود، تحقق من الإنترنت';
  }

  @override
  Widget build(BuildContext context) {
    return PortalDashboardScaffold(
      title: 'بوابة المستأجر الكرام',
      onLogout: _logout,
      header: FutureBuilder<List<Map<String, dynamic>>>(
        future: _contracts,
        builder: (context, snap) {
          final list = snap.data ?? const <Map<String, dynamic>>[];
          return PortalGreeting(
            name: list.isEmpty ? '' : '${list.first['name'] ?? ''}',
            hint: 'اختر القسم الذي تريد متابعته',
          );
        },
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
        children: [
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PortalGrid(
                    children: [
                      PortalTile(
                        emoji: '📜',
                        title: 'قسم العقود',
                        onTap: _openContracts,
                      ),
                      PortalTile(
                        emoji: '🛠️',
                        title: 'قسم الصيانة',
                        onTap: () => _push(const MaintenancePage()),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  _status(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// حالة جلب العقود (تظهر فقط عند وجود مشكلة)
  Widget _status() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _contracts,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const SizedBox.shrink();
        }
        if (snap.hasError) {
          return PortalNotice(
            emoji: '⚠️',
            title: _errorText(snap.error!),
            action: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PortalTextLink('إعادة المحاولة', onTap: _retry),
            ),
          );
        }
        if ((snap.data ?? const []).isEmpty) {
          return PortalNotice(
            emoji: '🔎',
            title: 'لا توجد عقود مسجّلة برقم جوالك',
            message:
                'الرقم ${PortalSession.verifiedPhone} غير مرتبط بأي عقد. تأكد من المالك أن رقمك مسجّل في العقد بشكل صحيح.',
            action: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PortalTextLink('تحديث', onTap: _retry),
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}

