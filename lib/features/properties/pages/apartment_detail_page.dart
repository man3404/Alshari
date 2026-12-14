import 'package:flutter/material.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:hijri/hijri_calendar.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/features/contracts/pages/add_contract_page.dart';
import 'package:liver/features/contracts/services/contract_pdf.dart';
import 'package:liver/features/contracts/pages/edit_contract_page.dart';

// ─── ألوان مختصرة للكود القديم (PDF / رسائل) ──
class _C {
  static const goldPrimary = AppColors.goldPrimary;
  static const redAccent = FormColors.red;
}

class ApartmentDetailPage extends StatefulWidget {
  final String apartmentId;
  final String apartmentNumber;

  const ApartmentDetailPage({
    super.key,
    required this.apartmentId,
    required this.apartmentNumber,
  });

  @override
  State<ApartmentDetailPage> createState() => _ApartmentDetailPageState();
}

class _ApartmentDetailPageState extends State<ApartmentDetailPage>
    with SingleTickerProviderStateMixin {
  String get _userId => FirebaseAuth.instance.currentUser?.uid ?? '';

  String displaySaudiPhone(String phone) {
    phone = phone.trim();
    if (phone.startsWith('+966')) return '0${phone.substring(4)}';
    if (phone.startsWith('966')) return '0${phone.substring(3)}';
    return phone;
  }

  late AnimationController _animController;
  late Animation<double> _fadeAnim;

  // تُنشأ مرة واحدة بدل إعادة الاشتراك مع كل build
  late final Stream<DocumentSnapshot<Map<String, dynamic>>> _apartmentStream =
      AppDb.instance
          .collection('apartments')
          .doc(widget.apartmentId)
          .snapshots();

  late final Stream<QuerySnapshot<Map<String, dynamic>>> _contractsStream =
      AppDb.instance
          .collection('contracts')
          .where('apartmentId', isEqualTo: widget.apartmentId)
          .where('userId', isEqualTo: _userId)
          .orderBy('createdAt', descending: true)
          .snapshots();

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _fadeAnim =
        CurvedAnimation(parent: _animController, curve: Curves.easeInOut);
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // ─── أرشفة العقد ──────────────────────────
  Future<void> _deleteContract(String contractId) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: Dialog(
          backgroundColor: AppColors.whiteCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.navyDark.withValues(alpha: 0.08),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.archive_outlined,
                        color: AppColors.navyDark, size: 32),
                  ),
                  const SizedBox(height: 16),
                  const Text('أرشفة العقد',
                      style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 18,
                          fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  const Text(
                    'سيُنقل العقد إلى الأرشيف وتصبح الشقة شاغرة.\nيمكنك مراجعته لاحقاً من أرشيف المستأجرين.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: AppColors.textSub, fontSize: 13, height: 1.6),
                  ),
                  const SizedBox(height: 22),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textBody,
                            side: const BorderSide(color: AppColors.borderGray),
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => Navigator.pop(ctx, false),
                          child: const Text('إلغاء',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.navyDark,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('أرشفة',
                              style: TextStyle(fontWeight: FontWeight.w800)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (confirm != true) return;

    try {
      final db = AppDb.instance;
      final ref = db.collection('contracts').doc(contractId);
      final snap = await ref.get();
      if (snap.exists) {
        // نسخ + حذف في عملية واحدة: لا يضيع العقد ولا يتكرر
        final batch = db.batch();
        batch.set(db.collection('contracts_archive').doc(), {
          ...?snap.data(),
          'archivedAt': FieldValue.serverTimestamp(),
        });
        batch.delete(ref);
        await batch.commit();
      }
      if (mounted) _showSnack('تم نقل العقد إلى الأرشيف', AppColors.navyDark);
    } catch (e) {
      if (mounted) _showSnack('خطأ في الأرشفة: $e', _C.redAccent);
    }
  }

  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg,
          style: const TextStyle(
              color: Colors.white, fontWeight: FontWeight.w600)),
      backgroundColor: color,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.all(16),
    ));
  }

  // ─── حسابات ───────────────────────────────
  double _calculateRemainingAmount(List<dynamic> installments) {
    double r = 0;
    for (var i in installments) {
      if (i['isPaid'] != true)
        r += double.tryParse(i['amount']?.toString() ?? '0') ?? 0;
    }
    return r;
  }

  double _calculatePaidAmount(List<dynamic> installments) {
    double p = 0;
    for (var i in installments) {
      if (i['isPaid'] == true)
        p += double.tryParse(i['amount']?.toString() ?? '0') ?? 0;
    }
    return p;
  }

  // ─── أدوات ────────────────────────────────
  String _s(dynamic v) {
    final t = (v ?? '').toString().trim();
    return t.isEmpty ? '—' : t;
  }

  double _toNum(dynamic v) =>
      double.tryParse((v ?? '0').toString().replaceAll(',', '')) ?? 0;

  String _money(num v) => '${NumberFormat('#,##0.##', 'en').format(v)} ر.س';

  // ─── تصدير PDF (التصميم في contract_pdf.dart) ───
  Future<void> _exportContractToPdf(
      Map<String, dynamic> contract, Map<String, dynamic> apartment) async {
    bool loadingOpen = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: _C.goldPrimary),
      ),
    );

    void closeLoading() {
      if (loadingOpen && mounted) {
        loadingOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
    }

    try {
      final bytes = await ContractPdf.build(contract, apartment);
      closeLoading();
      await ContractPdf.share(bytes, contract);
    } catch (e) {
      closeLoading();
      debugPrint('❌ PDF export error: $e');
      if (mounted) _showSnack('تعذر إنشاء ملف PDF', _C.redAccent);
    }
  }

  // ══════════════════════════════════════════
  //  أدوات العرض
  // ══════════════════════════════════════════
  static const _slate = Color(0xFF64748B);

  DateTime? _parseAnyDate(String s) {
    s = s.trim();
    if (s.isEmpty) return null;
    try {
      if (s.contains('/')) {
        final p = s.split('/');
        if (p.length != 3) return null;
        final d = int.parse(p[0]), m = int.parse(p[1]), y = int.parse(p[2]);
        if (y < 1600) {
          final g = HijriCalendar().hijriToGregorian(y, m, d);
          return DateTime(g.year, g.month, g.day);
        }
        return DateTime(y, m, d);
      }
      final d = DateTime.parse(s);
      return DateTime(d.year, d.month, d.day);
    } catch (_) {
      return null;
    }
  }

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  ({String label, Color color, IconData icon}) _instStatus(Map inst) {
    if (inst['isPaid'] == true) {
      return (
        label: 'مدفوع',
        color: FormColors.green,
        icon: Icons.check_rounded
      );
    }
    final d = _parseAnyDate('${inst['dueDate'] ?? ''}');
    if (d == null) {
      return (label: 'غير مدفوع', color: _slate, icon: Icons.pending_outlined);
    }
    final diff = d.difference(_today).inDays;
    if (diff < 0) {
      return (
        label: 'متأخر ${-diff} يوم',
        color: FormColors.red,
        icon: Icons.priority_high_rounded
      );
    }
    if (diff == 0) {
      return (label: 'مستحق اليوم', color: FormColors.amber, icon: Icons.today);
    }
    if (diff <= 20) {
      return (
        label: 'خلال $diff يوم',
        color: FormColors.amber,
        icon: Icons.schedule_rounded
      );
    }
    return (label: 'قادم', color: _slate, icon: Icons.event_outlined);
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
        body: StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
          stream: _apartmentStream,
          builder: (context, aptSnap) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _contractsStream,
              builder: (context, cSnap) {
                final error = aptSnap.error ?? cSnap.error;
                final loading = !aptSnap.hasData || !cSnap.hasData;
                final aptData = aptSnap.data?.data();
                final docs = cSnap.data?.docs ?? const [];
                final contractDoc = docs.isNotEmpty ? docs.first : null;
                final contract = contractDoc?.data();

                Widget content;
                if (error != null) {
                  debugPrint('ApartmentDetailPage error: $error');
                  content = _centerMessage(
                      Icons.cloud_off_rounded, 'تعذّر تحميل البيانات');
                } else if (loading) {
                  content = const Center(
                    child: CircularProgressIndicator(
                        color: AppColors.goldPrimary, strokeWidth: 2.5),
                  );
                } else if (aptData == null) {
                  content = _centerMessage(
                      Icons.search_off_rounded, 'الشقة غير موجودة');
                } else if (contract == null) {
                  content = _buildEmptyContract();
                } else {
                  content = _buildContractBody(contract);
                }

                return Column(
                  children: [
                    _buildHero(aptData, contract),
                    Expanded(
                      child: FadeTransition(opacity: _fadeAnim, child: content),
                    ),
                    if (contract != null && aptData != null)
                      _buildActionBar(contractDoc!.id, contract, aptData),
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
                style: const TextStyle(
                    color: AppColors.textSub, fontWeight: FontWeight.w600)),
          ],
        ),
      );

  // ══════════════════════════════════════════
  //  الهيدر
  // ══════════════════════════════════════════
  Widget _buildHero(Map<String, dynamic>? apt, Map<String, dynamic>? contract) {
    final rented = contract != null;
    final propertyName = (contract?['propertyName'] ?? '').toString().trim();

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
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _glassIconButton(Icons.arrow_forward_ios_rounded,
                          () => Navigator.maybePop(context)),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              propertyName.isEmpty
                                  ? 'تفاصيل الشقة'
                                  : propertyName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: AppColors.goldAccent,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'شقة رقم ${widget.apartmentNumber}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.w800),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: (rented ? FormColors.green : _slate)
                              .withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(
                              color: (rented
                                      ? const Color(0xFF4ADE80)
                                      : Colors.white38)
                                  .withValues(alpha: 0.6)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                                rented
                                    ? Icons.key_rounded
                                    : Icons.door_front_door_outlined,
                                size: 14,
                                color: rented
                                    ? const Color(0xFF4ADE80)
                                    : Colors.white70),
                            const SizedBox(width: 5),
                            Text(rented ? 'مؤجرة' : 'شاغرة',
                                style: TextStyle(
                                    color: rented
                                        ? const Color(0xFF4ADE80)
                                        : Colors.white70,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  if (apt != null) ...[
                    const SizedBox(height: 18),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _heroChip(
                            Icons.layers_rounded, 'الدور', _s(apt['floor'])),
                        _heroChip(Icons.meeting_room_rounded, 'النوع',
                            _s(apt['type'])),
                        _heroChip(Icons.bathtub_outlined, 'دورات المياه',
                            _s(apt['bathrooms'])),
                        _heroChip(Icons.kitchen_rounded, 'المطبخ',
                            apt['hasKitchen'] == true ? 'يوجد' : 'لا يوجد'),
                      ],
                    ),
                    // ── رقم عداد الكهرباء بخط كبير وواضح ──
                    if ((apt['electricityMeterNumber'] ?? '')
                        .toString()
                        .trim()
                        .isNotEmpty) ...[
                      const SizedBox(height: 10),
                      _heroMeter(
                          apt['electricityMeterNumber'].toString().trim()),
                    ],
                  ],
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

  // ── شريط رقم عداد الكهرباء (اضغط للنسخ) ──
  Widget _heroMeter(String no) => Material(
        color: Colors.white.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _copyText(no, 'رقم العداد'),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.fromLTRB(12, 9, 12, 11),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: AppColors.goldAccent.withValues(alpha: 0.45)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const Icon(Icons.electric_meter_rounded,
                        size: 16, color: AppColors.goldAccent),
                    const SizedBox(width: 6),
                    const Text('رقم عداد الكهرباء',
                        style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12,
                            fontWeight: FontWeight.w600)),
                    const Spacer(),
                    Icon(Icons.copy_rounded,
                        size: 15, color: Colors.white.withValues(alpha: 0.7)),
                  ],
                ),
                const SizedBox(height: 5),
                Text(
                  no,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.center,
                  softWrap: true,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.8,
                    height: 1.25,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  // ══════════════════════════════════════════
  //  محتوى العقد
  // ══════════════════════════════════════════
  Widget _buildContractBody(Map<String, dynamic> c) {
    final installments =
        (c['installments'] as List? ?? []).whereType<Map>().toList();
    final hasNotes = _noteItemsOf(c).isNotEmpty;

    final start = <Widget>[
      _buildSummaryCard(c, installments),
      _buildPartiesCard(c),
      _buildContractInfoCard(c),
      if (hasNotes) _buildNotesCard(c),
    ];
    final end = <Widget>[_buildInstallmentsCard(installments)];

    return LayoutBuilder(builder: (context, cons) {
      final wide = cons.maxWidth >= 900;
      Widget col(List<Widget> items) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                items[i],
              ],
            ],
          );

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: col(start)),
                      const SizedBox(width: 16),
                      Expanded(child: col(end)),
                    ],
                  )
                : col([...start, ...end]),
          ),
        ),
      );
    });
  }

  // ── الملخص المالي ─────────────────────────
  Widget _buildSummaryCard(Map<String, dynamic> c, List<Map> installments) {
    final paid = _calculatePaidAmount(installments);
    final remaining = _calculateRemainingAmount(installments);
    final total = paid + remaining;
    final paidCount = installments.where((i) => i['isPaid'] == true).length;
    final progress = total > 0 ? (paid / total).clamp(0.0, 1.0) : 0.0;

    return FormSection(
      icon: Icons.account_balance_wallet_outlined,
      title: 'الملخص المالي',
      trailing: _pill(_s(c['rentType']), AppColors.navyDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _statTile('الإيجار', _money(_toNum(c['rentAmount'])),
                  AppColors.navyDark),
              const SizedBox(width: 8),
              _statTile('المدفوع', _money(paid), FormColors.green),
              const SizedBox(width: 8),
              _statTile('المتبقي', _money(remaining), FormColors.red),
            ],
          ),
          if (installments.isNotEmpty) ...[
            const SizedBox(height: 16),
            Row(
              children: [
                Text('سُدد $paidCount من ${installments.length} قسط',
                    style: const TextStyle(
                        color: AppColors.textBody,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600)),
                const Spacer(),
                Text('${(progress * 100).round()}%',
                    style: const TextStyle(
                        color: FormColors.green,
                        fontSize: 13,
                        fontWeight: FontWeight.w800)),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 9,
                backgroundColor: AppColors.surfaceGray,
                color: FormColors.green,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statTile(String label, String value, Color color) => Expanded(
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: color.withValues(alpha: 0.18)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(
                      color: AppColors.textSub, fontSize: 11.5)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: AlignmentDirectional.centerStart,
                child: Text(value,
                    style: TextStyle(
                        color: color,
                        fontSize: 16,
                        fontWeight: FontWeight.w900)),
              ),
            ],
          ),
        ),
      );

  Widget _pill(String text, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text,
            style: TextStyle(
                color: color, fontSize: 11.5, fontWeight: FontWeight.w800)),
      );

  // ── الأطراف ───────────────────────────────
  Widget _buildPartiesCard(Map<String, dynamic> c) {
    return FormSection(
      icon: Icons.people_alt_outlined,
      title: 'أطراف العقد',
      child: Column(
        children: [
          _personRow(
            role: 'المستأجر',
            name: _s(c['tenantName']),
            phone: displaySaudiPhone((c['phone'] ?? '').toString()),
            gold: true,
          ),
          const SizedBox(height: 10),
          _personRow(
            role: 'المالك',
            name: _s(c['ownerName']),
            phone: displaySaudiPhone((c['ownerPhone'] ?? '').toString()),
            gold: false,
          ),
        ],
      ),
    );
  }

  Widget _personRow({
    required String role,
    required String name,
    required String phone,
    required bool gold,
  }) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: FormColors.field,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderGray),
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: gold
                  ? const LinearGradient(
                      colors: [AppColors.goldAccent, AppColors.goldPrimary])
                  : const LinearGradient(
                      colors: [AppColors.navyDark, FormColors.navyLight]),
            ),
            child: Text(
              name == '—' ? '?' : name.characters.first,
              style: TextStyle(
                  color: gold ? AppColors.navyDark : AppColors.goldAccent,
                  fontSize: 18,
                  fontWeight: FontWeight.w900),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(role,
                    style: const TextStyle(
                        color: AppColors.textSub, fontSize: 11.5)),
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
          if (phone.trim().isNotEmpty)
            Material(
              color: AppColors.whiteCard,
              borderRadius: BorderRadius.circular(10),
              child: InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () {
                  Clipboard.setData(ClipboardData(text: phone));
                  _showSnack('تم نسخ الرقم', AppColors.navyDark);
                },
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppColors.borderGray),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(phone,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              color: AppColors.textBody,
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(width: 6),
                      const Icon(Icons.copy_rounded,
                          size: 14, color: AppColors.goldPrimary),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── تفاصيل العقد ──────────────────────────
  Widget _buildContractInfoCard(Map<String, dynamic> c) {
    final calLabel = c['calendarType'] == 'hijri' ? 'هجري' : 'ميلادي';
    final location = [c['city'], c['district']]
        .map((e) => (e ?? '').toString().trim())
        .where((e) => e.isNotEmpty)
        .join(' - ');

    final start = _parseAnyDate('${c['contractDate'] ?? ''}');
    final end = _parseAnyDate('${c['endDate'] ?? ''}');

    Widget? timeline;
    if (start != null && end != null && end.isAfter(start)) {
      final totalDays = end.difference(start).inDays;
      final left = end.difference(_today).inDays;
      final elapsed = (1 - left / totalDays).clamp(0.0, 1.0);
      final color = left < 0
          ? FormColors.red
          : left <= 30
              ? FormColors.amber
              : AppColors.navyDark;
      final text = left < 0
          ? 'انتهى العقد منذ ${-left} يوم'
          : left == 0
              ? 'ينتهي العقد اليوم'
              : 'متبقي $left يوم على نهاية العقد';

      timeline = Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: color.withValues(alpha: 0.2)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.hourglass_bottom_rounded, size: 16, color: color),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(text,
                      style: TextStyle(
                          color: color,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(
                value: elapsed,
                minHeight: 6,
                backgroundColor: AppColors.surfaceGray,
                color: color,
              ),
            ),
          ],
        ),
      );
    }

    return FormSection(
      icon: Icons.description_outlined,
      title: 'تفاصيل العقد',
      trailing: _pill('تقويم $calLabel', AppColors.goldDark),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          LayoutBuilder(builder: (context, cons) {
            final cols = cons.maxWidth >= 420 ? 2 : 1;
            final w = (cons.maxWidth - 8 * (cols - 1)) / cols;
            final tiles = [
              _infoTile(Icons.tag_rounded, 'رقم العقد', _s(c['contractNumber']),
                  ltr: true, copyable: true),
              _infoTile(
                  Icons.category_outlined, 'نوع العقد', _s(c['contractType'])),
              _infoTile(
                  Icons.timelapse_rounded, 'مدة العقد', _durationLabel(c)),
              _infoTile(Icons.event_available_rounded, 'بداية العقد',
                  _s(c['contractDate']),
                  ltr: true),
              _infoTile(
                  Icons.event_busy_rounded, 'نهاية العقد', _s(c['endDate']),
                  ltr: true),
              _infoTile(
                  Icons.home_work_outlined, 'العقار', _s(c['propertyName'])),
              _infoTile(Icons.place_outlined, 'الموقع',
                  location.isEmpty ? '—' : location),
            ];
            return Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [for (final t in tiles) SizedBox(width: w, child: t)],
            );
          }),
          if (timeline != null) ...[
            const SizedBox(height: 12),
            timeline,
          ],
        ],
      ),
    );
  }

  String _durationLabel(Map<String, dynamic> c) {
    final d = (c['contractDuration'] ?? '').toString();
    final v = c['customDurationValue'];
    if (d == 'بالأيام' && v != null) return '$v يوم';
    if (d == 'بالأشهر' && v != null) return '$v شهر';
    return _s(d);
  }

  Widget _infoTile(IconData icon, String label, String value,
      {bool ltr = false, bool copyable = false}) {
    final canCopy = copyable && value.trim().isNotEmpty && value != '—';
    final tile = Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: FormColors.field,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderGray),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppColors.goldPrimary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label,
                    style: const TextStyle(
                        color: AppColors.textSub, fontSize: 11)),
                const SizedBox(height: 2),
                Text(value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textDirection: ltr ? TextDirection.ltr : null,
                    textAlign: TextAlign.start,
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
              ],
            ),
          ),
          if (canCopy) ...[
            const SizedBox(width: 6),
            _copyIcon(value, label),
          ],
        ],
      ),
    );
    if (!canCopy) return tile;
    return GestureDetector(
      onLongPress: () => _copyText(value, label),
      child: tile,
    );
  }

  // ── نسخ ───────────────────────────────────
  void _copyText(String text, String label) {
    if (text.trim().isEmpty) return;
    Clipboard.setData(ClipboardData(text: text.trim()));
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    _showSnack('تم نسخ $label', AppColors.navyDark);
  }

  Widget _copyIcon(String text, String label) => Material(
        color: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(9),
        child: InkWell(
          borderRadius: BorderRadius.circular(9),
          onTap: () => _copyText(text, label),
          child: Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(9),
              border: Border.all(color: AppColors.borderGray),
            ),
            child: const Icon(Icons.copy_rounded,
                size: 15, color: AppColors.goldPrimary),
          ),
        ),
      );

  // ── الأقساط ───────────────────────────────
  Widget _buildInstallmentsCard(List<Map> installments) {
    final nextIndex = installments.indexWhere((i) => i['isPaid'] != true);
    final overdue = installments
        .where((i) => _instStatus(i).color == FormColors.red)
        .length;

    return FormSection(
      icon: Icons.calendar_month_rounded,
      title: 'جدول الأقساط',
      subtitle: '${installments.length} قسط',
      trailing: overdue > 0
          ? _pill('$overdue متأخر', FormColors.red)
          : installments.isNotEmpty && nextIndex == -1
              ? _pill('مكتمل السداد', FormColors.green)
              : null,
      child: installments.isEmpty
          ? const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Text('لا توجد أقساط لهذا العقد',
                    style: TextStyle(color: AppColors.textSub)),
              ),
            )
          : Column(
              children: [
                for (int i = 0; i < installments.length; i++) ...[
                  if (i > 0) const SizedBox(height: 8),
                  _installmentRow(i, installments[i], isNext: i == nextIndex),
                ],
              ],
            ),
    );
  }

  Widget _installmentRow(int index, Map inst, {required bool isNext}) {
    final st = _instStatus(inst);
    final paid = inst['isPaid'] == true;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: paid
            ? FormColors.green.withValues(alpha: 0.04)
            : isNext
                ? AppColors.goldPrimary.withValues(alpha: 0.06)
                : FormColors.field,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isNext
              ? AppColors.goldPrimary.withValues(alpha: 0.55)
              : paid
                  ? FormColors.green.withValues(alpha: 0.25)
                  : AppColors.borderGray,
          width: isNext ? 1.4 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: paid ? FormColors.green : AppColors.navyDark,
              borderRadius: BorderRadius.circular(11),
            ),
            child: paid
                ? const Icon(Icons.check_rounded, color: Colors.white, size: 19)
                : Text('${index + 1}',
                    style: const TextStyle(
                        color: AppColors.goldAccent,
                        fontWeight: FontWeight.w900)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(_s(inst['dueDate']),
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 14,
                            fontWeight: FontWeight.w800)),
                    if (isNext) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 1),
                        decoration: BoxDecoration(
                          color: AppColors.goldPrimary,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: const Text('القادم',
                            style: TextStyle(
                                color: AppColors.navyDark,
                                fontSize: 10,
                                fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 3),
                Row(
                  children: [
                    Icon(st.icon, size: 13, color: st.color),
                    const SizedBox(width: 4),
                    Text(st.label,
                        style: TextStyle(
                            color: st.color,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ],
            ),
          ),
          Text(_money(_toNum(inst['amount'])),
              style: TextStyle(
                  color: paid ? FormColors.green : AppColors.textDark,
                  fontSize: 14,
                  fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  // ── ملاحظات ───────────────────────────────
  List<String> _noteItemsOf(Map<String, dynamic> c) {
    final items = c['noteItems'];
    if (items is List && items.isNotEmpty) {
      return items
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final text = (c['notes'] ?? '').toString().trim();
    if (text.isEmpty) return [];
    return text
        .split('\n')
        .map((l) => l.replaceFirst(RegExp(r'^\s*\d+\s*[-.)]\s*'), '').trim())
        .where((l) => l.isNotEmpty)
        .toList();
  }

  /// ما يُنسخ من البند: القيمة بعد النقطتين إن وجدت، وإلا البند كامل
  String _noteCopyValue(String item) {
    final i = item.indexOf(':');
    if (i != -1 && i < item.length - 1) {
      final v = item.substring(i + 1).trim();
      if (v.isNotEmpty) return v;
    }
    return item;
  }

  Widget _buildNotesCard(Map<String, dynamic> c) {
    final notes = _noteItemsOf(c);
    return FormSection(
      icon: Icons.sticky_note_2_outlined,
      title: 'ملاحظات',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: List.generate(notes.length, (i) {
          final item = notes[i];
          final colon = item.indexOf(':');
          final label = colon > 0 ? item.substring(0, colon).trim() : 'البند';
          return Container(
            margin: EdgeInsets.only(bottom: i == notes.length - 1 ? 0 : 6),
            padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
            decoration: BoxDecoration(
              color: FormColors.field,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderGray),
            ),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 11,
                  backgroundColor: AppColors.goldPrimary,
                  child: Text('${i + 1}',
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.bold)),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: SelectableText(item,
                      style: const TextStyle(
                          color: AppColors.textBody,
                          fontSize: 14,
                          height: 1.5)),
                ),
                const SizedBox(width: 6),
                _copyIcon(_noteCopyValue(item), label),
              ],
            ),
          );
        }),
      ),
    );
  }

  // ══════════════════════════════════════════
  //  شريط الإجراءات
  // ══════════════════════════════════════════
  Widget _buildActionBar(String contractId, Map<String, dynamic> contract,
      Map<String, dynamic> aptData) {
    Widget outlined(
            IconData icon, String label, Color color, VoidCallback onTap) =>
        Expanded(
          child: SizedBox(
            height: 50,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: color,
                side: BorderSide(color: color.withValues(alpha: 0.35)),
                padding: const EdgeInsets.symmetric(horizontal: 8),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
              onPressed: onTap,
              icon: Icon(icon, size: 19),
              label: Text(label,
                  style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
          ),
        );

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
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    flex: 2,
                    child: SizedBox(
                      height: 50,
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.navyDark,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => EditContractPage(
                                contractId: contractId, data: contract),
                          ),
                        ),
                        icon: const Icon(Icons.edit_rounded,
                            size: 19, color: AppColors.goldAccent),
                        label: const Text('تعديل العقد',
                            style: TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  outlined(Icons.picture_as_pdf_outlined, 'PDF', FormColors.red,
                      () => _exportContractToPdf(contract, aptData)),
                  const SizedBox(width: 8),
                  outlined(Icons.archive_outlined, 'أرشفة', _slate,
                      () => _deleteContract(contractId)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════
  //  لا يوجد عقد
  // ══════════════════════════════════════════
  Widget _buildEmptyContract() {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
            decoration: BoxDecoration(
              color: AppColors.whiteCard,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppColors.borderGray),
              boxShadow: [
                BoxShadow(
                  color: AppColors.navyDark.withValues(alpha: 0.06),
                  blurRadius: 20,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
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
                  child: const Icon(Icons.door_front_door_outlined,
                      size: 52, color: AppColors.goldPrimary),
                ),
                const SizedBox(height: 18),
                const Text('الشقة شاغرة',
                    style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textDark)),
                const SizedBox(height: 6),
                const Text('أضف عقداً لتسكين مستأجر في هذه الشقة',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSub, fontSize: 13)),
                const SizedBox(height: 22),
                SizedBox(
                  width: double.infinity,
                  height: 52,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.goldPrimary,
                      foregroundColor: AppColors.navyDark,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) =>
                              AddContractPage(apartmentId: widget.apartmentId)),
                    ),
                    icon: const Icon(Icons.person_add_alt_1_rounded),
                    label: const Text('تسكين مستأجر',
                        style: TextStyle(
                            fontWeight: FontWeight.w800, fontSize: 15)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
