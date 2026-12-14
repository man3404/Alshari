import 'dart:async';

import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:hijri/hijri_calendar.dart';

import 'package:liver/navigation/app_shell.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/responsive.dart';
import 'package:liver/features/properties/pages/add_property_page.dart';
import 'package:liver/features/properties/pages/edit_property_page.dart';
import 'package:liver/features/properties/pages/property_detail_page.dart';
import 'package:liver/features/notifications/pages/notifications_page.dart';

// ─────────────────────────────────────────────
//  PropertiesPage — قسم العقارات
//  (كان سابقاً HomeTab في home_page.dart، والرئيسية أصبحت لوحة أقسام)
// ─────────────────────────────────────────────
class PropertiesPage extends StatefulWidget {
  const PropertiesPage({super.key});
  @override
  State<PropertiesPage> createState() => _PropertiesPageState();
}

class _PropertiesPageState extends State<PropertiesPage>
    with SingleTickerProviderStateMixin {
  String get _userId => FirebaseAuth.instance.currentUser?.uid ?? '';
  final TextEditingController _searchController = TextEditingController();

  // يُنشأ مرة واحدة بدل إنشائه في كل build
  late final Stream<int> _notificationsCount = _getNotificationsCount();

  // ── بيانات مشتركة للصفحة كلها ──
  // استماع واحد لكل الشقق وكل العقود بدل استماعين لكل بطاقة عقار،
  // وبطاقات العقارات والإحصائيات والتنبيهات تُحسب من الذاكرة.
  // (سابقاً كانت الاستماعات تُنشأ داخل build فتُلغى وتُعاد مع كل حرف في البحث)
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _apartmentsSub;
  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? _contractsSub;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _apartments = const [];
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _contracts = const [];

  // استعلامات العقارات تُنشأ مرة واحدة (كل واحد يستخدمه StreamBuilder واحد فقط)
  late final Stream<QuerySnapshot<Map<String, dynamic>>> _propertiesListStream =
      AppDb.instance
          .collection('properties')
          .where('userId', isEqualTo: _userId)
          .orderBy('createdAt', descending: true)
          .snapshots();
  late final Stream<QuerySnapshot<Map<String, dynamic>>>
      _propertiesStatsStream = AppDb.instance
          .collection('properties')
          .where('userId', isEqualTo: _userId)
          .snapshots();

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _apartmentsOf(
          String propertyId) =>
      _apartments.where((d) => d.data()['propertyId'] == propertyId).toList();

  List<QueryDocumentSnapshot<Map<String, dynamic>>> _contractsOf(
          String propertyId) =>
      _contracts.where((d) => d.data()['propertyId'] == propertyId).toList();

  void _listenSharedData() {
    final uid = _userId;
    final db = AppDb.instance;

    _apartmentsSub = db
        .collection('apartments')
        .where('userId', isEqualTo: uid)
        .snapshots()
        .listen((snap) {
      if (mounted) setState(() => _apartments = snap.docs);
    }, onError: (Object e) {
      debugPrint('apartments listen error: $e');
    });

    _contractsSub = db
        .collection('contracts')
        .where('userId', isEqualTo: uid)
        .snapshots()
        .listen((snap) {
      if (mounted) setState(() => _contracts = snap.docs);
    }, onError: (Object e) {
      debugPrint('contracts listen error: $e');
    });
  }

  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();

    _listenSharedData();

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2500),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(
      begin: 0.88,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _pulseController,
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    _apartmentsSub?.cancel();
    _contractsSub?.cancel();
    _pulseController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  DateTime? parseDate(String dateStr) {
    try {
      if (dateStr.contains('/') &&
          dateStr.split('/').last.length == 4 &&
          int.tryParse(dateStr.split('/').last) != null &&
          int.parse(dateStr.split('/').last) < 1700) {
        final parts = dateStr.split('/');

        if (parts.length != 3) return null;

        final hijri = HijriCalendar()
          ..hDay = int.parse(parts[0])
          ..hMonth = int.parse(parts[1])
          ..hYear = int.parse(parts[2]);

        final g = hijri.hijriToGregorian(
          hijri.hYear,
          hijri.hMonth,
          hijri.hDay,
        );

        return DateTime(
          g.year,
          g.month,
          g.day,
        );
      }

      return DateTime.parse(dateStr);
    } catch (_) {
      return null;
    }
  }

  // ignore: unused_element
  Future<void> _deleteProperty(String docId, String propertyName) async {
    final db = AppDb.instance;

    // جلب الشقق والعقود المرتبطة أولاً لعرض عددها في التحذير
    List<QueryDocumentSnapshot<Map<String, dynamic>>> apartments = [];
    final List<QueryDocumentSnapshot<Map<String, dynamic>>> contracts = [];
    try {
      final aptSnap = await db
          .collection('apartments')
          .where('propertyId', isEqualTo: docId)
          .where('userId', isEqualTo: _userId)
          .get();
      apartments = aptSnap.docs;
      for (final apartment in apartments) {
        final cSnap = await db
            .collection('contracts')
            .where('apartmentId', isEqualTo: apartment.id)
            .where('userId', isEqualTo: _userId)
            .get();
        contracts.addAll(cSnap.docs);
      }
    } catch (e) {
      debugPrint('Load related data error: $e');
      if (mounted)
        _showSnack("تعذر تحميل البيانات المرتبطة: $e", Colors.red.shade700);
      return;
    }

    if (!mounted) return;
    final hasRelated = apartments.isNotEmpty || contracts.isNotEmpty;

    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AppColors.whiteCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            Icon(Icons.warning_amber_rounded,
                color: Colors.red.shade700, size: 28),
            const SizedBox(width: 8),
            const Expanded(
              child: Text("تأكيد الحذف",
                  style: TextStyle(
                      color: AppColors.textDark, fontWeight: FontWeight.bold)),
            ),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              hasRelated
                  ? 'هل تريد حذف عقار "$propertyName" مع كل الشقق والعقود المرتبطة به؟'
                  : 'هل تريد حذف عقار "$propertyName"؟',
              style: const TextStyle(color: AppColors.textBody, height: 1.6),
            ),
            if (hasRelated) ...[
              const SizedBox(height: 14),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.shade50,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: Colors.red.shade200),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('سيتم حذف:',
                        style: TextStyle(
                            color: Colors.red.shade800,
                            fontWeight: FontWeight.w700)),
                    const SizedBox(height: 6),
                    Text('• ${apartments.length} شقة/وحدة',
                        style: TextStyle(color: Colors.red.shade700)),
                    Text('• ${contracts.length} عقد',
                        style: TextStyle(color: Colors.red.shade700)),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            Text('لا يمكن التراجع عن هذا الإجراء.',
                style: TextStyle(
                    color: Colors.red.shade700,
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text("إلغاء",
                style: TextStyle(
                    color: AppColors.goldPrimary, fontWeight: FontWeight.w700)),
          ),
          _dialogActionButton(
            label: hasRelated ? "حذف الكل" : "حذف",
            color: Colors.red.shade700,
            onTap: () => Navigator.of(dialogContext).pop(true),
          ),
        ],
      ),
    );
    if (confirm != true) return;

    try {
      // حذف دفعة واحدة (الحد 500 عملية لكل batch)
      final refs = <DocumentReference>[
        ...contracts.map((c) => c.reference),
        ...apartments.map((a) => a.reference),
        db.collection('properties').doc(docId),
      ];
      for (var i = 0; i < refs.length; i += 450) {
        final batch = db.batch();
        for (final ref in refs.skip(i).take(450)) {
          batch.delete(ref);
        }
        await batch.commit();
      }
      if (mounted) _showSnack("تم حذف العقار بنجاح", Colors.orange.shade700);
    } catch (e) {
      debugPrint('Delete property error: $e');
      if (mounted) _showSnack("تعذر حذف العقار: $e", Colors.red.shade700);
    }
  }

  // ignore: unused_element
  void _showSnack(String msg, Color color) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w600)),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Stream<int> _getNotificationsCount() {
    return AppDb.instance
        .collection('contracts')
        .where('userId', isEqualTo: _userId)
        .snapshots()
        .map((snapshot) {
      int count = 0;
      final now = DateTime.now();
      for (var doc in snapshot.docs) {
        final data = doc.data();
        final installments = data['installments'];
        if (installments is List) {
          for (var inst in installments) {
            if (inst is Map) {
              final isPaid = inst['isPaid'] == true;
              final dueDate = inst['dueDate'];

              if (!isPaid && dueDate != null && dueDate.toString().isNotEmpty) {
                try {
                  final dt = parseDate(dueDate.toString());

                  if (dt == null) continue;

                  final daysLeft = dt.difference(now).inDays;

                  if (!dt.isAfter(now) || (daysLeft <= 10 && daysLeft >= 0)) {
                    count++;
                  }
                } catch (_) {}
              }
            }
          }
        }
      }
      return count;
    });
  }

  // ─────────────────────────────────────────────
  //  بطاقة العقار – قابلة للضغط بالكامل
  //  شريط حالة ← صورة + اسم + حي + مالك + حالة ← إحصائيات ← إشغال ← أزرار
  // ─────────────────────────────────────────────
  static const Color _goldDark = Color(0xFF8A6A10);

  void _go(Widget page) =>
      Navigator.push(context, MaterialPageRoute(builder: (_) => page));

  Widget buildPropertyCard({
    required String propertyId,
    required String propertyName,
    required String district,
    required String owner,
    required String phone,
    required Map<String, dynamic> data,
  }) {
    final String imageUrl = (data['imageUrl'] ?? '').toString();
    final ownerName = (data['ownerName'] ?? owner).toString().trim();

    void openDetails() => _go(PropertyDetailPage(
          propertyId: propertyId,
          data: data,
          propertyName: propertyName,
        ));

    return Directionality(
      textDirection: TextDirection.rtl,
      // من البيانات المشتركة في الذاكرة (بدون استماع خاص لكل بطاقة)
      child: Builder(
        builder: (context) {
          final totalUnits = _apartmentsOf(propertyId).length;

          return Builder(
            builder: (context) {
              final contractDocs = _contractsOf(propertyId);
              final vacantUnits =
                  (totalUnits - contractDocs.length).clamp(0, totalUnits);
              final rentedUnits = totalUnits - vacantUnits;
              int overdueCount = 0;
              bool hasDueSoon = false;
              final now = DateTime.now();

              for (var doc in contractDocs) {
                final d = doc.data();
                final installments = d['installments'];
                if (installments is List) {
                  for (var inst in installments) {
                    if (inst is! Map || inst['isPaid'] == true) continue;
                    final dueDate = inst['dueDate'];
                    if (dueDate == null || dueDate.toString().isEmpty) {
                      continue;
                    }
                    final dt = parseDate(dueDate.toString());
                    if (dt == null) continue;
                    if (dt.isBefore(now)) {
                      overdueCount++;
                    } else if (dt.difference(now).inDays <= 7) {
                      hasDueSoon = true;
                    }
                  }
                }
              }

              // ── حالة العقار: لون الكارت كامل ──
              late final Color accent;
              late final String statusText;
              late final IconData statusIcon;
              if (overdueCount > 0) {
                accent = const Color(0xFFDC2626);
                statusText = overdueCount == 1
                    ? 'دفعة متأخرة'
                    : '$overdueCount دفعات متأخرة';
                statusIcon = Icons.error_rounded;
              } else if (hasDueSoon) {
                accent = const Color(0xFFCA8A04);
                statusText = 'دفعة مستحقة قريباً';
                statusIcon = Icons.schedule_rounded;
              } else if (contractDocs.isNotEmpty) {
                accent = const Color(0xFF16A34A);
                statusText = 'جميع الدفعات مسددة';
                statusIcon = Icons.check_circle_rounded;
              } else {
                accent = AppColors.textSub;
                statusText = 'لا توجد عقود';
                statusIcon = Icons.info_outline_rounded;
              }
              final neutral = contractDocs.isEmpty && overdueCount == 0;
              final occupancy =
                  totalUnits == 0 ? 0.0 : rentedUnits / totalUnits;

              return _raised(
                margin: const EdgeInsets.only(bottom: 16),
                edge: neutral
                    ? const Color(0xFFC9C9C9)
                    : Color.alphaBlend(
                        accent.withValues(alpha: 0.60), AppColors.whiteCard),
                child: Container(
                  decoration: BoxDecoration(
                    // الكرت بلونه الطبيعي، والحالة تظهر في الإطار فقط
                    color: AppColors.whiteCard,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(
                      color: neutral
                          ? const Color(0xFFD6D6D6)
                          : accent.withValues(alpha: 0.55),
                      width: 1.6,
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(18),
                    child: Material(
                      color: Colors.transparent,
                      child: InkWell(
                        onTap: openDetails,
                        splashColor:
                            AppColors.goldPrimary.withValues(alpha: 0.10),
                        highlightColor:
                            AppColors.goldPrimary.withValues(alpha: 0.05),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Container(height: 4, color: accent),
                            Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // ── الرأس ──
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Builder(builder: (context) {
                                        final imgSize =
                                            Responsive.isMobile(context)
                                                ? 76.0
                                                : 88.0;
                                        return ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          child: imageUrl.isNotEmpty
                                              ? Image.network(
                                                  imageUrl,
                                                  width: imgSize,
                                                  height: imgSize,
                                                  fit: BoxFit.cover,
                                                  errorBuilder: (_, __, ___) =>
                                                      _placeholderImage(
                                                          imgSize),
                                                )
                                              : _placeholderImage(imgSize),
                                        );
                                      }),
                                      const SizedBox(width: 12),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              propertyName.isNotEmpty
                                                  ? propertyName
                                                  : 'عقار',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                color: AppColors.textDark,
                                                fontSize: 17,
                                                fontWeight: FontWeight.w800,
                                              ),
                                            ),
                                            if (district.isNotEmpty) ...[
                                              const SizedBox(height: 3),
                                              _iconLine(
                                                  Icons.location_on_outlined,
                                                  district),
                                            ],
                                            if (ownerName.isNotEmpty) ...[
                                              const SizedBox(height: 2),
                                              _iconLine(
                                                  Icons.person_outline_rounded,
                                                  ownerName),
                                            ],
                                            const SizedBox(height: 8),
                                            _propStatusPill(
                                                statusText, statusIcon, accent),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),

                                  // ── الإحصائيات ──
                                  const SizedBox(height: 14),
                                  Row(
                                    children: [
                                      Expanded(
                                        child: _propStat(
                                            Icons.apartment_rounded,
                                            '$totalUnits',
                                            'الوحدات',
                                            AppColors.textDark),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _propStat(
                                            Icons.people_alt_rounded,
                                            '$rentedUnits',
                                            'مؤجرة',
                                            const Color(0xFF16A34A)),
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: _propStat(
                                            Icons.door_front_door_rounded,
                                            '$vacantUnits',
                                            'شاغرة',
                                            vacantUnits > 0
                                                ? const Color(0xFFEA580C)
                                                : AppColors.textSub),
                                      ),
                                    ],
                                  ),

                                  // ── نسبة الإشغال ──
                                  if (totalUnits > 0) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        const Text('نسبة الإشغال',
                                            style: TextStyle(
                                                color: AppColors.textSub,
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w600)),
                                        const Spacer(),
                                        Text('${(occupancy * 100).round()}٪',
                                            style: const TextStyle(
                                                color: AppColors.textDark,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w800)),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    ClipRRect(
                                      borderRadius: BorderRadius.circular(6),
                                      child: LinearProgressIndicator(
                                        value: occupancy,
                                        minHeight: 7,
                                        backgroundColor: AppColors.borderGray,
                                        valueColor:
                                            const AlwaysStoppedAnimation<Color>(
                                                AppColors.goldPrimary),
                                      ),
                                    ),
                                  ],

                                  // ── التذييل ──
                                  Container(
                                    height: 1,
                                    margin: const EdgeInsets.symmetric(
                                        vertical: 12),
                                    color: neutral
                                        ? AppColors.borderGray
                                        : accent.withValues(alpha: 0.20),
                                  ),
                                  Row(
                                    children: [
                                      const Text('عرض الشقق',
                                          style: TextStyle(
                                              color: _goldDark,
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800)),
                                      const SizedBox(width: 2),
                                      const Icon(Icons.chevron_left_rounded,
                                          color: _goldDark, size: 20),
                                      const Spacer(),
                                      _cardIconBtn(
                                        icon: Icons.edit_rounded,
                                        color: const Color(0xFF2563EB),
                                        tooltip: 'تعديل',
                                        onTap: () => _go(EditPropertyPage(
                                            propertyId: propertyId,
                                            data: data)),
                                      ),
                                      const SizedBox(width: 8),
                                      _cardIconBtn(
                                        icon: Icons.more_horiz_rounded,
                                        color: AppColors.textBody,
                                        tooltip: 'خيارات',
                                        onTap: () => _showPropertyMenu(context,
                                            propertyId, propertyName, data),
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
                ),
              );
            },
          );
        },
      ),
    );
  }

  /// إطار مرتفع: حافة سفلية بلون الحالة + ظل مزدوج
  Widget _raised({
    required Widget child,
    required Color edge,
    double radius = 18,
    double depth = 5,
    EdgeInsetsGeometry? margin,
  }) {
    return Container(
      margin: margin,
      padding: EdgeInsets.only(bottom: depth),
      decoration: BoxDecoration(
        color: edge,
        borderRadius: BorderRadius.circular(radius),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.10),
            blurRadius: 4,
            offset: const Offset(0, 2),
          ),
          BoxShadow(
            color: edge.withValues(alpha: 0.35),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _iconLine(IconData icon, String text) {
    return Row(
      children: [
        Icon(icon, color: AppColors.textSub, size: 14),
        const SizedBox(width: 4),
        Expanded(
          child: Text(text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: AppColors.textBody,
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600)),
        ),
      ],
    );
  }

  Widget _propStatusPill(String text, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: Color.alphaBlend(
            color.withValues(alpha: 0.10), AppColors.whiteCard),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.30)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 13),
          const SizedBox(width: 4),
          Flexible(
            child: Text(text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: color, fontSize: 11, fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
  }

  Widget _propStat(IconData icon, String value, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F8F8),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.borderGray.withValues(alpha: 0.8)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 14, color: color.withValues(alpha: 0.8)),
              const SizedBox(width: 4),
              Text(value,
                  style: TextStyle(
                      color: color,
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      height: 1.1)),
            ],
          ),
          const SizedBox(height: 2),
          Text(label,
              style: const TextStyle(
                  color: AppColors.textSub,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  Widget _cardIconBtn({
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
    String? tooltip,
  }) {
    final btn = Material(
      color:
          Color.alphaBlend(color.withValues(alpha: 0.09), AppColors.whiteCard),
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: 0.22)),
          ),
          child: Icon(icon, color: color, size: 18),
        ),
      ),
    );
    return tooltip == null ? btn : Tooltip(message: tooltip, child: btn);
  }

  void _showPropertyMenu(BuildContext context, String propertyId,
      String propertyName, Map<String, dynamic> data) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => Container(
        decoration: const BoxDecoration(
          color: AppColors.whiteCard,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                decoration: BoxDecoration(
                  color: AppColors.borderGray,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              _buildMenuItem(
                icon: Icons.edit_rounded,
                title: 'تعديل العقار',
                onTap: () {
                  Navigator.pop(context);
                  Navigator.push(
                      context,
                      MaterialPageRoute(
                          builder: (_) => EditPropertyPage(
                              propertyId: propertyId, data: data)));
                },
              ),
              Divider(
                  height: 1,
                  color: AppColors.borderGray,
                  indent: 16,
                  endIndent: 16),
              _buildMenuItem(
                icon: Icons.delete_rounded,
                title: 'حذف العقار',
                iconColor: Colors.red.shade500,
                textColor: Colors.red.shade600,
                onTap: () {
                  Navigator.pop(context);
                  _deleteProperty(propertyId, propertyName);
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _placeholderImage(double size) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: const Color.fromRGBO(218, 212, 27, 1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderGray, width: 1),
      ),
      child: Center(
        child: Icon(
          Icons.add_business_rounded,
          color: const Color.fromARGB(255, 32, 3, 162),
          size: size * 0.52,
        ),
      ),
    );
  }

  Widget _dialogActionButton({
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
        decoration: BoxDecoration(
            color: color, borderRadius: BorderRadius.circular(12)),
        child: Text(label,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.w700)),
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  شريط العنوان — زر الرجوع للأقسام + العنوان + الإشعارات
  // ─────────────────────────────────────────────
  PreferredSizeWidget _buildAdaptiveAppBar(BuildContext context) {
    final isMobile = Responsive.isMobile(context);
    final horizontalPadding = isMobile ? 14.0 : 24.0;

    return PreferredSize(
      preferredSize: const Size.fromHeight(78),
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.navyDark,
          boxShadow: [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 12,
              offset: Offset(0, 3),
            ),
          ],
        ),
        child: SafeArea(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: horizontalPadding),
            child: Row(
              textDirection: TextDirection.rtl,
              children: [
                // الرجوع لصفحة الأقسام
                _appBarIcon(
                  icon: Icons.grid_view_rounded,
                  color: AppColors.goldAccent,
                  tooltip: 'الأقسام',
                  onTap: () => AppShell.of(context).backToSections(),
                ),

                const SizedBox(width: 10),

                Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        "قسم العقارات",
                        style: TextStyle(
                          color: AppColors.goldAccent,
                          fontSize: Responsive.fontSize(context, 18),
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        "العقارات • الوحدات • المستأجرين • العقود",
                        style: TextStyle(
                          color: Colors.white70,
                          fontSize: Responsive.fontSize(context, 11),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),

                // زر الإشعارات
                StreamBuilder<int>(
                  stream: _notificationsCount,
                  builder: (context, snapshot) {
                    final count = snapshot.data ?? 0;
                    return Stack(
                      clipBehavior: Clip.none,
                      children: [
                        _appBarIcon(
                          icon: Icons.notifications_none_rounded,
                          color: Colors.white70,
                          tooltip: 'الإشعارات',
                          onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                  builder: (_) => const NotificationsPage())),
                        ),
                        if (count > 0)
                          Positioned(
                            top: -2,
                            right: -2,
                            child: Container(
                              width: 18,
                              height: 18,
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(colors: [
                                  Color(0xFFFF6B6B),
                                  Color(0xFFEE0979)
                                ]),
                              ),
                              child: Center(
                                child: Text("$count",
                                    style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  اختصارات صفحات قسم العقارات
  // ─────────────────────────────────────────────
  Widget _buildQuickLinks() {
    const links = <(String, String, IconData, Color)>[
      ('tenants', 'المستأجرين', Icons.people_alt_rounded, Color(0xFF7C3AED)),
      ('payments', 'الدفعات', Icons.payments_rounded, Color(0xFFDC2626)),
      ('owners', 'الملاك', Icons.add_business_rounded, Color(0xFFCB9F2B)),
      ('tenants_archive', 'الأرشيف', Icons.archive_rounded, Color(0xFF0284C7)),
      ('dashboard', 'لوحة التحكم', Icons.dashboard_rounded, Color(0xFF7C3AED)),
      (
        'excel_export',
        'تصدير Excel',
        Icons.table_view_rounded,
        Color(0xFF16A34A)
      ),
    ];
    final hPad = Responsive.padding(context, small: 16, medium: 20, large: 28);

    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.symmetric(horizontal: hPad),
        itemCount: links.length,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, i) {
          final (id, label, icon, color) = links[i];
          return Material(
            color: AppColors.whiteCard,
            borderRadius: BorderRadius.circular(12),
            child: InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: () => AppShell.of(context).openInPlace(context, id),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderGray),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(icon, color: color, size: 18),
                    const SizedBox(width: 6),
                    Text(label,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700)),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildMenuItem({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    Color iconColor = const Color(0xFF444444),
    Color textColor = AppColors.textDark,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor, size: 26),
      title: Text(title,
          style: TextStyle(
              color: textColor, fontSize: 15, fontWeight: FontWeight.w600)),
      onTap: onTap,
      trailing: Icon(Icons.chevron_left, color: AppColors.textHint),
      contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 4),
      minLeadingWidth: 36,
    );
  }

  Widget _appBarIcon({
    required IconData icon,
    required VoidCallback onTap,
    Color? color,
    String? tooltip,
  }) {
    final button = GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: Colors.white24),
        ),
        child: Icon(icon, color: color ?? Colors.white70, size: 20),
      ),
    );
    if (tooltip != null) return Tooltip(message: tooltip, child: button);
    return button;
  }

  // ─────────────────────────────────────────────
  //  build الرئيسي — المحتوى فقط، التنقل في AppShell
  // ─────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.whiteBg,
      appBar: _buildAdaptiveAppBar(context),
      body: _buildMainContent(),
    );
  }

  // ─────────────────────────────────────────────
  //  المحتوى الرئيسي — موحّد لكل أحجام الشاشات
  // ─────────────────────────────────────────────
  Widget _buildMainContent() {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 1320),
                  child: Column(
                    children: [
                      const SizedBox(height: 18),
                      // ─── عنوان عقاراتك ───
                      Padding(
                        padding: EdgeInsets.symmetric(
                            horizontal: Responsive.padding(context,
                                small: 18, medium: 22, large: 30)),
                        child: Directionality(
                          textDirection: TextDirection.rtl,
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final titleBlock = Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    "عقاراتي",
                                    style: TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: Responsive.fontSize(
                                        context,
                                        Responsive.isTablet(context) ? 30 : 24,
                                      ),
                                      fontWeight: FontWeight.w900,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    "إدارة جميع عقاراتك من مكان واحد",
                                    style: TextStyle(
                                      color: AppColors.goldPrimary,
                                      fontSize:
                                          Responsive.fontSize(context, 12),
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              );

                              final searchField = TextField(
                                controller: _searchController,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  hintText:
                                      'ابحث باسم صاحب العقار أو رقم الجوال',
                                  hintStyle: const TextStyle(fontSize: 13),
                                  prefixIcon: const Icon(Icons.search),
                                  filled: true,
                                  fillColor: Colors.white,
                                  contentPadding:
                                      const EdgeInsets.symmetric(vertical: 14),
                                  border: OutlineInputBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              );

                              // شاشات ضيقة: العنوان فوق، البحث بعرض كامل تحته
                              if (constraints.maxWidth < 640) {
                                return Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    titleBlock,
                                    const SizedBox(height: 14),
                                    SizedBox(height: 48, child: searchField),
                                  ],
                                );
                              }

                              // شاشات واسعة: عنوان على اليمين + بحث على اليسار بعرض مرن
                              return Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  Flexible(child: titleBlock),
                                  const SizedBox(width: 16),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      minWidth: 200,
                                      maxWidth: 320,
                                    ),
                                    child: SizedBox(
                                        height: 50, child: searchField),
                                  ),
                                ],
                              );
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      // ─── اختصارات القسم ───
                      _buildQuickLinks(),
                      const SizedBox(height: 14),
                      // ─── بطاقات الإحصائيات ───
                      _buildStatsSection(),
                      const SizedBox(height: 16),
                      // ─── قسم التنبيهات ───
                      _buildAlertsSection(),
                      const SizedBox(height: 16),
                      // ─── قائمة العقارات ───
                      StreamBuilder<QuerySnapshot>(
                        stream: _propertiesListStream,
                        builder: (context, snapshot) {
                          if (snapshot.hasError) {
                            return const Center(
                                child: Text("حدث خطأ",
                                    style:
                                        TextStyle(color: AppColors.textBody)));
                          }
                          if (snapshot.connectionState ==
                              ConnectionState.waiting) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 40),
                              child: Center(
                                child: CircularProgressIndicator(
                                    color: AppColors.goldPrimary,
                                    strokeWidth: 2.5),
                              ),
                            );
                          }
                          final search =
                              _searchController.text.trim().toLowerCase();

                          final docs = snapshot.data!.docs.where((doc) {
                            final data = doc.data() as Map<String, dynamic>;

                            final ownerName = (data['ownerName'] ?? '')
                                .toString()
                                .toLowerCase();

                            final phone = (data['phone'] ?? '').toString();

                            return ownerName.contains(search) ||
                                phone.contains(search);
                          }).toList();

                          if (docs.isEmpty) return _emptyState();

                          return Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: Responsive.padding(
                                context,
                                small: 16,
                                medium: 20,
                                large: 28,
                              ),
                            ),
                            child: _buildPropertyGrid(docs),
                          );
                        },
                      ),
                      const SizedBox(height: 20),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  شبكة بطاقات العقارات — عمود واحد على الجوال،
  //  وشبكة متعددة الأعمدة على الأجهزة اللوحية والحاسوب
  // ─────────────────────────────────────────────
  Widget _buildPropertyGrid(List<QueryDocumentSnapshot> docs) {
    return LayoutBuilder(builder: (context, constraints) {
      int columns = 1;
      if (constraints.maxWidth >= 1100) {
        columns = 3;
      } else if (constraints.maxWidth >= 700) {
        columns = 2;
      }

      Widget cardFor(QueryDocumentSnapshot doc) {
        final data = doc.data() as Map<String, dynamic>;
        return buildPropertyCard(
          propertyId: doc.id,
          propertyName: data['city'] ?? '',
          district: data['district'] ?? '',
          owner: data['owner'] ?? '',
          phone: data['phone'] ?? '',
          data: data,
        );
      }

      if (columns == 1) {
        return Column(children: docs.map(cardFor).toList());
      }

      const spacing = 14.0;
      final cardWidth =
          (constraints.maxWidth - spacing * (columns - 1)) / columns;
      return Wrap(
        textDirection: TextDirection.rtl,
        alignment: WrapAlignment.start,
        spacing: spacing,
        runSpacing: 0,
        children: docs
            .map((doc) => SizedBox(width: cardWidth, child: cardFor(doc)))
            .toList(),
      );
    });
  }

  // ─────────────────────────────────────────────
  //  بطاقات الإحصائيات الأربع
  // ─────────────────────────────────────────────
  Widget _buildStatsSection() {
    final hPad = Responsive.padding(context, small: 16, medium: 20, large: 28);
    return StreamBuilder<QuerySnapshot>(
      stream: _propertiesStatsStream,
      builder: (context, propSnap) {
        final propDocs = propSnap.data?.docs ?? [];
        final totalProps = propDocs.length;
        final propertyIds = propDocs.map((d) => d.id).toList();

        // إذا لم تتوفر عقارات بعد، نعرض 0 للكل
        if (propertyIds.isEmpty) {
          return Padding(
            padding: EdgeInsets.symmetric(horizontal: hPad),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: _statsRow([
                _statCard(
                    icon: Icons.door_front_door_rounded,
                    iconColor: const Color(0xFFEA580C),
                    iconBg: const Color(0xFFFEF3C7),
                    title: "الشقق الشاغرة",
                    value: "0",
                    unit: "وحدة"),
                _statCard(
                    icon: Icons.credit_card_rounded,
                    iconColor: const Color(0xFFDC2626),
                    iconBg: const Color(0xFFFEE2E2),
                    onTap: () =>
                        AppShell.of(context).openInPlace(context, 'payments'),
                    title: "الدفعات المستحقة",
                    value: "0",
                    unit: "دفعات"),
                _statCard(
                    icon: Icons.people_alt_rounded,
                    iconColor: const Color(0xFF7C3AED),
                    iconBg: const Color(0xFFEDE9FE),
                    onTap: () =>
                        AppShell.of(context).openInPlace(context, 'tenants'),
                    title: "الوحدات المؤجرة",
                    value: "0",
                    unit: "وحدة"),
                _statCard(
                    icon: Icons.add_business_rounded,
                    iconColor: AppColors.goldPrimary,
                    iconBg: const Color(0xFFFEF3C7),
                    title: "إجمالي العقارات",
                    value: "$totalProps",
                    unit: "عقار"),
              ]),
            ),
          );
        }

        // كل شقق المستخدم مباشرة (سابقاً: إذا زادت العقارات عن 30
        // كان يحسب شقق أول 10 عقارات فقط فتظهر الإحصائيات خاطئة)
        // من البيانات المشتركة في الذاكرة (_apartments / _contracts)
        return Builder(
          builder: (context) {
            return Builder(
              builder: (context) {
                final contractDocs = _contracts;
                final rentedUnits = contractDocs.length;
                final totalApts = _apartments.length;
                final vacantApts =
                    (totalApts - rentedUnits).clamp(0, totalApts);
                final now = DateTime.now();

                int duePayments = 0;

                for (var doc in contractDocs) {
                  final d = doc.data();

                  // الدفعات المستحقة داخل installments
                  final installments = d['installments'];
                  if (installments is List) {
                    for (var inst in installments) {
                      if (inst is Map) {
                        final isPaid = inst['isPaid'] == true;
                        final dueDate = inst['dueDate'];
                        if (!isPaid &&
                            dueDate != null &&
                            dueDate.toString().isNotEmpty) {
                          try {
                            final dt = parseDate(dueDate.toString());

                            if (dt == null) continue;

                            if (!dt.isAfter(now)) {
                              duePayments++;
                            }
                          } catch (_) {}
                        }
                      }
                    }
                  }
                }

                return Padding(
                  padding: EdgeInsets.symmetric(horizontal: hPad),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: _statsRow([
                      _statCard(
                        icon: Icons.door_front_door_rounded,
                        iconColor: const Color(0xFFEA580C),
                        iconBg: const Color(0xFFFEF3C7),
                        title: "الشقق الشاغرة",
                        value: "$vacantApts",
                        unit: "وحدة",
                      ),
                      _statCard(
                        icon: Icons.credit_card_rounded,
                        iconColor: const Color(0xFFDC2626),
                        iconBg: const Color(0xFFFEE2E2),
                        onTap: () => AppShell.of(context)
                            .openInPlace(context, 'payments'),
                        title: "الدفعات المستحقة",
                        value: "$duePayments",
                        unit: "دفعات",
                      ),
                      _statCard(
                        icon: Icons.people_alt_rounded,
                        iconColor: const Color(0xFF7C3AED),
                        iconBg: const Color(0xFFEDE9FE),
                        onTap: () => AppShell.of(context)
                            .openInPlace(context, 'tenants'),
                        title: "الوحدات المؤجرة",
                        value: "$rentedUnits",
                        unit: "وحدة",
                      ),
                      _statCard(
                        icon: Icons.apartment_rounded,
                        iconColor: AppColors.goldPrimary,
                        iconBg: const Color(0xFFFEF3C7),
                        title: "إجمالي العقارات",
                        value: "$totalProps",
                        unit: "عقار",
                      ),
                    ]),
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  // ─────────────────────────────────────────────
  //  صف/شبكة بطاقات الإحصائيات — متجاوب:
  //  4 أعمدة على الشاشات العريضة، 2×2 على الجوال
  // ─────────────────────────────────────────────
  Widget _statsRow(List<Widget> cards) {
    return LayoutBuilder(builder: (context, constraints) {
      const spacing = 10.0;
      if (constraints.maxWidth >= 600) {
        return Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: spacing),
              Expanded(child: cards[i]),
            ],
          ],
        );
      }
      final cardWidth = (constraints.maxWidth - spacing) / 2;
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children:
            cards.map((c) => SizedBox(width: cardWidth, child: c)).toList(),
      );
    });
  }

  Widget _statCard({
    required IconData icon,
    required Color iconColor,
    required Color iconBg,
    required String title,
    required String value,
    required String unit,
    VoidCallback? onTap,
  }) {
    final card = Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.borderGray, width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, color: iconColor, size: 18),
          ),
          const SizedBox(height: 6),
          Text(
            title,
            style: const TextStyle(
              color: AppColors.textSub,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
            textAlign: TextAlign.center,
            maxLines: 2,
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(
            unit,
            style: const TextStyle(
              color: AppColors.textSub,
              fontSize: 10,
            ),
          ),
        ],
      ),
    );
    return _raised(
      radius: 14,
      depth: 4,
      edge: Color.alphaBlend(
          iconColor.withValues(alpha: 0.45), AppColors.whiteCard),
      child: onTap == null
          ? card
          : Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: onTap,
                child: card,
              ),
            ),
    );
  }

  // ─────────────────────────────────────────────
  //  قسم التنبيهات المهمة
  // ─────────────────────────────────────────────
  Widget _buildAlertsSection() {
    final hPad = Responsive.padding(context, small: 16, medium: 20, large: 28);
    // من البيانات المشتركة في الذاكرة (_contracts)
    return Builder(
      builder: (context) {
        final docs = _contracts;
        final now = DateTime.now();

        int expiringSoon = 0;
        int overduePayments = 0;
        double overdueAmount = 0;
        int expiredContracts = 0;
        bool allContractsActive = true;

        for (var doc in docs) {
          final d = doc.data();
          final rentAmount =
              double.tryParse(d['rentAmount']?.toString() ?? '0') ?? 0;

          final endDate = d['endDate'];

          if (endDate != null && endDate.toString().isNotEmpty) {
            final dt = parseDate(endDate.toString());

            if (dt != null) {
              final today = DateTime(
                now.year,
                now.month,
                now.day,
              );

              final contractEnd = DateTime(
                dt.year,
                dt.month,
                dt.day,
              );

              final daysLeft = contractEnd.difference(today).inDays;

              if (daysLeft >= 0 && daysLeft <= 15) {
                expiringSoon++;
              }

              if (contractEnd.isBefore(today)) {
                allContractsActive = false;
                expiredContracts++;
              }
            }
          }

          // دفعات متأخرة داخل installments
          final installments = d['installments'];
          if (installments is List) {
            for (var inst in installments) {
              if (inst is Map) {
                final isPaid = inst['isPaid'] == true;
                final dueDate = inst['dueDate'];
                if (!isPaid &&
                    dueDate != null &&
                    dueDate.toString().isNotEmpty) {
                  try {
                    final dt = parseDate(dueDate.toString());

                    if (dt == null) continue;

                    if (dt.isBefore(now)) {
                      overduePayments++;
                      overdueAmount += rentAmount /
                          (installments.length > 0 ? installments.length : 1);
                    }
                  } catch (_) {}
                }
              }
            }
          }
        }

        return Padding(
          padding: EdgeInsets.symmetric(horizontal: hPad),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.notifications_active_rounded,
                        color: AppColors.textDark, size: 18),
                    const SizedBox(width: 6),
                    const Text(
                      "تنبيهات مهمة",
                      style: TextStyle(
                        color: AppColors.textDark,
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: () => Navigator.push(
                          context,
                          MaterialPageRoute(
                              builder: (_) => const NotificationsPage())),
                      child: const Text(
                        "عرض الكل  <",
                        style: TextStyle(
                          color: AppColors.goldPrimary,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _alertsRow([
                  // بطاقة العقود النشطة
                  _alertCard(
                    onTap: () => _go(const NotificationsPage()),
                    bgColor: allContractsActive
                        ? const Color(0xFFDCFCE7)
                        : const Color(0xFFFEF9EC),
                    borderColor: allContractsActive
                        ? const Color(0xFF86EFAC)
                        : const Color(0xFFFCD34D),
                    icon: allContractsActive
                        ? Icons.check_circle_rounded
                        : Icons.warning_amber_rounded,
                    iconColor: allContractsActive
                        ? const Color(0xFF16A34A)
                        : const Color(0xFFD97706),
                    title: expiredContracts == 0
                        ? "جميع العقود نشطة"
                        : expiredContracts == 1
                            ? "عقد منتهي"
                            : "$expiredContracts عقود منتهية",
                    subtitle: expiredContracts == 0
                        ? "لا يوجد عقود منتهية"
                        : "راجع العقود المنتهية",
                    titleColor: allContractsActive
                        ? const Color(0xFF16A34A)
                        : const Color(0xFFB45309),
                  ),
                  // بطاقة عقد ينتهي قريبًا
                  // بطاقة العقود التي تحتاج متابعة
                  _alertCard(
                    onTap: () => _go(const NotificationsPage()),
                    bgColor: (expiredContracts + expiringSoon) > 0
                        ? const Color(0xFFFEF9EC)
                        : const Color(0xFFF0F9FF),
                    borderColor: (expiredContracts + expiringSoon) > 0
                        ? const Color(0xFFFCD34D)
                        : const Color(0xFFBAE6FD),
                    icon: Icons.calendar_today_rounded,
                    iconColor: (expiredContracts + expiringSoon) > 0
                        ? const Color(0xFFD97706)
                        : const Color(0xFF0284C7),
                    title: (expiredContracts + expiringSoon) == 0
                        ? "جميع العقود بخير"
                        : (expiredContracts + expiringSoon) == 1
                            ? "عقد واحد يحتاج متابعة"
                            : (expiredContracts + expiringSoon) == 2
                                ? "عقدان يحتاجان متابعة"
                                : "${expiredContracts + expiringSoon} عقود تحتاج متابعة",
                    subtitle: (expiredContracts + expiringSoon) == 0
                        ? "لا توجد تنبيهات"
                        : "منتهية أو قريبة الانتهاء",
                    titleColor: (expiredContracts + expiringSoon) > 0
                        ? const Color(0xFFB45309)
                        : const Color(0xFF0369A1),
                  ),
                  // بطاقة الدفعات المتأخرة
                  _alertCard(
                    onTap: () =>
                        AppShell.of(context).openInPlace(context, 'payments'),
                    bgColor: overduePayments > 0
                        ? const Color(0xFFFEF2F2)
                        : const Color(0xFFDCFCE7),
                    borderColor: overduePayments > 0
                        ? const Color(0xFFFCA5A5)
                        : const Color(0xFF86EFAC),
                    icon: overduePayments > 0
                        ? Icons.error_rounded
                        : Icons.check_circle_rounded,
                    iconColor: overduePayments > 0
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF16A34A),
                    title: overduePayments > 0
                        ? "${_arabicNum(overduePayments)} دفعات متأخرة"
                        : "جميع الدفعات مسددة",
                    subtitle: overduePayments > 0
                        ? "إجمالي المبلغ ${overdueAmount.toInt()} ريال"
                        : "",
                    titleColor: overduePayments > 0
                        ? const Color(0xFFDC2626)
                        : const Color(0xFF16A34A),
                  ),
                ]),
              ],
            ),
          ),
        );
      },
    );
  }

  // ─────────────────────────────────────────────
  //  صف/تكديس بطاقات التنبيهات — متجاوب:
  //  3 أعمدة على الشاشات العريضة، عمود واحد على الجوال
  // ─────────────────────────────────────────────
  Widget _alertsRow(List<Widget> cards) {
    return LayoutBuilder(builder: (context, constraints) {
      if (constraints.maxWidth >= 600) {
        const spacing = 8.0;
        return Row(
          children: [
            for (int i = 0; i < cards.length; i++) ...[
              if (i > 0) const SizedBox(width: spacing),
              Expanded(child: cards[i]),
            ],
          ],
        );
      }
      return Column(
        children: [
          for (int i = 0; i < cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            cards[i],
          ],
        ],
      );
    });
  }

  String _arabicNum(int n) {
    const map = ['صفر', 'واحد', 'دفعتان', 'ثلاث', 'أربع', 'خمس'];
    if (n < map.length) return map[n];
    return n.toString();
  }

  Widget _alertCard({
    required Color bgColor,
    required Color borderColor,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Color titleColor,
    VoidCallback? onTap,
  }) {
    final card = Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: borderColor, width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    color: titleColor,
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 4),
              Icon(icon, color: iconColor, size: 18),
            ],
          ),
          if (subtitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              subtitle,
              style: const TextStyle(
                color: AppColors.textSub,
                fontSize: 10.5,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
    return _raised(
      radius: 12,
      depth: 4,
      edge: Color.alphaBlend(
          iconColor.withValues(alpha: 0.50), AppColors.whiteCard),
      child: onTap == null
          ? card
          : Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(12),
                onTap: onTap,
                child: card,
              ),
            ),
    );
  }

  // ─────────────────────────────────────────────
  //  حالة فارغة – ثيم أبيض
  // ─────────────────────────────────────────────
  Widget _emptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          ScaleTransition(
            scale: _pulseAnimation,
            child: Container(
              padding: EdgeInsets.all(Responsive.padding(context,
                  small: 28, medium: 32, large: 36)),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.goldPrimary.withValues(alpha: 0.10),
                border: Border.all(
                    color: AppColors.goldPrimary.withValues(alpha: 0.30),
                    width: 1.5),
              ),
              child: Icon(
                Icons.home_work_outlined,
                color: AppColors.goldPrimary,
                size: Responsive.iconSize(context,
                    small: 70, medium: 90, large: 110),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            "لا توجد عقارات حالياً",
            style: TextStyle(
              color: AppColors.textDark,
              fontSize: Responsive.fontSize(
                  context, Responsive.isTablet(context) ? 26 : 22),
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            "ابدأ بإضافة أول عقار لك",
            style: TextStyle(
                color: AppColors.textSub,
                fontSize: 14,
                fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 28),
          GestureDetector(
            onTap: () => Navigator.push(context,
                MaterialPageRoute(builder: (_) => const AddPropertyPage())),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 14),
              decoration: BoxDecoration(
                color: AppColors.goldPrimary,
                borderRadius: BorderRadius.circular(16),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.goldPrimary.withValues(alpha: 0.40),
                    blurRadius: 18,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: const Text(
                "إضافة عقار الآن",
                style: TextStyle(
                  color: AppColors.goldText,
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
