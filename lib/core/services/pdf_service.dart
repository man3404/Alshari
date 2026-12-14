import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

class PdfService {
  static Future<void> exportFilteredTenantsToPdf(
    List<Map<String, dynamic>> filteredTenants,
  ) async {
    if (filteredTenants.isEmpty) return;

    pw.Font ttf;

    try {
      final fontData = await rootBundle.load(
        'assets/fonts/Cairo-Regular.ttf',
      );

      ttf = pw.Font.ttf(fontData);
    } catch (e) {
      ttf = pw.Font.helvetica();
    }

    final pdf = pw.Document();

    int pageNumber = 1;

    for (var tenant in filteredTenants) {
      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.symmetric(
            horizontal: 24,
            vertical: 18,
          ),
          build: (pw.Context context) => [
            pw.Directionality(
              textDirection: pw.TextDirection.rtl,
              child: pw.Theme(
                data: pw.ThemeData.withFont(
                  base: ttf,
                  bold: ttf,
                ),
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    // ================= HEADER =================

                    _buildPdfHeader(
                      pageNumber,
                      filteredTenants.length,
                    ),

                    pw.SizedBox(height: 12),

                    // ================= SYSTEM BAR =================

                    pw.Container(
                      padding: const pw.EdgeInsets.symmetric(
                        vertical: 8,
                        horizontal: 14,
                      ),
                      decoration: pw.BoxDecoration(
                        color: PdfColors.blue50,
                        borderRadius: pw.BorderRadius.circular(8),
                      ),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'نظام إدارة العقارات',
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900,
                              fontSize: 12,
                            ),
                          ),
                          pw.Text(
                            'livpra',
                            style: pw.TextStyle(
                              fontWeight: pw.FontWeight.bold,
                              color: PdfColors.blue900,
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),

                    pw.SizedBox(height: 16),

                    // ================= CONTRACT =================

                    _buildPdfSection(
                      'بيانات العقد',
                      [
                        _buildPdfRow(
                          'رقم العقد',
                          tenant['contractNumber'] ?? '',
                        ),
                        _buildPdfRow(
                          'اسم المستأجر',
                          tenant['tenantName'] ?? '',
                        ),
                        _buildPdfRow(
                          'الجوال',
                          tenant['phone'] ?? '',
                        ),
                        _buildPdfRow(
                          'تاريخ العقد',
                          tenant['contractDate'] ?? 'غير متوفر',
                        ),
                        _buildPdfRow(
                          'مدة العقد',
                          tenant['contractDuration'] ?? 'غير متوفر',
                        ),
                        _buildPdfRow(
                          'تاريخ الانتهاء',
                          tenant['endDate'] ?? 'غير محدد',
                        ),
                        _buildPdfRow(
                          'حالة العقد',
                          tenant['contractStatus'] ?? 'غير محدد',
                        ),
                        _buildPdfRow(
                          'الإيجار الأساسي',
                          '${tenant['rentAmount'] ?? '0'} ريال',
                        ),
                        _buildPdfRow(
                          'نوع الإيجار',
                          tenant['rentType'] ?? 'غير محدد',
                        ),
                      ],
                    ),

                    pw.SizedBox(height: 12),

                    // ================= OWNER =================

                    _buildPdfSection(
                      'بيانات المالك والعقار',
                      [
                        _buildPdfRow(
                          'اسم المالك',
                          tenant['ownerName'] ?? 'غير متوفر',
                        ),
                        _buildPdfRow(
                          'جوال المالك',
                          tenant['ownerPhone'] ?? 'غير متوفر',
                        ),
                        _buildPdfRow(
                          'المدينة',
                          tenant['city'] ?? 'غير متوفر',
                        ),
                        _buildPdfRow(
                          'الحي',
                          tenant['district'] ?? 'غير متوفر',
                        ),
                        _buildPdfRow(
                          'العقار',
                          tenant['property'] ?? 'غير معروف',
                        ),
                        _buildPdfRow(
                          'رقم الشقة',
                          tenant['apartment'] ?? '?',
                        ),
                      ],
                    ),

                    pw.SizedBox(height: 12),

                    // ================= INSTALLMENTS =================

                    _buildInstallmentsSection(
                      tenant,
                    ),

                    // ================= NOTES =================

                    if ((tenant['notes'] ?? '').toString().isNotEmpty)
                      _buildPdfSection(
                        'ملاحظات',
                        [
                          pw.Text(
                            tenant['notes'],
                            style: const pw.TextStyle(
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),

                    pw.SizedBox(height: 22),

                    // ================= SIGN =================

                    pw.Container(
                      padding: const pw.EdgeInsets.only(top: 10),
                      child: pw.Row(
                        mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                        children: [
                          pw.Text(
                            'التوقيع: _________________',
                            style: const pw.TextStyle(
                              fontSize: 12,
                            ),
                          ),
                          pw.Text(
                            'الختم: _________________',
                            style: const pw.TextStyle(
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),

                    pw.SizedBox(height: 14),

                    pw.Center(
                      child: pw.Text(
                        'الصفحة $pageNumber من ${filteredTenants.length}',
                        style: pw.TextStyle(
                          fontSize: 10,
                          color: PdfColors.grey,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );

      pageNumber++;
    }

    final bytes = await pdf.save();

    await Printing.sharePdf(
      bytes: bytes,
      filename: 'all_contracts_${DateTime.now().millisecondsSinceEpoch}.pdf',
    );
  }

  // ================= HEADER =================

  static pw.Widget _buildPdfHeader(
    int page,
    int total,
  ) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(
        bottom: 20,
      ),
      child: pw.Column(
        children: [
          pw.Text(
            'عقد إيجار',
            style: pw.TextStyle(
              fontSize: 24,
              fontWeight: pw.FontWeight.bold,
              color: PdfColor.fromHex('#1e3a8a'),
            ),
          ),
          pw.SizedBox(height: 6),
          pw.Text(
            'تاريخ التقرير: ${DateFormat('yyyy-MM-dd').format(DateTime.now())}',
            style: pw.TextStyle(
              fontSize: 12,
              color: PdfColors.grey700,
            ),
          ),
          pw.SizedBox(height: 10),
          pw.Divider(
            thickness: 1.2,
            color: PdfColors.blue300,
          ),
        ],
      ),
    );
  }

  // ================= SECTION =================

  static pw.Widget _buildPdfSection(
    String title,
    List<pw.Widget> children,
  ) {
    return pw.Container(
      margin: const pw.EdgeInsets.only(
        bottom: 16,
      ),
      decoration: pw.BoxDecoration(
        color: PdfColors.white,
        borderRadius: pw.BorderRadius.circular(12),
        border: pw.Border.all(
          color: PdfColors.blue200,
          width: 1,
        ),
      ),
      child: pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: double.infinity,
            padding: const pw.EdgeInsets.symmetric(
              vertical: 10,
              horizontal: 12,
            ),
            decoration: pw.BoxDecoration(
              color: PdfColor.fromHex('#1e3a8a'),
              borderRadius: const pw.BorderRadius.only(
                topLeft: pw.Radius.circular(12),
                topRight: pw.Radius.circular(12),
              ),
            ),
            child: pw.Text(
              title,
              style: pw.TextStyle(
                color: PdfColors.white,
                fontSize: 15,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.Padding(
            padding: const pw.EdgeInsets.all(12),
            child: pw.Column(
              children: children,
            ),
          ),
        ],
      ),
    );
  }

  // ================= ROW =================

  static pw.Widget _buildPdfRow(
    String label,
    String value,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.symmetric(
        vertical: 6,
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.start,
        children: [
          pw.Container(
            width: 130,
            child: pw.Text(
              label,
              style: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                color: PdfColors.blue900,
                fontSize: 12,
              ),
            ),
          ),
          pw.Expanded(
            child: pw.Container(
              alignment: pw.Alignment.centerRight,
              child: pw.Text(
                value,
                style: const pw.TextStyle(
                  fontSize: 12,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ================= INSTALLMENTS =================

  static pw.Widget _buildInstallmentsSection(
    Map tenant,
  ) {
    final List installments = tenant['installments'] as List? ?? [];

    if (installments.isEmpty) {
      return pw.Container();
    }

    return _buildPdfSection(
      'جدول الأقساط',
      [
        pw.Table(
          border: pw.TableBorder.all(
            color: PdfColors.grey400,
            width: 0.7,
          ),
          columnWidths: {
            0: const pw.FlexColumnWidth(0.8),
            1: const pw.FlexColumnWidth(2.2),
            2: const pw.FlexColumnWidth(1.4),
            3: const pw.FlexColumnWidth(1.3),
          },
          children: [
            // ================= HEADER =================

            pw.TableRow(
              decoration: const pw.BoxDecoration(
                color: PdfColors.blue700,
              ),
              children: [
                _pdfHeader('القسط'),
                _pdfHeader('تاريخ الاستحقاق'),
                _pdfHeader('المبلغ'),
                _pdfHeader('الحالة'),
              ],
            ),

            // ================= ROWS =================

            ...List.generate(
              installments.length,
              (index) {
                final inst = installments[index];

                final isPaid = inst['isPaid'] == true;

                return pw.TableRow(
                  decoration: pw.BoxDecoration(
                    color: index.isEven ? PdfColors.grey100 : PdfColors.white,
                  ),
                  children: [
                    _pdfCell(
                      '${index + 1}',
                    ),
                    _pdfCell(
                      inst['dueDate'] ?? '',
                    ),
                    _pdfCell(
                      "${inst['amount'] ?? '0'} ر.س",
                    ),
                    pw.Padding(
                      padding: const pw.EdgeInsets.all(
                        6,
                      ),
                      child: pw.Container(
                        padding: const pw.EdgeInsets.symmetric(
                          vertical: 4,
                        ),
                        decoration: pw.BoxDecoration(
                          color: isPaid ? PdfColors.green100 : PdfColors.red100,
                          borderRadius: pw.BorderRadius.circular(
                            6,
                          ),
                        ),
                        child: pw.Center(
                          child: pw.Text(
                            isPaid ? 'مدفوع' : 'غير مدفوع',
                            style: pw.TextStyle(
                              color: isPaid
                                  ? PdfColors.green900
                                  : PdfColors.red900,
                              fontWeight: pw.FontWeight.bold,
                              fontSize: 11,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
          ],
        ),
      ],
    );
  }

  // ================= TABLE HEADER =================

  static pw.Widget _pdfHeader(
    String text,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(8),
      child: pw.Center(
        child: pw.Text(
          text,
          style: pw.TextStyle(
            color: PdfColors.white,
            fontWeight: pw.FontWeight.bold,
            fontSize: 11,
          ),
        ),
      ),
    );
  }

  // ================= TABLE CELL =================

  static pw.Widget _pdfCell(
    String text,
  ) {
    return pw.Padding(
      padding: const pw.EdgeInsets.all(6),
      child: pw.Text(
        text,
        textAlign: pw.TextAlign.center,
        style: const pw.TextStyle(
          fontSize: 11,
        ),
      ),
    );
  }
}
