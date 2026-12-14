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

  bool get isOverdue =>
      !isDone && dueDate != null && ContractDates.daysUntil(dueDate!) < 0;

  bool get isToday =>
      !isDone && dueDate != null && ContractDates.daysUntil(dueDate!) == 0;

  bool get isUpcoming =>
      !isDone && dueDate != null && ContractDates.daysUntil(dueDate!) > 0;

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
    );
  }

  Map<String, dynamic> toMap() => {
        'title': title,
        'details': details,
        'dueDate': dueDate == null ? null : Timestamp.fromDate(dueDate!),
        'priority': priority.name,
        'isDone': isDone,
        'propertyId': propertyId,
        'propertyName': propertyName,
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
