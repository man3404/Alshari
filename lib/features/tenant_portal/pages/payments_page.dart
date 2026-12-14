import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contract_dates.dart';

/// دفعات المستأجر (قراءة فقط)
class PaymentsPage extends StatelessWidget {
  final Map<String, dynamic> tenantData;

  const PaymentsPage({super.key, required this.tenantData});

  static const _green = Color(0xFF16A34A);
  static const _red = Color(0xFFDC2626);
  static const _amber = Color(0xFFD97706);

  @override
  Widget build(BuildContext context) {
    final raw = tenantData['installments'];
    final installments =
        raw is List ? raw.whereType<Map>().toList() : <Map>[];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(
          backgroundColor: AppColors.navyDark,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
          title: const Text('الدفعات',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: installments.isEmpty
            ? const Center(
                child: Text('لا توجد دفعات',
                    style: TextStyle(color: AppColors.textSub, fontSize: 16)),
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: installments.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, i) => _card(i, installments[i]),
                  ),
                ),
              ),
      ),
    );
  }

  Widget _card(int index, Map inst) {
    final rawDue = inst['dueDate'];
    final due = ContractDates.parse(rawDue);
    final isPaid = inst['isPaid'] == true;
    final days = due == null ? null : ContractDates.daysUntil(due);

    final Color color;
    final String label;
    final String detail;
    if (isPaid) {
      color = _green;
      label = 'مدفوع';
      detail = 'تم السداد';
    } else if (days == null) {
      color = AppColors.textSub;
      label = 'غير محدد';
      detail = 'تاريخ غير صالح';
    } else if (days < 0) {
      color = _red;
      label = 'متأخر';
      detail = 'متأخر ${-days} يوم';
    } else if (days == 0) {
      color = _amber;
      label = 'اليوم';
      detail = 'مستحق اليوم';
    } else if (days <= 5) {
      color = _amber;
      label = 'قريب';
      detail = 'متبقي $days يوم';
    } else {
      color = AppColors.navyDark;
      label = 'قادم';
      detail = 'متبقي $days يوم';
    }

    final dates = due == null
        ? (rawDue?.toString() ?? '')
        : ContractDates.bothCalendars(rawDue, due).primary;

    return Container(
      decoration: BoxDecoration(
        color: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      padding: const EdgeInsets.all(16),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(isPaid ? Icons.check_rounded : Icons.schedule_rounded,
                color: color),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('القسط ${index + 1}',
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 16,
                        fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(dates,
                    style: const TextStyle(
                        color: AppColors.textSub, fontSize: 13)),
                const SizedBox(height: 2),
                Text(detail,
                    style: TextStyle(
                        color: color,
                        fontSize: 13,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('${inst['amount'] ?? '-'} ر.س',
                  style: const TextStyle(
                      color: AppColors.navyDark,
                      fontSize: 16,
                      fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(label,
                    style: TextStyle(
                        color: color,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
