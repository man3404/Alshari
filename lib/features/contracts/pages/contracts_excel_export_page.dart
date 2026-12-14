import 'dart:io' show File;
import 'dart:typed_data';

import 'package:liver/core/data/app_db.dart';
import 'package:excel/excel.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

// للويب فقط
import 'package:universal_html/html.dart' as html;

class ContractsExcelExportPage extends StatefulWidget {
  const ContractsExcelExportPage({super.key});

  @override
  State<ContractsExcelExportPage> createState() =>
      _ContractsExcelExportPageState();
}

class _ContractsExcelExportPageState extends State<ContractsExcelExportPage> {
  bool _isLoading = false;

  String get _userId => FirebaseAuth.instance.currentUser?.uid ?? '';

  Future<void> _exportContractsToExcel() async {
    setState(() => _isLoading = true);

    try {
      final contractsSnapshot = await AppDb.instance
          .collection('contracts')
          .where('userId', isEqualTo: _userId)
          .get();

      if (contractsSnapshot.docs.isEmpty) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('لا توجد عقود للتصدير'),
              backgroundColor: Colors.orange,
            ),
          );
        }
        setState(() => _isLoading = false);
        return;
      }

      final excel = Excel.createExcel();
      // تسمية الورقة الافتراضية بدل إنشاء ورقة ثانية (كانت Sheet1 تظهر فارغة)
      final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
      excel.rename(defaultSheet, 'العقود');
      final Sheet sheet = excel['العقود'];

      // رؤوس الجدول
      sheet.appendRow([
        TextCellValue('رقم العقد'),
        TextCellValue('اسم المستأجر'),
        TextCellValue('الجوال'),
        TextCellValue('نوع الإيجار'),
        TextCellValue('مبلغ الإيجار'),
        TextCellValue('تاريخ العقد'),
        TextCellValue('تاريخ الانتهاء'),
        TextCellValue('المدينة'),
        TextCellValue('الحي'),
        TextCellValue('العقار'),
        TextCellValue('رقم الشقة'),
        TextCellValue('الدور'),
        TextCellValue('اسم المالك'),
        TextCellValue('جوال المالك'),
        TextCellValue('الحالة'),
      ]);

      for (final doc in contractsSnapshot.docs) {
        final data = doc.data();

        sheet.appendRow([
          TextCellValue(data['contractNumber']?.toString() ?? ''),
          TextCellValue(data['tenantName']?.toString() ?? ''),
          TextCellValue(data['phone']?.toString() ?? ''),
          TextCellValue(data['rentType']?.toString() ?? ''),
          TextCellValue(data['rentAmount']?.toString() ?? ''),
          TextCellValue(data['contractDate']?.toString() ?? ''),
          TextCellValue(data['endDate']?.toString() ?? ''),
          TextCellValue(data['city']?.toString() ?? ''),
          TextCellValue(data['district']?.toString() ?? ''),
          TextCellValue(data['propertyName']?.toString() ?? ''),
          TextCellValue(data['apartmentNumber']?.toString() ?? ''),
          TextCellValue(data['floor']?.toString() ?? ''),
          TextCellValue(data['ownerName']?.toString() ?? ''),
          TextCellValue(data['ownerPhone']?.toString() ?? ''),
          TextCellValue(data['status']?.toString() ?? ''),
        ]);
      }

      // عرض الأعمدة
      for (int i = 0; i < 15; i++) {
        sheet.setColumnWidth(i, 24);
      }

      final now = DateFormat('yyyy_MM_dd_HH_mm').format(DateTime.now());
      final fileName = 'contracts_$now.xlsx';

      final fileBytes = excel.encode();
      if (fileBytes == null) {
        throw Exception('فشل إنشاء ملف الإكسل');
      }

      final bytes = Uint8List.fromList(fileBytes);

      if (kIsWeb) {
        await _downloadExcelWeb(bytes, fileName);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('تم تنزيل ملف Excel بنجاح'),
              backgroundColor: Colors.green,
            ),
          );
        }
      } else {
        final savedPath = await _saveExcelMobile(bytes, fileName);

        await OpenFilex.open(savedPath);

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('تم إنشاء ملف الإكسل بنجاح\n$savedPath'),
              backgroundColor: Colors.green,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('حدث خطأ أثناء التصدير: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    }

    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  // =========================
  // WEB
  // =========================
  Future<void> _downloadExcelWeb(Uint8List bytes, String fileName) async {
    final blob = html.Blob(
      [bytes],
      'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    );

    final url = html.Url.createObjectUrlFromBlob(blob);

    final anchor = html.AnchorElement(href: url)
      ..setAttribute('download', fileName);

    anchor.click();
    html.Url.revokeObjectUrl(url);
  }

  // =========================
  // MOBILE / ANDROID / iOS
  // =========================
  Future<String> _saveExcelMobile(Uint8List bytes, String fileName) async {
    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/$fileName';

    final file = File(path);
    await file.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);

    return path;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('تصدير العقود Excel'),
        centerTitle: true,
        backgroundColor: Colors.green,
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 120,
                height: 120,
                decoration: BoxDecoration(
                  color: Colors.green.shade100,
                  borderRadius: BorderRadius.circular(30),
                ),
                child: const Icon(
                  Icons.table_view_rounded,
                  size: 70,
                  color: Colors.green,
                ),
              ),
              const SizedBox(height: 30),
              const Text(
                'تصدير جميع العقود',
                style: TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 10),
              const Text(
                'سيتم إنشاء ملف Excel يحتوي على جميع العقود',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 16,
                  color: Colors.grey,
                ),
              ),
              const SizedBox(height: 40),
              _isLoading
                  ? const CircularProgressIndicator()
                  : SizedBox(
                      width: double.infinity,
                      height: 55,
                      child: ElevatedButton.icon(
                        onPressed: _exportContractsToExcel,
                        icon: const Icon(Icons.download),
                        label: const Text(
                          'تصدير ملف Excel',
                          style: TextStyle(fontSize: 18),
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: Colors.green,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(18),
                          ),
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    );
  }
}
