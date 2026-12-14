import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:liver/features/tasks/data/task_models.dart';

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

  static Future<void> addTask(TaskItem t) => _tasks.add({
        ...t.toMap(),
        'userId': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'doneAt': null,
      });

  static Future<void> updateTask(TaskItem t) =>
      _tasks.doc(t.id).update(t.toMap());

  static Future<void> setDone(String id, bool done) => _tasks.doc(id).update({
        'isDone': done,
        'doneAt': done ? FieldValue.serverTimestamp() : null,
      });

  static Future<void> deleteTask(String id) => _tasks.doc(id).delete();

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
