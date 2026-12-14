import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contact_launcher.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/pages/chat_page.dart';

// ═════════════════════════════════════════════════════════════
//  إجراءات التواصل مع صاحب المهنة
// ═════════════════════════════════════════════════════════════

/// "مراسلة": محادثة داخل التطبيق إن كان له حساب، وإلا واتساب
Future<void> messageProfessional(BuildContext context, Professional p) async {
  if (p.uid != null && p.uid == ChatRepository.uid) {
    showAppSnack(context, 'هذا ملفك كصاحب مهنة');
    return;
  }
  if (!p.hasAppAccount) {
    await whatsAppProfessional(context, p);
    return;
  }
  try {
    final id = await ChatRepository.openWith(p);
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => ChatPage(conversationId: id)),
    );
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'تعذر فتح المحادثة: $e',
          color: Colors.red.shade700);
    }
  }
}

Future<void> whatsAppProfessional(BuildContext context, Professional p) async {
  final ok = await ContactLauncher.whatsApp(
    p.whatsappNumber,
    message:
        'السلام عليكم ${p.name}، تواصلت معك عبر تطبيق Livora بخصوص خدمة ${p.professionInfo.label}.',
  );
  if (!ok && context.mounted) {
    showAppSnack(context, 'تعذر فتح واتساب', color: Colors.red.shade700);
  }
}

Future<void> callProfessional(BuildContext context, Professional p) async {
  final ok = await ContactLauncher.call(p.phone);
  if (!ok && context.mounted) {
    showAppSnack(context, 'تعذر إجراء الاتصال', color: Colors.red.shade700);
  }
}

// ═════════════════════════════════════════════════════════════
//  صورة / أحرف صاحب المهنة
// ═════════════════════════════════════════════════════════════
class ProAvatar extends StatelessWidget {
  const ProAvatar({
    super.key,
    required this.name,
    required this.profession,
    this.imageUrl = '',
    this.size = 56,
    this.verified = false,
  });

  final String name;
  final Profession profession;
  final String imageUrl;
  final double size;
  final bool verified;

  @override
  Widget build(BuildContext context) {
    final trimmed = name.trim();
    final letter = trimmed.isEmpty ? '؟' : trimmed.characters.first;
    final fallback = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [profession.color, profession.color.withValues(alpha: 0.7)],
        ),
        borderRadius: BorderRadius.circular(size * 0.3),
      ),
      alignment: Alignment.center,
      child: Text(letter,
          style: TextStyle(
              color: Colors.white,
              fontSize: size * 0.42,
              fontWeight: FontWeight.w900)),
    );

    return Stack(
      clipBehavior: Clip.none,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(size * 0.3),
          child: imageUrl.isEmpty
              ? fallback
              : Image.network(
                  imageUrl,
                  width: size,
                  height: size,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => fallback,
                ),
        ),
        // أيقونة المهنة أسفل الصورة
        PositionedDirectional(
          bottom: -4,
          end: -4,
          child: Container(
            padding: EdgeInsets.all(size * 0.06),
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.borderGray),
            ),
            child: Icon(profession.icon,
                size: size * 0.26, color: profession.color),
          ),
        ),
        if (verified)
          PositionedDirectional(
            top: -4,
            end: -4,
            child: Container(
              decoration: const BoxDecoration(
                  color: Colors.white, shape: BoxShape.circle),
              child: Icon(Icons.verified_rounded,
                  size: size * 0.3, color: const Color(0xFF0284C7)),
            ),
          ),
      ],
    );
  }
}

/// ★ 4.8 (120) أو "جديد"
class RatingLine extends StatelessWidget {
  const RatingLine({
    super.key,
    required this.rating,
    required this.count,
    this.size = 13,
  });

  final double rating;
  final int count;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (count <= 0) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFF0284C7).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text('جديد',
            style: TextStyle(
                color: const Color(0xFF0284C7),
                fontSize: size - 1.5,
                fontWeight: FontWeight.w800)),
      );
    }
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.star_rounded,
            color: const Color(0xFFF59E0B), size: size + 4),
        const SizedBox(width: 2),
        Text(rating.toStringAsFixed(1),
            style: TextStyle(
                color: AppColors.textDark,
                fontSize: size,
                fontWeight: FontWeight.w900)),
        const SizedBox(width: 3),
        Text('($count)',
            style: TextStyle(color: AppColors.textSub, fontSize: size - 1.5)),
      ],
    );
  }
}

/// شارة متاح / مشغول
class AvailabilityPill extends StatelessWidget {
  const AvailabilityPill({super.key, required this.available});
  final bool available;

  @override
  Widget build(BuildContext context) {
    final c = available ? const Color(0xFF16A34A) : const Color(0xFF94A3B8);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 4),
          Text(available ? 'متاح' : 'مشغول',
              style: TextStyle(
                  color: c, fontSize: 11, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  الكرت التعريفي لصاحب المهنة
// ═════════════════════════════════════════════════════════════
class ProfessionalCard extends StatelessWidget {
  const ProfessionalCard({
    super.key,
    required this.pro,
    required this.onOpen,
    this.saved = false,
    this.onToggleSave,
  });

  final Professional pro;
  final VoidCallback onOpen;

  /// محفوظ في "جهاتي"؟
  final bool saved;
  final VoidCallback? onToggleSave;

  @override
  Widget build(BuildContext context) {
    final prof = pro.professionInfo;
    final meta = [
      prof.label,
      if (pro.city.isNotEmpty) pro.city,
      if (pro.yearsExperience > 0) 'خبرة ${pro.yearsExperience} سنة',
    ].join(' • ');

    return AppCard(
      padding: EdgeInsets.zero,
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // شريط علوي بلون المهنة
          Container(
            height: 6,
            decoration: BoxDecoration(
              color: prof.color,
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(18)),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ProAvatar(
                      name: pro.name,
                      profession: prof,
                      imageUrl: pro.imageUrl,
                      verified: pro.isVerified,
                      size: 58,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(pro.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: AppColors.textDark,
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w900)),
                              ),
                              const SizedBox(width: 6),
                              AvailabilityPill(available: pro.isAvailable),
                              if (onToggleSave != null)
                                SaveHeartButton(
                                    saved: saved, onTap: onToggleSave!),
                            ],
                          ),
                          if (pro.isFeatured)
                            const Padding(
                              padding: EdgeInsets.only(top: 2),
                              child: FeaturedTag(),
                            ),
                          const SizedBox(height: 3),
                          Text(meta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                  color: prof.color,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              RatingLine(
                                  rating: pro.rating, count: pro.ratingCount),
                              if (pro.jobsCount > 0) ...[
                                const SizedBox(width: 10),
                                const Icon(Icons.task_alt_rounded,
                                    size: 14, color: AppColors.textSub),
                                const SizedBox(width: 3),
                                Text('${pro.jobsCount} عمل',
                                    style: const TextStyle(
                                        color: AppColors.textSub,
                                        fontSize: 11.5)),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                if (pro.bio.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(pro.bio,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textBody,
                          fontSize: 12.5,
                          height: 1.6)),
                ],
                if (pro.services.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in pro.services.take(3))
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceGray,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(s,
                              style: const TextStyle(
                                  color: AppColors.textBody,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600)),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 42,
                        child: FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.navyDark,
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => messageProfessional(context, pro),
                          icon: Icon(
                              pro.hasAppAccount
                                  ? Icons.chat_rounded
                                  : Icons.chat_bubble_outline_rounded,
                              size: 18),
                          label: const Text('مراسلة',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    _squareButton(
                      icon: Icons.call_rounded,
                      color: const Color(0xFF16A34A),
                      tooltip: 'اتصال',
                      onTap: pro.phone.isEmpty
                          ? null
                          : () => callProfessional(context, pro),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: SizedBox(
                        height: 42,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.goldDark,
                            side:
                                const BorderSide(color: AppColors.goldPrimary),
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: onOpen,
                          icon: const Icon(Icons.badge_rounded, size: 18),
                          label: const Text('الملف التعريفي',
                              maxLines: 1,
                              style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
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

  Widget _squareButton({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback? onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withValues(alpha: onTap == null ? 0.05 : 0.12),
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: SizedBox(
            width: 42,
            height: 42,
            child: Icon(icon,
                color: onTap == null ? AppColors.textHint : color, size: 20),
          ),
        ),
      ),
    );
  }
}

/// زر القلب: حفظ صاحب المهنة في "جهاتي"
class SaveHeartButton extends StatelessWidget {
  const SaveHeartButton({super.key, required this.saved, required this.onTap});

  final bool saved;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: saved ? 'إزالة من جهاتي' : 'حفظ في جهاتي',
      visualDensity: VisualDensity.compact,
      onPressed: onTap,
      icon: AnimatedSwitcher(
        duration: const Duration(milliseconds: 180),
        transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
        child: Icon(
          saved ? Icons.favorite_rounded : Icons.favorite_border_rounded,
          key: ValueKey(saved),
          color: saved ? const Color(0xFFE11D48) : AppColors.textHint,
          size: 22,
        ),
      ),
    );
  }
}

/// شارة "مقترح من الإدارة"
class FeaturedTag extends StatelessWidget {
  const FeaturedTag({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: AppColors.goldPrimary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.workspace_premium_rounded,
              size: 12, color: AppColors.goldDark),
          SizedBox(width: 3),
          Text('مقترح من الإدارة',
              style: TextStyle(
                  color: AppColors.goldDark,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }
}

/// حفظ/إزالة من الدليل مع رسالة تأكيد
Future<void> toggleSaveProfessional(
    BuildContext context, Professional p, bool saved) async {
  try {
    final nowSaved = await MyContactsRepository.toggleDirectory(p, saved);
    if (context.mounted) {
      showAppSnack(
          context,
          nowSaved
              ? 'تم حفظ ${p.name} في جهاتي ⭐'
              : 'تمت إزالة ${p.name} من جهاتي');
    }
  } catch (e) {
    if (context.mounted) {
      showAppSnack(context, 'تعذر الحفظ: $e', color: Colors.red.shade700);
    }
  }
}
