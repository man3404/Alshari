import 'package:flutter/material.dart';

import 'package:liver/features/tenant_portal/pages/payments_page.dart';
import 'package:liver/core/theme/app_colors.dart';

class TenantHomePage extends StatelessWidget {
  final Map<String, dynamic> tenantData;

  const TenantHomePage({super.key, required this.tenantData});

  String _v(String key, [String fallback = 'غير متوفر']) {
    final v = tenantData[key];
    return (v == null || v.toString().trim().isEmpty) ? fallback : v.toString();
  }

  @override
  Widget build(BuildContext context) {
    final status = _v('contractStatus', '');
    final active = status == 'نشط';

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(
          backgroundColor: AppColors.navyDark,
          foregroundColor: Colors.white,
          centerTitle: true,
          elevation: 0,
          title: const Text('بيانات العقد',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 820),
              child: ListView(
                padding: const EdgeInsets.all(18),
                children: [
                  // ─── بطاقة المستأجر ───
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      color: AppColors.navyDark,
                      borderRadius: BorderRadius.circular(22),
                      border: Border.all(
                          color: AppColors.goldPrimary.withValues(alpha: 0.4)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 62,
                          height: 62,
                          decoration: BoxDecoration(
                            color: AppColors.goldPrimary.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Icon(Icons.person_rounded,
                              color: AppColors.goldPrimary, size: 34),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(_v('name', ''),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text(_v('phone', ''),
                                  textDirection: TextDirection.ltr,
                                  style: const TextStyle(
                                      color: Colors.white70, fontSize: 14)),
                            ],
                          ),
                        ),
                        if (status.isNotEmpty)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: (active
                                      ? const Color(0xFF16A34A)
                                      : const Color(0xFFDC2626))
                                  .withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Text(status,
                                style: TextStyle(
                                    color: active
                                        ? const Color(0xFF86EFAC)
                                        : const Color(0xFFFCA5A5),
                                    fontWeight: FontWeight.w800,
                                    fontSize: 13)),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  SizedBox(
                    height: 54,
                    child: FilledButton.icon(
                      onPressed: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => PaymentsPage(tenantData: tenantData),
                        ),
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.goldPrimary,
                        foregroundColor: AppColors.navyDark,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.payments_rounded),
                      label: const Text('عرض الدفعات',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 18),

                  _section('العقد', [
                    _Item(Icons.confirmation_number_outlined, 'رقم العقد',
                        _v('contractNumber')),
                    _Item(Icons.event_available_outlined, 'بداية العقد',
                        _v('contractDate')),
                    _Item(Icons.event_busy_outlined, 'نهاية العقد',
                        _v('endDate')),
                    _Item(Icons.timelapse_rounded, 'المدة',
                        _v('contractDuration')),
                    _Item(Icons.calendar_month_outlined, 'التقويم',
                        tenantData['calendarType'] == 'hijri'
                            ? 'هجري'
                            : 'ميلادي'),
                    _Item(Icons.payments_outlined, 'قيمة الإيجار',
                        _v('rentAmount')),
                    _Item(Icons.repeat_rounded, 'نوع الإيجار', _v('rentType')),
                  ]),
                  _section('الوحدة', [
                    _Item(Icons.home_work_outlined, 'العقار',
                        _v('propertyName')),
                    _Item(Icons.apartment_rounded, 'رقم الشقة',
                        _v('apartmentNumber')),
                    _Item(Icons.layers_outlined, 'الدور', _v('floor')),
                    _Item(Icons.location_city_outlined, 'المدينة', _v('city')),
                    _Item(Icons.map_outlined, 'الحي', _v('district')),
                  ]),
                  _section('المالك', [
                    _Item(Icons.person_outline, 'اسم المالك', _v('ownerName')),
                    _Item(Icons.phone_outlined, 'جوال المالك',
                        _v('ownerPhone')),
                  ]),
                  if (_v('notes', '').isNotEmpty)
                    _section('ملاحظات', [
                      _Item(Icons.notes_rounded, 'ملاحظات', _v('notes')),
                    ]),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(String title, List<_Item> items) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        color: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.borderGray),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
            child: Text(title,
                style: const TextStyle(
                    color: AppColors.goldText,
                    fontWeight: FontWeight.w800,
                    fontSize: 15)),
          ),
          for (int i = 0; i < items.length; i++) ...[
            if (i > 0)
              const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              dense: true,
              leading: Icon(items[i].icon, color: AppColors.navyDark),
              title: Text(items[i].label,
                  style: const TextStyle(
                      color: AppColors.textSub, fontSize: 13)),
              subtitle: Text(items[i].value,
                  style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 15,
                      fontWeight: FontWeight.w700)),
            ),
          ],
        ],
      ),
    );
  }
}

class _Item {
  const _Item(this.icon, this.label, this.value);
  final IconData icon;
  final String label;
  final String value;
}
