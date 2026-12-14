import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/services/portal_session.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/portal_ui.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/pages/conversations_page.dart';
import 'package:liver/features/maintenance/pages/join_professional_page.dart';
import 'package:liver/main.dart' show appShellActive, openPendingNotification;

/// ═════════════════════════════════════════════════════════════
///  بوابة مزود الخدمة / الفني — بعد التحقق برقم الجوال
///  - حالة الاستعداد (متاح / غير متاح) تظهر للعملاء في دليل الصيانة
///  - الطلبات المسجلة: محادثات العملاء وطلبات الصيانة المرسلة له
///  - ملفي التعريفي: تعديل البيانات أو التسجيل لأول مرة
/// ═════════════════════════════════════════════════════════════
class ProPortalPage extends StatefulWidget {
  const ProPortalPage({super.key});

  @override
  State<ProPortalPage> createState() => _ProPortalPageState();
}

class _ProPortalPageState extends State<ProPortalPage> {
  late final Stream<int> _unread = ChatRepository.watchUnreadTotal();

  bool _loading = true;
  Object? _error;
  Professional? _pro;
  Stream<Professional?>? _proStream;

  /// قيمة مؤقتة أثناء حفظ حالة الاستعداد (تحديث فوري للواجهة)
  bool? _pendingAvailable;

  @override
  void initState() {
    super.initState();
    _resolve();
    PortalSession.registerPushToken();
    appShellActive = true;
    // إشعار رسالة فُتح منه التطبيق → يفتح المحادثة بعد الدخول
    WidgetsBinding.instance
        .addPostFrameCallback((_) => openPendingNotification());
  }

  @override
  void dispose() {
    appShellActive = false;
    super.dispose();
  }

  void _retry() {
    setState(() {
      _loading = true;
      _error = null;
    });
    _resolve();
  }

  /// ملف صاحب المهنة: المرتبط بالحساب، وإلا المسجّل بنفس رقم الجوال
  Future<void> _resolve() async {
    try {
      var pro = await ProfessionalsRepository.fetchMine();
      pro ??= await ProfessionalsRepository.findByPhone(
          PortalSession.verifiedPhone);
      if (pro != null) {
        try {
          await ProfessionalsRepository.linkToCurrentUser(pro);
        } catch (e) {
          debugPrint('link professional: $e');
        }
        PortalSession.setDisplayName(pro.name);
      }
      if (!mounted) return;
      setState(() {
        _pro = pro;
        _proStream =
            pro == null ? null : ProfessionalsRepository.watchById(pro.id);
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e;
        _loading = false;
      });
    }
  }

  Future<void> _setAvailable(Professional p, bool value) async {
    setState(() => _pendingAvailable = value);
    try {
      await ProfessionalsRepository.setAvailable(p.id, value);
      if (!mounted) return;
      showPortalSnack(
        context,
        value ? 'أنت الآن متاح لاستقبال الطلبات' : 'تم إيقاف استقبال الطلبات',
      );
    } catch (e) {
      if (!mounted) return;
      showPortalSnack(
        context,
        e is FirebaseException && e.code == 'permission-denied'
            ? 'لا تملك صلاحية تعديل هذا الملف، تواصل مع الإدارة'
            : 'تعذر حفظ الحالة، تحقق من الإنترنت',
        error: true,
      );
    } finally {
      if (mounted) setState(() => _pendingAvailable = null);
    }
  }

  Future<void> _openProfile() async {
    await Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => const JoinProfessionalPage()));
    if (mounted && _pro == null) _retry();
  }

  Future<void> _logout() async {
    if (!await confirmPortalLogout(context)) return;
    if (!mounted) return;
    Navigator.of(context).popUntil((r) => r.isFirst);
    await PortalSession.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return PortalDashboardScaffold(
      title: 'بوابة مزود الخدمة / الفني',
      onLogout: _logout,
      header: PortalGreeting(
        name: _pro?.name ?? '',
        hint: _pro == null
            ? null
            : '${_pro!.professionInfo.label} • ${_pro!.city.isEmpty ? 'مزود خدمة' : _pro!.city}',
      ),
      body: _loading
          ? const Center(
              child: CircularProgressIndicator(color: AppColors.navyDark))
          : ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 28),
              children: [
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 720),
                    child: _content(),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _content() {
    if (_error != null) {
      return PortalNotice(
        emoji: '⚠️',
        title: 'تعذر تحميل ملفك',
        message: _error is FirebaseException &&
                (_error as FirebaseException).code == 'permission-denied'
            ? 'خدمة بوابة مزود الخدمة غير مفعّلة حالياً'
            : 'تحقق من اتصالك بالإنترنت ثم أعد المحاولة',
        action: Align(
          alignment: AlignmentDirectional.centerStart,
          child: PortalTextLink('إعادة المحاولة', onTap: _retry),
        ),
      );
    }

    if (_pro == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PortalNotice(
            emoji: '🧰',
            title: 'رقمك غير مرتبط بملف مزود خدمة',
            message:
                'سجّل ملفك التعريفي (المهنة، المدينة، الخدمات) لتراجعه الإدارة، ثم يظهر للعملاء ويستطيعون إرسال طلبات الصيانة إليك.',
            action: PortalButton(
              label: 'تسجيل ملف مزود خدمة',
              height: 50,
              onPressed: _openProfile,
            ),
          ),
          const SizedBox(height: 24),
          _requestsCard(),
        ],
      );
    }

    return StreamBuilder<Professional?>(
      stream: _proStream,
      initialData: _pro,
      builder: (context, snap) {
        final p = snap.data ?? _pro!;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _availabilityPanel(p),
            if (!p.isApproved) ...[
              const SizedBox(height: 14),
              const PortalNotice(
                emoji: '⏳',
                title: 'ملفك قيد المراجعة من الإدارة',
                message: 'سيظهر ملفك للعملاء في دليل الصيانة بعد اعتماده.',
              ),
            ],
            const SizedBox(height: 40),
            _requestsCard(),
            const SizedBox(height: 16),
            PortalListCard(
              emoji: '🪪',
              title: 'ملفي التعريفي',
              subtitle: p.isApproved
                  ? '${p.professionInfo.label} • ملفك معتمد وظاهر للعملاء'
                  : '${p.professionInfo.label} • قيد المراجعة',
              onTap: _openProfile,
            ),
          ],
        );
      },
    );
  }

  Widget _requestsCard() {
    return StreamBuilder<int>(
      stream: _unread,
      builder: (context, s) {
        final n = s.data ?? 0;
        return PortalListCard(
          emoji: '📋',
          title: 'الطلبات المسجلة',
          subtitle: n > 0
              ? 'لديك $n رسالة جديدة من العملاء'
              : 'جاري معالجة طلبات الصيانة النشطة',
          badge: n,
          onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                  builder: (_) =>
                      const ConversationsPage(title: 'الطلبات المسجلة'))),
        );
      },
    );
  }

  /// لوحة "حالة الاستعداد" مع مفتاح التشغيل
  Widget _availabilityPanel(Professional p) {
    final available = _pendingAvailable ?? p.isAvailable;
    final saving = _pendingAvailable != null;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 20),
      decoration: BoxDecoration(
        color: AppColors.softBlue,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'حالة الاستعداد:',
                  style: TextStyle(
                    color: AppColors.textStrong,
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 180),
                  child: Text(
                    available ? 'متاح لاستقبال الطلبات' : 'غير متاح حالياً',
                    key: ValueKey(available),
                    style: TextStyle(
                      color:
                          available ? AppColors.success : AppColors.textMuted,
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: 1.15,
            child: Switch(
              value: available,
              onChanged: saving ? null : (v) => _setAvailable(p, v),
              thumbColor: WidgetStateProperty.all(Colors.white),
              trackColor: WidgetStateProperty.resolveWith((states) =>
                  states.contains(WidgetState.selected)
                      ? AppColors.success
                      : const Color(0xFFCBD5E1)),
              trackOutlineColor: WidgetStateProperty.all(Colors.transparent),
            ),
          ),
        ],
      ),
    );
  }
}
