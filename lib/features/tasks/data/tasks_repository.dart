import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/features/tasks/services/task_alarm_service.dart';

/// المهام (tasks) والملاحظات (notes) — كل مستخدم يرى بياناته فقط
class TasksRepository {
  TasksRepository._();

  static FirebaseFirestore get _db => AppDb.instance;
  static String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  static CollectionReference<Map<String, dynamic>> get _tasks =>
      _db.collection('tasks');
  static CollectionReference<Map<String, dynamic>> get _notes =>
      _db.collection('notes');

  // ─────────────── المهام ───────────────
  static Stream<List<TaskItem>> watchTasks() => _tasks
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map(TaskItem.fromDoc).toList());

  /// عدد المهام المفتوحة والمتأخرة (لبطاقة القسم)
  static Stream<({int open, int overdue})> watchOpenCounts() =>
      watchTasks().map((list) {
        final open = list.where((t) => !t.isDone).toList();
        return (open: open.length, overdue: open.where((t) => t.isOverdue).length);
      });

  static Future<void> addTask(TaskItem t) {
    // نولّد المعرّف أولاً حتى نجدول المنبّه فوراً (حتى بدون إنترنت)
    final ref = _tasks.doc();
    TaskAlarmService.schedule(t.withId(ref.id));
    return ref.set({
      ...t.toMap(),
      'userId': uid,
      'createdAt': FieldValue.serverTimestamp(),
      'doneAt': null,
    });
  }

  static Future<void> updateTask(TaskItem t) {
    TaskAlarmService.schedule(t, resetSnooze: true);
    return _tasks.doc(t.id).update(t.toMap());
  }

  /// [task] يُمرَّر عند إعادة فتح مهمة حتى يُعاد جدولة منبّهها
  static Future<void> setDone(String id, bool done, {TaskItem? task}) {
    if (done) {
      TaskAlarmService.cancel(id);
    } else if (task != null) {
      TaskAlarmService.schedule(task.withId(id, isDone: false), resetSnooze: true);
    }
    return _tasks.doc(id).update({
      'isDone': done,
      'doneAt': done ? FieldValue.serverTimestamp() : null,
    });
  }

  /// إنجاز مهمة: المكررة تنتقل للموعد القادم، وغيرها تذهب إلى «المنجزة»
  /// يرجع المهمة بعد الإنجاز (لعرض الموعد القادم)
  static TaskItem complete(TaskItem t) {
    if (!t.isRecurring) {
      setDone(t.id, true).catchError((e) => debugPrint('خطأ الإنجاز: $e'));
      return t.copyWith(isDone: true);
    }
    final next = t.nextOccurrence();
    TaskAlarmService.schedule(next, resetSnooze: true);
    final batch = AppDb.instance.batch()
      // سجل في «المنجزة» لهذه المرة
      ..set(_tasks.doc(), t.doneRecordMap(uid))
      // المهمة نفسها → الموعد القادم
      ..update(_tasks.doc(t.id), t.nextOccurrenceUpdate());
    batch
        .commit()
        .catchError((e) => debugPrint('خطأ نقل المهمة المكررة: $e'));
    return next;
  }

  /// إنجاز بالمعرّف (من نافذة المنبّه)
  static Future<TaskItem?> completeById(String id) async {
    try {
      final doc = await _tasks.doc(id).get();
      if (!doc.exists) return null;
      return complete(TaskItem.fromDoc(doc));
    } catch (e) {
      debugPrint('خطأ قراءة المهمة: $e');
      return null;
    }
  }

  static Future<void> deleteTask(String id) {
    TaskAlarmService.cancel(id);
    return _tasks.doc(id).delete();
  }

  /// إعادة جدولة كل المنبّهات من Firestore (عند فتح التطبيق)
  static Future<void> syncAlarms() async {
    if (uid.isEmpty) return;
    try {
      final s = await _tasks.where('userId', isEqualTo: uid).get();
      await TaskAlarmService.syncAll(s.docs.map(TaskItem.fromDoc).toList());
    } catch (e) {
      debugPrint('خطأ مزامنة المنبّهات: $e');
    }
  }

  // ─────────────── الملاحظات ───────────────
  static Stream<List<NoteItem>> watchNotes() => _notes
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map(NoteItem.fromDoc).toList()
        ..sort((a, b) {
          if (a.isPinned != b.isPinned) return a.isPinned ? -1 : 1;
          return (b.updatedAt ?? DateTime.now())
              .compareTo(a.updatedAt ?? DateTime.now());
        }));

  /// يحفظ الملاحظة ويرجع معرّفها (جديدة أو موجودة)
  static Future<String> saveNote(NoteItem n) async {
    final data = {
      ...n.toMap(),
      'userId': uid,
      'updatedAt': FieldValue.serverTimestamp(),
    };
    if (n.id.isEmpty) {
      final ref = await _notes.add({
        ...data,
        'createdAt': FieldValue.serverTimestamp(),
      });
      return ref.id;
    }
    await _notes.doc(n.id).update(data);
    return n.id;
  }

  static Future<void> setPinned(String id, bool pinned) =>
      _notes.doc(id).update({'isPinned': pinned});

  static Future<void> deleteNote(String id) => _notes.doc(id).delete();
}
