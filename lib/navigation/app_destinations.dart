import 'package:flutter/material.dart';

import 'package:liver/features/properties/pages/properties_page.dart';
import 'package:liver/features/tenants/pages/tenants_list_page.dart';
import 'package:liver/features/properties/pages/add_property_page.dart';
import 'package:liver/features/payments/pages/due_payments_page.dart';
import 'package:liver/features/properties/pages/owners_page.dart';
import 'package:liver/features/dashboard/pages/dashboard_page.dart';
import 'package:liver/features/contracts/pages/contracts_excel_export_page.dart';
import 'package:liver/features/tenants/pages/tenants_archive_page.dart';
import 'package:liver/features/settings/pages/device_requests_page.dart';
import 'package:liver/features/settings/pages/app_support_page.dart';
import 'package:liver/features/settings/pages/delete_account_page.dart';

/// سجل صفحات **قسم العقارات** (AppShell).
/// الأقسام الأخرى (المصروفات، الصيانة، المهام) مسجّلة في
/// features/home/data/app_sections.dart وتُفتح من صفحة الأقسام.
///
/// مجموعات الصفحات — تظهر كأقسام في الشريط الجانبي وصفحة "المزيد"
enum NavGroup {
  main('عقاراتي'),
  management('الإدارة'),
  reports('التقارير'),
  system('النظام');

  const NavGroup(this.label);
  final String label;
}

/// تعريف صفحة واحدة في التطبيق
class AppDestination {
  const AppDestination({
    required this.id,
    required this.label,
    required this.icon,
    required this.builder,
    this.selectedIcon,
    this.group = NavGroup.main,
    this.primary = false,
    this.isAction = false,
    this.color,
  });

  /// معرّف فريد
  final String id;
  final String label;
  final IconData icon;
  final IconData? selectedIcon;
  final WidgetBuilder builder;
  final NavGroup group;

  /// primary = يظهر في الشريط السفلي (الجوال) و NavigationRail (التابلت)
  final bool primary;

  /// isAction = إجراء يفتح صفحة فوق كل شيء (مثل إضافة عقار) وليس تبويباً
  final bool isAction;

  /// لون مميز للأيقونة (اختياري)
  final Color? color;
}

// ═════════════════════════════════════════════════════════════
//  ✅ سجل الصفحات — لإضافة صفحة جديدة أضف عنصراً واحداً هنا فقط
//  الترتيب هنا = ترتيب الظهور
//  الشريط السفلي يعرض أول 4 عناصر primary + زر "المزيد"
//  وكل ما ليس primary يظهر تلقائياً في "المزيد" وفي الشريط الجانبي
// ═════════════════════════════════════════════════════════════
final List<AppDestination> appDestinations = [
  AppDestination(
    id: 'home',
    label: 'عقاراتي',
    icon: Icons.home_outlined,
    selectedIcon: Icons.home_rounded,
    builder: (_) => const PropertiesPage(),
    primary: true,
  ),
  AppDestination(
    id: 'tenants',
    label: 'المستأجرين',
    icon: Icons.people_alt_outlined,
    selectedIcon: Icons.people_alt_rounded,
    builder: (_) => const TenantsListPage(),
    primary: true,
  ),
  AppDestination(
    id: 'add_property',
    label: 'إضافة عقار',
    icon: Icons.add_rounded,
    builder: (_) => const AddPropertyPage(),
    primary: true,
    isAction: true,
  ),

  AppDestination(
    id: 'payments',
    label: 'الدفعات',
    icon: Icons.payments_outlined,
    selectedIcon: Icons.payments_rounded,
    builder: (_) => const DuePaymentsPage(),
    primary: true,
  ),

  // ─── الإدارة ───
  AppDestination(
    id: 'owners',
    label: 'الملاك',
    icon: Icons.add_business_outlined,
    selectedIcon: Icons.add_business_rounded,
    builder: (_) => const OwnersPage(),
    group: NavGroup.management,
    color: Color(0xFFCB9F2B),
  ),
  AppDestination(
    id: 'tenants_archive',
    label: 'أرشيف المستأجرين',
    icon: Icons.archive_outlined,
    selectedIcon: Icons.archive_rounded,
    builder: (_) => const TenantsArchivePage(),
    group: NavGroup.management,
    color: Color(0xFF0284C7),
  ),

  // ─── التقارير ───
  AppDestination(
    id: 'dashboard',
    label: 'لوحة التحكم',
    icon: Icons.dashboard_outlined,
    selectedIcon: Icons.dashboard_rounded,
    builder: (_) => const DashboardPage(),
    group: NavGroup.reports,
    color: Color(0xFF7C3AED),
  ),
  AppDestination(
    id: 'excel_export',
    label: 'تصدير Excel',
    icon: Icons.table_view_outlined,
    selectedIcon: Icons.table_view_rounded,
    builder: (_) => const ContractsExcelExportPage(),
    group: NavGroup.reports,
    color: Color(0xFF16A34A),
  ),

  // ─── النظام ───
  AppDestination(
    id: 'device_requests',
    label: 'طلبات الأجهزة',
    icon: Icons.devices_outlined,
    selectedIcon: Icons.devices_rounded,
    builder: (_) => const DeviceRequestsPage(),
    group: NavGroup.system,
    color: Color(0xFFEA580C),
  ),
  AppDestination(
    id: 'support',
    label: 'الدعم الفني',
    icon: Icons.support_agent_outlined,
    selectedIcon: Icons.support_agent_rounded,
    builder: (_) => const AppSupportPage(),
    group: NavGroup.system,
    color: Color(0xFF0D9488),
  ),
  // مطلوبة لنشر التطبيق على Google Play و App Store
  AppDestination(
    id: 'delete_account',
    label: 'حذف الحساب',
    icon: Icons.person_remove_outlined,
    selectedIcon: Icons.person_remove_rounded,
    builder: (_) => const DeleteAccountPage(),
    group: NavGroup.system,
    color: Color(0xFFDC2626),
  ),
];
