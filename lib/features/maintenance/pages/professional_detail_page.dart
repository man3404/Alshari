import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/pages/join_professional_page.dart';
import 'package:liver/features/maintenance/widgets/professional_widgets.dart';

/// الملف التعريفي الكامل لصاحب المهنة + أزرار التواصل
class ProfessionalDetailPage extends StatelessWidget {
  const ProfessionalDetailPage({super.key, required this.pro});

  final Professional pro;

  @override
  Widget build(BuildContext context) {
    final prof = pro.professionInfo;
    final isMine = pro.uid != null && pro.uid == ChatRepository.uid;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(
          backgroundColor: prof.color,
          title: Text(prof.label),
          actions: [
            if (!isMine)
              StreamBuilder<Set<String>>(
                stream: MyContactsRepository.watchSavedIds(),
                builder: (context, s) {
                  final saved = s.data?.contains(pro.id) ?? false;
                  return IconButton(
                    tooltip: saved ? 'إزالة من جهاتي' : 'حفظ في جهاتي',
                    onPressed: () =>
                        toggleSaveProfessional(context, pro, saved),
                    icon: Icon(
                      saved
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: Colors.white,
                    ),
                  );
                },
              ),
            if (isMine)
              IconButton(
                tooltip: 'تعديل ملفي',
                icon: const Icon(Icons.edit_rounded),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => const JoinProfessionalPage())),
              ),
          ],
        ),
        bottomNavigationBar: isMine ? null : _contactBar(context),
        body: ListView(
          padding: EdgeInsets.zero,
          children: [
            // ─── الرأس ───
            Container(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 26),
              decoration: BoxDecoration(
                color: prof.color,
                borderRadius:
                    const BorderRadius.vertical(bottom: Radius.circular(28)),
              ),
              child: PageWidth(
                maxWidth: 820,
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(32),
                      ),
                      child: ProAvatar(
                        name: pro.name,
                        profession: prof,
                        imageUrl: pro.imageUrl,
                        verified: pro.isVerified,
                        size: 92,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(pro.name,
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 21,
                                  fontWeight: FontWeight.w900)),
                        ),
                        if (pro.isVerified) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified_rounded,
                              color: Colors.white, size: 20),
                        ],
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      [prof.label, if (pro.city.isNotEmpty) pro.city]
                          .join(' • '),
                      style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 13,
                          fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: AvailabilityPill(available: pro.isAvailable),
                    ),
                  ],
                ),
              ),
            ),

            PageWidth(
              maxWidth: 820,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ─── أرقام سريعة ───
                    Row(
                      children: [
                        _stat(
                          icon: Icons.star_rounded,
                          color: const Color(0xFFF59E0B),
                          value: pro.ratingCount > 0
                              ? pro.rating.toStringAsFixed(1)
                              : 'جديد',
                          label: pro.ratingCount > 0
                              ? '${pro.ratingCount} تقييم'
                              : 'التقييم',
                        ),
                        const SizedBox(width: 10),
                        _stat(
                          icon: Icons.workspace_premium_rounded,
                          color: AppColors.goldPrimary,
                          value: pro.yearsExperience > 0
                              ? '${pro.yearsExperience}'
                              : '-',
                          label: 'سنوات الخبرة',
                        ),
                        const SizedBox(width: 10),
                        _stat(
                          icon: Icons.task_alt_rounded,
                          color: const Color(0xFF16A34A),
                          value: '${pro.jobsCount}',
                          label: 'عمل منجز',
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    if (isMine)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _infoBox(
                          Icons.badge_rounded,
                          pro.isApproved
                              ? 'هذا ملفك كصاحب مهنة وهو ظاهر للعملاء.'
                              : 'ملفك قيد المراجعة من الإدارة ولن يظهر للعملاء حتى اعتماده.',
                          AppColors.goldDark,
                        ),
                      )
                    else if (!pro.hasAppAccount)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: _infoBox(
                          Icons.info_outline_rounded,
                          'صاحب المهنة يستقبل الرسائل عبر واتساب. زر "مراسلة" يفتح محادثة واتساب مباشرة.',
                          const Color(0xFF0284C7),
                        ),
                      ),

                    if (pro.bio.isNotEmpty)
                      _block(
                        'نبذة',
                        Icons.person_rounded,
                        Text(pro.bio,
                            style: const TextStyle(
                                color: AppColors.textBody,
                                fontSize: 14,
                                height: 1.8)),
                      ),

                    if (pro.services.isNotEmpty)
                      _block(
                        'الخدمات',
                        Icons.handyman_rounded,
                        _chips(pro.services, prof.color),
                      ),

                    if (pro.areas.isNotEmpty || pro.city.isNotEmpty)
                      _block(
                        'مناطق الخدمة',
                        Icons.location_on_rounded,
                        _chips(pro.areas.isEmpty ? [pro.city] : pro.areas,
                            AppColors.navyDark),
                      ),

                    if (pro.workingHours.isNotEmpty)
                      _block(
                        'أوقات العمل',
                        Icons.schedule_rounded,
                        Text(pro.workingHours,
                            style: const TextStyle(
                                color: AppColors.textBody,
                                fontSize: 14,
                                fontWeight: FontWeight.w600)),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _contactBar(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.whiteCard,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        // ارتفاع ثابت للشريط حتى لا يتمدد ويغطي الملف التعريفي
        child: SizedBox(
          height: 76,
          child: PageWidth(
            maxWidth: 820,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.navyDark,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => messageProfessional(context, pro),
                        icon: const Icon(Icons.chat_rounded),
                        label: const Text('مراسلة',
                            style: TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 52,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF16A34A),
                          side: const BorderSide(color: Color(0xFF16A34A)),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: pro.phone.isEmpty
                            ? null
                            : () => callProfessional(context, pro),
                        icon: const Icon(Icons.call_rounded),
                        label: const Text('اتصال',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                  if (pro.hasAppAccount && pro.whatsappNumber.isNotEmpty) ...[
                    const SizedBox(width: 10),
                    SizedBox(
                      height: 52,
                      width: 52,
                      child: IconButton.filledTonal(
                        tooltip: 'واتساب',
                        onPressed: () => whatsAppProfessional(context, pro),
                        icon: const Icon(Icons.chat_bubble_outline_rounded),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _stat({
    required IconData icon,
    required Color color,
    required String value,
    required String label,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14),
        decoration: BoxDecoration(
          color: AppColors.whiteCard,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderGray),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(height: 4),
            Text(value,
                style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 17,
                    fontWeight: FontWeight.w900)),
            Text(label,
                style:
                    const TextStyle(color: AppColors.textSub, fontSize: 11.5)),
          ],
        ),
      ),
    );
  }

  Widget _block(String title, IconData icon, Widget child) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(title, icon: icon),
            child,
          ],
        ),
      ),
    );
  }

  Widget _chips(List<String> items, Color color) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final s in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: color.withValues(alpha: 0.25)),
            ),
            child: Text(s,
                style: TextStyle(
                    color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
      ],
    );
  }

  Widget _infoBox(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.25)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    color: color,
                    fontSize: 12.5,
                    height: 1.6,
                    fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
