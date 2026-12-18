import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/reports/data/report_data.dart';
import 'package:liver/features/reports/services/reports_excel.dart';
import 'package:liver/features/reports/services/reports_pdf.dart';

/// صيغة التصدير
enum ReportFormat {
  pdf('تصدير PDF', 'تقرير منسّق جاهز للطباعة والمشاركة',
      Icons.picture_as_pdf_rounded, Color(0xFFB91C1C)),
  excel('تصدير Excel', 'جداول قابلة للتعديل والفرز والحساب',
      Icons.table_view_rounded, Color(0xFF15803D));

  const ReportFormat(this.label, this.hint, this.icon, this.color);
  final String label;
  final String hint;
  final IconData icon;
  final Color color;
}

/// ═════════════════════════════════════════════════════════════
///  قسم إصدار التقارير — زرّان (PDF / Excel)
///  عند الضغط يختار المستخدم القسم: الكل (ما عدا العقارات والتنبيهات المهمة)
///  أو المصروفات أو الصيانة أو المهام والملاحظات
/// ═════════════════════════════════════════════════════════════
class ReportsPage extends StatefulWidget {
  const ReportsPage({super.key});

  @override
  State<ReportsPage> createState() => _ReportsPageState();
}

class _ReportsPageState extends State<ReportsPage> {
  /// الصيغة الجاري تصديرها (null = لا يوجد تصدير)
  ReportFormat? _busy;

  Future<void> _start(ReportFormat format) async {
    if (_busy != null) return;
    final scope = await _pickScope(format);
    if (scope == null || !mounted) return;

    setState(() => _busy = format);
    try {
      final data = await ReportData.load(scope);
      if (!mounted) return;

      if (data.isEmpty) {
        showAppSnack(context, 'لا توجد بيانات للتصدير في ${scope.label}',
            color: Colors.orange.shade800);
        return;
      }

      switch (format) {
        case ReportFormat.pdf:
          await ReportsPdf.printReport(data);
          break;
        case ReportFormat.excel:
          final path = await ReportsExcel.export(data);
          if (!mounted) return;
          showAppSnack(
            context,
            kIsWeb || path == null
                ? 'تم تنزيل ملف Excel بنجاح'
                : 'تم إنشاء ملف Excel بنجاح\n$path',
            color: Colors.green.shade700,
          );
          break;
      }
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر إصدار التقرير: $e',
            color: Colors.red.shade700);
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  /// نافذة اختيار القسم
  Future<ReportScope?> _pickScope(ReportFormat format) {
    return showModalBottomSheet<ReportScope>(
      context: context,
      backgroundColor: AppColors.whiteBg,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 5,
                        decoration: BoxDecoration(
                          color: AppColors.borderGray,
                          borderRadius: BorderRadius.circular(3),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Row(
                      children: [
                        Icon(format.icon, color: format.color),
                        const SizedBox(width: 8),
                        Text(format.label,
                            style: const TextStyle(
                                color: AppColors.textDark,
                                fontSize: 17,
                                fontWeight: FontWeight.w800)),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text('اختر القسم الذي تريد إصدار تقريره',
                        style: TextStyle(color: AppColors.textSub)),
                    const SizedBox(height: 14),
                    for (final s in ReportScope.values) ...[
                      _scopeTile(ctx, s),
                      const SizedBox(height: 10),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _scopeTile(BuildContext ctx, ReportScope s) {
    final isAll = s == ReportScope.all;
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      color: isAll ? const Color(0xFFFAF4E3) : null,
      onTap: () => Navigator.of(ctx).pop(s),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: s.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(s.emoji, style: const TextStyle(fontSize: 22)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(s.label,
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 15,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 2),
                Text(s.description,
                    style: const TextStyle(
                        color: AppColors.textSub, fontSize: 12.5)),
              ],
            ),
          ),
          const Icon(Icons.chevron_left_rounded, color: AppColors.textHint),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(title: const Text('إصدار التقارير')),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 18, 16, 32),
          children: [
            PageWidth(
              maxWidth: 720,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _intro(),
                  const SizedBox(height: 18),
                  for (final f in ReportFormat.values) ...[
                    _formatButton(f),
                    const SizedBox(height: 14),
                  ],
                  const SizedBox(height: 6),
                  const Text(
                    'التقارير تشمل: المصروفات، الصيانة، المهام والملاحظات.\n'
                    'قسم العقارات والتنبيهات المهمة لهما تقاريرهما داخل أقسامهما.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.textHint, fontSize: 12, height: 1.7),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _intro() => AppCard(
        child: Row(
          children: [
            Container(
              width: 52,
              height: 52,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: AppColors.navyDark,
                borderRadius: BorderRadius.circular(14),
              ),
              child: const Text('📑', style: TextStyle(fontSize: 26)),
            ),
            const SizedBox(width: 14),
            const Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('إصدار التقارير',
                      style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)),
                  SizedBox(height: 4),
                  Text('اختر صيغة التقرير، ثم حدد القسم المطلوب',
                      style: TextStyle(color: AppColors.textSub)),
                ],
              ),
            ),
          ],
        ),
      );

  Widget _formatButton(ReportFormat f) {
    final loading = _busy == f;
    final disabled = _busy != null && !loading;
    return Opacity(
      opacity: disabled ? 0.5 : 1,
      child: Material(
        color: f.color,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: _busy == null ? () => _start(f) : null,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
            child: Row(
              children: [
                Container(
                  width: 54,
                  height: 54,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: loading
                      ? const SizedBox(
                          width: 26,
                          height: 26,
                          child: CircularProgressIndicator(
                              strokeWidth: 3, color: Colors.white),
                        )
                      : Icon(f.icon, color: Colors.white, size: 30),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(loading ? 'جاري إصدار التقرير...' : f.label,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 3),
                      Text(f.hint,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 13)),
                    ],
                  ),
                ),
                const Icon(Icons.chevron_left_rounded,
                    color: Colors.white, size: 28),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
