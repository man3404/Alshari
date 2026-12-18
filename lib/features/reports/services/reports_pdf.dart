import 'dart:typed_data';

import 'package:flutter/services.dart' show rootBundle;
import 'package:intl/intl.dart' hide TextDirection;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import 'package:liver/core/utils/contract_dates.dart';
import 'package:liver/features/expenses/data/expense.dart';
import 'package:liver/features/reports/data/report_data.dart';
import 'package:liver/features/tasks/data/task_models.dart';

/// ═════════════════════════════════════════════════════════════
///  تقرير PDF للأقسام (المصروفات / الصيانة / المهام والملاحظات / الكل)
///    await ReportsPdf.printReport(data);
/// ═════════════════════════════════════════════════════════════
class ReportsPdf {
  ReportsPdf._();

  // ─── ألوان الهوية (نفس تقرير المذكرات وعقد الإيجار) ───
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
  static const _greenBg = PdfColor.fromInt(0xFFDCFCE7);
  static const _red = PdfColor.fromInt(0xFFB91C1C);
  static const _redBg = PdfColor.fromInt(0xFFFEE2E2);
  static const _amber = PdfColor.fromInt(0xFFB45309);
  static const _amberBg = PdfColor.fromInt(0xFFFEF3C7);
  static const _blue = PdfColor.fromInt(0xFF1D4ED8);
  static const _slate = PdfColor.fromInt(0xFF64748B);
  static const _slateBg = PdfColor.fromInt(0xFFF1F5F9);
  static const _orange = PdfColor.fromInt(0xFFEA580C);

  // ─── أدوات ───
  static String _money(num v) =>
      '${NumberFormat('#,##0.##', 'en').format(v)} ر.س';
  static String _date(DateTime? d) =>
      d == null ? '—' : DateFormat('yyyy/MM/dd', 'en').format(d);
  static String _or(String s) => s.trim().isEmpty ? '—' : s.trim();

  // ─── الخطوط ───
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

  static String fileName(ReportData data) {
    final stamp = DateFormat('yyyy-MM-dd_HH-mm', 'en').format(data.issuedAt);
    return 'livora_report_${data.scope.name}_$stamp.pdf';
  }

  /// يفتح نافذة المعاينة (طباعة + حفظ + مشاركة PDF)
  static Future<void> printReport(ReportData data) => Printing.layoutPdf(
        name: fileName(data),
        onLayout: (_) => build(data),
      );

  static Future<Uint8List> build(ReportData data) async {
    final (font, fontBold) = await _fonts();

    pw.MemoryImage? logo;
    try {
      final img = await rootBundle.load('assets/images/building.png');
      logo = pw.MemoryImage(img.buffer.asUint8List());
    } catch (_) {}

    final now = data.issuedAt;
    final issued = '${_date(now)} — ${ContractDates.hijriString(now)} هـ';
    final title = data.scope == ReportScope.all
        ? 'التقرير الشامل'
        : 'تقرير ${data.scope.sectionsText}';

    final pdf = pw.Document(title: title, author: 'Livora', creator: 'Livora');

    pdf.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        margin: const pw.EdgeInsets.fromLTRB(28, 26, 28, 22),
        textDirection: pw.TextDirection.rtl,
        theme: pw.ThemeData.withFont(base: font, bold: fontBold),
        header: (ctx) =>
            ctx.pageNumber == 1 ? pw.SizedBox() : _pageHeader(title),
        footer: (ctx) => _footer(ctx, issued),
        build: (ctx) => [
          _topHeader(logo: logo, title: title, data: data, issued: issued),
          pw.SizedBox(height: 14),
          _summary(data),
          pw.SizedBox(height: 18),
          if (data.isEmpty)
            pw.Padding(
              padding: const pw.EdgeInsets.symmetric(vertical: 40),
              child: pw.Center(
                child: pw.Text('لا توجد بيانات في القسم المختار',
                    style: const pw.TextStyle(fontSize: 13, color: _muted)),
              ),
            ),
          if (data.scope.hasExpenses) ..._expensesSection(data),
          if (data.scope.hasMaintenance) ..._maintenanceSection(data),
          if (data.scope.hasTasks) ..._tasksSection(data),
          pw.SizedBox(height: 10),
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

  // ═════════════════════════════════════════════════════════════
  //  الملخص
  // ═════════════════════════════════════════════════════════════
  static pw.Widget _summary(ReportData d) {
    final stats = <pw.Widget>[
      if (d.scope.hasExpenses) ...[
        _stat('إجمالي المصروفات', _money(d.expensesTotal),
            sub: '${d.expenses.length} مصروف', color: _gold),
      ],
      if (d.scope.hasMaintenance) ...[
        _stat('طلبات الصيانة', '${d.requests.length}',
            sub: '${d.contacts.length} جهة اتصال', color: _orange),
      ],
      if (d.scope.hasTasks) ...[
        _stat('المهام المفتوحة', '${d.openTasks.length}',
            sub: 'منها ${d.overdueTasks} متأخرة', color: _red),
        _stat('المهام المنجزة', '${d.doneTasks.length}',
            sub: '${d.notes.length} ملاحظة', color: _green),
      ],
    ];
    return pw.Row(
      children: [
        for (int i = 0; i < stats.length; i++) ...[
          if (i > 0) pw.SizedBox(width: 8),
          stats[i],
        ],
      ],
    );
  }

  // ═════════════════════════════════════════════════════════════
  //  المصروفات
  // ═════════════════════════════════════════════════════════════
  static List<pw.Widget> _expensesSection(ReportData d) {
    if (d.expenses.isEmpty) {
      return [
        _sectionTitle('المصروفات', '0 مصروف'),
        _emptyLine('لا توجد مصروفات مسجلة'),
      ];
    }
    final total = d.expensesTotal;
    final byCat = d.expensesByCategory;

    return [
      _sectionTitle('المصروفات', '${d.expenses.length} مصروف'),
      pw.SizedBox(height: 6),

      // توزيع حسب التصنيف
      _subTitle('التوزيع حسب التصنيف'),
      ..._table(
        cols: const [('التصنيف', 4), ('العدد', 2), ('الإجمالي', 3), ('النسبة', 2)],
        rows: [
          for (final c in byCat)
            [
              _cell(c.category.label, bold: true),
              _cell('${c.count}', center: true),
              _cell(_money(c.total), center: true, bold: true),
              _cell(
                  total > 0
                      ? '${(c.total / total * 100).toStringAsFixed(1)}%'
                      : '—',
                  center: true),
            ],
        ],
        footer: ('الإجمالي', _money(total), '${d.expenses.length} مصروف'),
      ),
      pw.SizedBox(height: 12),

      // السجل التفصيلي
      _subTitle('سجل المصروفات'),
      ..._table(
        cols: const [
          ('التاريخ', 3),
          ('الوصف', 5),
          ('التصنيف', 3),
          ('العقار', 3),
          ('الدفع', 2),
          ('المبلغ', 3),
        ],
        rows: [
          for (final e in d.expenses)
            [
              _cell(_date(e.date), center: true),
              _cell(
                  [
                    e.displayTitle,
                    if (e.vendor.trim().isNotEmpty) 'المورد: ${e.vendor.trim()}',
                    if (e.note.trim().isNotEmpty) e.note.trim(),
                  ].join(' — '),
                  maxLines: 3),
              _cell(e.categoryInfo.label, center: true),
              _cell(_or(e.propertyName ?? ''), center: true),
              _cell(expensePaymentMethods[e.paymentMethod] ?? '—',
                  center: true),
              _cell(_money(e.amount), center: true, bold: true),
            ],
        ],
        footer: ('الإجمالي', _money(total), '${d.expenses.length} مصروف'),
        footerValueCol: 5,
      ),
      pw.SizedBox(height: 18),
    ];
  }

  // ═════════════════════════════════════════════════════════════
  //  الصيانة
  // ═════════════════════════════════════════════════════════════
  static List<pw.Widget> _maintenanceSection(ReportData d) {
    final out = <pw.Widget>[
      _sectionTitle('الصيانة',
          '${d.requests.length} طلب • ${d.contacts.length} جهة اتصال'),
      pw.SizedBox(height: 6),
      _subTitle('طلبات الصيانة'),
    ];

    if (d.requests.isEmpty) {
      out.add(_emptyLine('لا توجد طلبات صيانة مرسلة'));
    } else {
      out.addAll(_table(
        cols: const [
          ('التاريخ', 3),
          ('صاحب المهنة', 4),
          ('العقار / الموقع', 4),
          ('الوصف', 6),
          ('الاستعجال', 2),
        ],
        rows: [
          for (final r in d.requests)
            [
              _cell(_date(r.sentAt), center: true),
              _cell(
                  [
                    r.professionalName,
                    if (r.professionLabel.isNotEmpty) r.professionLabel,
                  ].join(' — '),
                  maxLines: 2),
              _cell(
                  _or([
                    r.request.propertyName,
                    r.request.unit,
                  ].where((s) => s.trim().isNotEmpty).join(' — ')),
                  maxLines: 2),
              _cell(
                  [
                    r.request.description,
                    if (r.request.preferredTime.trim().isNotEmpty)
                      'الوقت المناسب: ${r.request.preferredTime.trim()}',
                  ].join(' — '),
                  maxLines: 4),
              _badgeCell(r.request.urgencyLabel, _urgency(r.request.urgency)),
            ],
        ],
      ));
    }

    out
      ..add(pw.SizedBox(height: 12))
      ..add(_subTitle('جهات الاتصال (أصحاب المهن)'));

    if (d.contacts.isEmpty) {
      out.add(_emptyLine('لا توجد جهات اتصال محفوظة'));
    } else {
      out.addAll(_table(
        cols: const [
          ('الاسم', 4),
          ('المهنة', 3),
          ('الجوال', 3),
          ('المدينة', 3),
          ('ملاحظات', 5),
        ],
        rows: [
          for (final c in d.contacts)
            [
              _cell('${c.name}${c.isFavorite ? ' (مفضلة)' : ''}',
                  bold: true),
              _cell(c.professionInfo.label, center: true),
              _cell(_or(c.phone.isNotEmpty ? c.phone : c.whatsapp),
                  center: true),
              _cell(_or(c.city), center: true),
              _cell(_or(c.notes), maxLines: 3),
            ],
        ],
      ));
    }
    out.add(pw.SizedBox(height: 18));
    return out;
  }

  static ({PdfColor color, PdfColor bg}) _urgency(String u) => switch (u) {
        'emergency' => (color: _red, bg: _redBg),
        'urgent' => (color: _amber, bg: _amberBg),
        _ => (color: _green, bg: _greenBg),
      };

  // ═════════════════════════════════════════════════════════════
  //  المهام والملاحظات
  // ═════════════════════════════════════════════════════════════
  static List<pw.Widget> _tasksSection(ReportData d) {
    final out = <pw.Widget>[
      _sectionTitle('المهام والملاحظات',
          '${d.tasks.length} مهمة • ${d.notes.length} ملاحظة'),
      pw.SizedBox(height: 6),
      _subTitle('المهام'),
    ];

    if (d.tasks.isEmpty) {
      out.add(_emptyLine('لا توجد مهام'));
    } else {
      out.addAll(_table(
        cols: const [
          ('المهمة', 6),
          ('العقار', 3),
          ('الموعد', 3),
          ('الأولوية', 2),
          ('التكرار', 2),
          ('الحالة', 3),
        ],
        rows: [
          for (final t in d.tasks)
            [
              _cell(
                  [
                    t.title,
                    if (t.details.trim().isNotEmpty) t.details.trim(),
                  ].join(' — '),
                  maxLines: 3,
                  bold: !t.isDone),
              _cell(_or(t.propertyName ?? ''), center: true),
              _cell(_date(t.dueDate), center: true),
              _cell(t.priority.label,
                  center: true,
                  color: t.priority == TaskPriority.high ? _red : _text),
              _cell(t.repeat.isRecurring ? t.repeat.label : '—',
                  center: true),
              _badgeCell(ReportData.taskStatus(t), _taskColors(t)),
            ],
        ],
      ));
    }

    out
      ..add(pw.SizedBox(height: 12))
      ..add(_subTitle('الملاحظات'));

    if (d.notes.isEmpty) {
      out.add(_emptyLine('لا توجد ملاحظات'));
    } else {
      out.addAll(_table(
        cols: const [('العنوان', 4), ('المحتوى', 10), ('آخر تعديل', 3)],
        rows: [
          for (final n in d.notes)
            [
              _cell('${n.isPinned ? '(مثبتة) ' : ''}${_or(n.title)}',
                  bold: true, maxLines: 2),
              _cell(_or(n.body), maxLines: 8),
              _cell(_date(n.updatedAt), center: true),
            ],
        ],
      ));
    }
    out.add(pw.SizedBox(height: 18));
    return out;
  }

  static ({PdfColor color, PdfColor bg}) _taskColors(TaskItem t) {
    if (t.isDone) return (color: _green, bg: _greenBg);
    if (t.isOverdue) return (color: _red, bg: _redBg);
    if (t.isToday) return (color: _amber, bg: _amberBg);
    if (t.dueDate == null) return (color: _blue, bg: _slateBg);
    return (color: _slate, bg: _slateBg);
  }

  // ═════════════════════════════════════════════════════════════
  //  عناصر مشتركة
  // ═════════════════════════════════════════════════════════════
  static const _cNo = 22.0;

  /// جدول مرن: رأس + صفوف متناوبة + سطر إجمالي اختياري
  /// footer = (العنوان، القيمة، نص العدد)
  static List<pw.Widget> _table({
    required List<(String, int)> cols,
    required List<List<pw.Widget>> rows,
    (String, String, String)? footer,
    int footerValueCol = 2,
  }) {
    pw.Widget h(String t) => pw.Text(t,
        textAlign: pw.TextAlign.center,
        style: pw.TextStyle(
            fontSize: 9,
            color: PdfColors.white,
            fontWeight: pw.FontWeight.bold));

    final header = pw.Container(
      padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
      decoration: const pw.BoxDecoration(
        color: _navy,
        borderRadius: pw.BorderRadius.only(
          topLeft: pw.Radius.circular(8),
          topRight: pw.Radius.circular(8),
        ),
      ),
      child: pw.Row(children: [
        pw.SizedBox(width: _cNo, child: h('#')),
        for (final c in cols) pw.Expanded(flex: c.$2, child: h(c.$1)),
      ]),
    );

    final body = <pw.Widget>[
      for (int i = 0; i < rows.length; i++)
        pw.Container(
          padding: const pw.EdgeInsets.symmetric(vertical: 5, horizontal: 6),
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
                    style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
              ),
              for (int c = 0; c < cols.length; c++)
                pw.Expanded(
                  flex: cols[c].$2,
                  child: pw.Padding(
                    padding: const pw.EdgeInsets.symmetric(horizontal: 2),
                    child: rows[i][c],
                  ),
                ),
            ],
          ),
        ),
    ];

    pw.Widget? foot;
    if (footer != null) {
      final style = pw.TextStyle(
          fontSize: 9.5, color: _navy, fontWeight: pw.FontWeight.bold);
      final beforeFlex =
          cols.take(footerValueCol).fold<int>(0, (s, c) => s + c.$2);
      final valueFlex = cols[footerValueCol].$2;
      final afterFlex =
          cols.skip(footerValueCol + 1).fold<int>(0, (s, c) => s + c.$2);
      foot = pw.Container(
        padding: const pw.EdgeInsets.symmetric(vertical: 7, horizontal: 6),
        decoration: const pw.BoxDecoration(
          color: _navySoft,
          borderRadius: pw.BorderRadius.only(
            bottomLeft: pw.Radius.circular(8),
            bottomRight: pw.Radius.circular(8),
          ),
        ),
        child: pw.Row(children: [
          pw.SizedBox(width: _cNo),
          pw.Expanded(
            flex: beforeFlex,
            child: pw.Row(children: [
              pw.Text(footer.$1, style: style),
              pw.SizedBox(width: 10),
              pw.Text(footer.$3,
                  style: const pw.TextStyle(fontSize: 8.5, color: _muted)),
            ]),
          ),
          pw.Expanded(
            flex: valueFlex,
            child: pw.Text(footer.$2,
                textAlign: pw.TextAlign.center, style: style),
          ),
          if (afterFlex > 0) pw.Expanded(flex: afterFlex, child: pw.SizedBox()),
        ]),
      );
    }

    return [header, ...body, if (foot != null) foot];
  }

  static pw.Widget _cell(String t,
          {bool center = false,
          bool bold = false,
          int maxLines = 2,
          PdfColor color = _text}) =>
      pw.Text(t,
          maxLines: maxLines,
          textAlign: center ? pw.TextAlign.center : pw.TextAlign.right,
          style: pw.TextStyle(
              fontSize: 9,
              color: color,
              fontWeight: bold ? pw.FontWeight.bold : pw.FontWeight.normal));

  static pw.Widget _badgeCell(
          String t, ({PdfColor color, PdfColor bg}) c) =>
      pw.Center(
        child: pw.Container(
          padding: const pw.EdgeInsets.symmetric(horizontal: 7, vertical: 1.5),
          decoration: pw.BoxDecoration(
            color: c.bg,
            borderRadius: pw.BorderRadius.circular(10),
          ),
          child: pw.Text(t,
              style: pw.TextStyle(
                  fontSize: 8, color: c.color, fontWeight: pw.FontWeight.bold)),
        ),
      );

  static pw.Widget _emptyLine(String t) => pw.Container(
        alignment: pw.Alignment.center,
        padding: const pw.EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        margin: const pw.EdgeInsets.only(bottom: 6),
        decoration: pw.BoxDecoration(
          color: _slateBg,
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: pw.Text(t,
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 9.5, color: _muted)),
      );

  static pw.Widget _topHeader({
    required pw.MemoryImage? logo,
    required String title,
    required ReportData data,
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
                      pw.Text(title,
                          style: pw.TextStyle(
                              fontSize: 22,
                              color: PdfColors.white,
                              fontWeight: pw.FontWeight.bold)),
                      pw.Text('Livora  |  إصدار التقارير',
                          style: const pw.TextStyle(fontSize: 9, color: _gold)),
                      pw.SizedBox(height: 8),
                      pw.Wrap(
                        spacing: 18,
                        runSpacing: 2,
                        children: [
                          meta('الأقسام', data.scope.sectionsText),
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

  static pw.Widget _pageHeader(String title) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 12),
        padding: const pw.EdgeInsets.only(bottom: 6),
        decoration: const pw.BoxDecoration(
          border: pw.Border(bottom: pw.BorderSide(color: _gold, width: 1.2)),
        ),
        child: pw.Row(
          mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
          children: [
            pw.Text(title,
                style: pw.TextStyle(
                    fontSize: 10,
                    color: _navy,
                    fontWeight: pw.FontWeight.bold)),
            pw.Text('Livora',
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
            pw.Text('Livora - إصدار التقارير',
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

  static pw.Widget _sectionTitle(String title, String count) => pw.Container(
        margin: const pw.EdgeInsets.only(bottom: 4),
        padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: pw.BoxDecoration(
          color: _goldLight,
          borderRadius: pw.BorderRadius.circular(8),
        ),
        child: pw.Row(
          children: [
            pw.Container(width: 4, height: 16, color: _gold),
            pw.SizedBox(width: 7),
            pw.Text(title,
                style: pw.TextStyle(
                    fontSize: 14,
                    color: _navy,
                    fontWeight: pw.FontWeight.bold)),
            pw.Spacer(),
            pw.Text(count,
                style: const pw.TextStyle(fontSize: 9, color: _muted)),
          ],
        ),
      );

  static pw.Widget _subTitle(String t) => pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 5, top: 2),
        child: pw.Text(t,
            style: pw.TextStyle(
                fontSize: 11, color: _navy, fontWeight: pw.FontWeight.bold)),
      );
}

