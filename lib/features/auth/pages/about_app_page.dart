import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/portal_ui.dart';

/// صفحة عن التطبيق (متاحة قبل تسجيل الدخول)
class AboutAppPage extends StatelessWidget {
  const AboutAppPage({super.key});

  static const _features = [
    ('🏢', 'إدارة العقارات', 'العقارات والوحدات والمستأجرين والعقود والدفعات'),
    ('💰', 'المصروفات', 'تسجيل المصروفات وتوزيعها على العقارات'),
    ('🔧', 'الصيانة', 'أصحاب مهن موثوقون ومراسلة مباشرة'),
    ('🔑', 'بوابة المستأجر', 'متابعة العقد والدفعات وطلبات الصيانة'),
    ('🛠️', 'بوابة مزود الخدمة', 'استقبال طلبات الصيانة وإدارة حالة الاستعداد'),
    ('🔔', 'تنبيهات ذكية', 'إشعار بمواعيد الإيجارات قبل استحقاقها'),
  ];

  @override
  Widget build(BuildContext context) {
    return PortalAuthScaffold(
      title: 'عن التطبيق',
      subtitle: 'Livora — منصتك لإدارة العقارات والإيجارات والخدمات',
      children: [
        const Text(
          'منصة متكاملة لإدارة العقارات بشكل احترافي، تجمع المالك والمستأجر ومزود الخدمة في مكان واحد بسهولة ووضوح.',
          style: TextStyle(
            color: AppColors.textStrong,
            fontSize: 15,
            height: 1.9,
          ),
        ),
        const SizedBox(height: 22),
        for (final f in _features) ...[
          PortalCard(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            child: Row(
              children: [
                EmojiBox(f.$1, size: 46),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        f.$2,
                        style: const TextStyle(
                          color: AppColors.navyDark,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        f.$3,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],
      ],
    );
  }
}
