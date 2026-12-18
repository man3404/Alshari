import 'dart:io' show File;
import 'dart:typed_data';

import 'package:excel/excel.dart';
import 'package:flutter/foundation.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

// للويب فقط
import 'package:universal_html/html.dart' as html;

import 'package:liver/features/expenses/data/expense.dart';
import 'package:liver/features/reports/data/report_data.dart';

/// ═════════════════════════════════════════════════════════════
///  تقرير Excel — ورقة مستقلة لكل جزء من القسم المختار
///    final path = await ReportsExcel.export(data); // null على الويب
/// ═════════════════════════════════════════════════════════════
class ReportsExcel {
  ReportsExcel._();

  static final _headerStyle = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.fromHexString('#FFFFFFFF'),
    backgroundColorHex: ExcelColor.fromHexString('#FF1A2744'),
    horizontalAlign: HorizontalAlign.Center,
    verticalAlign: VerticalAlign.Center,
  );

  static final _totalStyle = CellStyle(
    bold: true,
    fontColorHex: ExcelColor.fromHexString('#FF1A2744'),
    backgroundColorHex: ExcelColor.fromHexString('#FFFAF4E3'),
  );

  static String _date(DateTime? d) =>
      d == null ? '' : DateFormat('yyyy/MM/dd', 'en').format(d);

  static String fileName(ReportData data) {
    final stamp = DateFormat('yyyy-MM-dd_HH-mm', 'en').format(data.issuedAt);
    return 'livora_report_${data.scope.name}_$stamp.xlsx';
  }

  static Uint8List build(ReportData d) {
    final excel = Excel.createExcel();
    final defaultSheet = excel.getDefaultSheet() ?? 'Sheet1';
    var first = true;

    /// أول ورقة تأخذ اسم الورقة الافتراضية (حتى لا تبقى Sheet1 فارغة)
    Sheet sheet(String name) {
      if (first) {
        first = false;
        excel.rename(defaultSheet, name);
      }
      final s = excel[name];
      s.isRTL = true;
      return s;
    }

    // ─── المصروفات ───
    if (d.scope.hasExpenses) {
      final s = sheet('المصروفات');
      _header(s, const [
        'التاريخ',
        'الوصف',
        'التصنيف',
        'العقار',
        'طريقة الدفع',
        'المورد',
        'ملاحظات',
        'المبلغ (ر.س)',
      ]);
      for (final e in d.expenses) {
        s.appendRow([
          TextCellValue(_date(e.date)),
          TextCellValue(e.displayTitle),
          TextCellValue(e.categoryInfo.label),
          TextCellValue(e.propertyName ?? ''),
          TextCellValue(expensePaymentMethods[e.paymentMethod] ?? ''),
          TextCellValue(e.vendor),
          TextCellValue(e.note),
          DoubleCellValue(e.amount),
        ]);
      }
      _total(s, [
        TextCellValue('الإجمالي'),
        TextCellValue('${d.expenses.length} مصروف'),
        null,
        null,
        null,
        null,
        null,
        DoubleCellValue(d.expensesTotal),
      ]);
      _widths(s, const [14, 30, 16, 20, 14, 18, 30, 16]);

      final c = sheet('المصروفات حسب التصنيف');
      _header(c, const ['التصنيف', 'العدد', 'الإجمالي (ر.س)', 'النسبة %']);
      final total = d.expensesTotal;
      for (final row in d.expensesByCategory) {
        c.appendRow([
          TextCellValue(row.category.label),
          IntCellValue(row.count),
          DoubleCellValue(row.total),
          DoubleCellValue(total > 0
              ? double.parse((row.total / total * 100).toStringAsFixed(1))
              : 0.0),
        ]);
      }
      _total(c, [
        TextCellValue('الإجمالي'),
        IntCellValue(d.expenses.length),
        DoubleCellValue(total),
        DoubleCellValue(total > 0 ? 100.0 : 0.0),
      ]);
      _widths(c, const [22, 10, 18, 12]);
    }

    // ─── الصيانة ───
    if (d.scope.hasMaintenance) {
      final r = sheet('طلبات الصيانة');
      _header(r, const [
        'التاريخ',
        'صاحب المهنة',
        'المهنة',
        'العقار',
        'الموقع / الوحدة',
        'الوصف',
        'الوقت المناسب',
        'الاستعجال',
        'المرسل',
      ]);
      for (final x in d.requests) {
        r.appendRow([
          TextCellValue(_date(x.sentAt)),
          TextCellValue(x.professionalName),
          TextCellValue(x.professionLabel),
          TextCellValue(x.request.propertyName),
          TextCellValue(x.request.unit),
          TextCellValue(x.request.description),
          TextCellValue(x.request.preferredTime),
          TextCellValue(x.request.urgencyLabel),
          TextCellValue(x.senderName),
        ]);
      }
      _widths(r, const [14, 22, 16, 20, 16, 40, 18, 12, 18]);

      final c = sheet('جهات الصيانة');
      _header(c, const [
        'الاسم',
        'المهنة',
        'الجوال',
        'واتساب',
        'المدينة',
        'المصدر',
        'مفضلة',
        'ملاحظات',
      ]);
      for (final x in d.contacts) {
        c.appendRow([
          TextCellValue(x.name),
          TextCellValue(x.professionInfo.label),
          TextCellValue(x.phone),
          TextCellValue(x.whatsapp),
          TextCellValue(x.city),
          TextCellValue(x.isPrivate ? 'خاص' : 'من الدليل'),
          TextCellValue(x.isFavorite ? 'نعم' : 'لا'),
          TextCellValue(x.notes),
        ]);
      }
      _widths(c, const [22, 16, 16, 16, 14, 12, 10, 34]);
    }

    // ─── المهام والملاحظات ───
    if (d.scope.hasTasks) {
      final t = sheet('المهام');
      _header(t, const [
        'المهمة',
        'التفاصيل',
        'العقار',
        'الموعد',
        'الأولوية',
        'التكرار',
        'الحالة',
        'تاريخ الإنجاز',
      ]);
      for (final x in d.tasks) {
        t.appendRow([
          TextCellValue(x.title),
          TextCellValue(x.details),
          TextCellValue(x.propertyName ?? ''),
          TextCellValue(_date(x.dueDate)),
          TextCellValue(x.priority.label),
          TextCellValue(x.repeat.isRecurring ? x.repeat.label : ''),
          TextCellValue(ReportData.taskStatus(x)),
          TextCellValue(x.isDone ? _date(x.doneAt) : ''),
        ]);
      }
      _widths(t, const [28, 36, 20, 14, 12, 12, 16, 14]);

      final n = sheet('الملاحظات');
      _header(n, const ['العنوان', 'المحتوى', 'مثبتة', 'آخر تعديل']);
      for (final x in d.notes) {
        n.appendRow([
          TextCellValue(x.title),
          TextCellValue(x.body),
          TextCellValue(x.isPinned ? 'نعم' : 'لا'),
          TextCellValue(_date(x.updatedAt)),
        ]);
      }
      _widths(n, const [26, 70, 10, 14]);
    }

    final bytes = excel.encode();
    if (bytes == null) throw Exception('فشل إنشاء ملف الإكسل');
    return Uint8List.fromList(bytes);
  }

  /// ينشئ الملف ثم: الويب → تنزيل مباشر (يرجع null)
  /// الجوال → حفظ في مستندات التطبيق وفتحه (يرجع المسار)
  static Future<String?> export(ReportData data) async {
    final bytes = build(data);
    final name = fileName(data);

    if (kIsWeb) {
      final blob = html.Blob([bytes],
          'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet');
      final url = html.Url.createObjectUrlFromBlob(blob);
      html.AnchorElement(href: url)
        ..setAttribute('download', name)
        ..click();
      html.Url.revokeObjectUrl(url);
      return null;
    }

    final dir = await getApplicationDocumentsDirectory();
    final path = '${dir.path}/$name';
    final file = File(path);
    await file.create(recursive: true);
    await file.writeAsBytes(bytes, flush: true);
    await OpenFilex.open(path);
    return path;
  }

  // ─── أدوات الأوراق ───
  static void _header(Sheet s, List<String> titles) {
    s.appendRow([for (final t in titles) TextCellValue(t)]);
    final row = s.maxRows - 1;
    for (int i = 0; i < titles.length; i++) {
      s
          .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: row))
          .cellStyle = _headerStyle;
    }
  }

  static void _total(Sheet s, List<CellValue?> values) {
    s.appendRow(values);
    final row = s.maxRows - 1;
    for (int i = 0; i < values.length; i++) {
      s
          .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: row))
          .cellStyle = _totalStyle;
    }
  }

  static void _widths(Sheet s, List<double> widths) {
    for (int i = 0; i < widths.length; i++) {
      s.setColumnWidth(i, widths[i]);
    }
  }
}
