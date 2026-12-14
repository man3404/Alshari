import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:liver/features/memos/data/memos_repository.dart';

/// تقرير المذكرات PDF — حسب نوع المذكرة أو الكل
///   await MemosReportPdf.printReport(memos: list, typeLabel: 'الكل', statusLabel: 'الكل');
class MemosReportPdf {
  MemosReportPdf._();

  // ─── ألوان (نفس ألوان عقد الإيجار) ─────────
  static const _navy = PdfColor.fromInt(0xFF1A2744);
  static const _navySoft = PdfColor.fromInt(0xFFE8ECF5);
  static const _gold = PdfColor.fromInt(0xFFCB9F2B);
  static const _goldLight = PdfColor.fromInt(0xFFFAF4E3);
  static const _zebra = PdfColor.fromInt(0xFFF8F8FA);
  static const _border = PdfColor.fromInt(0xFFE3E3E8);
  static const _text = PdfColor.fromInt(0xFF1F2937);
  static const _muted = PdfColor.fromInt(0xFF6B7280);
  static const _whiteMuted = PdfColor.fromInt(0xFFC9D1E3);
  static const _green = PdfColor.fromInt(0xFF15803D);
  static const _blue = PdfColor.fromInt(0xFF1D4ED8);
  static const _greenBg = PdfColor.fromInt(0xFFDCFCE7);
  static const _red = PdfColor.fromInt(0xFFB91C1C);
  static const _redBg = PdfColor.fromInt(0xFFFEE2E2);
  static const _amber = PdfColor.fromInt(0xFFB45309);
  static const _amberBg = PdfColor.fromInt(0xFFFEF3C7);
  static const _slate = PdfColor.fromInt(0xFF64748B);
  static const _slateBg = PdfColor.fromInt(0xFFF1F5F9);

  // ─── أدوات ────────────────────────────────
  static String _money(num v) =>
      '${NumberFormat('#,##0.##', 'en').format(v)} ر.س';

  static String _time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    return '$h:${d.minute.toString().padLeft(2, '0')} ${d.hour < 12 ? 'ص' : 'م'}';
  }

  static DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// عدد أيام التأخير (0 = غير متأخرة)
  static int _overdueDays(Memo m) {
    final r = m.remindAt;
    if (r == null || m.isDone) return 0;
    final diff = DateTime(r.year, r.month, r.day).difference(_today).inDays;
    return diff < 0 ? -diff : 0;
  }

  static ({String text, PdfColor color, PdfColor bg}) _status(Memo m) {
    if (m.isDone) return (text: 'منجزة', color: _green, bg: _greenBg);
    if (m.isSnoozed) return (text: 'مؤجلة', color: _amber, bg: _amberBg);
    final r = m.remindAt;
    if (r == null) return (text: 'بدون موعد', color: _slate, bg: _slateBg);
    final diff = DateTime(r.year, r.month, r.day).difference(_today).inDays;
    if (diff < 0) return (text: 'متأخرة ${-diff} يوم', color: _red, bg: _redBg);
    if (diff == 0) return (text: 'اليوم', color: _amber, bg: _amberBg);
    return (text: 'بعد $diff يوم', color: _slate, bg: _slateBg);
  }

  // ─── الخطوط ───────────────────────────────
  // Noto Naskh Arabic: خط Cairo يكسر حرف "ي" بعد ر/د/و في PDF
  static Future<(pw.Font, pw.Font)> _fonts() async {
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
    final bold = await asset('assets/fonts/NotoNaskhArabic-Bold.ttf') ??
        await google(PdfGoogleFonts.notoNaskhArabicBold);
    regular ??= await asset('assets/fonts/Cairo-Regular.ttf') ??
        await PdfGoogleFonts.cairoRegular();
    return (regular, bold ?? regular);
  }

  /// يفتح نافذة الطباعة (معاينة + طباعة + حفظ/مشاركة PDF)
  static Future<void> printReport({
    required List<Memo> memos,
    required String typeLabel,
    required String statusLabel,
    String periodLabel = 'كل الفترات',
    String extraLabel = 'الكل',
    String dateColumnLabel = 'موعد التذكير',
  }) {
    final stamp = DateFormat('yyyy-MM-dd', 'en').format(DateTime.now());
    return Printing.layoutPdf(
      name: 'memos_report_$stamp.pdf',
      onLayout: (_) => build(
        memos: memos,
        typeLabel: typeLabel,
        statusLabel: statusLabel,
        periodLabel: periodLabel,
        extraLabel: extraLabel,
        dateColumnLabel: dateColumnLabel,
      ),
    );
  }

  static Future<Uint8List> build({
    required List<Memo> memos,
    required String typeLabel,
    required String statusLabel,
    String periodLabel = 'كل الفترات',
    String extraLabel = 'الكل',
    String dateColumnLabel = 'موعد التذكير',
  }) async {
    final (font, fontBold) = await _fonts();

    pw.MemoryImage? logo;
    try {
      final data = await rootBundle.load('assets/images/building.png');
      logo = pw.MemoryImage(data.buffer.asUint8List());
    } catch (_) {}

    // ─── التجميع حسب النوع (بترتيب قائمة الأنواع) ───
    final groups = <String, List<Memo>>{};
    for (final t in MemoType.all) {
      final items = memos.where((m) => m.type == t).toList();
      if (items.isNotEmpty) groups[t] = items;
    }
    final legacy = memos.where((m) => m.type == null).toList();
    if (legacy.isNotEmpty) groups['أخرى'] = legacy;

    // داخل كل نوع: الأقرب موعداً (مع الساعة) أولاً، وبدون موعد في الأخير
    for (final list in groups.values) {
      list.sort(Memo.compareByDate);
    }

    final total = memos.fold<double>(0, (s, m) => s + m.totalAmount);
    final expenseTotal = memos.fold<double>(0, (s, m) => s + m.amount);
    final sadaqahTotal = memos.fold<double>(0, (s, m) => s + m.sadaqahAmount);
    final zakatTotal = memos.fold<double>(0, (s, m) => s + m.zakatAmount);
    final hasExtras = sadaqahTotal > 0 || zakatTotal > 0;
    final doneCount = memos.where((m) => m.isDone).length;
    final overdue = memos.where((m) => _overdueDays(m) > 0).toList();
    final overdueTotal = overdue.fold<double>(0, (s, m) => s + m.totalAmount);
    final now = DateTime.now();
    final issued = '${DateFormat('yyyy/MM/dd', 'en').format(now)}'
        ' — ${MemoCalendar.hijriText(now)}';
    final showGroups = groups.length > 1;

    final pdf = pw.Document(
      title: 'تقرير المذكرات',
      author: 'Livora',
      creator: 'Livora',
    );

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 22),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        header: (ctx) =>
            ctx.pageNumber == 1 ? pw.SizedBox() : _pageHeader(typeLabel),
        footer: (ctx) => _footer(ctx, issued),
        build: (ctx) => [
          _topHeader(
            logo: logo,
            typeLabel: typeLabel,
            statusLabel: statusLabel,
            periodLabel: periodLabel,
            extraLabel: extraLabel,
            issued: issued,
          ),
          pw.SizedBox(height: 14),

          // ═══ الملخص ═══
          pw.Row(
            children: [
              _stat('عدد المذكرات', '${memos.length}',
                  sub: showGroups ? '${groups.length} أنواع' : typeLabel,
                  color: _navy),
              pw.SizedBox(width: 8),
              _stat('إجمالي المبالغ', _money(total),
                  sub: 'لكل المذكرات في التقرير', color: _gold),
              pw.SizedBox(width: 8),
              _stat('المنجزة', '$doneCount',
                  sub: 'من ${memos.length}', color: _green),
              pw.SizedBox(width: 8),
              _stat('المتأخرة', '${overdue.length}',
                  sub: _money(overdueTotal), color: _red),
            ],
          ),
          // تفصيل الإجمالي: نفقات / صدقة / زكاة
          if (hasExtras) ...[
            pw.SizedBox(height: 8),
            pw.Row(
              children: [
                _stat('النفقات', _money(expenseTotal),
                    sub: 'مبالغ المذكرات', color: _navy),
                pw.SizedBox(width: 8),
                _stat('الصدقات', _money(sadaqahTotal),
                    sub: 'المضافة للمذكرات', color: _blue),
                pw.SizedBox(width: 8),
                _stat('الزكاة', _money(zakatTotal),
                    sub: 'المضافة للمذكرات', color: _green),
              ],
            ),
          ],
          pw.SizedBox(height: 16),

          if (memos.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 40),
              child: pw.Center(
                child: pw.Text('لا توجد مذكرات مطابقة',
                    style: const pw.TextStyle(fontSize: 13, color: _muted)),
              ),
            ),

          // ═══ الجداول ═══
          for (final e in groups.entries) ...[
            if (showGroups) ...[
              _sectionTitle(e.key, e.value.length),
              pw.SizedBox(height: 6),
            ],
            _tableHeader(dateColumnLabel),
            for (int i = 0; i < e.value.length; i++) _row(i, e.value[i]),
            _subtotal(
              showGroups ? 'إجمالي ${e.key}' : 'الإجمالي',
              e.value.fold<double>(0, (s, m) => s + m.totalAmount),
              e.value.length,
            ),
            pw.SizedBox(height: 14),
          ],

          // ═══ الإجمالي العام ═══
          if (showGroups)
            pw.Container(
              padding:
                  const pw.EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: pw.BoxDecoration(
                color: _navy,
                borderRadius: pw.BorderRadius.circular(10),
              ),
              child: pw.Row(
                children: [
                  pw.Text('الإجمالي العام',
                      style: pw.TextStyle(
                          fontSize: 12,
                          color: PdfColors.white,
                          fontWeight: pw.FontWeight.bold)),
                  pw.Spacer(),
                  pw.Text('${memos.length} مذكرة',
                      style:
                          const pw.TextStyle(fontSize: 10, color: _whiteMuted)),
                  pw.SizedBox(width: 16),
                  pw.Text(_money(total),
                      style: pw.TextStyle(
                          fontSize: 13,
                          color: _gold,
                          fontWeight: pw.FontWeight.bold)),
                ],
              ),
            ),

          pw.SizedBox(height: 14),
          pw.Center(
            child: pw.Text(
              'تم إصدار هذا التقرير إلكترونياً عبر تطبيق Livora',
              style: const pw.TextStyle(fontSize: 8, color: _muted),
            ),
          ),
        ],
      ),
    );

    return pdf.save();
  }

  // ─── عناصر PDF ─────────────────────────────

  static pw.Widget _topHeader({
    required pw.MemoryImage? logo,
    required String typeLabel,
    required String statusLabel,
    required String periodLabel,
    required String extraLabel,
    required String issued,
  }) {
    pw.Widget meta(String label, String value) => pw.Row(
          mainAxisSize: pw.MainAxisSize.min,
          children: [
            pw.Text('$label: ',
                style: const pw.TextStyle(fontSize: 8.5, color: _whiteMuted)),
            pw.Text(value,
                style: pw.TextStyle(
                    fontSize: 10.5,
                    color: PdfColors.white,
                    fontWeight: pw.FontWeight.bold)),
          ],
        );

    return pw.Container(
      decoration: pw.BoxDecoration(
        color: _navy,
        borderRadius: pw.BorderRadius.circular(14),
      ),
      child: pw.Column(
        children: [
          pw.Padding(
            padding: const pw.EdgeInsets.fromLTRB(18, 16, 18, 14),
            child: pw.Row(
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
                      pw.Text('تقرير المذكرات',
                          style: pw.TextStyle(
                              fontSize: 22,
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold)),
                      pw.Text('Livora  |  مذكرات مهمة',
                          style: const pw.TextStyle(fontSize: 9, color: _gold)),
                      pw.SizedBox(height: 8),
                      pw.Wrap(
                        spacing: 18,
                        runSpacing: 2,
                        children: [
                          meta('النوع', typeLabel),
                          meta('الحالة', statusLabel),
                          meta('الفترة', periodLabel),
                          if (extraLabel != 'الكل')
                            meta('المبالغ الإضافية', extraLabel),
                          meta('تاريخ الإصدار', issued),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          pw.Container(
            height: 4,
            decoration: const pw.BoxDecoration(
              color: _gold,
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

  static pw.Widget _pageHeader(String typeLabel) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.only(bottom: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _gold, width: 1.2)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('تقرير المذكرات',
                style: pw.TextStyle(
                    fontSize: 10,
                    color: _navy,
                    fontWeight: pw.FontWeight.bold)),
            pw.Text(typeLabel,
                style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ],
        ),
      );

  static pw.Widget _footer(pw.Context ctx, String issued) => pw.Container(
        margin: const pw.EdgeInsets.only(top: 10),
        padding: const pw.EdgeInsets.only(top: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(top: pw.BorderSide(color: _border, width: 0.8)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text('Livora - مذكرات مهمة',
                style: const pw.TextStyle(fontSize: 8, color: _muted)),
            pw.Text('صفحة ${ctx.pageNumber} من ${ctx.pagesCount}',
                style: const pw.TextStyle(fontSize: 8, color: _muted)),
            pw.Text('تاريخ الإصدار: $issued',
                style: const pw.TextStyle(fontSize: 8, color: _muted)),
          ],
        ),
      );

  static pw.Widget _stat(String label, String value,
          {required String sub, required PdfColor color}) =>
      pw.Expanded(
        child: pw.Container(
          padding: const pw.EdgeInsets.fromLTRB(10, 8, 10, 8),
          decoration: pw.BoxDecoration(
            color: PdfColors.white,
            borderRadius: pw.BorderRadius.circular(10),
            border: pw.Border.all(color: _border, width: 0.8),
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
                        style: const pw.TextStyle(fontSize: 8, color: _muted)),
                    pw.Text(value,
                        style: pw.TextStyle(
                            fontSize: 11.5,
                            color: color,
                            fontWeight: pw.FontWeight.bold)),
                    pw.Text(sub,
                        maxLines: 1,
                        style:
                            const pw.TextStyle(fontSize: 7.5, color: _muted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      );

  static pw.Widget _sectionTitle(String title, int count) => pw.Container(
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: pw.BoxDecoration(
          color: _goldLight,
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: pw.Row(
          children: [
            pw.Container(width: 4, height: 14, color: _gold),
            pw.SizedBox(width: 7),
            pw.Text(title,
                style: pw.TextStyle(
                    fontSize: 12.5,
                    color: _navy,
                    fontWeight: pw.FontWeight.bold)),
            pw.Spacer(),
            pw.Text('$count مذكرة',
                style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ],
        ),
      );

  // أعمدة الجدول
  static const _cNo = 24.0;
  static const _fDetails = 5;
  static const _fAmount = 3;
  static const _fRepeat = 2;
  static const _fDate = 3;
  static const _fStatus = 3;

  static pw.Widget _tableHeader(String dateLabel) {
    pw.Widget h(String t) => pw.Text(t,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
            fontSize: 9,
            color: PdfColors.white,
            fontWeight: pw.FontWeight.bold));
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      decoration: const pw.BoxDecoration(
        color: _navy,
        borderRadius: pw.BorderRadius.only(
          topLeft: pw.Radius.circular(8),
          topRight: pw.Radius.circular(8),
        ),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(width: _cNo, child: h('#')),
          pw.Expanded(flex: _fDetails, child: h('التفاصيل')),
          pw.Expanded(flex: _fAmount, child: h('المبلغ')),
          pw.Expanded(flex: _fRepeat, child: h('التكرار')),
          pw.Expanded(flex: _fDate, child: h(dateLabel)),
          pw.Expanded(flex: _fStatus, child: h('الحالة')),
        ],
      ),
    );
  }

  static pw.Widget _row(int i, Memo m) {
    final st = _status(m);
    final r = m.remindAt;
    final details = [
      if (m.type == null) m.displayTitle,
      if (m.content.trim().isNotEmpty) m.content.trim(),
    ].join(' — ');

    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 5.5, horizontal: 6),
      decoration: pw.BoxDecoration(
        color: i.isOdd ? _zebra : PdfColors.white,
        border: const pw.Border(
          left: pw.BorderSide(color: _border, width: 0.6),
          right: pw.BorderSide(color: _border, width: 0.6),
          bottom: pw.BorderSide(color: _border, width: 0.6),
        ),
      ),
      child: pw.Row(
        crossAxisAlignment: pw.CrossAxisAlignment.center,
        children: [
          pw.SizedBox(
            width: _cNo,
            child: pw.Text('${i + 1}',
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ),
          pw.Expanded(
            flex: _fDetails,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                pw.Text(details.isEmpty ? '—' : details,
                    maxLines: 3,
                    style: const pw.TextStyle(fontSize: 9.5, color: _text)),
                if (m.priority != MemoPriority.normal)
                  pw.Text(m.priority,
                      style: pw.TextStyle(
                          fontSize: 8,
                          color:
                              m.priority == MemoPriority.urgent ? _red : _amber,
                          fontWeight: pw.FontWeight.bold)),
              ],
            ),
          ),
          pw.Expanded(
            flex: _fAmount,
            child: pw.Column(
              children: [
                pw.Text(m.amount > 0 ? _money(m.amount) : '—',
                    textAlign: pw.TextAlign.center,
                    style: pw.TextStyle(
                        fontSize: 9.5,
                        color: _text,
                        fontWeight: pw.FontWeight.bold)),
                if (m.sadaqahAmount > 0)
                  pw.Text('صدقة: ${_money(m.sadaqahAmount)}',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 8, color: _blue)),
                if (m.zakatAmount > 0)
                  pw.Text('زكاة: ${_money(m.zakatAmount)}',
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 8, color: _green)),
              ],
            ),
          ),
          pw.Expanded(
            flex: _fRepeat,
            child: pw.Text(
                m.repeat == MemoRepeat.none ? '—' : MemoRepeat.label(m.repeat),
                textAlign: pw.TextAlign.center,
                style: const pw.TextStyle(fontSize: 9, color: _text)),
          ),
          pw.Expanded(
            flex: _fDate,
            child: pw.Column(
              children: [
                pw.Text(r == null ? '—' : MemoCalendar.format(r, m.calendar),
                    textAlign: pw.TextAlign.center,
                    style: const pw.TextStyle(fontSize: 9, color: _text)),
                // التاريخ بالتقويم الآخر
                if (r != null)
                  pw.Text(MemoCalendar.formatOther(r, m.calendar),
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 7.5, color: _muted)),
                if (r != null && m.hasRemindTime)
                  pw.Text(_time(r),
                      textAlign: pw.TextAlign.center,
                      style: const pw.TextStyle(fontSize: 8, color: _muted)),
              ],
            ),
          ),
          pw.Expanded(
            flex: _fStatus,
            child: pw.Center(
              child: pw.Container(
                padding:
                    const pw.EdgeInsets.symmetric(horizontal: 8, vertical: 1.5),
                decoration: pw.BoxDecoration(
                  color: st.bg,
                  borderRadius: pw.BorderRadius.circular(10),
                ),
                child: pw.Text(st.text,
                    style: pw.TextStyle(
                        fontSize: 8,
                        color: st.color,
                        fontWeight: pw.FontWeight.bold)),
              ),
            ),
          ),
        ],
      ),
    );
  }

  static pw.Widget _subtotal(String label, double sum, int count) {
    final style = pw.TextStyle(
        fontSize: 9.5, color: _navy, fontWeight: pw.FontWeight.bold);
    return pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      decoration: const pw.BoxDecoration(
        color: _navySoft,
        borderRadius: pw.BorderRadius.only(
          bottomLeft: pw.Radius.circular(8),
          bottomRight: pw.Radius.circular(8),
        ),
      ),
      child: pw.Row(
        children: [
          pw.SizedBox(width: _cNo),
          pw.Expanded(flex: _fDetails, child: pw.Text(label, style: style)),
          pw.Expanded(
              flex: _fAmount,
              child: pw.Text(_money(sum),
                  textAlign: pw.TextAlign.center, style: style)),
          pw.Expanded(
              flex: _fRepeat + _fDate + _fStatus,
              child: pw.Text('$count مذكرة',
                  textAlign: pw.TextAlign.center,
                  style: const pw.TextStyle(fontSize: 9, color: _muted))),
        ],
      ),
    );
  }
}
