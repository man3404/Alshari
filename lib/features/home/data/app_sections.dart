import 'package:flutter/material.dart';

import 'package:liver/features/expenses/pages/expenses_page.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/pages/maintenance_page.dart';
import 'package:liver/features/memos/data/memos_repository.dart';
import 'package:liver/features/memos/pages/memos_page.dart';
import 'package:liver/features/reports/pages/reports_page.dart';
import 'package:liver/features/tasks/pages/tasks_notes_page.dart';
import 'package:liver/navigation/app_shell.dart';

/// تعريف قسم يظهر في لوحة تحكم المالك بعد تسجيل الدخول
class AppSection {
  const AppSection({
    required this.id,
    required this.title,
    required this.cardTitle,
    required this.emoji,
    required this.icon,
    required this.builder,
    this.badge,
  });

  final String id;

  /// الاسم المختصر للقسم
  final String title;

  /// العنوان الظاهر على بطاقة القسم في لوحة التحكم
  final String cardTitle;

  /// أيقونة البطاقة (إيموجي)
  final String emoji;

  /// أيقونة بديلة للقوائم والأزرار
  final IconData icon;

  /// الصفحة التي تُفتح عند اختيار القسم
  final WidgetBuilder builder;

  /// عدّاد حيّ يظهر كشارة على البطاقة (اختياري)
  final Stream<int> Function()? badge;
}

// ═════════════════════════════════════════════════════════════
//  ✅ سجل الأقسام — لإضافة قسم جديد أضف عنصراً واحداً هنا فقط
//  الترتيب هنا = ترتيب الظهور في لوحة التحكم (يمين ← يسار)
// ═════════════════════════════════════════════════════════════
final List<AppSection> appSections = [
  AppSection(
    id: 'properties',
    title: 'العقارات',
    cardTitle: 'قسم العقارات',
    emoji: '🏢',
    icon: Icons.apartment_rounded,
    // نظام العقارات الكامل بتبويباته (عقاراتي، المستأجرين، الدفعات، المزيد)
    builder: (_) => const AppShell(),
  ),
  AppSection(
    id: 'expenses',
    title: 'المصروفات',
    cardTitle: 'قسم المصروفات',
    emoji: '💰',
    icon: Icons.account_balance_wallet_rounded,
    builder: (_) => const ExpensesPage(),
  ),
  AppSection(
    id: 'maintenance',
    title: 'الصيانة',
    cardTitle: 'قسم الصيانة',
    emoji: '🔧',
    icon: Icons.home_repair_service_rounded,
    builder: (_) => const MaintenancePage(),
    badge: ChatRepository.watchUnreadTotal,
  ),
  AppSection(
    id: 'tasks',
    title: 'المهام والملاحظات',
    cardTitle: 'المهام والملاحظات',
    emoji: '📝',
    icon: Icons.task_alt_rounded,
    builder: (_) => const TasksNotesPage(),
  ),
  AppSection(
    id: 'memos',
    title: 'تنبيهات  مهمة',
    cardTitle: 'تنبيهات  مهمة',
    emoji: '📌',
    icon: Icons.push_pin_rounded,
    builder: (_) => const MemosPage(),
    // الشارة = عدد المذكرات العاجلة
    badge: MemosRepository.watchUrgentCount,
  ),
  AppSection(
    id: 'reports',
    title: 'إصدار التقارير',
    cardTitle: 'إصدار التقارير',
    emoji: '📑',
    icon: Icons.summarize_rounded,
    // تصدير PDF / Excel للمصروفات والصيانة والمهام والملاحظات
    builder: (_) => const ReportsPage(),
  ),
];
