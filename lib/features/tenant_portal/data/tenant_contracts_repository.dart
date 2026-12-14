import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';

import 'package:liver/core/utils/contract_dates.dart';
import 'package:liver/core/utils/phone_utils.dart';

/// ═════════════════════════════════════════════════════════════
///  عقود المستأجر — تُجلب برقم جواله الموثّق (OTP) فقط
///  الرقم قد يكون محفوظاً بصيغ مختلفة (05.. / +966.. / int) → نبحث بكل الصيغ
/// ═════════════════════════════════════════════════════════════
class TenantContractsRepository {
  TenantContractsRepository._();

  static CollectionReference<Map<String, dynamic>> get _col =>
      AppDb.instance.collection('contracts');

  /// عقود هذا الجوال بصيغة tenantData (النشط أولاً)
  /// استعلام مستقل لكل صيغة (isEqualTo) حتى يتوافق مع قواعد الحماية،
  /// وفشل صيغة واحدة لا يُسقط البقية
  static Future<List<Map<String, dynamic>>> findByPhone(String phone) async {
    final errors = <Object>[];
    Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> query(Object v) =>
        _col
            .where('phone', isEqualTo: v)
            .limit(20)
            .get()
            .then((r) => r.docs)
            .catchError((Object e) {
          errors.add(e);
          return <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        });

    final variants = PhoneUtils.lookupVariants(phone);
    final results = await Future.wait([for (final v in variants) query(v)]);

    // كل الاستعلامات فشلت (صلاحيات أو اتصال) → نُظهر الخطأ بدل "لا توجد عقود"
    if (errors.length == variants.length && errors.isNotEmpty) {
      throw errors.first;
    }

    final seen = <String>{};
    final contracts = <Map<String, dynamic>>[
      for (final docs in results)
        for (final d in docs)
          if (seen.add(d.id)) {...toTenantData(d.data()), 'id': d.id},
    ];

    int rank(Map<String, dynamic> c) => c['contractStatus'] == 'نشط' ? 0 : 1;
    contracts.sort((a, b) => rank(a).compareTo(rank(b)));
    return contracts;
  }

  /// تحويل مستند العقد إلى البيانات التي تعرضها صفحات المستأجر
  static Map<String, dynamic> toTenantData(Map<String, dynamic> data) {
    // تاريخ الانتهاء محفوظ في العقد؛ نحسبه فقط للعقود القديمة
    var endDate = data['endDate']?.toString() ?? '';
    if (endDate.trim().isEmpty) endDate = _computeEndDate(data);

    final end = ContractDates.parse(endDate);
    final String status;
    if (end != null) {
      status = end.isBefore(ContractDates.today) ? 'منتهي' : 'نشط';
    } else {
      status = data['status'] == 'active' ? 'نشط' : '';
    }

    return {
      'name': data['tenantName'] ?? '',
      'phone': data['phone'] ?? '',
      'ownerName': data['ownerName'] ?? '',
      'ownerPhone': data['ownerPhone'] ?? '',
      'city': data['city'] ?? '',
      'district': data['district'] ?? '',
      'propertyName': data['propertyName'] ?? '',
      'apartmentNumber': data['apartmentNumber'] ?? '',
      'floor': data['floor'] ?? '',
      'rentAmount': data['rentAmount'] ?? '',
      'rentType': data['rentType'] ?? '',
      'contractNumber': data['contractNumber'] ?? '',
      'contractDate': data['contractDate'] ?? '',
      'contractDuration': data['contractDuration'] ?? '',
      'endDate': endDate,
      'contractStatus': status,
      'calendarType': data['calendarType'] ?? 'gregorian',
      'notes': data['notes'] ?? '',
      'installments': data['installments'] ?? [],
    };
  }

  static String _computeEndDate(Map<String, dynamic> data) {
    final start = data['contractDate']?.toString() ?? '';
    final c = start.split(RegExp(r'[/\-]'));
    if (c.length != 3) return '';
    final duration = data['contractDuration']?.toString() ?? '';
    final years = switch (duration) {
      'سنتين' => 2,
      '3 سنوات' => 3,
      '4 سنوات' => 4,
      '5 سنوات' => 5,
      _ => 1,
    };
    final n = c.map(int.tryParse).toList();
    if (n.any((x) => x == null)) return '';
    // dd/MM/yyyy (هجري) أو yyyy-MM-dd (ميلادي)
    if (start.contains('/')) {
      return '${c[0]}/${c[1]}/${n[2]! + years}';
    }
    return '${n[0]! + years}-${c[1]}-${c[2]}';
  }
}
