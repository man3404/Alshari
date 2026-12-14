import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/property_picker.dart';
import 'package:liver/features/expenses/data/expense.dart';
import 'package:liver/features/expenses/data/expenses_repository.dart';
import 'package:liver/features/expenses/pages/expense_form_page.dart';

/// الفترات المتاحة لتصفية المصروفات
enum ExpensePeriod {
  month('هذا الشهر'),
  quarter('آخر 3 أشهر'),
  year('هذه السنة'),
  all('الكل');

  const ExpensePeriod(this.label);
  final String label;

  bool contains(DateTime d) {
    final now = DateTime.now();
    return switch (this) {
      ExpensePeriod.month => d.year == now.year && d.month == now.month,
      ExpensePeriod.quarter => !d.isBefore(DateTime(now.year, now.month - 2, 1)),
      ExpensePeriod.year => d.year == now.year,
      ExpensePeriod.all => true,
    };
  }
}

/// ═════════════════════════════════════════════════════════════
///  قسم المصروفات — ملخص + توزيع حسب التصنيف + سجل المصروفات
/// ═════════════════════════════════════════════════════════════
class ExpensesPage extends StatefulWidget {
  const ExpensesPage({super.key});

  @override
  State<ExpensesPage> createState() => _ExpensesPageState();
}

class _ExpensesPageState extends State<ExpensesPage> {
  late final Stream<List<Expense>> _stream = ExpensesRepository.watchAll();

  ExpensePeriod _period = ExpensePeriod.month;
  String? _propertyId;
  String? _propertyName;
  String? _category;

  List<Expense> _apply(List<Expense> all) => all
      .where((e) => _period.contains(e.date))
      .where((e) => _propertyId == null || e.propertyId == _propertyId)
      .where((e) => _category == null || e.category == _category)
      .toList();

  Future<void> _openForm([Expense? e]) async {
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ExpenseFormPage(expense: e)),
    );
  }

  Future<void> _delete(Expense e) async {
    final ok = await showConfirmDialog(
      context,
      title: 'حذف المصروف',
      message: 'هل تريد حذف "${e.displayTitle}" بقيمة ${Fmt.money(e.amount)}؟',
    );
    if (!ok) return;
    try {
      await ExpensesRepository.delete(e.id);
      if (mounted) showAppSnack(context, 'تم حذف المصروف');
    } catch (err) {
      if (mounted) {
        showAppSnack(context, 'تعذر الحذف: $err', color: Colors.red.shade700);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(
          title: const Text('المصروفات'),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'add_expense',
          backgroundColor: AppColors.goldPrimary,
          foregroundColor: AppColors.navyDark,
          onPressed: () => _openForm(),
          icon: const Icon(Icons.add_rounded),
          label: const Text('إضافة مصروف',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: StreamBuilder<List<Expense>>(
          stream: _stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                child: Text('تعذر تحميل المصروفات\n${snap.error}',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: AppColors.textSub)),
              );
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }

            final all = snap.data!;
            final items = _apply(all);

            return ListView(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
              children: [
                PageWidth(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _filters(),
                      const SizedBox(height: 14),
                      _overview(items),
                      const SizedBox(height: 18),
                      if (all.isEmpty)
                        EmptyView(
                          icon: Icons.receipt_long_rounded,
                          title: 'لا توجد مصروفات بعد',
                          subtitle:
                              'سجّل مصروفات عقاراتك (صيانة، كهرباء، مياه...) لتتابع التكاليف بدقة',
                          actionLabel: 'إضافة أول مصروف',
                          onAction: () => _openForm(),
                        )
                      else if (items.isEmpty)
                        const EmptyView(
                          icon: Icons.filter_alt_off_rounded,
                          title: 'لا توجد نتائج',
                          subtitle: 'غيّر الفترة أو العقار أو التصنيف',
                        )
                      else
                        ..._history(items),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  التصفية: الفترة + العقار + التصنيف
  // ─────────────────────────────────────────────
  Widget _filters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final p in ExpensePeriod.values)
              FilterPill(
                label: p.label,
                selected: _period == p,
                onTap: () => setState(() => _period = p),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilterPill(
              icon: Icons.apartment_rounded,
              label: _propertyName ?? 'كل العقارات',
              selected: _propertyId != null,
              color: AppColors.goldPrimary,
              onTap: () async {
                final pick = await showPropertyPicker(
                  context,
                  selectedId: _propertyId,
                  noneLabel: 'كل العقارات',
                );
                if (pick == null) return;
                setState(() {
                  _propertyId = pick.property?.id;
                  _propertyName = pick.property?.name;
                });
              },
            ),
            if (_category != null)
              FilterPill(
                icon: Icons.close_rounded,
                label: ExpenseCategory.of(_category!).label,
                selected: true,
                color: ExpenseCategory.of(_category!).color,
                onTap: () => setState(() => _category = null),
              ),
          ],
        ),
      ],
    );
  }

  // ─────────────────────────────────────────────
  //  الملخص + التوزيع حسب التصنيف
  // ─────────────────────────────────────────────
  Widget _overview(List<Expense> items) {
    final total = items.fold<double>(0, (s, e) => s + e.amount);
    final byCat = <String, double>{};
    for (final e in items) {
      byCat[e.category] = (byCat[e.category] ?? 0) + e.amount;
    }
    final sorted = byCat.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    final summary = _summaryCard(total, items.length, sorted);
    final breakdown = _breakdownCard(total, sorted);

    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth >= 820) {
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(flex: 2, child: summary),
              const SizedBox(width: 14),
              Expanded(flex: 3, child: breakdown),
            ],
          ),
        );
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [summary, const SizedBox(height: 14), breakdown],
      );
    });
  }

  Widget _summaryCard(
      double total, int count, List<MapEntry<String, double>> sorted) {
    final top = sorted.isEmpty ? null : ExpenseCategory.of(sorted.first.key);
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, Color(0xFF26375E)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.25),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            children: [
              const Icon(Icons.account_balance_wallet_rounded,
                  color: AppColors.goldAccent, size: 20),
              const SizedBox(width: 6),
              Text('إجمالي المصروفات • ${_period.label}',
                  style: const TextStyle(
                      color: Colors.white70,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600)),
            ],
          ),
          const SizedBox(height: 10),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(Fmt.money(total),
                style: const TextStyle(
                    color: AppColors.goldAccent,
                    fontSize: 30,
                    fontWeight: FontWeight.w900)),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _whitePill(Icons.receipt_long_rounded, '$count عملية'),
              if (top != null)
                _whitePill(top.icon, 'الأعلى: ${top.label}'),
              if (_propertyName != null)
                _whitePill(Icons.apartment_rounded, _propertyName!),
            ],
          ),
        ],
      ),
    );
  }

  Widget _whitePill(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: Colors.white70, size: 14),
          const SizedBox(width: 4),
          Text(text,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }

  Widget _breakdownCard(double total, List<MapEntry<String, double>> sorted) {
    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('التوزيع حسب التصنيف',
              icon: Icons.donut_small_rounded),
          if (sorted.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 18),
              child: Text('لا توجد مصروفات في هذه الفترة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSub)),
            )
          else
            for (final entry in sorted.take(6))
              _categoryBar(entry.key, entry.value, total),
          if (sorted.length > 6)
            Text('+ ${sorted.length - 6} تصنيفات أخرى',
                style: const TextStyle(color: AppColors.textSub, fontSize: 12)),
        ],
      ),
    );
  }

  Widget _categoryBar(String key, double value, double total) {
    final cat = ExpenseCategory.of(key);
    final ratio = total <= 0 ? 0.0 : (value / total).clamp(0.0, 1.0);
    final selected = _category == key;
    return InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: () => setState(() => _category = selected ? null : key),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
        child: Row(
          children: [
            Icon(cat.icon, color: cat.color, size: 18),
            const SizedBox(width: 8),
            SizedBox(
              width: 92,
              child: Text(cat.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: AppColors.textDark,
                      fontSize: 12.5,
                      fontWeight: selected ? FontWeight.w900 : FontWeight.w700)),
            ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: ratio,
                  minHeight: 8,
                  backgroundColor: cat.color.withValues(alpha: 0.12),
                  valueColor: AlwaysStoppedAnimation(cat.color),
                ),
              ),
            ),
            const SizedBox(width: 8),
            SizedBox(
              width: 96,
              child: Text(
                '${Fmt.number(value)} • ${(ratio * 100).round()}%',
                textAlign: TextAlign.left,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    color: AppColors.textBody,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  السجل مجمّعاً حسب الشهر
  // ─────────────────────────────────────────────
  List<Widget> _history(List<Expense> items) {
    final groups = <String, List<Expense>>{};
    for (final e in items) {
      groups.putIfAbsent(Fmt.monthYear(e.date), () => []).add(e);
    }

    return [
      const SectionTitle('سجل المصروفات', icon: Icons.history_rounded),
      for (final g in groups.entries) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
          child: Row(
            children: [
              Text(g.key,
                  style: const TextStyle(
                      color: AppColors.textSub,
                      fontSize: 13,
                      fontWeight: FontWeight.w800)),
              const Spacer(),
              Text(Fmt.money(g.value.fold<double>(0, (s, e) => s + e.amount)),
                  style: const TextStyle(
                      color: AppColors.textSub,
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700)),
            ],
          ),
        ),
        for (final e in g.value)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _ExpenseTile(
              expense: e,
              onTap: () => _openForm(e),
              onDelete: () => _delete(e),
            ),
          ),
      ],
    ];
  }
}

class _ExpenseTile extends StatelessWidget {
  const _ExpenseTile({
    required this.expense,
    required this.onTap,
    required this.onDelete,
  });

  final Expense expense;
  final VoidCallback onTap;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final cat = expense.categoryInfo;
    final sub = [
      if ((expense.propertyName ?? '').isNotEmpty) expense.propertyName!,
      Fmt.date(expense.date),
      if (expense.vendor.isNotEmpty) expense.vendor,
    ].join(' • ');

    return AppCard(
      padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: cat.color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(cat.icon, color: cat.color, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(expense.displayTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 3),
                Text(sub,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textSub, fontSize: 12)),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(Fmt.money(expense.amount),
                  style: const TextStyle(
                      color: Color(0xFFDC2626),
                      fontSize: 14,
                      fontWeight: FontWeight.w900)),
              const SizedBox(height: 3),
              Text(expensePaymentMethods[expense.paymentMethod] ?? '',
                  style: const TextStyle(
                      color: AppColors.textHint, fontSize: 11)),
            ],
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.more_vert, color: AppColors.textSub),
            onSelected: (v) {
              if (v == 'edit') {
                onTap();
              } else {
                onDelete();
              }
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: 'edit', child: Text('تعديل')),
              PopupMenuItem(value: 'delete', child: Text('حذف')),
            ],
          ),
        ],
      ),
    );
  }
}
