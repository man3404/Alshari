import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

/// ملف PDF لعقد الإيجار — كل تصميم الـ PDF هنا
///   final bytes = await ContractPdf.build(contract, apartment);
///   await ContractPdf.share(bytes, contract);
class ContractPdf {
  ContractPdf._();

  /// مشاركة / حفظ الملف
  static Future<void> share(Uint8List bytes, Map<String, dynamic> contract) {
    final safeNo = _s(contract['contractNumber'])
        .replaceAll(RegExp(r'[^A-Za-z0-9\-_]'), '');
    return Printing.sharePdf(
      bytes: bytes,
      filename:
          'contract_${safeNo.isEmpty ? DateTime.now().millisecondsSinceEpoch : safeNo}.pdf',
    );
  }

  // ─── حسابات ───────────────────────────────
  static double _paid(List<dynamic> installments) {
    double p = 0;
    for (var i in installments) {
      if (i['isPaid'] == true) {
        p += double.tryParse(i['amount']?.toString() ?? '0') ?? 0;
      }
    }
    return p;
  }

  static double _remaining(List<dynamic> installments) {
    double r = 0;
    for (var i in installments) {
      if (i['isPaid'] != true) {
        r += double.tryParse(i['amount']?.toString() ?? '0') ?? 0;
      }
    }
    return r;
  }

  // ─── ألوان وأدوات ─────────────────────────
  static const _pdfNavy = PdfColor.fromInt(0xFF1A2744);
  static const _pdfNavySoft = PdfColor.fromInt(0xFFE8ECF5);
  static const _pdfGold = PdfColor.fromInt(0xFFCB9F2B);
  static const _pdfGoldLight = PdfColor.fromInt(0xFFFAF4E3);
  static const _pdfZebra = PdfColor.fromInt(0xFFF8F8FA);
  static const _pdfBorder = PdfColor.fromInt(0xFFE3E3E8);
  static const _pdfText = PdfColor.fromInt(0xFF1F2937);
  static const _pdfMuted = PdfColor.fromInt(0xFF6B7280);
  static const _pdfWhiteMuted = PdfColor.fromInt(0xFFC9D1E3);
  static const _pdfGreen = PdfColor.fromInt(0xFF15803D);
  static const _pdfGreenBg = PdfColor.fromInt(0xFFDCFCE7);
  static const _pdfRed = PdfColor.fromInt(0xFFB91C1C);
  static const _pdfRedBg = PdfColor.fromInt(0xFFFEE2E2);

  static String _s(dynamic v) {
    final t = (v ?? '').toString().trim();
    return t.isEmpty ? '—' : t;
  }

  static double _toNum(dynamic v) =>
      double.tryParse((v ?? '0').toString().replaceAll(',', '')) ?? 0;

  static String _money(num v) =>
      '${NumberFormat('#,##0.##', 'en').format(v)} ر.س';

  /// الخط: Noto Naskh Arabic
  /// (خط Cairo يكسر حرف "ي" بعد ر/د/و في PDF مثل: تجاري، ميلادي، سنوي)
  /// الترتيب: ملف محلي إن وُجد ← Google Fonts (يُخزَّن بعد أول تحميل) ← Cairo احتياطاً
  static Future<(pw.Font, pw.Font)> _loadPdfFonts() async {
    Future<pw.Font?> asset(String path) async {
      try {
        return pw.Font.ttf(await rootBundle.load(path));
      } catch (_) {
        return null;
      }
    }

    Future<pw.Font?> google(Future<pw.Font> Function() load) async {
      try {
        return await load().timeout(const Duration(seconds: 8));
      } catch (_) {
        return null;
      }
    }

    var regular = await asset('assets/fonts/NotoNaskhArabic-Regular.ttf') ??
        await google(PdfGoogleFonts.notoNaskhArabicRegular);
    var bold = await asset('assets/fonts/NotoNaskhArabic-Bold.ttf') ??
        await google(PdfGoogleFonts.notoNaskhArabicBold);

    // احتياط عند عدم توفر الإنترنت
    regular ??= await asset('assets/fonts/Cairo-Regular.ttf') ??
        await PdfGoogleFonts.cairoRegular();

    return (regular, bold ?? regular);
  }

  static Future<Uint8List> build(
      Map<String, dynamic> contract, Map<String, dynamic> apartment) async {
    final (font, fontBold) = await _loadPdfFonts();

    pw.MemoryImage? logo;
    try {
      final data = await rootBundle.load('assets/images/building.png');
      logo = pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {}

    final installments =
        (contract['installments'] as List? ?? []).whereType<Map>().toList();
    final paid = _paid(installments);
    final remaining = _remaining(installments);
    final total = paid + remaining;
    final paidCount = installments.where((i) => i['isPaid'] == true).length;
    final progress = total > 0 ? (paid / total).clamp(0.0, 1.0) : 0.0;

    final contractNo = _s(contract['contractNumber']);
    final contractType = (contract['contractType'] ?? '').toString().trim();
    final meterNo =
        (apartment['electricityMeterNumber'] ?? '').toString().trim();
    final tenantName = _s(contract['tenantName']);
    final ownerName = _s(contract['ownerName']);
    final issued = DateFormat('yyyy/MM/dd', 'en').format(DateTime.now());
    final calLabel = contract['calendarType'] == 'hijri' ? 'هجري' : 'ميلادي';
    final qrData =
        'LIVORA|CONTRACT:$contractNo|RENT:${_s(contract['rentAmount'])}|DATE:$issued'
            .replaceAll(RegExp(r'[^\x20-\x7E]'), '');

    final pdf = pw.Document(
      title: 'عقد إيجار $contractNo',
      author: 'Livora',
      creator: 'Livora',
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 22),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        header: (ctx) => ctx.pageNumber == 1
            ? pw.SizedBox()
            : _pdfPageHeader(contractNo, tenantName),
        footer: (ctx) => _pdfFooter(ctx, issued),
        build: (ctx) => [
          // ═══ الترويسة ═══
          _pdfTopHeader(
            logo: logo,
            contractNo: contractNo,
            contractType: contractType,
            issued: issued,
            qrData: qrData,
          ),
          pw.SizedBox(height: 14),

          // ═══ ملخص مالي ═══
          pw.Row(
            children: [
              _pdfStatCard(
                  'الإيجار الأساسي', _money(_toNum(contract['rentAmount'])),
                  sub: _s(contract['rentType']), color: _pdfNavy),
              pw.SizedBox(width: 8),
              _pdfStatCard('إجمالي الأقساط', _money(total),
                  sub: '${installments.length} قسط', color: _pdfGold),
              pw.SizedBox(width: 8),
              _pdfStatCard('المدفوع', _money(paid),
                  sub: '$paidCount قسط', color: _pdfGreen),
              pw.SizedBox(width: 8),
              _pdfStatCard('المتبقي', _money(remaining),
                  sub: '${installments.length - paidCount} قسط',
                  color: _pdfRed),
            ],
          ),
          if (installments.isNotEmpty) ...[
            pw.SizedBox(height: 10),
            _pdfProgress(progress, paidCount, installments.length),
          ],
          pw.SizedBox(height: 14),

          // ═══ الأطراف ═══
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _pdfCard('الطرف الأول (المؤجر)', [
                  _pdfInfo('الاسم', ownerName),
                  _pdfInfo('الجوال', _s(contract['ownerPhone']), ltr: true),
                ]),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: _pdfCard('الطرف الثاني (المستأجر)', [
                  _pdfInfo('الاسم', tenantName),
                  _pdfInfo('الجوال', _s(contract['phone']), ltr: true),
                ]),
              ),
            ],
          ),
          pw.SizedBox(height: 10),

          // ═══ العقار + مدة العقد ═══
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Expanded(
                child: _pdfCard('بيانات العقار', [
                  _pdfInfo('العقار', _s(contract['propertyName'])),
                  _pdfInfo('رقم الشقة', _s(contract['apartmentNumber'])),
                  _pdfInfo('الدور', _s(contract['floor'])),
                  _pdfInfo('المدينة', _s(contract['city'])),
                  _pdfInfo('الحي', _s(contract['district'])),
                  if (apartment.isNotEmpty) ...[
                    _pdfInfo('نوع الشقة', _s(apartment['type'])),
                    _pdfInfo('دورات المياه', _s(apartment['bathrooms'])),
                    _pdfInfo('المطبخ',
                        apartment['hasKitchen'] == true ? 'يوجد' : 'لا يوجد',
                        last: meterNo.isEmpty),
                    // رقم عداد الكهرباء بخط أكبر وأوضح
                    if (meterNo.isNotEmpty)
                      _pdfInfo('عداد الكهرباء', meterNo,
                          ltr: true, emphasize: true, last: true),
                  ],
                ]),
              ),
              pw.SizedBox(width: 10),
              pw.Expanded(
                child: _pdfCard('مدة العقد والإيجار', [
                  _pdfInfo('نوع العقد', _s(contract['contractType'])),
                  _pdfInfo('تاريخ العقد', _s(contract['contractDate'])),
                  _pdfInfo('مدة العقد', _s(contract['contractDuration'])),
                  _pdfInfo('تاريخ الانتهاء', _s(contract['endDate'])),
                  _pdfInfo('نوع التقويم', calLabel),
                  _pdfInfo('دورية السداد', _s(contract['rentType'])),
                  _pdfInfo(
                      'قيمة الإيجار', _money(_toNum(contract['rentAmount'])),
                      last: true),
                ]),
              ),
            ],
          ),

          // ═══ جدول الأقساط ═══
          if (installments.isNotEmpty) ...[
            pw.SizedBox(height: 16),
            _pdfSectionTitle('جدول الأقساط'),
            pw.SizedBox(height: 6),
            _pdfInstallmentHeader(),
            // كل صف مستقل حتى ينتقل الجدول لصفحة جديدة عند الحاجة
            ...List.generate(
              installments.length,
              (i) => _pdfInstallmentRow(i, installments[i]),
            ),
            _pdfInstallmentTotal(total, paidCount, installments.length),
          ],

          // ═══ ملاحظات ═══
          if ((contract['notes'] ?? '').toString().trim().isNotEmpty) ...[
            pw.SizedBox(height: 14),
            _pdfCard('ملاحظات', [
              pw.Padding(
                padding: const pw.EdgeInsets.symmetric(vertical: 4),
                child: pw.Text(
                  contract['notes'].toString().trim(),
                  style: const pw.TextStyle(
                      fontSize: 10, color: _pdfText, lineSpacing: 3),
                ),
              ),
            ]),
          ],

          // ═══ التواقيع ═══
          pw.SizedBox(height: 22),
          pw.Row(
            children: [
              pw.Expanded(
                  child: _pdfSignature('الطرف الأول (المؤجر)', ownerName)),
              pw.SizedBox(width: 16),
              pw.Expanded(
                  child: _pdfSignature('الطرف الثاني (المستأجر)', tenantName)),
            ],
          ),
          pw.SizedBox(height: 12),
          pw.Center(
            child: pw.Text(
              'تم إصدار هذا المستند إلكترونياً عبر تطبيق Livora لإدارة العقارات',
              style: const pw.TextStyle(fontSize: 8, color: _pdfMuted),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  // ─── عناصر PDF ─────────────────────────────

  static pw.Widget _pdfTopHeader({
    required pw.MemoryImage? logo,
    required String contractNo,
    required String contractType,
    required String issued,
    required String qrData,
  }) {
    pw.Widget meta(String label, String value) => pw.Row(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Text('$label: ',
                style:
                    const pw.TextStyle(fontSize: 8.5, color: _pdfWhiteMuted)),
            pw.Text(value,
                style: pw.TextStyle(
                    fontSize: 10.5,
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold)),
          ],
        );

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _pdfNavy,
        borderRadius: pw.BorderRadius.circular(14),
      ),
      child: pw.Column(
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: pw.Row(
              crossAxisAlignment: pw.CrossAxisAlignment.center,
              children: [
                if (logo != null) ...[
                  pw.Container(
                    width: 50,
                    height: 50,
                    padding: const pw.EdgeInsets.all(7),
                    decoration: pw.BoxDecoration(
                      color: PdfColors.white,
                      borderRadius: pw.BorderRadius.circular(12),
                    ),
                    child: pw.Image(logo, fit: pw.BoxFit.contain),
                  ),
                  pw.SizedBox(width: 12),
                ],
                pw.Expanded(
                  child: pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text(
                          contractType.isEmpty
                              ? 'عقد إيجار'
                              : 'عقد إيجار $contractType',
                          style: pw.TextStyle(
                              fontSize: 24,
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold)),
                      pw.Text('Livora  |  منصة إدارة العقارات',
                          style:
                              const pw.TextStyle(fontSize: 9, color: _pdfGold)),
                      pw.SizedBox(height: 8),
                      meta('رقم العقد', contractNo),
                      pw.SizedBox(height: 2),
                      meta('تاريخ الإصدار', issued),
                    ],
                  ),
                ),
                pw.Container(
                  padding: const pw.EdgeInsets.all(5),
                  decoration: pw.BoxDecoration(
                    color: PdfColors.white,
                    borderRadius: pw.BorderRadius.circular(8),
                  ),
                  child: pw.BarcodeWidget(
                    barcode: pw.Barcode.qrCode(),
                    data: qrData,
                    width: 58,
                    height: 58,
                    drawText: false,
                    color: _pdfNavy,
                  ),
                ),
              ],
            ),
          ),
          pw.Container(
            height: 4,
            decoration: const pw.BoxDecoration(
              color: _pdfGold,
              borderRadius: pw.BorderRadius.only(
                bottomLeft: pw.Radius.circular(14),
                bottomRight: pw.Radius.circular(14),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _pdfPageHeader(String contractNo, String tenant) =>
      pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.only(bottom: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _pdfGold, width: 1.2)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('عقد إيجار رقم $contractNo',
                style: pw.TextStyle(
                    fontSize: 10,
                    color: _pdfNavy,
                    fontWeight: pw.FontWeight.bold)),
            pw.Text(tenant,
                style: const pw.TextStyle(fontSize: 9, color: _pdfMuted)),
          ],
        ),
      );

  static pw.Widget _pdfFooter(pw.Context ctx, String issued) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _pdfBorder, width: 0.8)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Livora - إدارة العقارات',
                style: const pw.TextStyle(fontSize: 8, color: _pdfMuted)),
            pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _pdfMuted)),
            pw.Text('تاريخ الإصدار: $issued',
                style: const pw.TextStyle(fontSize: 8, color: _pdfMuted)),
          ],
        ),
      );

  static pw.Widget _pdfStatCard(String label, String value,
          {required String sub, required PdfColor color}) =>
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: pw.BorderRadius.circular(10),
            border: pw.Border.all(color: _pdfBorder, width: 0.8),
          ),
          child: pw.Row(
            children: [
              pw.Container(
                width: 3,
                height: 34,
                decoration: pw.BoxDecoration(
                  color: color,
                  borderRadius: pw.BorderRadius.circular(2),
                ),
              ),
              pw.SizedBox(width: 7),
              pw.Expanded(
                child: pw.Column(
                  crossAxisAlignment: pw.CrossAxisAlignment.start,
                  children: [
                    pw.Text(label,
                        style:
                            const pw.TextStyle(fontSize: 8, color: _pdfMuted)),
                    pw.Text(value,
                        style: pw.TextStyle(
                            fontSize: 11.5,
                            color: color,
                            fontWeight: pw.FontWeight.bold)),
                    pw.Text(sub,
                        style: const pw.TextStyle(
                            fontSize: 7.5, color: _pdfMuted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  static pw.Widget _pdfProgress(double progress, int paidCount, int count) {
    final paidFlex = (progress * 1000).round();
    final restFlex = 1000 - paidFlex;
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.stretch,
      children: [
        pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('نسبة السداد',
                style: const pw.TextStyle(fontSize: 8.5, color: _pdfMuted)),
            pw.Text(
                'تم سداد $paidCount من $count أقساط  (${(progress * 100).toStringAsFixed(0)}%)',
                style: pw.TextStyle(
                    fontSize: 8.5,
                    color: _pdfNavy,
                    fontWeight: pw.FontWeight.bold)),
          ],
        ),
        pw.SizedBox(height: 4),
        pw.ClipRRect(
          horizontalRadius: 4,
          verticalRadius: 4,
          child: pw.Container(
            height: 7,
            color: _pdfNavySoft,
            child: pw.Row(
              children: [
                if (paidFlex > 0)
                  pw.Expanded(
                      flex: paidFlex, child: pw.Container(color: _pdfGreen)),
                if (restFlex > 0)
                  pw.Expanded(flex: restFlex, child: pw.SizedBox()),
              ],
            ),
          ),
        ),
      ],
    );
  }

  static pw.Widget _pdfSectionTitle(String title) => pw.Row(
        children: [
          pw.Container(
            width: 4,
            height: 16,
            decoration: pw.BoxDecoration(
              color: _pdfGold,
              borderRadius: pw.BorderRadius.circular(2),
            ),
          ),
          pw.SizedBox(width: 7),
          pw.Text(title,
              style: pw.TextStyle(
                  fontSize: 13,
                  color: _pdfNavy,
                  fontWeight: pw.FontWeight.bold)),
        ],
      );

  static pw.Widget _pdfCard(String title, List<pw.Widget> rows) => pw.Container(
        decoration: pw.BoxDecoration(
          color: PdfColors.white,
          borderRadius: pw.BorderRadius.circular(10),
          border: pw.Border.all(color: _pdfBorder, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.stretch,
          children: [
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: const pw.BoxDecoration(
                color: _pdfGoldLight,
                borderRadius: pw.BorderRadius.only(
                  topLeft: pw.Radius.circular(10),
                  topRight: pw.Radius.circular(10),
                ),
              ),
              child: pw.Row(
                children: [
                  pw.Container(width: 3, height: 12, color: _pdfGold),
                  pw.SizedBox(width: 6),
                  pw.Text(title,
                      style: pw.TextStyle(
                          fontSize: 11,
                          color: _pdfNavy,
                          fontWeight: pw.FontWeight.bold)),
                ],
              ),
            ),
            pw.Padding(
              padding: const pw.EdgeInsets.fromLTRB(12, 4, 12, 6),
              child: pw.Column(children: rows),
            ),
          ],
        ),
      );

  static pw.Widget _pdfInfo(String label, String value,
          {bool ltr = false, bool last = false, bool emphasize = false}) =>
      pw.Container(
        padding: pw.EdgeInsets.symmetric(vertical: emphasize ? 5.5 : 4.5),
        decoration: last
            ? null
            : const pw.BoxDecoration(
                border: pw.Border(
                    bottom: pw.BorderSide(color: _pdfBorder, width: 0.5)),
              ),
        child: pw.Row(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.SizedBox(
              width: 70,
              child: pw.Text(label,
                  style: const pw.TextStyle(fontSize: 9, color: _pdfMuted)),
            ),
            pw.Expanded(
              child: pw.Text(
                value,
                textDirection: ltr ? pw.TextDirection.ltr : null,
                textAlign: pw.TextAlign.right,
                style: pw.TextStyle(
                    fontSize: emphasize ? 12.5 : 10,
                    color: emphasize ? _pdfNavy : _pdfText,
                    letterSpacing: emphasize ? 1.2 : null,
                    fontWeight: pw.FontWeight.bold),
              ),
            ),
          ],
        ),
      );

  static const _instColNo = 34.0;

  static pw.Widget _pdfInstallmentHeader() {
    pw.Widget h(String t) => pw.Text(t,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
            fontSize: 9.5,
            color: PdfColors.white,
            fontWeight: pw.FontWeight.bold));
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      decoration: const pw.BoxDecoration(
        color: _pdfNavy,
        borderRadius: pw.BorderRadius.only(
          topLeft: pw.Radius.circular(8),
          topRight: pw.Radius.circular(8),
        ),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(width: _instColNo, child: h('#')),
          pw.Expanded(flex: 3, child: h('تاريخ الاستحقاق')),
          pw.Expanded(flex: 3, child: h('المبلغ')),
          pw.Expanded(flex: 2, child: h('الحالة')),
        ],
      ),
    );
  }

  static pw.Widget _pdfInstallmentRow(int i, Map inst) {
    final isPaid = inst['isPaid'] == true;
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 5.5, horizontal: 6),
      decoration: pw.BoxDecoration(
        color: i.isOdd ? _pdfZebra : PdfColors.white,
        border: const pw.Border(
          left: pw.BorderSide(color: _pdfBorder, width: 0.6),
          right: pw.BorderSide(color: _pdfBorder, width: 0.6),
          bottom: pw.BorderSide(color: _pdfBorder, width: 0.6),
        ),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(
            width: _instColNo,
            child: pw.Text('${i + 1}',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9.5, color: _pdfMuted)),
          ),
          pw.Expanded(
            flex: 3,
            child: pw.Text(_s(inst['dueDate']),
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 10, color: _pdfText)),
          ),
          pw.Expanded(
            flex: 3,
            child: pw.Text(_money(_toNum(inst['amount'])),
                textAlign: pw.TextAlign.center,
                style: pw.TextStyle(
                    fontSize: 10,
                    color: _pdfText,
                    fontWeight: pw.FontWeight.bold)),
          ),
          pw.Expanded(
            flex: 2,
            child: pw.Center(
              child: pw.Container(
                padding: const pw.EdgeInsets.symmetric(
                    horizontal: 10, vertical: 1.5),
                decoration: pw.BoxDecoration(
                  color: isPaid ? _pdfGreenBg : _pdfRedBg,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Text(isPaid ? 'مدفوع' : 'غير مدفوع',
                    style: pw.TextStyle(
                        fontSize: 8.5,
                        color: isPaid ? _pdfGreen : _pdfRed,
                        fontWeight: pw.FontWeight.bold)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _pdfInstallmentTotal(
      double total, int paidCount, int count) {
    final style = pw.TextStyle(
        fontSize: 10, color: _pdfNavy, fontWeight: pw.FontWeight.bold);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      decoration: const pw.BoxDecoration(
        color: _pdfNavySoft,
        borderRadius: pw.BorderRadius.only(
          bottomLeft: pw.Radius.circular(8),
          bottomRight: pw.Radius.circular(8),
        ),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(width: _instColNo),
          pw.Expanded(
              flex: 3,
              child: pw.Text('الإجمالي',
                  textAlign: pw.TextAlign.center, style: style)),
          pw.Expanded(
              flex: 3,
              child: pw.Text(_money(total),
                  textAlign: pw.TextAlign.center, style: style)),
          pw.Expanded(
              flex: 2,
              child: pw.Text('$paidCount / $count مدفوع',
                  textAlign: pw.TextAlign.center, style: style)),
        ],
      ),
    );
  }

  static pw.Widget _pdfSignature(String title, String name) => pw.Container(
        padding: const pw.EdgeInsets.all(12),
        decoration: pw.BoxDecoration(
          borderRadius: pw.BorderRadius.circular(10),
          border: pw.Border.all(color: _pdfBorder, width: 0.8),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(title,
                style: pw.TextStyle(
                    fontSize: 10.5,
                    color: _pdfNavy,
                    fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 4),
            pw.Text('الاسم: $name',
                style: const pw.TextStyle(fontSize: 9.5, color: _pdfText)),
            pw.SizedBox(height: 26),
            pw.Row(
              children: [
                pw.Text('التوقيع:',
                    style: const pw.TextStyle(fontSize: 9, color: _pdfMuted)),
                pw.SizedBox(width: 6),
                pw.Expanded(
                  child: pw.Container(
                    height: 0.8,
                    color: _pdfMuted,
                  ),
                ),
              ],
            ),
            pw.SizedBox(height: 14),
            pw.Row(
              children: [
                pw.Text('التاريخ:',
                    style: const pw.TextStyle(fontSize: 9, color: _pdfMuted)),
                pw.SizedBox(width: 6),
                pw.Expanded(
                  child: pw.Container(height: 0.8, color: _pdfMuted),
                ),
              ],
            ),
          ],
        ),
      );
}
