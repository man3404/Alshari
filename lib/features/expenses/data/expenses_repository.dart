import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:liver/features/expenses/data/expense.dart';

/// الوصول لمجموعة expenses — كل مستخدم يرى مصروفاته فقط (userId)
/// الترتيب والتصفية تتم في التطبيق حتى لا نحتاج فهارس مركّبة
class ExpensesRepository {
  ExpensesRepository._();

  static CollectionReference<Map<String, dynamic>> get _col =>
      AppDb.instance.collection('expenses');

  static String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  static Stream<List<Expense>> watchAll() => _col
      .where('userId', isEqualTo: uid)
      .snapshots()
      .map((s) => s.docs.map(Expense.fromDoc).toList()
        ..sort((a, b) => b.date.compareTo(a.date)));

  /// إجمالي مصروفات الشهر الحالي (لبطاقة القسم في صفحة الأقسام)
  static Stream<double> watchCurrentMonthTotal() => watchAll().map((list) {
        final now = DateTime.now();
        return list
            .where((e) => e.date.year == now.year && e.date.month == now.month)
            .fold<double>(0, (sum, e) => sum + e.amount);
      });

  static Future<void> add(Expense e) => _col.add({
        ...e.toMap(),
        'userId': uid,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

  static Future<void> update(Expense e) => _col.doc(e.id).update({
        ...e.toMap(),
        'userId': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  static Future<void> delete(String id) => _col.doc(id).delete();
}
