import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/data/app_db.dart';
import 'package:liver/features/expenses/data/expense.dart';
import 'package:liver/features/expenses/data/expenses_repository.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/features/tasks/data/tasks_repository.dart';

/// ═════════════════════════════════════════════════════════════
///  نطاق التقرير — الأقسام التي يمكن تصديرها
///  (العقارات والتنبيهات المهمة غير مشمولة)
/// ═════════════════════════════════════════════════════════════
enum ReportScope {
  all('الكل', 'المصروفات + الصيانة + المهام والملاحظات', '📊',
      Icons.dashboard_rounded, Color(0xFF0D233A)),
  expenses('قسم المصروفات', 'كل المصروفات مع توزيعها حسب التصنيف', '💰',
      Icons.account_balance_wallet_rounded, Color(0xFFCB9F2B)),
  maintenance('قسم الصيانة', 'طلبات الصيانة المرسلة وجهات الاتصال', '🔧',
      Icons.home_repair_service_rounded, Color(0xFFEA580C)),
  tasks('قسم المهام والملاحظات', 'المهام بحالاتها وجميع الملاحظات', '📝',
      Icons.task_alt_rounded, Color(0xFF0284C7));

  const ReportScope(
      this.label, this.description, this.emoji, this.icon, this.color);

  final String label;
  final String description;
  final String emoji;
  final IconData icon;
  final Color color;

  bool get hasExpenses => this == all || this == expenses;
  bool get hasMaintenance => this == all || this == maintenance;
  bool get hasTasks => this == all || this == tasks;

  /// اسم الأقسام كما يظهر في رأس التقرير
  String get sectionsText => this == all
      ? 'المصروفات، الصيانة، المهام والملاحظات'
      : label.replaceFirst('قسم ', '');
}

/// طلب صيانة مُرسل داخل محادثة مع صاحب مهنة
class MaintenanceRequestRecord {
  const MaintenanceRequestRecord({
    required this.request,
    required this.professionalName,
    required this.profession,
    required this.senderName,
    this.sentAt,
  });

  final MaintenanceRequest request;
  final String professionalName;
  final String profession;
  final String senderName;
  final DateTime? sentAt;

  String get professionLabel =>
      profession.isEmpty ? '' : Profession.of(profession).label;
}

/// ═════════════════════════════════════════════════════════════
///  بيانات التقرير — تُقرأ مرة واحدة من Firestore عند التصدير
/// ═════════════════════════════════════════════════════════════
class ReportData {
  const ReportData({
    required this.scope,
    required this.issuedAt,
    this.expenses = const [],
    this.requests = const [],
    this.contacts = const [],
    this.tasks = const [],
    this.notes = const [],
  });

  final ReportScope scope;
  final DateTime issuedAt;

  final List<Expense> expenses;
  final List<MaintenanceRequestRecord> requests;
  final List<MyContact> contacts;
  final List<TaskItem> tasks;
  final List<NoteItem> notes;

  bool get isEmpty =>
      expenses.isEmpty &&
      requests.isEmpty &&
      contacts.isEmpty &&
      tasks.isEmpty &&
      notes.isEmpty;

  // ─── إحصاءات جاهزة للتقارير ───
  double get expensesTotal => expenses.fold(0, (s, e) => s + e.amount);

  /// مجموع المصروفات لكل تصنيف (بترتيب قائمة التصنيفات)
  List<({ExpenseCategory category, int count, double total})>
      get expensesByCategory => [
            for (final c in ExpenseCategory.all)
              if (expenses.any((e) => e.categoryInfo.key == c.key))
                (
                  category: c,
                  count: expenses
                      .where((e) => e.categoryInfo.key == c.key)
                      .length,
                  total: expenses
                      .where((e) => e.categoryInfo.key == c.key)
                      .fold<double>(0, (s, e) => s + e.amount),
                ),
          ];

  List<TaskItem> get openTasks => tasks.where((t) => !t.isDone).toList();
  List<TaskItem> get doneTasks => tasks.where((t) => t.isDone).toList();
  int get overdueTasks => tasks.where((t) => t.isOverdue).length;

  static String taskStatus(TaskItem t) {
    if (t.isDone) return 'منجزة';
    final d = t.daysLeft;
    if (d == null) return 'مفتوحة';
    if (d < 0) return 'متأخرة ${-d} يوم';
    if (d == 0) return 'اليوم';
    return 'بعد $d يوم';
  }

  // ─── التحميل ───
  static const _timeout = Duration(seconds: 25);

  static Future<ReportData> load(ReportScope scope) async {
    final results = await Future.wait<Object>([
      scope.hasExpenses ? _expenses() : Future.value(const <Expense>[]),
      scope.hasMaintenance
          ? _requests()
          : Future.value(const <MaintenanceRequestRecord>[]),
      scope.hasMaintenance
          ? MyContactsRepository.watch().first.timeout(_timeout)
          : Future.value(const <MyContact>[]),
      scope.hasTasks ? _tasks() : Future.value(const <TaskItem>[]),
      scope.hasTasks
          ? TasksRepository.watchNotes()
              .first
              .timeout(_timeout)
              .then((l) => l.where((n) => !n.isEmpty).toList())
          : Future.value(const <NoteItem>[]),
    ]);

    return ReportData(
      scope: scope,
      issuedAt: DateTime.now(),
      expenses: results[0] as List<Expense>,
      requests: results[1] as List<MaintenanceRequestRecord>,
      contacts: results[2] as List<MyContact>,
      tasks: results[3] as List<TaskItem>,
      notes: results[4] as List<NoteItem>,
    );
  }

  /// الأحدث أولاً
  static Future<List<Expense>> _expenses() =>
      ExpensesRepository.watchAll().first.timeout(_timeout);

  /// المفتوحة (المتأخرة ثم الأقرب) ثم المنجزة (الأحدث إنجازاً)
  static Future<List<TaskItem>> _tasks() async {
    final all = await TasksRepository.watchTasks().first.timeout(_timeout);
    final open = all.where((t) => !t.isDone).toList()
      ..sort(TaskItem.compareOpen);
    final done = all.where((t) => t.isDone).toList()
      ..sort((a, b) => (b.doneAt ?? b.dueDate ?? DateTime(2000))
          .compareTo(a.doneAt ?? a.dueDate ?? DateTime(2000)));
    return [...open, ...done];
  }

  /// طلبات الصيانة من كل محادثاتي — الأحدث أولاً
  /// (محادثة لا يمكن قراءتها تُتجاوز ولا توقف التقرير)
  static Future<List<MaintenanceRequestRecord>> _requests() async {
    List<Conversation> convs;
    try {
      convs = await ChatRepository.watchMine().first.timeout(_timeout);
    } catch (e) {
      debugPrint('تقرير الصيانة — تعذر قراءة المحادثات: $e');
      return const [];
    }

    final perConv = await Future.wait(convs.map((c) async {
      try {
        final snap = await AppDb.instance
            .collection('conversations')
            .doc(c.id)
            .collection('messages')
            .where('type', isEqualTo: 'request')
            .get()
            .timeout(_timeout);
        return snap.docs
            .map(ChatMessage.fromDoc)
            .where((m) => m.isRequest)
            .map((m) => MaintenanceRequestRecord(
                  request: m.request!,
                  professionalName: c.professionalName,
                  profession: c.profession,
                  senderName: m.senderName,
                  sentAt: m.createdAt,
                ))
            .toList();
      } catch (e) {
        debugPrint('تقرير الصيانة — تعذر قراءة المحادثة ${c.id}: $e');
        return <MaintenanceRequestRecord>[];
      }
    }));

    return perConv.expand((l) => l).toList()
      ..sort((a, b) => (b.sentAt ?? DateTime(2000))
          .compareTo(a.sentAt ?? DateTime(2000)));
  }
}
