import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat, NumberFormat;

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/features/memos/data/memos_repository.dart';
import 'package:liver/features/memos/pages/memo_form_page.dart';
import 'package:liver/features/memos/services/memo_alarm_service.dart';
import 'package:liver/features/memos/services/memos_report_pdf.dart';

/// قسم "مذكرات مهمة"
class MemosPage extends StatefulWidget {
  const MemosPage({super.key});

  @override
  State<MemosPage> createState() => _MemosPageState();
}

class _MemosPageState extends State<MemosPage> {
  late final Stream<List<Memo>> _stream = MemosRepository.watchAll();

  /// سجل المنجزة (كل إنجاز محفوظ بتاريخه)
  late final Stream<List<CompletionRecord>> _doneStream =
      MemosRepository.watchCompletions();
  List<CompletionRecord> _completions = const [];

  static const _months = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', //
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  final _searchCtrl = TextEditingController();
  String _query = '';

  static const _all = 'الكل';
  static const _pending = 'غير منجزة';
  static const _done = 'المنجزة';
  static const _pinned = 'المثبتة';
  static const _filters = [
    _all,
    _pending,
    _done,
    _pinned,
    MemoPriority.urgent,
    MemoPriority.important,
  ];
  String _filter = _all;

  static const _slate = Color(0xFF64748B);

  /// تحديث العدّادات (خاصة اليومي بالساعات والدقائق)
  Timer? _ticker;

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(seconds: 30), (_) {
      if (mounted) setState(() {});
    });
    // حالات "تم / تأجيل" التي ضُغطت والتطبيق مغلق بدون إنترنت
    MemoAlarmService.flushStatusQueue();
    // إعادة جدولة المنبهات على هذا الجهاز (مثلاً بعد إعادة تثبيت التطبيق)
    MemosRepository.syncAlarms();
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _searchCtrl.dispose();
    super.dispose();
  }

  // ─── أدوات ────────────────────────────────
  static Color priorityColor(String p) {
    switch (p) {
      case MemoPriority.urgent:
        return FormColors.red;
      case MemoPriority.important:
        return FormColors.amber;
      default:
        return _slate;
    }
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  String _fmt(DateTime d) => DateFormat('yyyy/MM/dd', 'en').format(d);

  String _money(num v) => '${NumberFormat('#,##0.##', 'en').format(v)} ر.س';

  List<Memo> _apply(List<Memo> all) {
    final q = _query.trim();
    return all.where((m) {
      final okFilter = switch (_filter) {
        _pending => !m.isDone,
        _done => m.isDone,
        _pinned => m.pinned,
        MemoPriority.urgent => m.priority == MemoPriority.urgent,
        MemoPriority.important => m.priority == MemoPriority.important,
        _ => true,
      };
      final okQuery =
          q.isEmpty || m.displayTitle.contains(q) || m.content.contains(q);
      return okFilter && okQuery;
    }).toList();
  }

  void _snack(String msg, Color color) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(msg,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
      ));
  }

  void _openForm([Memo? memo]) => Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => MemoFormPage(memo: memo)),
      );

  Future<void> _togglePin(Memo m) async {
    try {
      await MemosRepository.setPinned(m.id, !m.pinned);
    } catch (e) {
      if (mounted) _snack('خطأ: $e', FormColors.red);
    }
  }

  // ══════════════════════════════════════════
  //  طباعة تقرير: حسب النوع أو الكل
  // ══════════════════════════════════════════
  static const _allTypes = 'كل الأنواع';
  static const _statusAll = 'الكل';

  Future<void> _openPrintSheet(List<Memo> all) async {
    // المنجزة تُطبع من سجل الإنجازات (التاريخ = تاريخ الإنجاز)
    final doneMemos = _completions.map((c) => c.toReportMemo()).toList();
    if (all.isEmpty && doneMemos.isEmpty) {
      _snack('لا توجد مذكرات للطباعة', AppColors.navyDark);
      return;
    }

    // الأنواع الموجودة فعلاً فقط
    final types = [
      _allTypes,
      ...MemoType.all.where((t) =>
          all.any((m) => m.type == t) || doneMemos.any((m) => m.type == t)),
    ];
    const statuses = [_statusAll, _pending, _done];

    String type = _allTypes;
    String status = _statusAll;

    // ── الفترة: حسب موعد التذكير (أو تاريخ الإضافة إن لم يوجد موعد) ──
    const pAll = 'كل الفترات';
    const pThisMonth = 'هذا الشهر';
    const pLastMonth = 'الشهر الماضي';
    const pThisYear = 'هذه السنة';
    const pCustom = 'من تاريخ إلى تاريخ';
    const periods = [pAll, pThisMonth, pLastMonth, pThisYear, pCustom];
    String period = pAll;
    final t0 = _today;
    DateTime customFrom = DateTime(t0.year, t0.month, 1);
    DateTime customTo = DateTime(t0.year, t0.month + 1, 0);

    (DateTime?, DateTime?) range() => switch (period) {
          pThisMonth => (
              DateTime(t0.year, t0.month, 1),
              DateTime(t0.year, t0.month + 1, 0)
            ),
          pLastMonth => (
              DateTime(t0.year, t0.month - 1, 1),
              DateTime(t0.year, t0.month, 0)
            ),
          pThisYear => (DateTime(t0.year, 1, 1), DateTime(t0.year, 12, 31)),
          pCustom => (customFrom, customTo),
          _ => (null, null),
        };

    String periodLabel() {
      final (from, to) = range();
      if (from == null || to == null) return pAll;
      return 'من ${_fmt(from)} إلى ${_fmt(to)}';
    }

    // ── فرز المبالغ الإضافية (صدقة / زكاة) ──
    const xAll = 'الكل';
    const xSadaqah = 'فيها صدقة';
    const xZakat = 'فيها زكاة';
    const xAny = 'صدقة أو زكاة';
    const extras = [xAll, xSadaqah, xZakat, xAny];
    String extra = xAll;

    bool okExtra(Memo m) => switch (extra) {
          xSadaqah => m.sadaqahAmount > 0,
          xZakat => m.zakatAmount > 0,
          xAny => m.hasExtraAmounts,
          _ => true,
        };

    DateTime? memoDate(Memo m) {
      final d = m.remindAt ?? m.createdAt;
      return d == null ? null : DateTime(d.year, d.month, d.day);
    }

    List<Memo> pick() {
      final (from, to) = range();
      final source = status == _done ? doneMemos : all;
      return source.where((m) {
        final okType = type == _allTypes || m.type == type;
        final okStatus = status == _statusAll || status == _done || !m.isDone;
        var okDate = true;
        if (from != null && to != null) {
          final d = memoDate(m);
          okDate = d != null && !d.isBefore(from) && !d.isAfter(to);
        }
        return okType && okStatus && okDate && okExtra(m);
      }).toList();
    }

    Future<DateTime?> pickDate(BuildContext ctx, DateTime initial) =>
        showDatePicker(
          context: ctx,
          initialDate: initial,
          firstDate: DateTime(2000),
          lastDate: DateTime(2100),
          locale: const Locale('ar', 'SA'),
        );

    Widget dateBox(String label, DateTime value, VoidCallback onTap) =>
        Expanded(
          child: Material(
            color: FormColors.field,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTap,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.goldPrimary),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.event_rounded,
                        size: 20, color: AppColors.goldPrimary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(label,
                              style: const TextStyle(
                                  color: AppColors.textSub, fontSize: 11)),
                          Text(_fmt(value),
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  color: AppColors.textDark,
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

    Widget chips(List<String> options, String selected,
            void Function(String) onTap) =>
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final o in options)
              ChoiceChip(
                label: Text(o),
                selected: selected == o,
                onSelected: (_) => onTap(o),
                showCheckmark: false,
                avatar: o == _allTypes || !MemoType.all.contains(o)
                    ? null
                    : Icon(memoTypeIcon(o),
                        size: 16,
                        color: selected == o
                            ? Colors.white
                            : AppColors.goldPrimary),
                selectedColor: AppColors.navyDark,
                backgroundColor: AppColors.whiteCard,
                side: BorderSide(
                    color: selected == o
                        ? AppColors.navyDark
                        : AppColors.borderGray),
                labelStyle: TextStyle(
                  color: selected == o ? Colors.white : AppColors.textBody,
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(20)),
              ),
          ],
        );

    final result = await showModalBottomSheet<
        (List<Memo>, String, String, String, String)>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) {
          final list = pick();
          final sum = list.fold<double>(0, (s, m) => s + m.totalAmount);
          final sadaqahSum =
              list.fold<double>(0, (s, m) => s + m.sadaqahAmount);
          final zakatSum = list.fold<double>(0, (s, m) => s + m.zakatAmount);
          final summary = list.isEmpty
              ? 'لا توجد مذكرات مطابقة'
              : [
                  'سيُطبع ${list.length} مذكرة — الإجمالي ${_money(sum)}',
                  if (sadaqahSum > 0 && extra != xZakat)
                    'الصدقات: ${_money(sadaqahSum)}',
                  if (zakatSum > 0 && extra != xSadaqah)
                    'الزكاة: ${_money(zakatSum)}',
                ].join('\n');
          final media = MediaQuery.of(ctx);
          // مساحة شريط أزرار الجوال السفلي (حتى لا يختفي زر الطباعة تحته)
          final bottomInset = media.viewPadding.bottom;

          return Directionality(
            textDirection: TextDirection.rtl,
            child: Container(
              // لا تتجاوز النافذة 90% من الشاشة — الباقي يُسحب للأعلى
              constraints: BoxConstraints(maxHeight: media.size.height * 0.9),
              decoration: const BoxDecoration(
                color: AppColors.whiteCard,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // ── العنوان (ثابت) ──
                  Padding(
                    padding: const EdgeInsets.fromLTRB(18, 10, 18, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 4,
                            decoration: BoxDecoration(
                              color: AppColors.borderGray,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        const Row(
                          children: [
                            Icon(Icons.print_rounded,
                                color: AppColors.goldPrimary, size: 24),
                            SizedBox(width: 8),
                            Text('طباعة تقرير المذكرات',
                                style: TextStyle(
                                    color: AppColors.textDark,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900)),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // ── الخيارات (تُسحب للأعلى إذا طالت) ──
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(18, 6, 18, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          const FieldLabel('نوع المذكرة'),
                          chips(types, type, (v) => setS(() => type = v)),
                          const SizedBox(height: 14),
                          const FieldLabel('الحالة'),
                          chips(
                              statuses, status, (v) => setS(() => status = v)),
                          const SizedBox(height: 14),
                          FieldLabel(status == _done
                              ? 'الفترة (حسب تاريخ الإنجاز)'
                              : 'الفترة (حسب موعد التذكير)'),
                          chips(periods, period, (v) => setS(() => period = v)),
                          if (period == pCustom) ...[
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                dateBox('من تاريخ', customFrom, () async {
                                  final d = await pickDate(ctx, customFrom);
                                  if (d == null) return;
                                  setS(() {
                                    customFrom = d;
                                    if (customTo.isBefore(d)) customTo = d;
                                  });
                                }),
                                const SizedBox(width: 10),
                                dateBox('إلى تاريخ', customTo, () async {
                                  final d = await pickDate(ctx, customTo);
                                  if (d == null) return;
                                  setS(() {
                                    customTo = d;
                                    if (customFrom.isAfter(d)) customFrom = d;
                                  });
                                }),
                              ],
                            ),
                          ],
                          const SizedBox(height: 14),
                          const FieldLabel('المبالغ الإضافية'),
                          chips(extras, extra, (v) => setS(() => extra = v)),
                        ],
                      ),
                    ),
                  ),

                  // ── الملخص + زر الطباعة (ثابت أسفل النافذة دائماً) ──
                  Container(
                    padding: EdgeInsets.fromLTRB(18, 10, 18, 12 + bottomInset),
                    decoration: const BoxDecoration(
                      color: AppColors.whiteCard,
                      border:
                          Border(top: BorderSide(color: AppColors.borderGray)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        InfoBanner(
                          text: summary,
                          color: list.isEmpty
                              ? FormColors.amber
                              : AppColors.navyDark,
                          icon: list.isEmpty
                              ? Icons.info_outline_rounded
                              : Icons.description_outlined,
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 52,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.goldPrimary,
                              foregroundColor: AppColors.navyDark,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: list.isEmpty
                                ? null
                                : () => Navigator.pop(ctx, (
                                      list,
                                      type,
                                      status,
                                      periodLabel(),
                                      extra,
                                    )),
                            icon: const Icon(Icons.picture_as_pdf_rounded),
                            label: const Text('طباعة / حفظ PDF',
                                style: TextStyle(
                                    fontSize: 16, fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );

    if (result == null || !mounted) return;
    final (list, t, st, pl, ex) = result;
    try {
      await MemosReportPdf.printReport(
        memos: list,
        typeLabel: t,
        statusLabel: st,
        periodLabel: pl,
        extraLabel: ex,
        dateColumnLabel: st == _done ? 'تاريخ الإنجاز' : 'موعد التذكير',
      );
    } catch (e) {
      debugPrint('Memos report error: $e');
      if (mounted) _snack('تعذر إنشاء التقرير', FormColors.red);
    }
  }

  /// إنجاز المهمة يدوياً من الكرت (أو التراجع عنه)
  Future<void> _toggleDone(Memo m) async {
    final makeDone = !m.isDone;
    try {
      if (makeDone) {
        await MemosRepository.markDone(m);
      } else {
        await MemosRepository.undoDone(m.id);
      }
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(
          content: Text(
            !makeDone
                ? 'أُعيدت المهمة إلى غير المنجزة'
                : m.isRecurring
                    ? 'تم الإنجاز وحُفظ في المنجزة — الدورة القادمة ${MemoRepeat.nextLabel(m.repeat)}'
                    : (m.remindAt != null
                        ? 'تم إنجاز المهمة وإيقاف التذكير'
                        : 'تم إنجاز المهمة'),
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600),
          ),
          backgroundColor: makeDone ? FormColors.green : AppColors.navyDark,
          behavior: SnackBarBehavior.floating,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          margin: const EdgeInsets.all(16),
          action: SnackBarAction(
            label: 'تراجع',
            textColor: Colors.white,
            onPressed: () => makeDone
                ? MemosRepository.undoDone(m.id)
                : MemosRepository.markDone(m, force: true),
          ),
        ));
    } catch (e) {
      if (mounted) _snack('خطأ: $e', FormColors.red);
    }
  }

  Future<void> _delete(Memo m) async {
    if (!await confirmMemoDelete(context)) return;
    try {
      await MemosRepository.delete(m.id);
      if (mounted) _snack('تم حذف المذكرة', AppColors.navyDark);
    } catch (e) {
      if (mounted) _snack('خطأ في الحذف: $e', FormColors.red);
    }
  }

  // ══════════════════════════════════════════
  //  build
  // ══════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'memo_add',
          backgroundColor: AppColors.goldPrimary,
          foregroundColor: AppColors.navyDark,
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('مذكرة جديدة',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: StreamBuilder<List<CompletionRecord>>(
          stream: _doneStream,
          builder: (context, doneSnap) {
            _completions = doneSnap.data ?? const <CompletionRecord>[];
            return StreamBuilder<List<Memo>>(
              stream: _stream,
              builder: (context, snap) {
                final all = snap.data ?? const <Memo>[];

                Widget content;
                if (snap.hasError) {
                  debugPrint('MemosPage error: ${snap.error}');
                  content = _centerMessage(
                      Icons.cloud_off_rounded, 'تعذّر تحميل المذكرات');
                } else if (!snap.hasData) {
                  content = const Center(
                    child: CircularProgressIndicator(
                        color: AppColors.goldPrimary, strokeWidth: 2.5),
                  );
                } else if (_filter == _done) {
                  // ✓ المنجزة: سجل الإنجازات بتاريخها
                  content = _buildCompletions(_completions);
                } else if (all.isEmpty) {
                  content = _buildEmpty();
                } else {
                  final list = _apply(all);
                  content = list.isEmpty
                      ? _centerMessage(
                          Icons.search_off_rounded, 'لا توجد مذكرات مطابقة')
                      : _buildGrid(list);
                }

                return Column(
                  children: [
                    _buildHero(all),
                    if (all.isNotEmpty || _completions.isNotEmpty)
                      _buildFilters(),
                    Expanded(child: content),
                  ],
                );
              },
            );
          },
        ),
      ),
    );
  }

  Widget _centerMessage(IconData icon, String text) => Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: AppColors.textHint),
            const SizedBox(height: 10),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: AppColors.textSub, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  // ══════════════════════════════════════════
  //  الهيدر
  // ══════════════════════════════════════════
  Widget _buildHero(List<Memo> all) {
    final urgent = all.where((m) => m.priority == MemoPriority.urgent).length;
    final pinned = all.where((m) => m.pinned).length;
    final now = DateTime.now();
    final doneThisMonth = _completions
        .where((c) => c.doneAt.year == now.year && c.doneAt.month == now.month)
        .length;
    final total = all.fold<double>(0, (s, m) => s + m.totalAmount);

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, FormColors.navyLight],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
              color: Color(0x331A2744), blurRadius: 20, offset: Offset(0, 8)),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _glassIconButton(Icons.arrow_forward_ios_rounded,
                          () => Navigator.maybePop(context)),
                      const SizedBox(width: 14),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('📌 المذكرات',
                                style: TextStyle(
                                    color: AppColors.goldAccent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                            SizedBox(height: 2),
                            Text('مذكرات مهمة',
                                style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                      // 🖨️ طباعة تقرير
                      Tooltip(
                        message: 'طباعة تقرير',
                        child: _glassIconButton(
                            Icons.print_rounded, () => _openPrintSheet(all)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _heroChip(Icons.sticky_note_2_outlined, 'الكل',
                          '${all.length}'),
                      _heroChip(Icons.check_circle_outline_rounded,
                          'منجزة هذا الشهر', '$doneThisMonth'),
                      _heroChip(Icons.push_pin_rounded, 'مثبتة', '$pinned'),
                      _heroChip(
                          Icons.priority_high_rounded, 'عاجلة', '$urgent'),
                      _heroChip(Icons.account_balance_wallet_outlined,
                          'إجمالي المبالغ', _money(total)),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _buildSearch(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassIconButton(IconData icon, VoidCallback onTap) => Material(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(12),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: Colors.white24),
            ),
            child: Icon(icon, color: Colors.white, size: 17),
          ),
        ),
      );

  Widget _heroChip(IconData icon, String label, String value) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 15, color: AppColors.goldAccent),
            const SizedBox(width: 6),
            Text('$label: ',
                style: const TextStyle(color: Colors.white60, fontSize: 12)),
            Text(value,
                style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      );

  Widget _buildSearch() => TextField(
        controller: _searchCtrl,
        onChanged: (v) => setState(() => _query = v),
        style: const TextStyle(color: Colors.white, fontSize: 14.5),
        cursorColor: AppColors.goldAccent,
        decoration: InputDecoration(
          hintText: 'ابحث في المذكرات...',
          hintStyle: const TextStyle(color: Colors.white54),
          prefixIcon:
              const Icon(Icons.search_rounded, color: AppColors.goldAccent),
          suffixIcon: _query.isEmpty
              ? null
              : IconButton(
                  icon: const Icon(Icons.close_rounded, color: Colors.white70),
                  onPressed: () => setState(() {
                    _searchCtrl.clear();
                    _query = '';
                  }),
                ),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.10),
          contentPadding: const EdgeInsets.symmetric(vertical: 12),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide.none,
          ),
        ),
      );

  // ── فلاتر ─────────────────────────────────
  Widget _buildFilters() => Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 2),
            child: Row(
              children: [
                for (final f in _filters) ...[
                  ChoiceChip(
                    label: Text(f),
                    selected: _filter == f,
                    onSelected: (_) => setState(() => _filter = f),
                    showCheckmark: false,
                    selectedColor: AppColors.navyDark,
                    backgroundColor: AppColors.whiteCard,
                    side: BorderSide(
                        color: _filter == f
                            ? AppColors.navyDark
                            : AppColors.borderGray),
                    labelStyle: TextStyle(
                      color: _filter == f ? Colors.white : AppColors.textBody,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20)),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
        ),
      );

  // ══════════════════════════════════════════
  //  البطاقات
  // ══════════════════════════════════════════
  Widget _buildGrid(List<Memo> list) {
    return LayoutBuilder(builder: (context, cons) {
      final width = cons.maxWidth.clamp(0.0, 1200.0) - 32;
      final cols = width >= 1000
          ? 3
          : width >= 640
              ? 2
              : 1;
      final w = (width - 12 * (cols - 1)) / cols;

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final m in list) SizedBox(width: w, child: _memoCard(m)),
              ],
            ),
          ),
        ),
      );
    });
  }

  // ── لون الكرت حسب الحالة ───────────────────
  // منجزة: أخضر فاتح + علامة صح
  // قريبة (3 أيام أو أقل): أصفر فاتح
  // مستحقة اليوم أو متأخرة: أحمر فاتح
  static const _cardDoneBg = Color(0xFFEFFAF2);
  static const _cardSoonBg = Color(0xFFFFF8DC);
  static const _cardSoonBorder = Color(0xFFE6B800);
  static const _cardDueBg = Color(0xFFFDECEC);

  /// 0 = عادي، 1 = منجزة، 2 = قريبة، 3 = مستحقة/متأخرة
  int _cardTone(Memo m) {
    if (m.isDone) return 1;
    // المؤجلة: نعتمد موعد الرنين بعد التأجيل
    final d =
        (m.isSnoozed && m.snoozedUntil != null) ? m.snoozedUntil : m.remindAt;
    if (d == null) return 0;
    final days = DateTime(d.year, d.month, d.day).difference(_today).inDays;
    if (days <= 0) return 3;
    if (days <= MemoAlarmService.preAlertDays) return 2;
    return 0;
  }

  Widget _memoCard(Memo m) {
    final tone = _cardTone(m);
    // شريط الجانب: لون الحالة إن وجدت، وإلا لون الأهمية
    final color = switch (tone) {
      1 => FormColors.green,
      2 => _cardSoonBorder,
      3 => FormColors.red,
      _ => priorityColor(m.priority),
    };
    final bg = switch (tone) {
      1 => _cardDoneBg,
      2 => _cardSoonBg,
      3 => _cardDueBg,
      _ => AppColors.whiteCard,
    };
    final Color borderColor = switch (tone) {
      1 => FormColors.green.withValues(alpha: 0.45),
      2 => _cardSoonBorder.withValues(alpha: 0.65),
      3 => FormColors.red.withValues(alpha: 0.45),
      _ => m.pinned
          ? AppColors.goldPrimary.withValues(alpha: 0.55)
          : AppColors.borderGray,
    };

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => _openForm(m),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: borderColor,
              width: tone != 0 || m.pinned ? 1.4 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.navyDark.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                // شريط لون الأهمية
                PositionedDirectional(
                  start: 0,
                  top: 0,
                  bottom: 0,
                  width: 4,
                  child: Container(color: color),
                ),
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(16, 8, 6, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          _pill(m.priority, priorityColor(m.priority)),
                          const SizedBox(width: 8),
                          _doneButton(m),
                          if (m.isRecurring) ...[
                            const SizedBox(width: 6),
                            _repeatBadge(m.repeat),
                          ],
                          const Spacer(),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            tooltip: m.pinned ? 'إلغاء التثبيت' : 'تثبيت',
                            onPressed: () => _togglePin(m),
                            icon: Icon(
                              m.pinned
                                  ? Icons.push_pin_rounded
                                  : Icons.push_pin_outlined,
                              size: 20,
                              color: m.pinned
                                  ? AppColors.goldPrimary
                                  : AppColors.textHint,
                            ),
                          ),
                          PopupMenuButton<String>(
                            tooltip: 'خيارات',
                            icon: const Icon(Icons.more_vert_rounded,
                                size: 20, color: AppColors.textSub),
                            color: AppColors.whiteCard,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                            onSelected: (v) {
                              if (v == 'done') _toggleDone(m);
                              if (v == 'edit') _openForm(m);
                              if (v == 'delete') _delete(m);
                            },
                            itemBuilder: (_) => [
                              PopupMenuItem(
                                value: 'done',
                                child: Row(children: [
                                  Icon(
                                      m.isDone
                                          ? Icons.undo_rounded
                                          : Icons.check_circle_outline_rounded,
                                      size: 18,
                                      color: FormColors.green),
                                  const SizedBox(width: 8),
                                  Text(m.isDone
                                      ? 'إلغاء الإنجاز'
                                      : 'تحديد كمنجزة'),
                                ]),
                              ),
                              const PopupMenuItem(
                                value: 'edit',
                                child: Row(children: [
                                  Icon(Icons.edit_outlined,
                                      size: 18, color: AppColors.navyDark),
                                  SizedBox(width: 8),
                                  Text('تعديل'),
                                ]),
                              ),
                              const PopupMenuItem(
                                value: 'delete',
                                child: Row(children: [
                                  Icon(Icons.delete_outline_rounded,
                                      size: 18, color: FormColors.red),
                                  SizedBox(width: 8),
                                  Text('حذف',
                                      style: TextStyle(color: FormColors.red)),
                                ]),
                              ),
                            ],
                          ),
                        ],
                      ),
                      Padding(
                        padding: const EdgeInsetsDirectional.only(end: 10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                // ✓ مؤشر الإنجاز بدل أيقونة النوع
                                if (m.isDone)
                                  Container(
                                    width: 26,
                                    height: 26,
                                    decoration: const BoxDecoration(
                                      color: FormColors.green,
                                      shape: BoxShape.circle,
                                    ),
                                    child: const Icon(Icons.check_rounded,
                                        size: 18, color: Colors.white),
                                  )
                                else
                                  Icon(memoTypeIcon(m.type),
                                      size: 20,
                                      color: tone == 3
                                          ? FormColors.red
                                          : tone == 2
                                              ? _cardSoonBorder
                                              : AppColors.goldPrimary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    m.displayTitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      color: m.isDone
                                          ? AppColors.textSub
                                          : AppColors.textDark,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w800,
                                      decoration: m.isDone
                                          ? TextDecoration.lineThrough
                                          : null,
                                      decorationColor: AppColors.textSub,
                                    ),
                                  ),
                                ),
                                if (m.amount > 0)
                                  Text(
                                    _money(m.amount),
                                    style: const TextStyle(
                                        color: AppColors.goldDark,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900),
                                  ),
                              ],
                            ),
                            if (m.hasExtraAmounts) ...[
                              const SizedBox(height: 8),
                              _extraAmounts(m),
                            ],
                            if (m.content.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                m.content,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                    color: AppColors.textBody,
                                    fontSize: 13.5,
                                    height: 1.55),
                              ),
                            ],
                            if (_hasCounter(m)) ...[
                              const SizedBox(height: 12),
                              _countdown(m),
                            ],
                            if (m.isRecurring && m.lastDoneAt != null) ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  const Icon(Icons.check_circle_rounded,
                                      size: 15, color: FormColors.green),
                                  const SizedBox(width: 5),
                                  Text(
                                    'آخر إنجاز: ${_when(m.lastDoneAt!, m.calendar)}',
                                    style: const TextStyle(
                                        color: FormColors.green,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700),
                                  ),
                                ],
                              ),
                            ],
                            if (m.isDone || m.isSnoozed) ...[
                              const SizedBox(height: 12),
                              _statusBanner(m),
                            ],
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                // بعد "تم/تأجيل" يكفي شريط الحالة
                                // الشهري والسنوي: العدّاد يغني عن هذه الشارة
                                if (m.remindAt != null &&
                                    m.effectiveStatus == null &&
                                    !_hasCounter(m)) ...[
                                  _remindPill(m.remindAt!, m.hasRemindTime,
                                      m.calendar),
                                  const SizedBox(width: 8),
                                ],
                                const Spacer(),
                                if (m.updatedAt != null)
                                  Text(
                                    _fmt(m.updatedAt!),
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                        color: AppColors.textHint,
                                        fontSize: 11.5),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
      );

  /// العدّاد: يومي (ساعات/دقائق) + شهري وسنوي (أيام)
  bool _hasCounter(Memo m) =>
      m.isRecurring &&
      (m.repeat == MemoRepeat.daily ||
          m.repeat == MemoRepeat.monthly ||
          m.repeat == MemoRepeat.yearly);

  Widget _countdown(Memo m) =>
      m.repeat == MemoRepeat.daily ? _dailyCountdown(m) : _daysCountdown(m);

  /// عدّاد الأيام للمهام الشهرية والسنوية
  Widget _daysCountdown(Memo m) {
    final r = m.remindAt!;
    final target = DateTime(r.year, r.month, r.day);
    final days = target.difference(_today).inDays;
    final done = m.isDone;

    final color = done
        ? FormColors.green
        : days < 0
            ? FormColors.red
            : days <= MemoAlarmService.preAlertDays
                ? FormColors.amber
                : AppColors.navyDark;

    final heading = done
        ? 'حتى الدورة القادمة'
        : days > 0
            ? 'متبقي على الموعد'
            : days == 0
                ? 'الموعد اليوم'
                : 'متأخر عن الموعد';

    // تقدّم الدورة: من الموعد السابق إلى الموعد القادم (بتقويم المذكرة)
    final start =
        MemoRepeat.previous(r, m.repeat, m.repeatDay, calendar: m.calendar);
    final startDay = DateTime(start.year, start.month, start.day);
    final total = target.difference(startDay).inDays;
    final elapsed = _today.difference(startDay).inDays;
    final progress = total <= 0 ? 1.0 : (elapsed / total).clamp(0.0, 1.0);

    final date = MemoCalendar.format(r, m.calendar);
    final dateText = m.hasRemindTime
        ? '$date  ${formatMemoTime(r.hour, r.minute)}'
        : date;

    return _counterBox(
      color: color,
      circle: days == 0 && !done
          ? const Icon(Icons.today_rounded, color: Colors.white, size: 26)
          : _circleNumber('${days.abs()}', 'يوم'),
      heading: heading,
      dateText: dateText,
      progress: progress,
      footerIcon: Icons.notifications_active_outlined,
      footer: 'تنبيه قبل الموعد بـ ${MemoAlarmService.preAlertDays} أيام',
      otherDate: MemoCalendar.formatOther(r, m.calendar),
    );
  }

  /// عدّاد التكرار اليومي: الوقت المتبقي على منبه اليوم (ساعات ودقائق)
  /// يتحدّث تلقائياً كل نصف دقيقة
  Widget _dailyCountdown(Memo m) {
    final now = DateTime.now();
    final target = (m.isSnoozed && m.snoozedUntil != null)
        ? m.snoozedUntil!
        : MemoAlarmService.fireTime(m.remindAt, m.hasRemindTime)!;
    final diff = target.difference(now);
    final late = diff.isNegative;
    final abs = diff.abs();
    final atNow = abs.inMinutes == 0;

    final color = late && !atNow
        ? FormColors.red
        : abs.inHours < 1
            ? FormColors.amber
            : AppColors.navyDark;

    final Widget circle;
    if (atNow) {
      circle = const Icon(Icons.alarm_rounded, color: Colors.white, size: 26);
    } else if (abs.inDays >= 1) {
      circle = _circleNumber('${abs.inDays}', 'يوم');
    } else if (abs.inHours >= 1) {
      circle = _circleNumber('${abs.inHours}', 'ساعة');
    } else {
      circle = _circleNumber('${abs.inMinutes}', 'دقيقة');
    }

    final heading = atNow
        ? 'الموعد الآن'
        : late
            ? 'متأخر ${_durationText(abs)}'
            : 'متبقي ${_durationText(abs)}';

    // تقدّم اليوم: من موعد الأمس إلى موعد اليوم
    const dayMinutes = 24 * 60;
    final progress = late
        ? 1.0
        : (1 - diff.inMinutes / dayMinutes).clamp(0.0, 1.0).toDouble();

    final targetDay = DateTime(target.year, target.month, target.day);
    final dayDiff = targetDay.difference(_today).inDays;
    final dayLabel = switch (dayDiff) {
      0 => 'اليوم',
      1 => 'غداً',
      -1 => 'أمس',
      _ => MemoCalendar.format(target, m.calendar),
    };
    final dateText = '$dayLabel  ${formatMemoTime(target.hour, target.minute)}';

    return _counterBox(
      color: color,
      circle: circle,
      heading: heading,
      dateText: dateText,
      progress: progress,
      footerIcon: Icons.repeat_rounded,
      footer: 'يتكرر كل يوم',
      otherDate: MemoCalendar.formatBoth(target, m.calendar),
    );
  }

  /// "5 ساعات و 20 دقيقة" / "دقيقتان" / "3 أيام"
  static String _durationText(Duration d) {
    String unit(int n, String one, String two, String few) => n == 1
        ? one
        : n == 2
            ? two
            : (n >= 3 && n <= 10)
                ? '$n $few'
                : '$n $one';

    if (d.inDays >= 1) return unit(d.inDays, 'يوم', 'يومان', 'أيام');
    final h = d.inHours;
    final mi = d.inMinutes % 60;
    final hText = unit(h, 'ساعة', 'ساعتان', 'ساعات');
    final mText = unit(mi, 'دقيقة', 'دقيقتان', 'دقائق');
    if (h == 0) return mText;
    if (mi == 0) return hText;
    return '$hText و $mText';
  }

  Widget _circleNumber(String n, String unit) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(n,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  height: 1.1,
                  fontWeight: FontWeight.w900)),
          Text(unit,
              style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10.5,
                  height: 1.1,
                  fontWeight: FontWeight.w700)),
        ],
      );

  /// إطار العدّاد المشترك
  Widget _counterBox({
    required Color color,
    required Widget circle,
    required String heading,
    required String dateText,
    required double progress,
    required IconData footerIcon,
    required String footer,
    required String otherDate,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.22)),
      ),
      child: Row(
        children: [
          // الرقم
          Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: circle,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(heading,
                          style: TextStyle(
                              color: color,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800)),
                    ),
                    Text(dateText,
                        style: const TextStyle(
                            color: AppColors.textSub,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600)),
                  ],
                ),
                const SizedBox(height: 7),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: AppColors.surfaceGray,
                    color: color,
                  ),
                ),
                const SizedBox(height: 5),
                Row(
                  children: [
                    Icon(footerIcon, size: 12, color: AppColors.textHint),
                    const SizedBox(width: 4),
                    Text(footer,
                        style: const TextStyle(
                            color: AppColors.textHint, fontSize: 10.5)),
                    const Spacer(),
                    Flexible(
                      child: Text(otherDate,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.textHint, fontSize: 10.5)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// صدقة / زكاة المضافة للمذكرة + الإجمالي
  Widget _extraAmounts(Memo m) {
    const sadaqahColor = Color(0xFF1D4ED8);
    Widget chip(String label, double v, Color c, IconData icon) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
          decoration: BoxDecoration(
            color: c.withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: c.withValues(alpha: 0.25)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: c),
              const SizedBox(width: 4),
              Text('$label: ${_money(v)}',
                  style: TextStyle(
                      color: c, fontSize: 12, fontWeight: FontWeight.w800)),
            ],
          ),
        );

    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (m.sadaqahAmount > 0)
          chip('صدقة', m.sadaqahAmount, sadaqahColor,
              Icons.volunteer_activism_rounded),
        if (m.zakatAmount > 0)
          chip('زكاة', m.zakatAmount, FormColors.green, Icons.savings_rounded),
        Text('الإجمالي: ${_money(m.totalAmount)}',
            style: const TextStyle(
                color: AppColors.navyDark,
                fontSize: 12,
                fontWeight: FontWeight.w800)),
      ],
    );
  }

  /// شارة التكرار: 🔁 شهري / سنوي
  Widget _repeatBadge(String repeat) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.navyDark.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.repeat_rounded,
                size: 13, color: AppColors.navyDark),
            const SizedBox(width: 3),
            Text(MemoRepeat.label(repeat),
                style: const TextStyle(
                    color: AppColors.navyDark,
                    fontSize: 11,
                    fontWeight: FontWeight.w700)),
          ],
        ),
      );

  /// زر الإنجاز في رأس الكرت
  Widget _doneButton(Memo m) {
    final done = m.isDone;
    return Material(
      color: done ? FormColors.green : Colors.transparent,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => _toggleDone(m),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: done
                    ? FormColors.green
                    : FormColors.green.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                done
                    ? Icons.check_circle_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 15,
                color: done ? Colors.white : FormColors.green,
              ),
              const SizedBox(width: 5),
              Text(done ? 'منجزة' : 'إنجاز',
                  style: TextStyle(
                      color: done ? Colors.white : FormColors.green,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800)),
            ],
          ),
        ),
      ),
    );
  }

  /// شريط "تم إنجاز المهمة" / "تم تأجيل المهمة"
  Widget _statusBanner(Memo m) {
    String when(DateTime d) {
      final sameDay = DateTime(d.year, d.month, d.day) == _today;
      final t = formatMemoTime(d.hour, d.minute);
      return sameDay ? 'اليوم $t' : '${MemoCalendar.format(d, m.calendar)} $t';
    }

    String nextOf(DateTime d) => m.hasRemindTime
        ? when(d)
        : (DateTime(d.year, d.month, d.day) == _today
            ? 'اليوم'
            : MemoCalendar.format(d, m.calendar));

    final done = m.isDone;
    final color = done ? FormColors.green : FormColors.amber;
    final String title;
    final String? sub;
    if (done && m.isRecurring) {
      // متكررة: إنجاز هذه الدورة + موعد الدورة القادمة
      title = 'تم إنجاز مهمة ${MemoRepeat.periodLabel(m.repeat)}';
      // الشهري والسنوي: موعد الدورة القادمة ظاهر في العدّاد
      sub = _hasCounter(m)
          ? (m.alarmStatusAt == null
              ? null
              : 'أُنجزت ${when(m.alarmStatusAt!)}')
          : 'التذكير القادم ${nextOf(m.remindAt!)}';
    } else if (done) {
      title = 'تم إنجاز المهمة';
      sub = m.alarmStatusAt == null ? null : when(m.alarmStatusAt!);
    } else {
      title = 'تم تأجيل المهمة';
      sub = m.snoozedUntil == null
          ? null
          : 'التذكير القادم ${when(m.snoozedUntil!)}';
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            child: Icon(
              done ? Icons.check_rounded : Icons.snooze_rounded,
              size: 15,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title,
                    style: TextStyle(
                        color: color,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800)),
                if (sub != null)
                  Text(sub,
                      style: const TextStyle(
                          color: AppColors.textSub, fontSize: 11.5)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// حالة التذكير: متأخر / اليوم / قريب / لاحق (+ الوقت إن وُجد)
  Widget _remindPill(DateTime d, bool hasTime, String calendar) {
    final day = DateTime(d.year, d.month, d.day);
    final diff = day.difference(_today).inDays;
    final time = hasTime ? ' ${formatMemoTime(d.hour, d.minute)}' : '';
    final passedToday = diff == 0 && hasTime && d.isBefore(DateTime.now());

    final (String text, Color color, IconData icon) = diff < 0
        ? ('متأخر ${-diff} يوم', FormColors.red, Icons.alarm_off_rounded)
        : passedToday
            ? ('فات الموعد$time', FormColors.red, Icons.alarm_off_rounded)
            : diff == 0
                ? ('اليوم$time', FormColors.amber, Icons.alarm_rounded)
                : diff <= 3
                    ? (
                        'خلال $diff يوم$time',
                        FormColors.amber,
                        Icons.schedule_rounded
                      )
                    : (
                        '${MemoCalendar.format(d, calendar)}$time',
                        AppColors.navyDark,
                        Icons.event_rounded
                      );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(text,
              style: TextStyle(
                  color: color, fontSize: 11.5, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════
  //  لا توجد مذكرات
  // ══════════════════════════════════════════
  /// "اليوم 4:30 م" / "2026/12/03 4:30 م"
  String _when(DateTime d, [String calendar = MemoCalendar.gregorian]) {
    final day = DateTime(d.year, d.month, d.day);
    final t = formatMemoTime(d.hour, d.minute);
    return day == _today
        ? 'اليوم $t'
        : '${MemoCalendar.format(d, calendar)} $t';
  }

  // ══════════════════════════════════════════
  //  ✓ المنجزة: كل إنجاز محفوظ بتاريخه
  // ══════════════════════════════════════════
  Widget _buildCompletions(List<CompletionRecord> list) {
    if (list.isEmpty) {
      return _centerMessage(Icons.task_alt_rounded,
          'لا توجد مهام منجزة بعد\nعند إنجاز أي مهمة تُحفظ هنا بتاريخها');
    }

    // التجميع حسب شهر الإنجاز (الأحدث أولاً)
    final months = <String, List<CompletionRecord>>{};
    for (final c in list) {
      final key = '${_months[c.doneAt.month - 1]} ${c.doneAt.year}';
      (months[key] ??= []).add(c);
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final e in months.entries) ...[
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Container(
                        width: 4,
                        height: 18,
                        decoration: BoxDecoration(
                          color: FormColors.green,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(e.key,
                          style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(width: 8),
                      Text('(${e.value.length})',
                          style: const TextStyle(
                              color: AppColors.textSub, fontSize: 12.5)),
                      const Spacer(),
                      Text(
                          _money(e.value
                              .fold<double>(0, (s, c) => s + c.totalAmount)),
                          style: const TextStyle(
                              color: AppColors.goldDark,
                              fontSize: 14,
                              fontWeight: FontWeight.w800)),
                    ],
                  ),
                ),
                for (final c in e.value) ...[
                  _completionTile(c),
                  const SizedBox(height: 8),
                ],
                const SizedBox(height: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _completionTile(CompletionRecord c) {
    const sadaqahColor = Color(0xFF1D4ED8);
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFFAF2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: FormColors.green.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 30,
            height: 30,
            decoration: const BoxDecoration(
                color: FormColors.green, shape: BoxShape.circle),
            child:
                const Icon(Icons.check_rounded, size: 19, color: Colors.white),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(memoTypeIcon(c.type),
                        size: 17, color: AppColors.goldPrimary),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(c.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 15,
                              fontWeight: FontWeight.w800)),
                    ),
                    if (c.amount > 0)
                      Text(_money(c.amount),
                          style: const TextStyle(
                              color: AppColors.goldDark,
                              fontSize: 14.5,
                              fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 3),
                Text('أُنجزت: ${_when(c.doneAt, c.calendar)}',
                    style: const TextStyle(
                        color: FormColors.green,
                        fontSize: 12,
                        fontWeight: FontWeight.w700)),
                if (c.repeat != MemoRepeat.none && c.cycleDate != null)
                  Text(
                      'الدورة: ${MemoCalendar.format(c.cycleDate!, c.calendar)} (${MemoRepeat.label(c.repeat)})',
                      style: const TextStyle(
                          color: AppColors.textSub, fontSize: 11.5)),
                if (c.hasExtraAmounts)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 10,
                      children: [
                        if (c.sadaqahAmount > 0)
                          Text('صدقة: ${_money(c.sadaqahAmount)}',
                              style: const TextStyle(
                                  color: sadaqahColor,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700)),
                        if (c.zakatAmount > 0)
                          Text('زكاة: ${_money(c.zakatAmount)}',
                              style: const TextStyle(
                                  color: FormColors.green,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                if (c.content.trim().isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(c.content,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.textBody, fontSize: 12.5)),
                  ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'حذف من المنجزة',
            visualDensity: VisualDensity.compact,
            onPressed: () => _deleteCompletion(c),
            icon: const Icon(Icons.delete_outline_rounded,
                size: 20, color: AppColors.textHint),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteCompletion(CompletionRecord c) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: AppColors.whiteCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('حذف من المنجزة',
              style: TextStyle(fontWeight: FontWeight.w800)),
          content: const Text('سيُحذف هذا السجل فقط، ولن تتغير المهمة نفسها.',
              style: TextStyle(height: 1.5)),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('إلغاء')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: FormColors.red),
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (ok != true) return;
    try {
      await MemosRepository.deleteCompletion(c.id);
      if (mounted) _snack('تم حذف السجل', AppColors.navyDark);
    } catch (e) {
      if (mounted) _snack('خطأ: $e', FormColors.red);
    }
  }

  Widget _buildEmpty() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(22),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.goldPrimary.withValues(alpha: 0.10),
                  border: Border.all(
                      color: AppColors.goldPrimary.withValues(alpha: 0.30),
                      width: 1.5),
                ),
                child: const Icon(Icons.sticky_note_2_outlined,
                    size: 52, color: AppColors.goldPrimary),
              ),
              const SizedBox(height: 18),
              const Text('لا توجد مذكرات بعد',
                  style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: AppColors.textDark)),
              const SizedBox(height: 6),
              const Text(
                  'سجّل نفقاتك الدورية هنا: الرواتب، الصدقات، الزكاة، الكفالات',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                      color: AppColors.textSub, fontSize: 13, height: 1.5)),
            ],
          ),
        ),
      ),
    );
  }
}
