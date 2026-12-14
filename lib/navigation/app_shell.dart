import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/features/home/pages/home_page.dart';
import 'package:liver/navigation/app_destinations.dart';
import 'package:liver/navigation/more_page.dart';

enum _LayoutSize { mobile, tablet, desktop }

/// هيكل **قسم العقارات** (يُفتح من صفحة الأقسام).
/// منطق الجلسة (المهلة، التوكن، الحظر، الخروج) انتقل إلى HomePage
/// لأنه يجب أن يعمل في كل الأقسام وليس في العقارات فقط.
/// - جوال  (< 600)   : شريط سفلي (4 صفحات أساسية + المزيد)
/// - تابلت (600-1100): NavigationRail جانبي
/// - حاسوب (≥ 1100)  : شريط جانبي كامل مقسّم لمجموعات وقابل للطي
/// كل تبويب له Navigator خاص → الشريط يبقى ظاهراً عند فتح صفحات فرعية
/// والحالة (التمرير، البحث...) تُحفظ عند التنقل بين التبويبات.
class AppShell extends StatefulWidget {
  const AppShell({super.key, this.initialId = 'home'});

  final String initialId;

  /// للوصول للهيكل من أي صفحة: AppShell.of(context).open('owners')
  static AppShellState of(BuildContext context) =>
      context.findAncestorStateOfType<AppShellState>()!;

  @override
  State<AppShell> createState() => AppShellState();
}

class AppShellState extends State<AppShell> {
  static const String moreId = 'more';
  static const String homeId = 'home';

  late String _currentId = widget.initialId;
  final Map<String, GlobalKey<NavigatorState>> _navKeys = {};
  final Set<String> _visited = {};
  bool _sidebarCollapsed = false;

  // ─────────────────────────────────────────────
  //  قوائم مشتقة من السجل
  // ─────────────────────────────────────────────
  /// عناصر الشريط السفلي / الـ Rail (بدون المزيد)
  List<AppDestination> get _primaryItems =>
      appDestinations.where((d) => d.primary).take(4).toList();

  /// التبويبات الحقيقية في وضع الجوال/التابلت
  Set<String> get _compactTabIds => {
        ..._primaryItems.where((d) => !d.isAction).map((d) => d.id),
        moreId,
      };

  AppDestination? _find(String id) {
    for (final d in appDestinations) {
      if (d.id == id) return d;
    }
    return null;
  }

  _LayoutSize _sizeOf(double w) => w >= 1100
      ? _LayoutSize.desktop
      : w >= 600
          ? _LayoutSize.tablet
          : _LayoutSize.mobile;

  /// التبويب الفعلي المعروض حسب حجم الشاشة
  String _effectiveId(_LayoutSize size) {
    if (size == _LayoutSize.desktop) {
      return _currentId == moreId ? homeId : _currentId;
    }
    return _compactTabIds.contains(_currentId) ? _currentId : moreId;
  }

  _LayoutSize get _size => _sizeOf(MediaQuery.sizeOf(context).width);

  // ─────────────────────────────────────────────
  //  فتح صفحة — نقطة الدخول الوحيدة للتنقل
  // ─────────────────────────────────────────────
  void open(String id) {
    final dest = _find(id);

    // إجراء (مثل إضافة عقار) → يفتح فوق كل شيء
    if (dest != null && dest.isAction) {
      Navigator.of(context, rootNavigator: true)
          .push(MaterialPageRoute(builder: dest.builder));
      return;
    }

    final size = _size;

    // جوال/تابلت + صفحة ثانوية → تُفتح داخل تبويب "المزيد" مع زر رجوع
    if (size != _LayoutSize.desktop &&
        dest != null &&
        !_compactTabIds.contains(id)) {
      setState(() => _currentId = moreId);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navKeys[moreId]
            ?.currentState
            ?.push(MaterialPageRoute(builder: dest.builder));
      });
      return;
    }

    // الضغط على التبويب الحالي مرة ثانية → رجوع لأول الصفحة
    if (_effectiveId(size) == id) {
      _navKeys[id]?.currentState?.popUntil((r) => r.isFirst);
      return;
    }

    setState(() => _currentId = id);
  }

  /// يفتح صفحة من داخل صفحة أخرى:
  /// - إن كانت تبويباً ظاهراً (أو على الحاسوب) → ننتقل للتبويب
  /// - وإلا تُفتح داخل التبويب الحالي مع زر رجوع (بدون القفز لتبويب المزيد)
  void openInPlace(BuildContext pageContext, String id) {
    final dest = _find(id);
    if (dest == null) return;
    if (dest.isAction ||
        _size == _LayoutSize.desktop ||
        _compactTabIds.contains(id)) {
      open(id);
      return;
    }
    Navigator.of(pageContext).push(MaterialPageRoute(builder: dest.builder));
  }

  /// الرجوع إلى صفحة الأقسام (إغلاق قسم العقارات)
  void backToSections() {
    final nav = Navigator.of(context);
    if (nav.canPop()) nav.pop();
  }

  /// تسجيل الخروج — المنطق في HomePage (SessionGuard)
  Future<void> confirmLogout() => HomePage.of(context).confirmLogout();

  // ─────────────────────────────────────────────
  //  زر الرجوع (أندرويد / المتصفح)
  // ─────────────────────────────────────────────
  void _handleBack() {
    final id = _effectiveId(_size);
    final nav = _navKeys[id]?.currentState;
    if (nav != null && nav.canPop()) {
      nav.pop();
    } else if (id != homeId) {
      setState(() => _currentId = homeId);
    } else {
      backToSections();
    }
  }

  /// عندما تحاول صفحة الرجوع وهي أول صفحة في تبويبها
  /// (مثلاً زر رجوع مخصص يستدعي Navigator.pop) → نذهب لعقاراتي ثم للأقسام
  void _onTabRootPop(String id) {
    if (!mounted) return;
    if (id != homeId) {
      setState(() => _currentId = homeId);
    } else {
      backToSections();
    }
  }

  // ─────────────────────────────────────────────
  //  Navigator لكل تبويب (يُنشأ عند أول زيارة فقط)
  // ─────────────────────────────────────────────
  Widget _buildTabsStack(String activeId) {
    _visited.add(activeId);
    return Stack(
      children: [
        for (final id in _visited)
          Offstage(
            offstage: id != activeId,
            child: TickerMode(
              enabled: id == activeId,
              child: Navigator(
                key:
                    _navKeys.putIfAbsent(id, () => GlobalKey<NavigatorState>()),
                onGenerateRoute: (_) => _TabRootRoute(
                  builder: id == moreId
                      ? (_) => const MorePage()
                      : _find(id)!.builder,
                  onRootPop: () => _onTabRootPop(id),
                ),
              ),
            ),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = _sizeOf(MediaQuery.sizeOf(context).width);
    final activeId = _effectiveId(size);
    final body = _buildTabsStack(activeId);

    Widget scaffold;
    switch (size) {
      case _LayoutSize.mobile:
        scaffold = Scaffold(
          backgroundColor: AppColors.whiteBg,
          body: body,
          bottomNavigationBar: _BottomBar(
            items: _primaryItems,
            activeId: activeId,
            onSelect: open,
          ),
        );
        break;
      case _LayoutSize.tablet:
        scaffold = Scaffold(
          backgroundColor: AppColors.whiteBg,
          body: Row(
            children: [
              _Rail(
                items: _primaryItems,
                activeId: activeId,
                onSelect: open,
                onSections: backToSections,
              ),
              Expanded(child: body),
            ],
          ),
        );
        break;
      case _LayoutSize.desktop:
        scaffold = Scaffold(
          backgroundColor: AppColors.whiteBg,
          body: Row(
            children: [
              _Sidebar(
                activeId: activeId,
                collapsed: _sidebarCollapsed,
                onToggle: () =>
                    setState(() => _sidebarCollapsed = !_sidebarCollapsed),
                onSelect: open,
                onLogout: confirmLogout,
                onSections: backToSections,
              ),
              Expanded(child: body),
            ],
          ),
        );
        break;
    }

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _handleBack();
        },
        child: scaffold,
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  أول صفحة في كل تبويب — لا يمكن إزالتها من الـ Navigator
//  (يمنع خطأ _history.isNotEmpty عند استدعاء Navigator.pop عليها)
// ═════════════════════════════════════════════════════════════
class _TabRootRoute<T> extends MaterialPageRoute<T> {
  _TabRootRoute({required super.builder, required this.onRootPop});

  final VoidCallback onRootPop;

  @override
  // ignore: must_call_super
  bool didPop(T? result) {
    WidgetsBinding.instance.addPostFrameCallback((_) => onRootPop());
    return false; // تبقى الصفحة الأولى في التبويب دائماً
  }
}

// ═════════════════════════════════════════════════════════════
//  الشريط السفلي — جوال
// ═════════════════════════════════════════════════════════════
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.items,
    required this.activeId,
    required this.onSelect,
  });

  final List<AppDestination> items;
  final String activeId;
  final ValueChanged<String> onSelect;

  @override
  Widget build(BuildContext context) {
    final ids = [...items.map((d) => d.id), AppShellState.moreId];
    final selected = ids.indexOf(activeId).clamp(0, ids.length - 1);

    return NavigationBarTheme(
      data: NavigationBarThemeData(
        backgroundColor: AppColors.navyDark,
        indicatorColor: AppColors.goldPrimary.withValues(alpha: 0.18),
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
              fontSize: 11,
              fontWeight: s.contains(WidgetState.selected)
                  ? FontWeight.w800
                  : FontWeight.w500,
              color: s.contains(WidgetState.selected)
                  ? AppColors.goldPrimary
                  : Colors.white60,
            )),
        iconTheme: WidgetStateProperty.resolveWith((s) => IconThemeData(
              size: 24,
              color: s.contains(WidgetState.selected)
                  ? AppColors.goldPrimary
                  : Colors.white60,
            )),
      ),
      child: NavigationBar(
        selectedIndex: selected,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        onDestinationSelected: (i) => onSelect(ids[i]),
        destinations: [
          for (final d in items)
            d.isAction
                ? NavigationDestination(
                    icon: _ActionIcon(icon: d.icon),
                    label: d.label,
                  )
                : NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon ?? d.icon),
                    label: d.label,
                  ),
          const NavigationDestination(
            icon: Icon(Icons.grid_view_outlined),
            selectedIcon: Icon(Icons.grid_view_rounded),
            label: 'المزيد',
          ),
        ],
      ),
    );
  }
}

class _ActionIcon extends StatelessWidget {
  const _ActionIcon({required this.icon});
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(7),
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: AppColors.goldPrimary,
        boxShadow: [
          BoxShadow(
            color: AppColors.goldPrimary.withValues(alpha: 0.45),
            blurRadius: 12,
          ),
        ],
      ),
      child: Icon(icon, color: Colors.white, size: 22),
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  NavigationRail — تابلت
// ═════════════════════════════════════════════════════════════
class _Rail extends StatelessWidget {
  const _Rail({
    required this.items,
    required this.activeId,
    required this.onSelect,
    required this.onSections,
  });

  final List<AppDestination> items;
  final String activeId;
  final ValueChanged<String> onSelect;
  final VoidCallback onSections;

  @override
  Widget build(BuildContext context) {
    final action = items.where((d) => d.isAction).toList();
    final tabs = items.where((d) => !d.isAction).toList();
    final ids = [...tabs.map((d) => d.id), AppShellState.moreId];
    final idx = ids.indexOf(activeId);

    return NavigationRail(
      backgroundColor: AppColors.navyDark,
      selectedIndex: idx < 0 ? null : idx,
      onDestinationSelected: (i) => onSelect(ids[i]),
      labelType: NavigationRailLabelType.all,
      indicatorColor: AppColors.goldPrimary.withValues(alpha: 0.18),
      selectedIconTheme: const IconThemeData(color: AppColors.goldPrimary),
      unselectedIconTheme: const IconThemeData(color: Colors.white60),
      selectedLabelTextStyle: const TextStyle(
          color: AppColors.goldPrimary,
          fontWeight: FontWeight.w800,
          fontSize: 12),
      unselectedLabelTextStyle:
          const TextStyle(color: Colors.white60, fontSize: 12),
      leading: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 16),
        child: Column(
          children: [
            IconButton(
              tooltip: 'الأقسام',
              onPressed: onSections,
              icon: const Icon(Icons.grid_view_rounded,
                  color: AppColors.goldAccent, size: 28),
            ),
            const SizedBox(height: 12),
            for (final a in action)
              Tooltip(
                message: a.label,
                child: FloatingActionButton.small(
                  heroTag: 'rail_${a.id}',
                  elevation: 0,
                  backgroundColor: AppColors.goldPrimary,
                  foregroundColor: Colors.white,
                  onPressed: () => onSelect(a.id),
                  child: Icon(a.icon),
                ),
              ),
          ],
        ),
      ),
      destinations: [
        for (final d in tabs)
          NavigationRailDestination(
            icon: Icon(d.icon),
            selectedIcon: Icon(d.selectedIcon ?? d.icon),
            label: Text(d.label),
          ),
        const NavigationRailDestination(
          icon: Icon(Icons.grid_view_outlined),
          selectedIcon: Icon(Icons.grid_view_rounded),
          label: Text('المزيد'),
        ),
      ],
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  الشريط الجانبي — حاسوب / ويب
// ═════════════════════════════════════════════════════════════
class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.activeId,
    required this.collapsed,
    required this.onToggle,
    required this.onSelect,
    required this.onLogout,
    required this.onSections,
  });

  final String activeId;
  final bool collapsed;
  final VoidCallback onToggle;
  final ValueChanged<String> onSelect;
  final VoidCallback onLogout;
  final VoidCallback onSections;

  @override
  Widget build(BuildContext context) {
    final actions = appDestinations.where((d) => d.isAction).toList();

    return AnimatedContainer(
      duration: const Duration(milliseconds: 220),
      curve: Curves.easeOutCubic,
      width: collapsed ? 76 : 250,
      color: AppColors.navyDark,
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // ─── الشعار + زر الطي ───
            SizedBox(
              height: 72,
              child: Row(
                mainAxisAlignment: collapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.spaceBetween,
                children: [
                  if (!collapsed)
                    const Padding(
                      padding: EdgeInsetsDirectional.only(start: 20),
                      child: Row(
                        children: [
                          Icon(Icons.add_business_rounded,
                              color: AppColors.goldAccent, size: 28),
                          SizedBox(width: 8),
                          Text(
                            'livora',
                            style: TextStyle(
                              color: AppColors.goldAccent,
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  IconButton(
                    tooltip: collapsed ? 'توسيع' : 'طي',
                    onPressed: onToggle,
                    icon: Icon(
                      collapsed
                          ? Icons.keyboard_double_arrow_left_rounded
                          : Icons.keyboard_double_arrow_right_rounded,
                      color: Colors.white60,
                    ),
                  ),
                ],
              ),
            ),

            // ─── الرجوع لصفحة الأقسام ───
            _SidebarItem(
              icon: Icons.grid_view_rounded,
              label: 'كل الأقسام',
              collapsed: collapsed,
              iconColor: AppColors.goldAccent,
              onTap: onSections,
            ),
            const SizedBox(height: 8),

            // ─── أزرار الإجراءات (إضافة عقار...) ───
            for (final a in actions)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 4, 14, 12),
                child: Tooltip(
                  message: collapsed ? a.label : '',
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.goldPrimary,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: () => onSelect(a.id),
                    child: collapsed
                        ? Icon(a.icon)
                        : Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(a.icon, size: 20),
                              const SizedBox(width: 8),
                              Text(a.label,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w800)),
                            ],
                          ),
                  ),
                ),
              ),

            // ─── المجموعات (قابلة للتمرير مهما زادت الصفحات) ───
            Expanded(
              child: ListView(
                padding: const EdgeInsets.only(bottom: 8),
                children: [
                  for (final group in NavGroup.values) ..._buildGroup(group),
                ],
              ),
            ),

            Divider(color: Colors.white.withValues(alpha: 0.14), height: 1),
            const SizedBox(height: 6),
            _SidebarItem(
              icon: Icons.logout_rounded,
              label: 'تسجيل الخروج',
              collapsed: collapsed,
              iconColor: Colors.red.shade300,
              onTap: onLogout,
            ),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGroup(NavGroup group) {
    final items =
        appDestinations.where((d) => d.group == group && !d.isAction).toList();
    if (items.isEmpty) return const [];

    return [
      if (!collapsed)
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(24, 16, 24, 6),
          child: Text(
            group.label,
            style: const TextStyle(
              color: Colors.white38,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        )
      else
        const SizedBox(height: 12),
      for (final d in items)
        _SidebarItem(
          icon: d.id == activeId ? (d.selectedIcon ?? d.icon) : d.icon,
          label: d.label,
          collapsed: collapsed,
          selected: d.id == activeId,
          onTap: () => onSelect(d.id),
        ),
    ];
  }
}

class _SidebarItem extends StatelessWidget {
  const _SidebarItem({
    required this.icon,
    required this.label,
    required this.collapsed,
    required this.onTap,
    this.selected = false,
    this.iconColor,
  });

  final IconData icon;
  final String label;
  final bool collapsed;
  final bool selected;
  final Color? iconColor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color =
        iconColor ?? (selected ? AppColors.goldPrimary : Colors.white70);

    final tile = Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
          padding: EdgeInsets.symmetric(
              horizontal: collapsed ? 0 : 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.goldPrimary.withValues(alpha: 0.14)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(12),
            border: selected
                ? Border.all(
                    color: AppColors.goldPrimary.withValues(alpha: 0.35))
                : null,
          ),
          child: collapsed
              ? Center(child: Icon(icon, color: color, size: 22))
              : Row(
                  children: [
                    Icon(icon, color: color, size: 21),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: color,
                          fontSize: 14,
                          fontWeight:
                              selected ? FontWeight.w800 : FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );

    return collapsed ? Tooltip(message: label, child: tile) : tile;
  }
}
