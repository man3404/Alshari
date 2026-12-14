import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/pages/conversations_page.dart';
import 'package:liver/features/maintenance/pages/join_professional_page.dart';
import 'package:liver/features/maintenance/pages/my_contacts_page.dart';
import 'package:liver/features/maintenance/pages/professional_detail_page.dart';
import 'package:liver/features/maintenance/pages/professionals_review_page.dart';
import 'package:liver/features/maintenance/widgets/professional_widgets.dart';

/// ═════════════════════════════════════════════════════════════
///  قسم الصيانة — كروت تعريفية بأصحاب المهن
///  العميل يختار المهنة ← يتصفح الكروت ← يراسل صاحب المهنة
/// ═════════════════════════════════════════════════════════════
class MaintenancePage extends StatefulWidget {
  const MaintenancePage({super.key});

  @override
  State<MaintenancePage> createState() => _MaintenancePageState();
}

class _MaintenancePageState extends State<MaintenancePage> {
  late final Stream<List<Professional>> _pros =
      ProfessionalsRepository.watchApproved();
  late final Stream<int> _unread = ChatRepository.watchUnreadTotal();
  late final Stream<Set<String>> _savedIds =
      MyContactsRepository.watchSavedIds();

  /// زر المراجعة يظهر للمدير فقط (users/{uid}.role == 'admin')
  late final Stream<bool> _isAdmin = AppDb.instance
      .collection('users')
      .doc(FirebaseAuth.instance.currentUser?.uid ?? '_')
      .snapshots()
      .map((d) => d.data()?['role'] == 'admin');

  final TextEditingController _search = TextEditingController();
  String? _profession; // null = الكل
  bool _availableOnly = false;
  bool _verifiedOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<Professional> _filter(List<Professional> all) {
    final q = _search.text.trim();
    return all.where((p) {
      if (_profession != null && p.profession != _profession) return false;
      if (_availableOnly && !p.isAvailable) return false;
      if (_verifiedOnly && !p.isVerified) return false;
      if (q.isEmpty) return true;
      return p.name.contains(q) ||
          p.city.contains(q) ||
          p.professionInfo.label.contains(q) ||
          p.areas.any((a) => a.contains(q)) ||
          p.services.any((s) => s.contains(q));
    }).toList();
  }

  void _openConversations() => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const ConversationsPage()));

  void _openDetail(Professional p) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ProfessionalDetailPage(pro: p)));

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(
          title: const Text('الصيانة'),
          bottom: const TabBar(
            indicatorColor: AppColors.goldPrimary,
            indicatorWeight: 3,
            labelColor: AppColors.goldAccent,
            unselectedLabelColor: Colors.white70,
            labelStyle: TextStyle(
                fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 14),
            tabs: [
              Tab(icon: Icon(Icons.storefront_rounded), text: 'دليل أصحاب المهن'),
              Tab(icon: Icon(Icons.contact_phone_rounded), text: 'جهاتي'),
            ],
          ),
          actions: [
            StreamBuilder<bool>(
              stream: _isAdmin,
              builder: (context, s) => s.data == true
                  ? IconButton(
                      tooltip: 'مراجعة أصحاب المهن',
                      icon: const Icon(Icons.admin_panel_settings_rounded),
                      onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                              builder: (_) =>
                                  const ProfessionalsReviewPage())),
                    )
                  : const SizedBox.shrink(),
            ),
            StreamBuilder<int>(
              stream: _unread,
              builder: (context, s) => BadgeIconButton(
                icon: Icons.forum_rounded,
                count: s.data ?? 0,
                tooltip: 'رسائلي',
                onPressed: _openConversations,
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: TabBarView(
          children: [
            KeepAliveTab(child: _directoryTab()),
            KeepAliveTab(
              child: Builder(
                builder: (tabContext) => MyContactsTab(
                  onBrowseDirectory: () =>
                      DefaultTabController.of(tabContext).animateTo(0),
                ),
              ),
            ),
          ],
        ),
      ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  تبويب دليل أصحاب المهن (من الإدارة)
  // ─────────────────────────────────────────────
  Widget _directoryTab() {
    return StreamBuilder<List<Professional>>(
          stream: _pros,
          builder: (context, snap) {
            final all = snap.data ?? const <Professional>[];
            final shown = _filter(all);
            final featured = all.where((p) => p.isFeatured).toList();
            final noFilters = _profession == null &&
                _search.text.trim().isEmpty &&
                !_availableOnly &&
                !_verifiedOnly;

            return CustomScrollView(
              slivers: [
                SliverToBoxAdapter(
                  child: PageWidth(
                    maxWidth: 1200,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _hero(),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _search,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              hintText: 'ابحث بالاسم أو المدينة أو الخدمة',
                              prefixIcon: const Icon(Icons.search_rounded),
                              contentPadding:
                                  const EdgeInsets.symmetric(vertical: 12),
                              suffixIcon: _search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      icon: const Icon(Icons.close_rounded),
                                      onPressed: () =>
                                          setState(() => _search.clear()),
                                    ),
                            ),
                          ),
                          if (noFilters && featured.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            const SectionTitle('مقترحون من الإدارة',
                                icon: Icons.workspace_premium_rounded),
                            _featuredStrip(featured),
                          ],
                          const SizedBox(height: 16),
                          const SectionTitle('اختر المهنة',
                              icon: Icons.handyman_rounded),
                          _professionsStrip(all),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              FilterPill(
                                label: 'المتاحون الآن',
                                icon: Icons.circle,
                                color: const Color(0xFF16A34A),
                                selected: _availableOnly,
                                onTap: () => setState(
                                    () => _availableOnly = !_availableOnly),
                              ),
                              FilterPill(
                                label: 'موثّقون',
                                icon: Icons.verified_rounded,
                                color: const Color(0xFF0284C7),
                                selected: _verifiedOnly,
                                onTap: () => setState(
                                    () => _verifiedOnly = !_verifiedOnly),
                              ),
                              if (snap.hasData)
                                Padding(
                                  padding:
                                      const EdgeInsetsDirectional.only(start: 4),
                                  child: Text(
                                    '${shown.length} صاحب مهنة',
                                    style: const TextStyle(
                                        color: AppColors.textSub,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                        ],
                      ),
                    ),
                  ),
                ),
                if (snap.hasError)
                  SliverToBoxAdapter(
                    child: EmptyView(
                      icon: Icons.cloud_off_rounded,
                      title: 'تعذر تحميل أصحاب المهن',
                      subtitle: '${snap.error}',
                    ),
                  )
                else if (!snap.hasData)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(40),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (shown.isEmpty)
                  SliverToBoxAdapter(
                    child: EmptyView(
                      icon: Icons.engineering_rounded,
                      title: all.isEmpty
                          ? 'لا يوجد أصحاب مهن بعد'
                          : 'لا يوجد أصحاب مهن مطابقون',
                      subtitle: all.isEmpty
                          ? 'سيظهر هنا أصحاب المهن المعتمدون من الإدارة'
                          : 'جرّب مهنة أخرى أو أزل عوامل التصفية',
                    ),
                  )
                else
                  SliverToBoxAdapter(
                    child: PageWidth(
                      maxWidth: 1200,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _cardsGrid(shown),
                      ),
                    ),
                  ),
                SliverToBoxAdapter(
                  child: PageWidth(
                    maxWidth: 1200,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
                      child: _joinCard(),
                    ),
                  ),
                ),
              ],
            );
          },
        );
  }

  // ─────────────────────────────────────────────
  //  شريط "مقترحون من الإدارة"
  // ─────────────────────────────────────────────
  Widget _featuredStrip(List<Professional> list) {
    return SizedBox(
      height: 132,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: list.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, i) {
          final p = list[i];
          final prof = p.professionInfo;
          return SizedBox(
            width: 128,
            child: AppCard(
              padding: const EdgeInsets.all(10),
              color: const Color(0xFFFFFBEB),
              onTap: () => _openDetail(p),
              child: Column(
                children: [
                  ProAvatar(
                    name: p.name,
                    profession: prof,
                    imageUrl: p.imageUrl,
                    verified: p.isVerified,
                    size: 46,
                  ),
                  const SizedBox(height: 8),
                  Text(p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w900)),
                  Text(prof.label,
                      maxLines: 1,
                      style: TextStyle(
                          color: prof.color,
                          fontSize: 11,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  البانر العلوي
  // ─────────────────────────────────────────────
  Widget _hero() {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, Color(0xFF26375E)],
        ),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: const [
                Text('تحتاج صيانة؟',
                    style: TextStyle(
                        color: AppColors.goldAccent,
                        fontSize: 19,
                        fontWeight: FontWeight.w900)),
                SizedBox(height: 4),
                Text(
                  'اختر صاحب المهنة المناسب، اطّلع على ملفه وتقييمه، ثم راسله مباشرة وأرسل له طلب الصيانة.',
                  style: TextStyle(
                      color: Colors.white70, fontSize: 12.5, height: 1.7),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                  color: AppColors.goldAccent.withValues(alpha: 0.4)),
            ),
            child: const Icon(Icons.home_repair_service_rounded,
                color: AppColors.goldAccent, size: 34),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  شريط المهن (أيقونات قابلة للاختيار)
  // ─────────────────────────────────────────────
  Widget _professionsStrip(List<Professional> all) {
    int countOf(String? key) =>
        key == null ? all.length : all.where((p) => p.profession == key).length;

    Widget item({
      required String? key,
      required String label,
      required IconData icon,
      required Color color,
    }) {
      final sel = _profession == key;
      final n = countOf(key);
      return Padding(
        padding: const EdgeInsetsDirectional.only(end: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: () => setState(() => _profession = key),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 160),
            width: 86,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: sel ? color : AppColors.whiteCard,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: sel ? color : AppColors.borderGray),
              boxShadow: sel
                  ? [
                      BoxShadow(
                          color: color.withValues(alpha: 0.30),
                          blurRadius: 12,
                          offset: const Offset(0, 4))
                    ]
                  : null,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: sel
                        ? Colors.white.withValues(alpha: 0.18)
                        : color.withValues(alpha: 0.12),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, color: sel ? Colors.white : color, size: 22),
                ),
                const SizedBox(height: 6),
                Text(label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: sel ? Colors.white : AppColors.textDark,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800)),
                Text('$n',
                    style: TextStyle(
                        color: sel ? Colors.white70 : AppColors.textHint,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ),
        ),
      );
    }

    return SizedBox(
      height: 112,
      child: ListView(
        scrollDirection: Axis.horizontal,
        children: [
          item(
            key: null,
            label: 'الكل',
            icon: Icons.apps_rounded,
            color: AppColors.navyDark,
          ),
          for (final p in Profession.all)
            item(key: p.key, label: p.label, icon: p.icon, color: p.color),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  شبكة الكروت — عمود على الجوال، 2-3 أعمدة على الشاشات الأكبر
  // ─────────────────────────────────────────────
  Widget _cardsGrid(List<Professional> list) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 1050
          ? 3
          : c.maxWidth >= 640
              ? 2
              : 1;
      const gap = 12.0;
      final w = (c.maxWidth - gap * (cols - 1)) / cols;
      return StreamBuilder<Set<String>>(
        stream: _savedIds,
        builder: (context, s) {
          final saved = s.data ?? const <String>{};
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final p in list)
                SizedBox(
                  width: w,
                  child: ProfessionalCard(
                    pro: p,
                    onOpen: () => _openDetail(p),
                    saved: saved.contains(p.id),
                    onToggleSave: () => toggleSaveProfessional(
                        context, p, saved.contains(p.id)),
                  ),
                ),
            ],
          );
        },
      );
    });
  }

  // ─────────────────────────────────────────────
  //  دعوة أصحاب المهن للتسجيل
  // ─────────────────────────────────────────────
  Widget _joinCard() {
    return AppCard(
      color: const Color(0xFFFFFBEB),
      onTap: () => Navigator.of(context).push(
          MaterialPageRoute(builder: (_) => const JoinProfessionalPage())),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.goldPrimary.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.engineering_rounded,
                color: AppColors.goldDark, size: 26),
          ),
          const SizedBox(width: 12),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('هل أنت صاحب مهنة؟',
                    style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 15,
                        fontWeight: FontWeight.w900)),
                SizedBox(height: 2),
                Text('سجّل ملفك التعريفي ليصلك العملاء ويراسلوك مباشرة',
                    style: TextStyle(color: AppColors.textSub, fontSize: 12)),
              ],
            ),
          ),
          const Icon(Icons.chevron_left_rounded, color: AppColors.goldDark),
        ],
      ),
    );
  }
}
