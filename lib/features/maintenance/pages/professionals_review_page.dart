import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contact_launcher.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/widgets/professional_widgets.dart';

/// ═════════════════════════════════════════════════════════════
///  مراجعة أصحاب المهن (للمدير فقط: users/{uid}.role == 'admin')
///  اعتماد / إيقاف / توثيق / رفض الطلب
/// ═════════════════════════════════════════════════════════════
class ProfessionalsReviewPage extends StatefulWidget {
  const ProfessionalsReviewPage({super.key});

  @override
  State<ProfessionalsReviewPage> createState() =>
      _ProfessionalsReviewPageState();
}

class _ProfessionalsReviewPageState extends State<ProfessionalsReviewPage> {
  static CollectionReference<Map<String, dynamic>> get _col =>
      AppDb.instance.collection('professionals');

  late final Stream<List<Professional>> _pending = _watch(false);
  late final Stream<List<Professional>> _approved = _watch(true);

  static Stream<List<Professional>> _watch(bool approved) => _col
      .where('isApproved', isEqualTo: approved)
      .snapshots()
      .map((s) => s.docs.map(Professional.fromDoc).toList()
        ..sort((a, b) => a.name.compareTo(b.name)));

  Future<void> _update(Professional p, Map<String, dynamic> data,
      String done) async {
    try {
      await _col.doc(p.id).update({
        ...data,
        'reviewedAt': FieldValue.serverTimestamp(),
      });
      if (mounted) showAppSnack(context, done, color: const Color(0xFF16A34A));
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر التحديث: $e', color: Colors.red.shade700);
      }
    }
  }

  Future<void> _reject(Professional p) async {
    final ok = await showConfirmDialog(
      context,
      title: 'رفض الطلب',
      message: 'سيتم حذف ملف "${p.name}" نهائياً. متابعة؟',
      confirmLabel: 'رفض وحذف',
    );
    if (!ok) return;
    try {
      await _col.doc(p.id).delete();
      if (mounted) showAppSnack(context, 'تم رفض الطلب');
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر الحذف: $e', color: Colors.red.shade700);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DefaultTabController(
        length: 2,
        child: Scaffold(
          backgroundColor: AppColors.whiteBg,
          appBar: AppBar(
            title: const Text('مراجعة أصحاب المهن'),
            bottom: const TabBar(
              indicatorColor: AppColors.goldPrimary,
              indicatorWeight: 3,
              labelColor: AppColors.goldAccent,
              unselectedLabelColor: Colors.white70,
              labelStyle: TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.w800,
                  fontSize: 14),
              tabs: [
                Tab(text: 'قيد المراجعة'),
                Tab(text: 'المعتمدون'),
              ],
            ),
          ),
          body: TabBarView(
            children: [
              _list(_pending, pending: true),
              _list(_approved, pending: false),
            ],
          ),
        ),
      ),
    );
  }

  Widget _list(Stream<List<Professional>> stream, {required bool pending}) {
    return StreamBuilder<List<Professional>>(
      stream: stream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
            child: EmptyView(
              icon: Icons.lock_outline_rounded,
              title: 'لا توجد صلاحية أو تعذر التحميل',
              subtitle: '${snap.error}',
            ),
          );
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final list = snap.data!;
        if (list.isEmpty) {
          return Center(
            child: EmptyView(
              icon: pending ? Icons.inbox_rounded : Icons.engineering_rounded,
              title: pending ? 'لا توجد طلبات جديدة' : 'لا يوجد معتمدون بعد',
            ),
          );
        }
        return ListView.separated(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          itemCount: list.length,
          separatorBuilder: (_, __) => const SizedBox(height: 10),
          itemBuilder: (context, i) =>
              PageWidth(maxWidth: 820, child: _tile(list[i], pending)),
        );
      },
    );
  }

  Widget _tile(Professional p, bool pending) {
    final prof = p.professionInfo;
    final info = [
      prof.label,
      if (p.city.isNotEmpty) p.city,
      if (p.yearsExperience > 0) 'خبرة ${p.yearsExperience} سنة',
      p.hasAppAccount ? 'له حساب في التطبيق' : 'بدون حساب (واتساب)',
    ].join(' • ');

    return AppCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              ProAvatar(
                name: p.name,
                profession: prof,
                imageUrl: p.imageUrl,
                verified: p.isVerified,
                size: 52,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(p.name,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w900)),
                    Text(info,
                        style: TextStyle(
                            color: prof.color,
                            fontSize: 12,
                            fontWeight: FontWeight.w700)),
                    InkWell(
                      onTap: () => ContactLauncher.call(p.phone),
                      child: Text(p.phone,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              color: AppColors.textSub, fontSize: 12.5)),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (p.bio.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(p.bio,
                style: const TextStyle(
                    color: AppColors.textBody, fontSize: 12.5, height: 1.6)),
          ],
          if (p.services.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text('الخدمات: ${p.services.join('، ')}',
                style:
                    const TextStyle(color: AppColors.textSub, fontSize: 12)),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (pending)
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFF16A34A)),
                  onPressed: () => _update(
                      p, {'isApproved': true}, 'تم اعتماد ${p.name}'),
                  icon: const Icon(Icons.check_circle_rounded, size: 18),
                  label: const Text('اعتماد'),
                )
              else
                OutlinedButton.icon(
                  onPressed: () => _update(p, {'isApproved': false},
                      'تم إيقاف ظهور ${p.name}'),
                  icon: const Icon(Icons.visibility_off_rounded, size: 18),
                  label: const Text('إيقاف الظهور'),
                ),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                    foregroundColor: const Color(0xFF0284C7)),
                onPressed: () => _update(
                    p,
                    {'isVerified': !p.isVerified},
                    p.isVerified ? 'تم إلغاء التوثيق' : 'تم توثيق ${p.name}'),
                icon: Icon(
                    p.isVerified
                        ? Icons.remove_moderator_rounded
                        : Icons.verified_rounded,
                    size: 18),
                label: Text(p.isVerified ? 'إلغاء التوثيق' : 'توثيق'),
              ),
              if (!pending)
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.goldDark),
                  onPressed: () => _update(
                      p,
                      {'isFeatured': !p.isFeatured},
                      p.isFeatured
                          ? 'أُزيل ${p.name} من المقترحين'
                          : 'أصبح ${p.name} مقترحاً لكل المستخدمين'),
                  icon: Icon(
                      p.isFeatured
                          ? Icons.star_rounded
                          : Icons.star_border_rounded,
                      size: 18),
                  label:
                      Text(p.isFeatured ? 'إلغاء الاقتراح' : 'اقتراح للمستخدمين'),
                ),
              if (pending)
                TextButton.icon(
                  style: TextButton.styleFrom(
                      foregroundColor: Colors.red.shade700),
                  onPressed: () => _reject(p),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('رفض'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
