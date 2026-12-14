import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';

/// صفحة سياسة الخصوصية
/// غيّر البريد في آخر قسم إلى بريد الدعم الحقيقي
class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  static const String lastUpdated = '23 سبتمبر 2026';

  static const String _intro =
      'توضح هذه السياسة كيف يجمع تطبيق Livora (المقدَّم من MansourSoft) بياناتك ويستخدمها ويحميها عند استخدامك للتطبيق على الجوال أو الويب. باستخدامك للتطبيق فإنك توافق على ما ورد في هذه السياسة.';

  static const List<_Section> _sections = [
    _Section(
      'البيانات التي نجمعها',
      [
        'بيانات الحساب: الاسم والبريد الإلكتروني ورقم الجوال عند التسجيل.',
        'البيانات التي تُدخلها في التطبيق: العقارات والوحدات، وبيانات المستأجرين (الاسم ورقم الجوال)، والعقود والدفعات والملاحظات.',
        'بيانات الجهاز: اسم الجهاز ونوع النظام ومعرّف عشوائي يُنشئه التطبيق، وتُستخدم لميزة توثيق الأجهزة.',
        'رمز الإشعارات: لإرسال التنبيهات إلى جهازك.',
        'تقارير الأعطال: معلومات تقنية عند حدوث خطأ في التطبيق لتحسين استقراره.'
      ],
    ),
    _Section(
      'البصمة وبصمة الوجه',
      [
        'يستخدم التطبيق خاصية القفل الحيوي الموجودة في جهازك. تتم عملية التحقق بالكامل داخل الجهاز، ولا نستلم أو نخزّن أي بيانات بصمة أو صورة وجه.'
      ],
    ),
    _Section(
      'كيف نستخدم البيانات',
      [
        'تشغيل الخدمة: إدارة العقارات والعقود والمدفوعات وعرض التقارير.',
        'حماية الحساب: توثيق الأجهزة ومنع الدخول غير المصرّح به.',
        'إرسال الإشعارات: مثل تذكير الإيجارات المستحقة وانتهاء العقود.',
        'الدعم الفني وتحسين التطبيق وإصلاح الأخطاء.',
        'إدارة الاشتراك والتحقق من صلاحيته.'
      ],
    ),
    _Section(
      'مكان التخزين',
      [
        'تُخزَّن البيانات على خدمات Google Firebase (المصادقة وقاعدة البيانات والإشعارات وتقارير الأعطال)، وقد تكون خوادمها خارج المملكة العربية السعودية.'
      ],
    ),
    _Section(
      'مشاركة البيانات',
      [
        'لا نبيع بياناتك ولا نؤجرها ولا نستخدمها للإعلانات.',
        'لا نشارك البيانات إلا مع مزودي الخدمة التقنية اللازمين لتشغيل التطبيق (Google Firebase)، أو عند وجود طلب نظامي من جهة مختصة.'
      ],
    ),
    _Section(
      'بيانات المستأجرين',
      [
        'المالك أو المستخدم هو المسؤول عن البيانات التي يُدخلها عن مستأجريه، وعن وجود مسوّغ نظامي لجمعها.',
        'يمكن للمستأجر الاطلاع على عقده عبر بوابة المستأجر باستخدام رقم الجوال أو رقم العقد.'
      ],
    ),
    _Section(
      'مدة الاحتفاظ والحذف',
      [
        'نحتفظ بالبيانات طوال مدة نشاط حسابك.',
        'يمكنك حذف العقارات والعقود من داخل التطبيق في أي وقت.',
        'يمكنك طلب حذف حسابك وجميع بياناته بالتواصل معنا، ويتم الحذف خلال مدة لا تتجاوز 30 يوماً.'
      ],
    ),
    _Section(
      'حماية البيانات',
      [
        'نستخدم اتصالاً مشفّراً، وقواعد صلاحيات تمنع وصول أي مستخدم لبيانات غيره، إضافة إلى توثيق الأجهزة والقفل الحيوي.',
        'لا يوجد نظام آمن بنسبة 100%، لذا ننصح بعدم مشاركة كلمة المرور مع أحد.'
      ],
    ),
    _Section(
      'حقوقك',
      [
        'وفق نظام حماية البيانات الشخصية في المملكة العربية السعودية يحق لك:',
        'الاطلاع على بياناتك والحصول على نسخة منها.',
        'تصحيح البيانات غير الدقيقة.',
        'طلب حذف بياناتك.',
        'سحب موافقتك على المعالجة.'
      ],
    ),
    _Section(
      'الأطفال',
      [
        'التطبيق موجّه لأصحاب العقارات والمستخدمين البالغين، وليس موجهاً لمن هم دون 18 عاماً.'
      ],
    ),
    _Section(
      'التعديلات على السياسة',
      [
        'قد نحدّث هذه السياسة من وقت لآخر، وسيظهر تاريخ آخر تحديث أعلى الصفحة. التعديلات الجوهرية سنبلغك بها داخل التطبيق.'
      ],
    ),
    _Section(
      'التواصل معنا',
      [
        'لأي استفسار أو طلب يخص بياناتك: support@example.com'
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(title: const Text('سياسة الخصوصية')),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 20, 16, 32),
              children: [
                Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: AppColors.navyDark,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Row(
                        children: [
                          Icon(Icons.privacy_tip_rounded,
                              color: AppColors.goldPrimary, size: 28),
                          SizedBox(width: 10),
                          Text('سياسة الخصوصية',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800)),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text('آخر تحديث: $lastUpdated',
                          style: const TextStyle(
                              color: Colors.white70, fontSize: 13)),
                      const SizedBox(height: 12),
                      const Text(_intro,
                          style: TextStyle(
                              color: Colors.white, height: 1.7)),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < _sections.length; i++)
                  _buildSection(i + 1, _sections[i]),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildSection(int n, _Section s) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderGray),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('$n. ${s.title}',
              style: const TextStyle(
                  color: AppColors.navyDark,
                  fontSize: 16.5,
                  fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          for (final p in s.points)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 9, left: 8),
                    child: CircleAvatar(
                        radius: 3, backgroundColor: AppColors.goldPrimary),
                  ),
                  Expanded(
                    child: SelectableText(p,
                        style: const TextStyle(
                            color: Color(0xFF444444), height: 1.7)),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _Section {
  final String title;
  final List<String> points;
  const _Section(this.title, this.points);
}
