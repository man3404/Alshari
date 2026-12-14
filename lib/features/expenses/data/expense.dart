import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// تصنيف مصروف
class ExpenseCategory {
  const ExpenseCategory(this.key, this.label, this.icon, this.color);

  final String key;
  final String label;
  final IconData icon;
  final Color color;

  static const List<ExpenseCategory> all = [
    ExpenseCategory(
        'maintenance', 'صيانة', Icons.build_rounded, Color(0xFFEA580C)),
    ExpenseCategory(
        'electricity', 'كهرباء', Icons.bolt_rounded, Color(0xFFF59E0B)),
    ExpenseCategory(
        'water', 'مياه', Icons.water_drop_rounded, Color(0xFF0284C7)),
    ExpenseCategory('cleaning', 'نظافة', Icons.cleaning_services_rounded,
        Color(0xFF0D9488)),
    ExpenseCategory('fees', 'رسوم حكومية', Icons.account_balance_rounded,
        Color(0xFF7C3AED)),
    ExpenseCategory(
        'insurance', 'تأمين', Icons.shield_rounded, Color(0xFF2563EB)),
    ExpenseCategory('commission', 'عمولات وسعي', Icons.handshake_rounded,
        Color(0xFFCB9F2B)),
    ExpenseCategory(
        'salaries', 'رواتب وأجور', Icons.badge_rounded, Color(0xFF16A34A)),
    ExpenseCategory('purchases', 'مشتريات', Icons.shopping_cart_rounded,
        Color(0xFFDB2777)),
    ExpenseCategory(
        'other', 'أخرى', Icons.more_horiz_rounded, Color(0xFF64748B)),
  ];

  static ExpenseCategory of(String key) =>
      all.firstWhere((c) => c.key == key, orElse: () => all.last);
}

/// طرق الدفع
const Map<String, String> expensePaymentMethods = {
  'cash': 'نقداً',
  'transfer': 'تحويل بنكي',
  'card': 'بطاقة / مدى',
};

/// مصروف — مجموعة Firestore: expenses
class Expense {
  const Expense({
    this.id = '',
    required this.userId,
    required this.category,
    required this.amount,
    required this.date,
    this.title = '',
    this.propertyId,
    this.propertyName,
    this.paymentMethod = 'cash',
    this.vendor = '',
    this.note = '',
  });

  final String id;
  final String userId;
  final String category;
  final double amount;
  final DateTime date;
  final String title;
  final String? propertyId;
  final String? propertyName;
  final String paymentMethod;
  final String vendor;
  final String note;

  ExpenseCategory get categoryInfo => ExpenseCategory.of(category);

  /// العنوان المعروض: الوصف أو اسم التصنيف
  String get displayTitle => title.isNotEmpty ? title : categoryInfo.label;

  factory Expense.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawDate = d['date'];
    return Expense(
      id: doc.id,
      userId: (d['userId'] ?? '').toString(),
      category: (d['category'] ?? 'other').toString(),
      amount: (d['amount'] is num)
          ? (d['amount'] as num).toDouble()
          : double.tryParse('${d['amount']}') ?? 0,
      date: rawDate is Timestamp ? rawDate.toDate() : DateTime.now(),
      title: (d['title'] ?? '').toString(),
      propertyId: d['propertyId'] as String?,
      propertyName: d['propertyName'] as String?,
      paymentMethod: (d['paymentMethod'] ?? 'cash').toString(),
      vendor: (d['vendor'] ?? '').toString(),
      note: (d['note'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => {
        'userId': userId,
        'category': category,
        'amount': amount,
        'date': Timestamp.fromDate(date),
        'title': title,
        'propertyId': propertyId,
        'propertyName': propertyName,
        'paymentMethod': paymentMethod,
        'vendor': vendor,
        'note': note,
      };
}
