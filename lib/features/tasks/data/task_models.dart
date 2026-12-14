import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/utils/contract_dates.dart';

/// أولوية المهمة
enum TaskPriority {
  low('منخفضة', Color(0xFF64748B)),
  normal('عادية', Color(0xFF0284C7)),
  high('عالية', Color(0xFFDC2626));

  const TaskPriority(this.label, this.color);
  final String label;
  final Color color;

  static TaskPriority of(String? name) => TaskPriority.values.firstWhere(
      (p) => p.name == name,
      orElse: () => TaskPriority.normal);
}

/// تكرار المهمة — عند إنجاز مهمة مكررة تنتقل تلقائياً للموعد القادم
enum TaskRepeat {
  none('بدون تكرار', 'مرة واحدة'),
  daily('يومية', 'يومياً'),
  weekly('أسبوعية', 'أسبوعياً'),
  monthly('شهرية', 'شهرياً'),
  yearly('سنوية', 'سنوياً');

  const TaskRepeat(this.label, this.adverb);

  /// للأزرار والشارات: يومية / شهرية ...
  final String label;

  /// للجُمل: يرن يومياً / شهرياً ...
  final String adverb;

  bool get isRecurring => this != TaskRepeat.none;

  static TaskRepeat of(String? name) => TaskRepeat.values
      .firstWhere((r) => r.name == name, orElse: () => TaskRepeat.none);

  /// الموعد التالي بعد [d] — [anchorDay] يحفظ يوم الشهر الأصلي
  /// (مهمة يوم 31 → 28 فبراير → 31 مارس)
  DateTime advance(DateTime d, {int? anchorDay}) {
    switch (this) {
      case TaskRepeat.none:
        return d;
      case TaskRepeat.daily:
        return DateTime(d.year, d.month, d.day + 1, d.hour, d.minute);
      case TaskRepeat.weekly:
        return DateTime(d.year, d.month, d.day + 7, d.hour, d.minute);
      case TaskRepeat.monthly:
        return _addMonths(d, 1, anchorDay ?? d.day);
      case TaskRepeat.yearly:
        return _addMonths(d, 12, anchorDay ?? d.day);
    }
  }

  static DateTime _addMonths(DateTime d, int months, int day) {
    final first = DateTime(d.year, d.month + months, 1);
    final lastDay = DateTime(first.year, first.month + 1, 0).day;
    return DateTime(first.year, first.month, day > lastDay ? lastDay : day,
        d.hour, d.minute);
  }
}

/// مهمة — مجموعة Firestore: tasks
class TaskItem {
  const TaskItem({
    this.id = '',
    required this.title,
    this.details = '',
    this.dueDate,
    this.priority = TaskPriority.normal,
    this.isDone = false,
    this.propertyId,
    this.propertyName,
    this.createdAt,
    this.doneAt,
    this.alarmAt,
    this.repeat = TaskRepeat.none,
    this.repeatDay,
    this.completedCount = 0,
    this.lastDoneAt,
    this.parentId,
    this.remindBefore = 0,
  });

  final String id;
  final String title;
  final String details;
  final DateTime? dueDate;
  final TaskPriority priority;
  final bool isDone;
  final String? propertyId;
  final String? propertyName;
  final DateTime? createdAt;
  final DateTime? doneAt;

  /// وقت المنبّه (تاريخ + ساعة) — null = بدون تنبيه
  final DateTime? alarmAt;

  /// تكرار المهمة (والمنبّه يتبعها)
  final TaskRepeat repeat;

  /// يوم الشهر الأصلي للمهام الشهرية/السنوية
  final int? repeatDay;

  /// عدد مرات إنجاز المهمة المكررة
  final int completedCount;
  final DateTime? lastDoneAt;

  /// سجل إنجاز لمهمة مكررة → معرّف المهمة الأصلية
  final String? parentId;
  bool get isOccurrence => (parentId ?? '').isNotEmpty;

  /// تذكير مسبق قبل المنبّه بالدقائق — 0 = بدون
  final int remindBefore;

  bool get hasAlarm => alarmAt != null;
  bool get isRecurring => repeat.isRecurring && dueDate != null;

  /// عدد الأيام المتبقية (سالب = متأخرة) — null بدون موعد
  int? get daysLeft => dueDate == null ? null : ContractDates.daysUntil(dueDate!);

  bool get isOverdue => !isDone && (daysLeft ?? 0) < 0;
  bool get isToday => !isDone && daysLeft == 0;
  bool get isUpcoming => !isDone && (daysLeft ?? 0) > 0;

  static DateTime? _date(dynamic v) => v is Timestamp ? v.toDate() : null;

  factory TaskItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    return TaskItem(
      id: doc.id,
      title: (d['title'] ?? '').toString(),
      details: (d['details'] ?? '').toString(),
      dueDate: _date(d['dueDate']),
      priority: TaskPriority.of(d['priority'] as String?),
      isDone: d['isDone'] == true,
      propertyId: d['propertyId'] as String?,
      propertyName: d['propertyName'] as String?,
      createdAt: _date(d['createdAt']),
      doneAt: _date(d['doneAt']),
      alarmAt: _date(d['alarmAt']),
      // 'alarmRepeat' = الحقل القديم (توافق مع المهام السابقة)
      repeat: TaskRepeat.of((d['repeat'] ?? d['alarmRepeat']) as String?),
      repeatDay: (d['repeatDay'] as num?)?.toInt(),
      completedCount: (d['completedCount'] as num?)?.toInt() ?? 0,
      lastDoneAt: _date(d['lastDoneAt']),
      parentId: d['parentId'] as String?,
      remindBefore: (d['remindBefore'] as num?)?.toInt() ?? 0,
    );
  }

  TaskItem copyWith({
    String? id,
    bool? isDone,
    DateTime? dueDate,
    DateTime? alarmAt,
    int? completedCount,
    DateTime? lastDoneAt,
  }) =>
      TaskItem(
        id: id ?? this.id,
        title: title,
        details: details,
        dueDate: dueDate ?? this.dueDate,
        priority: priority,
        isDone: isDone ?? this.isDone,
        propertyId: propertyId,
        propertyName: propertyName,
        createdAt: createdAt,
        doneAt: doneAt,
        alarmAt: alarmAt ?? this.alarmAt,
        repeat: repeat,
        repeatDay: repeatDay,
        completedCount: completedCount ?? this.completedCount,
        lastDoneAt: lastDoneAt ?? this.lastDoneAt,
        parentId: parentId,
        remindBefore: remindBefore,
      );

  /// نسخة بمعرّف (وحالة إنجاز) جديدة — لجدولة المنبّه
  TaskItem withId(String newId, {bool? isDone}) =>
      copyWith(id: newId, isDone: isDone);

  /// المهمة بعد إنجاز مرة واحدة من المهمة المكررة:
  /// تنتقل لأول موعد بعد اليوم، والمنبّه يتبعها بنفس الساعة
  TaskItem nextOccurrence() {
    final today = ContractDates.today;
    final due = dueDate ?? today;
    var next = repeat.advance(due, anchorDay: repeatDay);
    while (!next.isAfter(today)) {
      next = repeat.advance(next, anchorDay: repeatDay);
    }
    final a = alarmAt;
    return copyWith(
      isDone: false,
      dueDate: next,
      alarmAt: a == null
          ? null
          : DateTime(next.year, next.month, next.day, a.hour, a.minute),
      completedCount: completedCount + 1,
      lastDoneAt: DateTime.now(),
    );
  }

  /// حقول Firestore لنقل المهمة المكررة لموعدها القادم
  Map<String, dynamic> nextOccurrenceUpdate() {
    final n = nextOccurrence();
    return {
      'isDone': false,
      'doneAt': null,
      'dueDate': Timestamp.fromDate(n.dueDate!),
      'alarmAt': n.alarmAt == null ? null : Timestamp.fromDate(n.alarmAt!),
      'completedCount': FieldValue.increment(1),
      'lastDoneAt': FieldValue.serverTimestamp(),
    };
  }

  /// سجل «منجزة» لمرة واحدة من المهمة المكررة (بتاريخ هذه المرة)
  Map<String, dynamic> doneRecordMap(String userId) => {
        'title': title,
        'details': details,
        'dueDate': dueDate == null ? null : Timestamp.fromDate(dueDate!),
        'priority': priority.name,
        'isDone': true,
        'doneAt': FieldValue.serverTimestamp(),
        'createdAt': FieldValue.serverTimestamp(),
        'propertyId': propertyId,
        'propertyName': propertyName,
        'alarmAt': null,
        'repeat': TaskRepeat.none.name,
        'occurrenceRepeat': repeat.name,
        'parentId': id,
        'userId': userId,
      };

  Map<String, dynamic> toMap() => {
        'title': title,
        'details': details,
        'dueDate': dueDate == null ? null : Timestamp.fromDate(dueDate!),
        'priority': priority.name,
        'isDone': isDone,
        'propertyId': propertyId,
        'propertyName': propertyName,
        'alarmAt': alarmAt == null ? null : Timestamp.fromDate(alarmAt!),
        'repeat': repeat.name,
        'repeatDay': repeatDay,
        'remindBefore': remindBefore,
      };

  /// ترتيب العرض: المتأخرة ثم الأقرب موعداً ثم الأعلى أولوية
  static int compareOpen(TaskItem a, TaskItem b) {
    if (a.dueDate != null && b.dueDate != null) {
      final c = a.dueDate!.compareTo(b.dueDate!);
      if (c != 0) return c;
    } else if (a.dueDate != null) {
      return -1;
    } else if (b.dueDate != null) {
      return 1;
    }
    final p = b.priority.index.compareTo(a.priority.index);
    if (p != 0) return p;
    return (b.createdAt ?? DateTime(2000)).compareTo(a.createdAt ?? DateTime(2000));
  }
}

/// ألوان الملاحظات
const List<Color> noteColors = [
  Color(0xFFFFFFFF),
  Color(0xFFFFF4C2),
  Color(0xFFDCFCE7),
  Color(0xFFDBEAFE),
  Color(0xFFFCE7F3),
  Color(0xFFEDE9FE),
  Color(0xFFFFEDD5),
];

/// ملاحظة — مجموعة Firestore: notes
class NoteItem {
  const NoteItem({
    this.id = '',
    this.title = '',
    this.body = '',
    this.colorIndex = 0,
    this.isPinned = false,
    this.updatedAt,
  });

  final String id;
  final String title;
  final String body;
  final int colorIndex;
  final bool isPinned;
  final DateTime? updatedAt;

  Color get color => noteColors[colorIndex.clamp(0, noteColors.length - 1)];

  bool get isEmpty => title.trim().isEmpty && body.trim().isEmpty;

  factory NoteItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final u = d['updatedAt'];
    return NoteItem(
      id: doc.id,
      title: (d['title'] ?? '').toString(),
      body: (d['body'] ?? '').toString(),
      colorIndex: (d['colorIndex'] is int) ? d['colorIndex'] as int : 0,
      isPinned: d['isPinned'] == true,
      updatedAt: u is Timestamp ? u.toDate() : null,
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'body': body,
        'colorIndex': colorIndex,
        'isPinned': isPinned,
      };

  NoteItem copyWith({
    String? title,
    String? body,
    int? colorIndex,
    bool? isPinned,
  }) =>
      NoteItem(
        id: id,
        title: title ?? this.title,
        body: body ?? this.body,
        colorIndex: colorIndex ?? this.colorIndex,
        isPinned: isPinned ?? this.isPinned,
        updatedAt: updatedAt,
      );
}
