import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// مرجع مختصر لعقار (للربط من المصروفات والمهام وطلبات الصيانة)
class PropertyRef {
  const PropertyRef({
    required this.id,
    required this.name,
    this.district = '',
  });

  final String id;
  final String name;
  final String district;

  /// الاسم المعروض: "تفاصيل العقار" ثم الحي إن وجد
  String get label => district.isEmpty ? name : '$name • $district';
}

/// قائمة عقارات المستخدم الحالي (حقل city هو "تفاصيل العقار" في نموذج الإضافة)
class PropertyLookup {
  PropertyLookup._();

  static Query<Map<String, dynamic>> _query() => AppDb.instance
      .collection('properties')
      .where('userId', isEqualTo: FirebaseAuth.instance.currentUser?.uid ?? '');

  static PropertyRef _fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> d) {
    final data = d.data();
    final name = (data['city'] ?? '').toString().trim();
    return PropertyRef(
      id: d.id,
      name: name.isEmpty ? 'عقار بدون اسم' : name,
      district: (data['district'] ?? '').toString().trim(),
    );
  }

  static List<PropertyRef> _map(QuerySnapshot<Map<String, dynamic>> s) =>
      s.docs.map(_fromDoc).toList()..sort((a, b) => a.name.compareTo(b.name));

  static Stream<List<PropertyRef>> watch() => _query().snapshots().map(_map);

  static Future<List<PropertyRef>> fetch() async => _map(await _query().get());
}
