import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/portal_ui.dart';
import 'package:liver/features/tenant_portal/pages/tenant_home_page.dart';

/// قائمة عقود المستأجر (عند وجود أكثر من عقد لنفس الجوال)
class TenantContractsPage extends StatelessWidget {
  const TenantContractsPage({super.key, required this.contracts});

  final List<Map<String, dynamic>> contracts;

  static Color _statusColor(String status) => status == 'نشط'
      ? const Color(0xFF16A34A)
      : status.isEmpty
          ? AppColors.textMuted
          : const Color(0xFFDC2626);

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.white,
        appBar: AppBar(title: const Text('قسم العقود')),
        body: ListView.separated(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
          itemCount: contracts.length,
          separatorBuilder: (_, __) => const SizedBox(height: 14),
          itemBuilder: (context, i) {
            final c = contracts[i];
            final status = '${c['contractStatus'] ?? ''}';
            final apt = '${c['apartmentNumber'] ?? ''}'.trim();
            final title = [
              '${c['propertyName'] ?? ''}'.trim(),
              if (apt.isNotEmpty) 'شقة $apt',
            ].where((e) => e.isNotEmpty).join(' - ');
            return Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 720),
                child: PortalCard(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(
                      builder: (_) => TenantHomePage(tenantData: c))),
                  child: Row(
                    children: [
                      const EmojiIcon('📜', size: 28),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              title.isEmpty ? 'عقد إيجار' : title,
                              style: const TextStyle(
                                color: AppColors.navyDark,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'عقد رقم ${c['contractNumber'] ?? ''}',
                              style: const TextStyle(
                                color: AppColors.textMuted,
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (status.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 12, vertical: 5),
                          decoration: BoxDecoration(
                            color: _statusColor(status).withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            status,
                            style: TextStyle(
                              color: _statusColor(status),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
