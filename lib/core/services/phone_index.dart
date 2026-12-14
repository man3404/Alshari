import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import 'package:liver/core/utils/phone_utils.dart';

/// ═════════════════════════════════════════════════════════════
///  فهرس أرقام الجوال للمالكين — phone_index/{05xxxxxxxx} = {email, uid}
///  يسمح بتسجيل دخول المالك برقم الجوال بدل البريد (Firebase يتطلب البريد)
///  القراءة بالمعرّف فقط (get) — لا يمكن سرد القائمة
/// ═════════════════════════════════════════════════════════════
class PhoneIndex {
  PhoneIndex._();

  static CollectionReference<Map<String, dynamic>> get _col =>
      AppDb.instance.collection('phone_index');

  /// البريد المرتبط بالرقم (null إن لم يوجد)
  static Future<String?> emailFor(String phone) async {
    final doc = await _col.doc(PhoneUtils.normalize(phone)).get();
    final email = (doc.data()?['email'] ?? '').toString().trim();
    return email.isEmpty ? null : email;
  }

  /// هل الرقم مستخدم لحساب آخر؟ (عند تعذر الفحص نعتبره متاحاً)
  static Future<bool> isTaken(String phone) async {
    try {
      return await emailFor(phone) != null;
    } catch (e) {
      debugPrint('PhoneIndex.isTaken: $e');
      return false;
    }
  }

  static Future<void> save({
    required String phone,
    required String email,
    required String uid,
  }) async {
    try {
      await _col.doc(PhoneUtils.normalize(phone)).set({
        'email': email.trim(),
        'uid': uid,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      debugPrint('PhoneIndex.save: $e');
    }
  }

  /// للحسابات القديمة: إن كان في users/{uid} رقم جوال ولم يُفهرس بعد → نفهرسه
  static Future<void> syncCurrentUser() async {
    final user = FirebaseAuth.instance.currentUser;
    final email = user?.email ?? '';
    if (user == null || email.isEmpty) return;
    try {
      final doc = await AppDb.instance
          .collection('users')
          .doc(user.uid)
          .get();
      final phone = PhoneUtils.normalize((doc.data()?['phone'] ?? '').toString());
      if (!PhoneUtils.isValidMobile(phone)) return;
      final indexed = await _col.doc(phone).get();
      if (indexed.data()?['uid'] == user.uid &&
          indexed.data()?['email'] == email) {
        return;
      }
      if (indexed.exists && indexed.data()?['uid'] != user.uid) return;
      await save(phone: phone, email: email, uid: user.uid);
    } catch (e) {
      debugPrint('PhoneIndex.sync: $e');
    }
  }
}
