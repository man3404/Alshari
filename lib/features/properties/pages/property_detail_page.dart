import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:hijri/hijri_calendar.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:liver/features/properties/pages/edit_apartment_page.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/features/properties/pages/add_apartment_for_property_page.dart';
import 'package:liver/features/properties/pages/apartment_detail_page.dart';
import 'package:liver/features/contracts/pages/add_contract_page.dart';

// ─── ألوان الحالات ──────────────────────────
class _S {
  static const green = Color(0xFF16A34A);
  static const red = Color(0xFFDC2626);
  static const amber = Color(0xFFD97706);
  static const orange = Color(0xFFEA580C);
  static const slate = Color(0xFF64748B);
  static const blue = Color(0xFF2563EB);
  static const panel = Color(0xFFF8F7F4);
  static const navyLight = Color(0xFF26375E);

  // خلفيات الكرت حسب عداد الأيام
  static const lightYellow = Color(0xFFFEF6C3);
  static const lightYellowBorder = Color(0xFFF2CD4B);
  static const lightRed = Color(0xFFFDE2E2);
  static const lightRedBorder = Color(0xFFF19A9A);
}

// ─── حالة الشقة ─────────────────────────────
class _AptStatus {
  const _AptStatus(this.label, this.color, this.icon, {this.attention = false});
  final String label;
  final Color color;
  final IconData icon;
  final bool attention; // تحتاج متابعة

  static const vacant = _AptStatus('شاغرة', _S.slate, Icons.home_outlined);
  static const active = _AptStatus('نشط', _S.green, Icons.verified_rounded);
}

// ─── بيانات الشقة الجاهزة للعرض ─────────────
class _AptView {
  _AptView({
    required this.id,
    required this.data,
    required this.number,
    required this.contract,
    required this.contractsCount,
    required this.status,
    this.due,
  });

  final String id;
  final Map<String, dynamic> data;
  final String number;
  final Map<String, dynamic>? contract;
  final int contractsCount;
  final _AptStatus status;
  final _DueInfo? due;

  String get tenantName => (contract?['tenantName'] ?? '').toString().trim();
  String get phone => (contract?['phone'] ?? '').toString().trim();
  String get meterNo =>
      (data['electricityMeterNumber'] ?? '').toString().trim();
  bool get hasTenant =>
      contract != null && (tenantName.isNotEmpty || phone.isNotEmpty);
}

// ─── عداد الأيام (متبقي / متأخر) ────────────
class _DueInfo {
  const _DueInfo(this.days, this.overdue, this.caption, this.dateText,
      {this.amount});
  final int days;
  final bool overdue;
  final String caption; // على ماذا يُحسب العداد
  final String dateText; // التاريخ للعرض
  final double? amount; // مبلغ الدفعة
  bool get isInstallment => caption == 'الدفعة القادمة';
}

enum _Filter {
  all('الكل'),
  rented('مؤجرة'),
  vacant('شاغرة'),
  attention('تحتاج متابعة');

  const _Filter(this.label);
  final String label;
}

class PropertyDetailPage extends StatefulWidget {
  final String propertyId;
  final String propertyName;

  const PropertyDetailPage({
    super.key,
    required this.propertyId,
    required this.propertyName,
    required Map<String, dynamic> data,
  });

  @override
  State<PropertyDetailPage> createState() => _PropertyDetailPageState();
}

class _PropertyDetailPageState extends State<PropertyDetailPage>
    with SingleTickerProviderStateMixin {
  String get _userId => FirebaseAuth.instance.currentUser?.uid ?? '';

  late final AnimationController _animController;
  late final Animation<double> _fadeAnim;

  // تُنشأ مرة واحدة حتى لا يُعاد الاشتراك مع كل setState
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _apartmentsStream;
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _contractsStream;

  _Filter _filter = _Filter.all;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim =
        CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic);
    _animController.forward();

    _apartmentsStream = AppDb.instance
        .collection('apartments')
        .where('propertyId', isEqualTo: widget.propertyId)
        .where('userId', isEqualTo: _userId)
        .snapshots();

    _contractsStream = AppDb.instance
        .collection('contracts')
        .where('userId', isEqualTo: _userId)
        .snapshots();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // ══════════════════════════════════════════
  //  أدوات
  // ══════════════════════════════════════════
  DateTime? parseDate(String dateStr) {
    try {
      if (dateStr.contains('/')) {
        final parts = dateStr.split('/');
        if (parts.length != 3) return null;
        final hijri = HijriCalendar()
          ..hDay = int.parse(parts[0])
          ..hMonth = int.parse(parts[1])
          ..hYear = int.parse(parts[2]);
        final g = hijri.hijriToGregorian(hijri.hYear, hijri.hMonth, hijri.hDay);
        return DateTime(g.year, g.month, g.day);
      }
      return DateTime.parse(dateStr);
    } catch (_) {
      return null;
    }
  }

  /// createdAt فارغ = عقد أُنشئ للتو → نعتبره الأحدث
  int _ts(dynamic v) {
    if (v is Timestamp) return v.millisecondsSinceEpoch;
    if (v == null) return 1 << 52;
    return 0;
  }

  String _money(double v) {
    final s = v.toStringAsFixed(0);
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      if (i > 0 && (s.length - i) % 3 == 0) buf.write(',');
      buf.write(s[i]);
    }
    return buf.toString();
  }

  int _compareNumbers(String a, String b) {
    final ia = int.tryParse(a), ib = int.tryParse(b);
    if (ia != null && ib != null) return ia.compareTo(ib);
    return a.compareTo(b);
  }

  _AptStatus _statusFor(Map<String, dynamic>? contract) {
    if (contract == null) return _AptStatus.vacant;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    bool overdue = false;
    bool dueSoon = false;

    final installments = contract['installments'];
    if (installments is List) {
      for (final inst in installments) {
        if (inst is! Map || inst['isPaid'] == true) continue;
        final dt = parseDate(inst['dueDate']?.toString() ?? '');
        if (dt == null) continue;
        if (!dt.isAfter(today)) {
          overdue = true;
        } else if (dt.difference(today).inDays <= 20) {
          dueSoon = true;
        }
      }
    }

    if (overdue) {
      return const _AptStatus('دفعات متأخرة', _S.red, Icons.error_rounded,
          attention: true);
    }

    final end = parseDate(contract['endDate']?.toString() ?? '');
    if (end != null) {
      final diff = end.difference(today).inDays;
      if (diff < 0) {
        return const _AptStatus('العقد منتهي', _S.red, Icons.cancel_rounded,
            attention: true);
      }
      if (diff <= 30) {
        return _AptStatus(
            'ينتهي خلال $diff يوم', _S.orange, Icons.hourglass_bottom_rounded,
            attention: true);
      }
    }

    if (dueSoon) {
      return const _AptStatus('دفعة قريبة', _S.amber, Icons.schedule_rounded,
          attention: true);
    }
    return _AptStatus.active;
  }

  /// أقرب دفعة غير مدفوعة → متأخر/متبقي، وإلا نهاية العقد
  _DueInfo? _dueFor(Map<String, dynamic>? contract) {
    if (contract == null) return null;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    DateTime? nearest;
    String nearestRaw = '';
    double? nearestAmount;
    final installments = contract['installments'];
    if (installments is List) {
      for (final inst in installments) {
        if (inst is! Map || inst['isPaid'] == true) continue;
        final dt = parseDate(inst['dueDate']?.toString() ?? '');
        if (dt == null) continue;
        if (nearest == null || dt.isBefore(nearest)) {
          nearest = dt;
          nearestRaw = inst['dueDate']?.toString() ?? '';
          nearestAmount = double.tryParse(
              '${inst['amount'] ?? inst['value'] ?? inst['installmentAmount'] ?? ''}');
        }
      }
    }
    if (nearest != null) {
      final diff = nearest.difference(today).inDays;
      // احتياطي: قسمة الإيجار على عدد الدفعات
      if (nearestAmount == null &&
          installments is List &&
          installments.isNotEmpty) {
        final rent = double.tryParse('${contract['rentAmount'] ?? ''}');
        if (rent != null) nearestAmount = rent / installments.length;
      }
      return _DueInfo(
          diff.abs(), diff < 0, 'الدفعة القادمة', _fmtDate(nearestRaw, nearest),
          amount: nearestAmount);
    }

    final endRaw = contract['endDate']?.toString() ?? '';
    final end = parseDate(endRaw);
    if (end != null) {
      final diff = end.difference(today).inDays;
      return _DueInfo(
          diff.abs(), diff < 0, 'نهاية العقد', _fmtDate(endRaw, end));
    }
    return null;
  }

  /// هجري كما هو مخزن + (هـ)، ميلادي بصيغة يوم/شهر/سنة
  String _fmtDate(String raw, DateTime dt) {
    if (raw.contains('/')) return '$raw هـ';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.day)}/${two(dt.month)}/${dt.year} م';
  }

  String _rentAmount(_AptView apt) {
    final v = double.tryParse(
        '${apt.contract?['rentAmount'] ?? apt.data['rent'] ?? apt.data['rentAmount'] ?? ''}');
    if (v == null || v == 0) return '-';
    return '${_money(v)} ر.س';
  }

  String _rentType(_AptView apt) {
    final c = apt.contract;
    if (c == null) return '-';
    final raw = (c['rentType'] ??
            c['paymentType'] ??
            c['paymentFrequency'] ??
            c['paymentMethod'] ??
            c['paymentPeriod'] ??
            '')
        .toString()
        .trim();
    const map = {
      'monthly': 'شهري',
      'quarterly': 'ربع سنوي',
      'semiannual': 'نصف سنوي',
      'semi-annual': 'نصف سنوي',
      'semi_annual': 'نصف سنوي',
      'halfyearly': 'نصف سنوي',
      'annual': 'سنوي',
      'annually': 'سنوي',
      'yearly': 'سنوي',
    };
    if (raw.isNotEmpty) return map[raw.toLowerCase()] ?? raw;

    // استنتاج من عدد الدفعات
    final inst = c['installments'];
    final n = inst is List ? inst.length : 0;
    switch (n) {
      case 12:
        return 'شهري';
      case 4:
        return 'ربع سنوي';
      case 2:
        return 'نصف سنوي';
      case 1:
        return 'سنوي';
      default:
        return n > 0 ? '$n دفعات' : '-';
    }
  }

  String _contractNo(_AptView apt) =>
      (apt.contract?['contractNumber'] ?? '').toString().trim();

  void _copyContractNo(String no) {
    Clipboard.setData(ClipboardData(text: no));
    _showSnack('تم نسخ رقم العقد $no', _S.green);
  }

  void _copyMeterNo(String no) {
    Clipboard.setData(ClipboardData(text: no));
    _showSnack('تم نسخ رقم العداد $no', _S.green);
  }

  String _whatsAppMessage(_AptView apt) {
    final d = apt.due;
    final no = _contractNo(apt);
    final ref = no.isNotEmpty ? 'للعقد رقم $no' : 'لشقة رقم ${apt.number}';
    if (d == null || !d.isInstallment) {
      return no.isNotEmpty
          ? 'عزيزي المستأجر، بخصوص العقد رقم $no'
          : 'عزيزي المستأجر، بخصوص شقة رقم ${apt.number}';
    }
    final amount = d.amount == null ? '-' : '${_money(d.amount!)} ريال';
    if (d.overdue || d.days == 0) {
      return 'عزيزي المستأجر، هناك دفعة مستحقة عليك $ref '
          'بتاريخ ${d.dateText} مبلغ الدفعة $amount، نرجو السداد.';
    }
    if (d.days < 20) {
      return 'عزيزي المستأجر، هناك دفعة $ref قربت على استحقاقها '
          'بتاريخ ${d.dateText} مبلغ الدفعة $amount.';
    }
    return 'عزيزي المستأجر، هناك دفعة $ref بتاريخ ${d.dateText} '
        'ومبلغ الدفعة $amount، نرجو الانتباه لذلك.';
  }

  Future<void> _openWhatsApp(_AptView apt) async {
    var digits = apt.phone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) digits = digits.substring(2);
    if (digits.startsWith('05') && digits.length == 10) {
      digits = '966${digits.substring(1)}';
    } else if (digits.startsWith('5') && digits.length == 9) {
      digits = '966$digits';
    }
    if (digits.isEmpty) {
      _showSnack('لا يوجد رقم جوال للمستأجر', _S.red);
      return;
    }
    final msg = Uri.encodeComponent(_whatsAppMessage(apt));
    final uri = Uri.parse('https://wa.me/$digits?text=$msg');
    final ok = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && mounted) _showSnack('تعذر فتح واتساب', _S.red);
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

  // ══════════════════════════════════════════
  //  حذف الشقة
  // ══════════════════════════════════════════
  Future<void> _deleteApartment(_AptView apt) async {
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
                      color: _S.red.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.delete_forever_rounded,
                        color: _S.red, size: 34),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'حذف الشقة رقم ${apt.number}',
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 18,
                        fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'لا يمكن التراجع عن هذا الإجراء.',
                    style: TextStyle(color: AppColors.textSub, fontSize: 13),
                  ),
                  if (apt.contractsCount > 0) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _S.amber.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(12),
                        border:
                            Border.all(color: _S.amber.withValues(alpha: 0.35)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.warning_amber_rounded,
                              color: _S.amber, size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              apt.contractsCount == 1
                                  ? 'سيتم حذف عقد واحد مرتبط بهذه الشقة'
                                  : 'سيتم حذف ${apt.contractsCount} عقود مرتبطة بهذه الشقة',
                              style: const TextStyle(
                                  color: Color(0xFF92400E),
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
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
                            backgroundColor: _S.red,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () => Navigator.pop(ctx, true),
                          child: const Text('حذف نهائي',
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
      final contracts = await AppDb.instance
          .collection('contracts')
          .where('apartmentId', isEqualTo: apt.id)
          .where('userId', isEqualTo: _userId)
          .get();

      // حذف الشقة وعقودها دفعة واحدة (إما الكل أو لا شيء)
      final batch = AppDb.instance.batch();
      for (final c in contracts.docs) {
        batch.delete(c.reference);
      }
      batch.delete(
          AppDb.instance.collection('apartments').doc(apt.id));
      await batch.commit();

      if (mounted) {
        _showSnack(
            contracts.docs.isEmpty
                ? 'تم حذف الشقة ${apt.number}'
                : 'تم حذف الشقة ${apt.number} وعقودها',
            _S.green);
      }
    } catch (e) {
      if (mounted) _showSnack('تعذّر الحذف: $e', _S.red);
    }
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
        floatingActionButton: FloatingActionButton.extended(
          backgroundColor: AppColors.navyDark,
          foregroundColor: Colors.white,
          elevation: 6,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(
                builder: (_) =>
                    AddApartmentForPropertyPage(propertyId: widget.propertyId)),
          ),
          icon: const Icon(Icons.add_rounded, color: AppColors.goldAccent),
          label: const Text('إضافة شقة',
              style: TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _apartmentsStream,
          builder: (context, aptSnap) {
            return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
              stream: _contractsStream,
              builder: (context, conSnap) {
                if (aptSnap.hasError || conSnap.hasError) {
                  return Column(children: [
                    _buildHeader(null),
                    const Expanded(
                        child:
                            Center(child: Text('حدث خطأ في تحميل البيانات'))),
                  ]);
                }
                if (!aptSnap.hasData || !conSnap.hasData) {
                  return Column(children: [
                    _buildHeader(null),
                    const Expanded(
                      child: Center(
                        child: CircularProgressIndicator(
                            color: AppColors.goldPrimary, strokeWidth: 2.5),
                      ),
                    ),
                  ]);
                }
                return _buildLoaded(aptSnap.data!.docs, conSnap.data!.docs);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _buildLoaded(
    List<QueryDocumentSnapshot<Map<String, dynamic>>> aptDocs,
    List<QueryDocumentSnapshot<Map<String, dynamic>>> contractDocs,
  ) {
    final aptIds = aptDocs.map((d) => d.id).toSet();

    // ── آخر عقد لكل شقة + عدد العقود + إجمالي الإيجار ──
    final latest = <String, Map<String, dynamic>>{};
    final counts = <String, int>{};
    double totalRent = 0;

    for (final doc in contractDocs) {
      final d = doc.data();
      final aptId = d['apartmentId']?.toString();
      if (aptId == null || !aptIds.contains(aptId)) continue;
      counts[aptId] = (counts[aptId] ?? 0) + 1;
      totalRent += double.tryParse('${d['rentAmount']}') ?? 0;
      final cur = latest[aptId];
      if (cur == null || _ts(d['createdAt']) > _ts(cur['createdAt'])) {
        latest[aptId] = d;
      }
    }

    final apts = aptDocs.map((doc) {
      final data = doc.data();
      final contract = latest[doc.id];
      return _AptView(
        id: doc.id,
        data: data,
        number: data['apartmentNumber']?.toString() ?? '',
        contract: contract,
        contractsCount: counts[doc.id] ?? 0,
        status: _statusFor(contract),
        due: _dueFor(contract),
      );
    }).toList()
      ..sort((a, b) => _compareNumbers(a.number, b.number));

    final rented = apts.where((a) => a.hasTenant).length;
    final attention = apts.where((a) => a.status.attention).length;
    final stats = _HeaderStats(
      total: apts.length,
      rented: rented,
      vacant: apts.length - rented,
      attention: attention,
      rent: totalRent,
    );

    final filtered = apts.where((a) {
      switch (_filter) {
        case _Filter.all:
          return true;
        case _Filter.rented:
          return a.hasTenant;
        case _Filter.vacant:
          return !a.hasTenant;
        case _Filter.attention:
          return a.status.attention;
      }
    }).toList();

    return FadeTransition(
      opacity: _fadeAnim,
      child: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: _buildHeader(stats)),
          if (apts.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: _buildEmptyState())
          else ...[
            SliverToBoxAdapter(child: _buildFilterBar(stats)),
            if (filtered.isEmpty)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Text('لا توجد شقق في هذا التصنيف',
                      style: TextStyle(color: AppColors.textSub)),
                ),
              )
            else
              SliverToBoxAdapter(child: _buildGrid(filtered)),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 100)),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════
  //  الهيدر الفاخر
  // ══════════════════════════════════════════
  Widget _buildHeader(_HeaderStats? s) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, _S.navyLight],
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
            constraints: const BoxConstraints(maxWidth: 1300),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── العنوان ──
                  Row(
                    children: [
                      _glassButton(
                        icon: Icons.arrow_forward_ios_rounded,
                        onTap: () => Navigator.maybePop(context),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text('العقار',
                                style: TextStyle(
                                    color: AppColors.goldAccent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(
                              widget.propertyName,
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
                        width: 46,
                        height: 46,
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(colors: [
                            AppColors.goldAccent,
                            AppColors.goldPrimary
                          ]),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: const Icon(Icons.apartment_rounded,
                            color: AppColors.navyDark, size: 24),
                      ),
                    ],
                  ),

                  const SizedBox(height: 22),

                  // ── الإيجار ──
                  const Text('إجمالي إيجارات العقار',
                      style: TextStyle(color: Colors.white60, fontSize: 13)),
                  const SizedBox(height: 4),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        s == null ? '—' : _money(s.rent),
                        style: const TextStyle(
                          color: AppColors.goldAccent,
                          fontSize: 32,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                      const SizedBox(width: 6),
                      const Text('ريال',
                          style: TextStyle(
                              color: Colors.white70,
                              fontSize: 14,
                              fontWeight: FontWeight.w600)),
                    ],
                  ),

                  const SizedBox(height: 18),

                  // ── الإحصائيات ──
                  Row(
                    children: [
                      _headerStat('الوحدات', s?.total, Icons.grid_view_rounded,
                          Colors.white),
                      const SizedBox(width: 8),
                      _headerStat('مؤجرة', s?.rented, Icons.key_rounded,
                          const Color(0xFF4ADE80)),
                      const SizedBox(width: 8),
                      _headerStat('شاغرة', s?.vacant, Icons.door_front_door,
                          const Color(0xFF93C5FD)),
                      const SizedBox(width: 8),
                      _headerStat(
                          'متابعة',
                          s?.attention,
                          Icons.notification_important_rounded,
                          const Color(0xFFFCA5A5)),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _glassButton({required IconData icon, required VoidCallback onTap}) {
    return Material(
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
  }

  Widget _headerStat(String label, int? value, IconData icon, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.07),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(height: 6),
            Text(
              value?.toString() ?? '—',
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800),
            ),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white60, fontSize: 11)),
          ],
        ),
      ),
    );
  }

  // ══════════════════════════════════════════
  //  شريط التصفية
  // ══════════════════════════════════════════
  Widget _buildFilterBar(_HeaderStats s) {
    int countOf(_Filter f) {
      switch (f) {
        case _Filter.all:
          return s.total;
        case _Filter.rented:
          return s.rented;
        case _Filter.vacant:
          return s.vacant;
        case _Filter.attention:
          return s.attention;
      }
    }

    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1300),
        child: SizedBox(
          height: 64,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 8),
            children: [
              for (final f in _Filter.values) ...[
                _filterChip(f, countOf(f)),
                const SizedBox(width: 8),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _filterChip(_Filter f, int count) {
    final selected = _filter == f;
    return Material(
      color: selected ? AppColors.navyDark : AppColors.whiteCard,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: () => setState(() => _filter = f),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
                color: selected ? AppColors.navyDark : AppColors.borderGray),
          ),
          child: Row(
            children: [
              Text(f.label,
                  style: TextStyle(
                    color: selected ? Colors.white : AppColors.textBody,
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                  )),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
                decoration: BoxDecoration(
                  color:
                      selected ? AppColors.goldPrimary : AppColors.surfaceGray,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text('$count',
                    style: TextStyle(
                      color: selected ? AppColors.navyDark : AppColors.textSub,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    )),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════
  //  شبكة الشقق
  // ══════════════════════════════════════════
  Widget _buildGrid(List<_AptView> apts) {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1300),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
          child: LayoutBuilder(builder: (context, c) {
            final cols = c.maxWidth >= 1000
                ? 3
                : c.maxWidth >= 660
                    ? 2
                    : 1;
            const spacing = 14.0;
            final w = (c.maxWidth - spacing * (cols - 1)) / cols;
            return Wrap(
              spacing: spacing,
              runSpacing: spacing,
              children: [
                for (final a in apts)
                  SizedBox(width: w, child: _buildApartmentCard(a)),
              ],
            );
          }),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════
  //  بطاقة الشقة
  // ══════════════════════════════════════════
  Widget _buildApartmentCard(_AptView apt) {
    final st = apt.status;

    void openDetails() => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ApartmentDetailPage(
                apartmentId: apt.id, apartmentNumber: apt.number),
          ),
        );

    // ── تلوين الكرت حسب عداد الأيام ──
    // 0 أو متأخر → أحمر فاتح، أقل من 20 يوم → أصفر فاتح
    final d = apt.due;
    final bool dueRed = d != null && (d.overdue || d.days == 0);
    final bool dueYellow = d != null && !dueRed && d.days < 20;

    final Color cardBg = dueRed
        ? _S.lightRed
        : dueYellow
            ? _S.lightYellow
            : AppColors.whiteCard;
    final Color cardBorder = dueRed
        ? _S.lightRedBorder
        : dueYellow
            ? _S.lightYellowBorder
            : st.attention
                ? st.color.withValues(alpha: 0.45)
                : AppColors.borderGray;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: cardBorder,
          width: (dueRed || dueYellow) ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.06),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: openDetails,
            splashColor: AppColors.goldPrimary.withValues(alpha: 0.06),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // شريط لون الحالة
                Container(height: 4, color: st.color),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // ── الرأس: الرقم + العنوان + الحالة ──
                      Row(
                        children: [
                          _numberBadge(apt.number),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // رقم العقد (اضغط للنسخ)، وإن كانت الشقة شاغرة يُعرض رقمها
                                if (_contractNo(apt).isNotEmpty)
                                  InkWell(
                                    onTap: () =>
                                        _copyContractNo(_contractNo(apt)),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        // عنوان صغير + أيقونة النسخ
                                        const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              'رقم العقد',
                                              style: TextStyle(
                                                  color: AppColors.textSub,
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600),
                                            ),
                                            SizedBox(width: 5),
                                            Tooltip(
                                              message: 'نسخ رقم العقد',
                                              child: Icon(Icons.copy_rounded,
                                                  size: 13,
                                                  color: AppColors.textSub),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 1),
                                        // الرقم كامل (يصغر الخط بدل القص)
                                        FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment:
                                              AlignmentDirectional.centerStart,
                                          child: Text(
                                            _contractNo(apt),
                                            maxLines: 1,
                                            style: const TextStyle(
                                                color: AppColors.textDark,
                                                fontSize: 17,
                                                fontWeight: FontWeight.w800,
                                                letterSpacing: 0.3),
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                else
                                  Text(
                                    'شقة رقم ${apt.number}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                        color: AppColors.textDark,
                                        fontSize: 16,
                                        fontWeight: FontWeight.w800),
                                  ),
                                const SizedBox(height: 6),
                                _statusPill(st),
                              ],
                            ),
                          ),
                          if (apt.due != null) ...[
                            const SizedBox(width: 8),
                            _dueCounter(apt.due!),
                          ],
                        ],
                      ),

                      const SizedBox(height: 14),

                      // ── المستأجر ──
                      _tenantPanel(apt),

                      const SizedBox(height: 12),

                      // ── الإيجار + نوع الإيجار ──
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _infoChip(Icons.payments_rounded, 'الإيجار',
                              _rentAmount(apt)),
                          _infoChip(Icons.event_repeat_rounded, 'نوع الإيجار',
                              _rentType(apt)),
                          if (apt.due != null)
                            _infoChip(
                              Icons.event_available_rounded,
                              apt.due!.caption == 'نهاية العقد'
                                  ? 'نهاية العقد'
                                  : 'تاريخ الاستحقاق',
                              apt.due!.dateText,
                            ),
                          if (apt.due != null &&
                              apt.due!.isInstallment &&
                              apt.due!.amount != null)
                            _infoChip(
                              Icons.account_balance_wallet_rounded,
                              'مبلغ الاستحقاق',
                              '${_money(apt.due!.amount!)} ر.س',
                            ),
                        ],
                      ),

                      // ── رقم عداد الكهرباء بخط كبير وواضح ──
                      if (apt.meterNo.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _meterStrip(apt.meterNo),
                      ],

                      const SizedBox(height: 14),
                      const Divider(height: 1, color: AppColors.borderGray),
                      const SizedBox(height: 12),

                      // ── الأزرار ──
                      Row(
                        children: [
                          Expanded(
                            child: SizedBox(
                              height: 40,
                              child: FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: AppColors.navyDark,
                                  shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11)),
                                ),
                                onPressed: openDetails,
                                icon: const Icon(Icons.visibility_outlined,
                                    size: 17),
                                label: const Text('التفاصيل',
                                    style: TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13)),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _iconAction(
                            icon: Icons.edit_outlined,
                            color: _S.blue,
                            tooltip: 'تعديل',
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => EditApartmentPage(
                                    apartmentId: apt.id, data: apt.data),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          _iconAction(
                            icon: Icons.delete_outline_rounded,
                            color: _S.red,
                            tooltip: 'حذف',
                            onTap: () => _deleteApartment(apt),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _numberBadge(String number) {
    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, _S.navyLight],
        ),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('شقة',
              style:
                  TextStyle(color: Colors.white60, fontSize: 9, height: 1.1)),
          FittedBox(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                number.isEmpty ? '-' : number,
                style: const TextStyle(
                    color: AppColors.goldAccent,
                    fontSize: 20,
                    fontWeight: FontWeight.w900,
                    height: 1.2),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _statusPill(_AptStatus st) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: st.color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(st.icon, color: st.color, size: 13),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              st.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  color: st.color, fontSize: 11.5, fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
    );
  }

  Widget _tenantPanel(_AptView apt) {
    if (!apt.hasTenant) {
      return Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 10, 10),
        decoration: BoxDecoration(
          color: _S.panel,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderGray),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: AppColors.surfaceGray,
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.borderGray),
              ),
              child: const Icon(Icons.person_off_outlined,
                  color: AppColors.textHint, size: 19),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text('لا يوجد مستأجر',
                  style: TextStyle(
                      color: AppColors.textSub,
                      fontSize: 13,
                      fontWeight: FontWeight.w600)),
            ),
            TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: _S.green,
                backgroundColor: _S.green.withValues(alpha: 0.10),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => AddContractPage(apartmentId: apt.id)),
              ),
              icon: const Icon(Icons.person_add_alt_1_rounded, size: 17),
              label: const Text('عقد جديد',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 12)),
            ),
          ],
        ),
      );
    }

    final name = apt.tenantName.isEmpty ? 'مستأجر' : apt.tenantName;
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: _S.panel,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderGray),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                  colors: [AppColors.goldAccent, AppColors.goldPrimary]),
              shape: BoxShape.circle,
            ),
            child: Text(
              name.characters.first,
              style: const TextStyle(
                  color: AppColors.navyDark,
                  fontWeight: FontWeight.w900,
                  fontSize: 16),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700)),
                if (apt.phone.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      const Icon(Icons.phone_rounded,
                          size: 12, color: AppColors.textSub),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          apt.phone,
                          textDirection: TextDirection.ltr,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.textSub,
                              fontSize: 12,
                              fontWeight: FontWeight.w500),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          if (apt.phone.isNotEmpty) ...[
            const SizedBox(width: 8),
            _whatsAppButton(apt),
          ],
        ],
      ),
    );
  }

  Widget _whatsAppButton(_AptView apt) {
    const wa = Color(0xFF25D366);
    return Tooltip(
      message: 'مراسلة واتساب',
      child: Material(
        color: wa.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: () => _openWhatsApp(apt),
          borderRadius: BorderRadius.circular(11),
          child: Container(
            height: 38,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: wa.withValues(alpha: 0.35)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.chat_rounded, color: Color(0xFF128C7E), size: 17),
                SizedBox(width: 5),
                Text('واتساب',
                    style: TextStyle(
                        color: Color(0xFF128C7E),
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _dueCounter(_DueInfo d) {
    final Color c = d.overdue
        ? _S.red
        : d.days == 0
            ? _S.orange
            : d.days <= 20
                ? _S.amber
                : _S.green;
    final String label = d.overdue
        ? 'متأخر'
        : d.days == 0
            ? 'مستحق'
            : 'متبقي';
    return Tooltip(
      message: d.caption,
      child: Container(
        width: 58,
        padding: const EdgeInsets.symmetric(vertical: 6),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.withValues(alpha: 0.35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(label,
                style: TextStyle(
                    color: c, fontSize: 10, fontWeight: FontWeight.w700)),
            FittedBox(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  d.days == 0 ? 'اليوم' : '${d.days}',
                  style: TextStyle(
                      color: c,
                      fontSize: d.days == 0 ? 14 : 20,
                      fontWeight: FontWeight.w900,
                      height: 1.2),
                ),
              ),
            ),
            if (d.days != 0)
              Text('يوم',
                  style: TextStyle(
                      color: c.withValues(alpha: 0.8),
                      fontSize: 9.5,
                      fontWeight: FontWeight.w600)),
          ],
        ),
      ),
    );
  }

  // ── شريط رقم عداد الكهرباء (اضغط للنسخ) ──
  Widget _meterStrip(String no) {
    return Material(
      color: AppColors.navyDark.withValues(alpha: 0.04),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => _copyMeterNo(no),
        child: Container(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border:
                Border.all(color: AppColors.navyDark.withValues(alpha: 0.20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Icon(Icons.electric_meter_rounded,
                      size: 16, color: AppColors.goldPrimary),
                  const SizedBox(width: 6),
                  const Text('رقم عداد الكهرباء',
                      style: TextStyle(
                          color: AppColors.textSub,
                          fontSize: 12,
                          fontWeight: FontWeight.w700)),
                  const Spacer(),
                  Tooltip(
                    message: 'نسخ رقم العداد',
                    child: Icon(Icons.copy_rounded,
                        size: 15,
                        color: AppColors.navyDark.withValues(alpha: 0.55)),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                no,
                textDirection: TextDirection.ltr,
                textAlign: TextAlign.center,
                softWrap: true,
                style: const TextStyle(
                  color: AppColors.navyDark,
                  fontSize: 20,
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
  }

  Widget _infoChip(IconData icon, String label, String value) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: AppColors.goldPrimary.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.goldPrimary),
          const SizedBox(width: 5),
          Text('$label: ',
              style: const TextStyle(fontSize: 11.5, color: AppColors.textSub)),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 150),
            child: Text(value,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                    fontSize: 11.5,
                    color: AppColors.textDark,
                    fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }

  Widget _iconAction({
    required IconData icon,
    required Color color,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(11),
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: color.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, color: color, size: 19),
          ),
        ),
      ),
    );
  }

  // ══════════════════════════════════════════
  //  حالة فارغة
  // ══════════════════════════════════════════
  Widget _buildEmptyState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(26),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.goldPrimary.withValues(alpha: 0.10),
                border: Border.all(
                    color: AppColors.goldPrimary.withValues(alpha: 0.30),
                    width: 1.5),
              ),
              child: const Icon(Icons.home_work_outlined,
                  size: 60, color: AppColors.goldPrimary),
            ),
            const SizedBox(height: 18),
            const Text('لا توجد شقق بعد',
                style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: AppColors.textDark)),
            const SizedBox(height: 6),
            const Text('أضف أول شقة لهذا العقار من زر "إضافة شقة"',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSub, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

class _HeaderStats {
  const _HeaderStats({
    required this.total,
    required this.rented,
    required this.vacant,
    required this.attention,
    required this.rent,
  });
  final int total;
  final int rented;
  final int vacant;
  final int attention;
  final double rent;
}
