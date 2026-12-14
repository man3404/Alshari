import 'package:flutter/material.dart';

import 'package:liver/navigation/app_destinations.dart';
import 'package:liver/navigation/app_shell.dart';
import 'package:liver/core/theme/app_colors.dart';

/// صفحة "المزيد" — تُبنى تلقائياً من سجل الصفحات
/// أي صفحة ليست primary تظهر هنا داخل مجموعتها
class MorePage extends StatelessWidget {
  const MorePage({super.key});

  @override
  Widget build(BuildContext context) {
    final shell = AppShell.of(context);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(
          backgroundColor: AppColors.navyDark,
          foregroundColor: Colors.white,
          centerTitle: true,
          title: const Text('المزيد',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: LayoutBuilder(
          builder: (context, c) {
            final columns = c.maxWidth >= 900
                ? 5
                : c.maxWidth >= 600
                    ? 4
                    : 3;

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                const SizedBox(height: 8),
                _SectionsTile(onTap: shell.backToSections),
                for (final group in NavGroup.values)
                  ..._section(context, group, columns, shell),
                const SizedBox(height: 24),
                _LogoutTile(onTap: shell.confirmLogout),
              ],
            );
          },
        ),
      ),
    );
  }

  List<Widget> _section(
    BuildContext context,
    NavGroup group,
    int columns,
    AppShellState shell,
  ) {
    final items = appDestinations
        .where((d) => d.group == group && !d.primary && !d.isAction)
        .toList();
    if (items.isEmpty) return const [];

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 10),
        child: Text(
          group.label,
          style: const TextStyle(
            color: AppColors.textDark,
            fontSize: 15,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      GridView.count(
        crossAxisCount: columns,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
        childAspectRatio: 0.95,
        children: [
          for (final d in items)
            _MoreTile(dest: d, onTap: () => shell.open(d.id)),
        ],
      ),
    ];
  }
}

class _MoreTile extends StatelessWidget {
  const _MoreTile({required this.dest, required this.onTap});

  final AppDestination dest;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = dest.color ?? AppColors.navyDark;

    return Material(
      color: AppColors.whiteCard,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderGray),
          ),
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(dest.selectedIcon ?? dest.icon,
                    color: color, size: 24),
              ),
              const SizedBox(height: 8),
              Text(
                dest.label,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: AppColors.textDark,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// الرجوع لصفحة الأقسام (العقارات، المصروفات، الصيانة، المهام)
class _SectionsTile extends StatelessWidget {
  const _SectionsTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.navyDark,
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        shape:
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        leading: const Icon(Icons.grid_view_rounded,
            color: AppColors.goldAccent),
        title: const Text('كل الأقسام',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
        subtitle: const Text('المصروفات • الصيانة • المهام والملاحظات',
            style: TextStyle(color: Colors.white60, fontSize: 12)),
        trailing:
            const Icon(Icons.chevron_left_rounded, color: Colors.white60),
        onTap: onTap,
      ),
    );
  }
}

class _LogoutTile extends StatelessWidget {
  const _LogoutTile({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.whiteCard,
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.borderGray),
        ),
        leading: Icon(Icons.logout_rounded, color: Colors.red.shade500),
        title: Text('تسجيل الخروج',
            style: TextStyle(
                color: Colors.red.shade600, fontWeight: FontWeight.w700)),
        onTap: onTap,
      ),
    );
  }
}
