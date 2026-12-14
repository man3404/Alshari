import 'package:liver/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:liver/core/services/pdf_service.dart';
import 'package:hijri/hijri_calendar.dart';

// ─── ألوان الثيم الأبيض والذهبي ──────────────
class _C {
  static const goldPrimary = AppColors.goldPrimary;
  static const goldText = AppColors.goldText;
  static const whiteBg = AppColors.whiteBg;
  static const whiteCard = AppColors.whiteCard;
  static const surfaceGray = AppColors.surfaceGray;
  static const borderGray = AppColors.borderGray;
  static const textDark = AppColors.textDark;
  static const textBody = AppColors.textBody;
  static const textSub = AppColors.textSub;
  static const greenAccent = Color(0xFF16A34A);
  static const redAccent = Color(0xFFDC2626);
  static const orangeAccent = Color(0xFFEA580C);
  static const blueAccent = Color(0xFF2563EB);
}

class TenantsListPage extends StatefulWidget {
  const TenantsListPage({super.key});
  @override
  State<TenantsListPage> createState() => _TenantsListPageState();
}

class _TenantsListPageState extends State<TenantsListPage>
    with SingleTickerProviderStateMixin {
  String displaySaudiPhone(String phone) {
    phone = phone.trim();
    if (phone.startsWith('+966')) return '0${phone.substring(4)}';
    if (phone.startsWith('966')) return '0${phone.substring(3)}';
    return phone;
  }

  List<Map<String, dynamic>> allTenants = [];
  List<Map<String, dynamic>> filteredTenants = [];
  String selectedProperty = 'الكل';
  String searchQuery = '';

  /// طريقة الترتيب: apartment | due | name
  String sortBy = 'apartment';

  // ── ترتيب طبيعي: 2 قبل 10، و A-2 قبل A-10، والأرقام العربية ٠-٩ مدعومة ──
  static final RegExp _chunkRe = RegExp(r'(\d+|\D+)');

  static String _toWesternDigits(String v) {
    const ar = '٠١٢٣٤٥٦٧٨٩';
    const fa = '۰۱۲۳۴۵۶۷۸۹';
    final b = StringBuffer();
    for (final ch in v.split('')) {
      final i = ar.indexOf(ch);
      final j = fa.indexOf(ch);
      b.write(i >= 0
          ? '$i'
          : j >= 0
              ? '$j'
              : ch);
    }
    return b.toString();
  }

  static int naturalCompare(String a, String b) {
    final ca = _chunkRe
        .allMatches(_toWesternDigits(a.trim()).toLowerCase())
        .map((m) => m.group(0)!)
        .toList();
    final cb = _chunkRe
        .allMatches(_toWesternDigits(b.trim()).toLowerCase())
        .map((m) => m.group(0)!)
        .toList();

    for (int i = 0; i < ca.length && i < cb.length; i++) {
      final na = int.tryParse(ca[i]);
      final nb = int.tryParse(cb[i]);
      final c = (na != null && nb != null)
          ? na.compareTo(nb)
          : ca[i].compareTo(cb[i]);
      if (c != 0) return c;
    }
    return ca.length.compareTo(cb.length);
  }

  int _compareTenants(Map<String, dynamic> a, Map<String, dynamic> b) {
    final aptA = (a['apartment'] ?? '').toString();
    final aptB = (b['apartment'] ?? '').toString();

    // الشقق غير المعروفة '?' في آخر القائمة
    int byApartment() {
      final unknownA = aptA.isEmpty || aptA == '?';
      final unknownB = aptB.isEmpty || aptB == '?';
      if (unknownA != unknownB) return unknownA ? 1 : -1;
      return naturalCompare(aptA, aptB);
    }

    int byProperty() => naturalCompare(
        (a['property'] ?? '').toString(), (b['property'] ?? '').toString());

    switch (sortBy) {
      case 'due':
        // المدفوع في الآخر، ثم الأقرب استحقاقاً (المتأخر أولاً)
        final paidA = a['isPaid'] == true;
        final paidB = b['isPaid'] == true;
        if (paidA != paidB) return paidA ? 1 : -1;
        final d = ((a['days'] ?? 0) as num).compareTo((b['days'] ?? 0) as num);
        return d != 0 ? d : byApartment();
      case 'name':
        final n = (a['tenantName'] ?? '')
            .toString()
            .compareTo((b['tenantName'] ?? '').toString());
        return n != 0 ? n : byApartment();
      default:
        // عند اختيار "الكل": حسب العقار ثم رقم الشقة
        if (selectedProperty == 'الكل') {
          final p = byProperty();
          if (p != 0) return p;
        }
        return byApartment();
    }
  }

  Widget _sortChip(String value, String label, IconData icon) {
    final selected = sortBy == value;
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 8),
      child: ChoiceChip(
        selected: selected,
        showCheckmark: false,
        avatar: Icon(icon,
            size: 16, color: selected ? Colors.white : _C.goldPrimary),
        label: Text(label),
        labelStyle: TextStyle(
          color: selected ? Colors.white : _C.textDark,
          fontSize: 13,
          fontWeight: selected ? FontWeight.bold : FontWeight.normal,
        ),
        selectedColor: _C.goldPrimary,
        backgroundColor: _C.whiteCard,
        side: BorderSide(color: selected ? _C.goldPrimary : _C.borderGray),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onSelected: (_) {
          sortBy = value;
          applyFilters();
        },
      ),
    );
  }

  late AnimationController _animController;
  late Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 700));
    _fadeAnimation =
        CurvedAnimation(parent: _animController, curve: Curves.easeInOut);
    _animController.forward();
    loadData();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  // ═══ منطق البيانات (محسّن - batch fetching) ══════════
  Future<List<Map<String, dynamic>>> _getAllTenants() async {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return [];

    // ── 1-5. جلب العقود والشقق والعقارات معاً في وقت واحد ──
    // (سابقاً: العقود ثم الشقق على دفعات من 10 ثم العقارات على دفعات،
    //  كل دفعة تنتظر التي قبلها → عدة رحلات للسيرفر بدل رحلة واحدة)
    final db = AppDb.instance;
    final results = await Future.wait([
      db.collection('contracts').where('userId', isEqualTo: uid).get(),
      db.collection('apartments').where('userId', isEqualTo: uid).get(),
      db.collection('properties').where('userId', isEqualTo: uid).get(),
    ]);

    final contractsSnap = results[0];
    if (contractsSnap.docs.isEmpty) return [];

    final Map<String, Map<String, dynamic>> apartmentsMap = {
      for (final d in results[1].docs) d.id: d.data(),
    };
    final Map<String, Map<String, dynamic>> propertiesMap = {
      for (final d in results[2].docs) d.id: d.data(),
    };

    // ── 6. بناء قائمة المستأجرين من الذاكرة بدون استعلامات إضافية ──
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    List<Map<String, dynamic>> tenants = [];

    for (var doc in contractsSnap.docs) {
      final data = doc.data();
      String tenantName = (data['tenantName'] ?? 'مستأجر').toString();
      String phone = (data['phone'] ?? '').toString();
      String contractNumber = (data['contractNumber'] ?? '').toString();
      String endDateRaw = (data['endDate'] ?? '').toString();
      String contractDate = (data['contractDate'] ?? '').toString();
      String contractDuration = (data['contractDuration'] ?? '').toString();
      String rentAmount = (data['rentAmount'] ?? '0').toString();
      String rentType = (data['rentType'] ?? 'سنوي').toString();
      String calendarType = (data['calendarType'] ?? 'gregorian').toString();
      String notes = (data['notes'] ?? '').toString();
      String ownerName = (data['ownerName'] ?? '').toString();
      String ownerPhone = (data['ownerPhone'] ?? '').toString();
      String city = (data['city'] ?? '').toString();
      String district = (data['district'] ?? '').toString();

      // ── من الذاكرة مباشرة بدون استعلام ──
      String apartmentNumber = '?';
      String propertyName = 'غير معروف';
      final apartmentId = data['apartmentId']?.toString() ?? '';
      if (apartmentId.isNotEmpty && apartmentsMap.containsKey(apartmentId)) {
        final apt = apartmentsMap[apartmentId]!;
        apartmentNumber = (apt['apartmentNumber'] ?? '?').toString();
        final propertyId = apt['propertyId']?.toString() ?? '';
        if (propertyId.isNotEmpty && propertiesMap.containsKey(propertyId)) {
          propertyName =
              (propertiesMap[propertyId]!['city'] ?? 'غير معروف').toString();
        }
      }

      String contractStatus = 'غير محدد';
      int? contractDaysRemaining;
      if (endDateRaw.isNotEmpty) {
        try {
          DateTime endDate;
          if (endDateRaw.contains('/')) {
            final parts = endDateRaw.split('/');
            if (parts.length == 3) {
              final hijri = HijriCalendar()
                ..hDay = int.parse(parts[0])
                ..hMonth = int.parse(parts[1])
                ..hYear = int.parse(parts[2]);
              final g =
                  hijri.hijriToGregorian(hijri.hYear, hijri.hMonth, hijri.hDay);
              endDate = DateTime(g.year, g.month, g.day);
            } else {
              throw FormatException('صيغة تاريخ غير صحيحة');
            }
          } else {
            endDate = DateTime.parse(endDateRaw);
          }
          final endOnly = DateTime(endDate.year, endDate.month, endDate.day);
          final daysLeft = endOnly.difference(today).inDays;
          contractDaysRemaining = daysLeft;
          if (daysLeft < 0) {
            contractStatus = 'منتهي';
          } else if (daysLeft <= 20) {
            contractStatus = 'ينتهي خلال $daysLeft يوم';
          } else {
            contractStatus = 'نشط';
          }
        } catch (_) {}
      }

      List<dynamic> fullInstallments = data['installments'] as List? ?? [];
      String amountForCard = rentAmount;
      String dueDateForCard = '-';
      bool isPaidForCard = false;
      int daysForCard = 0;
      String formattedDueDateForCard = '-';
      if (fullInstallments.isNotEmpty) {
        final unpaid =
            fullInstallments.where((i) => i['isPaid'] != true).toList();
        if (unpaid.isNotEmpty) {
          final next = unpaid.first;
          amountForCard = (next['amount']?.toString() ?? rentAmount);
          dueDateForCard = (next['dueDate']?.toString() ?? '');
          isPaidForCard = next['isPaid'] == true;
          if (dueDateForCard.isNotEmpty) {
            try {
              if (dueDateForCard.contains('/')) {
                formattedDueDateForCard = dueDateForCard;
                final parts = dueDateForCard.split('/');
                if (parts.length == 3) {
                  final hijri = HijriCalendar()
                    ..hDay = int.parse(parts[0])
                    ..hMonth = int.parse(parts[1])
                    ..hYear = int.parse(parts[2]);
                  final g = hijri.hijriToGregorian(
                      hijri.hYear, hijri.hMonth, hijri.hDay);
                  daysForCard =
                      DateTime(g.year, g.month, g.day).difference(now).inDays;
                }
              } else {
                final due = DateTime.parse(dueDateForCard);
                formattedDueDateForCard = "${due.day}-${due.month}-${due.year}";
                daysForCard = due.difference(now).inDays;
              }
            } catch (e) {
              formattedDueDateForCard = dueDateForCard;
            }
          }
        }
      }

      tenants.add({
        'tenantName': tenantName,
        'phone': phone,
        'contractNumber': contractNumber,
        'endDate': endDateRaw,
        'contractDate': contractDate,
        'contractDuration': contractDuration,
        'contractStatus': contractStatus,
        'contractDaysRemaining': contractDaysRemaining,
        'amount': amountForCard,
        'rentAmount': rentAmount,
        'rentType': rentType,
        'calendarType': calendarType,
        'dueDate': formattedDueDateForCard,
        'days': daysForCard,
        'isPaid': isPaidForCard,
        'apartment': apartmentNumber,
        'property': propertyName,
        'ownerName': ownerName,
        'ownerPhone': ownerPhone,
        'city': city,
        'district': district,
        'notes': notes,
        'installments': fullInstallments,
      });
    }
    return tenants;
  }

  Future<void> loadData() async {
    final data = await _getAllTenants();
    if (!mounted) return;
    allTenants = data;
    applyFilters();
  }

  void applyFilters() {
    if (!mounted) return;
    String normalize(String value) {
      value = value.replaceAll(' ', '');
      if (value.startsWith('+966')) return '0${value.substring(4)}';
      if (value.startsWith('966')) return '0${value.substring(3)}';
      return value;
    }

    setState(() {
      filteredTenants = allTenants.where((t) {
        final matchProp = selectedProperty == 'الكل' ||
            (t['property'] ?? '') == selectedProperty;
        final phone = normalize((t['phone'] ?? '').toString());
        final search = normalize(searchQuery);
        final matchSearch = search.isEmpty ||
            phone.contains(search) ||
            (t['contractNumber'] ?? '').toString().contains(search) ||
            (t['tenantName'] ?? '').toString().contains(search);
        return matchProp && matchSearch;
      }).toList()
        ..sort(_compareTenants);
    });
  }

  Future<void> _callPhone(String? phone) async {
    if (phone == null || phone.isEmpty) return;
    await launchUrl(Uri.parse("tel:$phone"));
  }

  Future<void> _openWhatsApp(
      String? phone, String name, List installments) async {
    if (phone == null || phone.isEmpty) return;
    final formatted = phone.replaceAll('+', '').replaceAll(' ', '');
    final now = DateTime.now();

    final unpaid = installments.where((i) {
      if (i['isPaid'] == true) return false;
      final dueDate = i['dueDate']?.toString() ?? '';
      try {
        if (dueDate.contains('/')) {
          final parts = dueDate.split('/');
          if (parts.length == 3) {
            final hijri = HijriCalendar()
              ..hDay = int.parse(parts[0])
              ..hMonth = int.parse(parts[1])
              ..hYear = int.parse(parts[2]);
            final g =
                hijri.hijriToGregorian(hijri.hYear, hijri.hMonth, hijri.hDay);
            return DateTime(g.year, g.month, g.day).isBefore(now);
          }
        }
        return DateTime.parse(dueDate).isBefore(now);
      } catch (_) {
        return false;
      }
    }).toList();

    // ignore: unused_local_variable
    final upcoming = installments.where((i) {
      if (i['isPaid'] == true) return false;
      final dueDate = i['dueDate']?.toString() ?? '';
      try {
        DateTime date;
        if (dueDate.contains('/')) {
          final parts = dueDate.split('/');
          if (parts.length != 3) return false;
          final hijri = HijriCalendar()
            ..hDay = int.parse(parts[0])
            ..hMonth = int.parse(parts[1])
            ..hYear = int.parse(parts[2]);
          final g =
              hijri.hijriToGregorian(hijri.hYear, hijri.hMonth, hijri.hDay);
          date = DateTime(g.year, g.month, g.day);
        } else {
          date = DateTime.parse(dueDate);
        }
        final days = date.difference(now).inDays;
        return days > 0 && days <= 40;
      } catch (_) {
        return false;
      }
    }).toList();

    if (unpaid.isEmpty) {
      List<Map<String, dynamic>> futureInstallments = [];
      for (var item in installments) {
        if (item['isPaid'] == true) continue;
        final dueDate = item['dueDate']?.toString() ?? '';
        try {
          DateTime date;
          if (dueDate.contains('/')) {
            final parts = dueDate.split('/');
            if (parts.length != 3) continue;
            final hijri = HijriCalendar()
              ..hDay = int.parse(parts[0])
              ..hMonth = int.parse(parts[1])
              ..hYear = int.parse(parts[2]);
            final g =
                hijri.hijriToGregorian(hijri.hYear, hijri.hMonth, hijri.hDay);
            date = DateTime(g.year, g.month, g.day);
          } else {
            date = DateTime.parse(dueDate);
          }
          final days = date.difference(now).inDays;
          if (days > 0) {
            futureInstallments.add({
              'days': days,
              'date': dueDate,
              'amount': item['amount']?.toString() ?? '0'
            });
          }
        } catch (_) {}
      }
      futureInstallments.sort((a, b) => a['days'].compareTo(b['days']));
      if (futureInstallments.isNotEmpty) {
        final next = futureInstallments.first;
        final msg = Uri.encodeComponent(
            "📌 أقرب دفعة قادمة\n\n📅 التاريخ: ${next['date']}\n💰 المبلغ: ${next['amount']} ريال\n⏳ متبقي: ${next['days']} يوم");
        await launchUrl(Uri.parse("https://wa.me/$formatted?text=$msg"),
            mode: LaunchMode.externalApplication);
      } else {
        final msg =
            Uri.encodeComponent("✅ مرحباً $name\nلا توجد دفعات مستحقة حالياً.");
        await launchUrl(Uri.parse("https://wa.me/$formatted?text=$msg"),
            mode: LaunchMode.externalApplication);
      }
      return;
    }

    double total = 0;
    String details = "";
    for (int i = 0; i < unpaid.length; i++) {
      final item = unpaid[i];
      final amount = double.tryParse(item['amount']?.toString() ?? '0') ?? 0;
      final dueDate = item['dueDate']?.toString() ?? 'غير محدد';
      total += amount;
      int remainingDays = 0;
      try {
        if (dueDate.contains('/')) {
          final parts = dueDate.split('/');
          if (parts.length == 3) {
            final hijri = HijriCalendar()
              ..hDay = int.parse(parts[0])
              ..hMonth = int.parse(parts[1])
              ..hYear = int.parse(parts[2]);
            final g =
                hijri.hijriToGregorian(hijri.hYear, hijri.hMonth, hijri.hDay);
            remainingDays =
                DateTime(g.year, g.month, g.day).difference(now).inDays;
          }
        } else {
          remainingDays = DateTime.parse(dueDate).difference(now).inDays;
        }
      } catch (_) {}
      String remainingText = '';
      if (remainingDays >= 0 && remainingDays <= 30) {
        remainingText = "\n⏳ متبقي على الدفعة $remainingDays يوم";
      }
      details +=
          "• دفعة ${i + 1}\n📅 الاستحقاق: $dueDate\n💰 المبلغ: ${amount.toStringAsFixed(0)} ريال$remainingText\n\n";
    }
    String upcomingText = '';
    if (upcoming.isNotEmpty) {
      upcomingText += "\n📌 دفعات قريبة:\n\n";
      for (int i = 0; i < upcoming.length; i++) {
        final item = upcoming[i];
        final amount = double.tryParse(item['amount']?.toString() ?? '0') ?? 0;
        final dueDate = item['dueDate']?.toString() ?? 'غير محدد';
        int remainingDays = 0;
        try {
          DateTime date;
          if (dueDate.contains('/')) {
            final parts = dueDate.split('/');
            final hijri = HijriCalendar()
              ..hDay = int.parse(parts[0])
              ..hMonth = int.parse(parts[1])
              ..hYear = int.parse(parts[2]);
            final g =
                hijri.hijriToGregorian(hijri.hYear, hijri.hMonth, hijri.hDay);
            date = DateTime(g.year, g.month, g.day);
          } else {
            date = DateTime.parse(dueDate);
          }
          remainingDays = date.difference(now).inDays;
        } catch (_) {}
        upcomingText +=
            "⏳ توجد دفعة متبقي لها $remainingDays يوم\n📅 التاريخ: $dueDate\n💰 المبلغ: ${amount.toStringAsFixed(0)} ريال\n\n";
      }
    }
    final message =
        "📢 تذكير دفعات الإيجار\n\n👤 المستأجر: $name\n\nعليك ${unpaid.length} دفعات متأخرة:\n\n$details\n💵 إجمالي المبالغ المتأخرة:\n${total.toStringAsFixed(0)} ريال\n\n$upcomingText\nنرجو السداد في أقرب وقت 🙏\n";
    await launchUrl(
        Uri.parse(
            "https://wa.me/$formatted?text=${Uri.encodeComponent(message)}"),
        mode: LaunchMode.externalApplication);
  }

  // ─── حالة القسط ───────────────────────────
  Color _installmentColor(Map t) {
    if (t['isPaid'] == true) return _C.greenAccent;
    final d = t['days'] ?? 0;
    if (d < 0) return _C.redAccent;
    if (d <= 10) return _C.orangeAccent;
    return _C.blueAccent;
  }

  String _installmentText(Map t) {
    if (t['isPaid'] == true) return 'مدفوع';
    final d = t['days'] ?? 0;
    if (d < 0) return 'متأخر';
    return 'متبقي';
  }

  IconData _installmentIcon(Map t) {
    if (t['isPaid'] == true) return Icons.check_circle_rounded;
    final d = t['days'] ?? 0;
    if (d < 0) return Icons.cancel_rounded;
    if (d <= 10) return Icons.warning_amber_rounded;
    return Icons.pending_rounded;
  }

  Color _contractStatusColor(String s) {
    if (s == 'نشط') return _C.greenAccent;
    if (s == 'منتهي') return _C.redAccent;
    if (s.startsWith('ينتهي خلال')) return _C.orangeAccent;
    return _C.textSub;
  }

  IconData _contractStatusIcon(String s) {
    if (s == 'نشط') return Icons.check_circle_rounded;
    if (s == 'منتهي') return Icons.cancel_rounded;
    if (s.startsWith('ينتهي خلال')) return Icons.warning_rounded;
    return Icons.help_rounded;
  }

  Widget _contractStatusBadge(String status, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(_contractStatusIcon(status), size: 13, color: color),
          const SizedBox(width: 5),
          Text(status,
              style: TextStyle(
                  color: color, fontSize: 12, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  // ══════════════════════════════════════════
  //  بطاقة المستأجر – ثيم أبيض
  // ══════════════════════════════════════════
  Widget buildTenantCard(Map t) {
    final instColor = _installmentColor(t);
    final contractStatus = (t['contractStatus'] ?? 'غير محدد').toString();
    final statusColor = _contractStatusColor(contractStatus);
    final tenantName = (t['tenantName'] ?? '').toString();
    final amount = (t['amount'] ?? '0').toString();
    final contractNumber = (t['contractNumber'] ?? '').toString();
    final endDate = (t['endDate'] ?? '').toString();
    final phone = (t['phone'] ?? '').toString();
    final apartment = (t['apartment'] ?? '?').toString();
    final property = (t['property'] ?? 'غير معروف').toString();
    final dueDate = (t['dueDate'] ?? '-').toString();
    final days = (t['days'] ?? 0) as int;

    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      decoration: BoxDecoration(
        color: _C.whiteCard,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: instColor.withValues(alpha: 0.30), width: 1),
        boxShadow: [
          BoxShadow(
              color: Colors.black.withValues(alpha: 0.07),
              blurRadius: 16,
              offset: const Offset(0, 5)),
        ],
      ),
      child: Theme(
        data: ThemeData(dividerColor: Colors.transparent),
        child: ExpansionTile(
          maintainState: true,
          tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 18),

          // ── رأس البطاقة ──
          leading: Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: instColor,
              borderRadius: BorderRadius.circular(14),
              boxShadow: [
                BoxShadow(color: instColor.withValues(alpha: 0.35), blurRadius: 10)
              ],
            ),
            child:
                const Icon(Icons.person_rounded, color: Colors.white, size: 24),
          ),
          title: Text(tenantName,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: _C.textDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 17)),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(children: [
                  Icon(Icons.payments_rounded, size: 14, color: _C.goldPrimary),
                  const SizedBox(width: 5),
                  Text("$amount ريال",
                      style: const TextStyle(
                          color: _C.goldPrimary,
                          fontSize: 14,
                          fontWeight: FontWeight.bold)),
                ]),
                const SizedBox(height: 4),
                Row(children: [
                  Icon(Icons.tag_rounded, size: 13, color: _C.textSub),
                  const SizedBox(width: 5),
                  Text("عقد: $contractNumber",
                      style: const TextStyle(
                          color: _C.textSub,
                          fontSize: 12,
                          fontWeight: FontWeight.w500)),
                ]),
                const SizedBox(height: 5),
                _contractStatusBadge(contractStatus, statusColor),
              ],
            ),
          ),
          trailing: LayoutBuilder(
            builder: (context, constraints) {
              final bool isSmallScreen =
                  MediaQuery.of(context).size.width < 430;
              return Container(
                width: isSmallScreen ? 74 : 84,
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
                decoration: BoxDecoration(
                  color: instColor.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: instColor.withValues(alpha: 0.30)),
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(_installmentIcon(t),
                          color: instColor, size: isSmallScreen ? 17 : 19),
                      const SizedBox(height: 3),
                      Text(_installmentText(t),
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: instColor,
                              fontWeight: FontWeight.bold,
                              fontSize: isSmallScreen ? 10 : 12)),
                      Text(days < 0 ? "${days.abs()}ي" : "${days}ي",
                          style: TextStyle(
                              color: instColor.withValues(alpha: 0.7),
                              fontWeight: FontWeight.w600,
                              fontSize: isSmallScreen ? 10 : 11)),
                    ],
                  ),
                ),
              );
            },
          ),
          iconColor: _C.goldPrimary,
          collapsedIconColor: _C.goldPrimary.withValues(alpha: 0.6),

          // ── محتوى التوسع ──
          children: [
            Divider(
                color: instColor.withValues(alpha: 0.20), thickness: 1, height: 20),
            _infoRow(Icons.phone_rounded, displaySaudiPhone(phone)),
            _infoRow(Icons.meeting_room_rounded, "شقة $apartment"),
            _infoRow(Icons.home_work_rounded, property),
            _infoRow(Icons.event_rounded,
                "ينتهي العقد: ${endDate.isEmpty ? 'غير محدد' : endDate}"),
            _infoRow(Icons.calendar_today_rounded, "تاريخ الاستحقاق: $dueDate"),
            const SizedBox(height: 14),
            Row(children: [
              Expanded(
                child: _contactButton(
                  label: "واتساب",
                  icon: Icons.chat_rounded,
                  bgColor: _C.greenAccent,
                  onTap: () =>
                      _openWhatsApp(phone, tenantName, t['installments'] ?? []),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _contactButton(
                  label: "اتصال",
                  icon: Icons.phone_rounded,
                  bgColor: _C.blueAccent,
                  onTap: () => _callPhone(phone),
                ),
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _infoRow(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 9),
      child: Row(
        textDirection: TextDirection.rtl,
        children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: _C.goldPrimary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, color: _C.goldPrimary, size: 15),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text,
                style: const TextStyle(
                    color: _C.textBody,
                    fontSize: 14,
                    fontWeight: FontWeight.w500)),
          ),
        ],
      ),
    );
  }

  Widget _contactButton({
    required String label,
    required IconData icon,
    required Color bgColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(12),
          boxShadow: [
            BoxShadow(
                color: bgColor.withValues(alpha: 0.30),
                blurRadius: 10,
                offset: const Offset(0, 4))
          ],
        ),
        child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Icon(icon, color: Colors.white, size: 18),
          const SizedBox(width: 7),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 14)),
        ]),
      ),
    );
  }

  // ── عدد أعمدة الشبكة حسب عرض الشاشة ──
  int _crossAxisCount(double width) {
    if (width >= 1180) return 3;
    if (width >= 760) return 2;
    return 1;
  }

  // ══════════════════════════════════════════
  //  build
  // ══════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    final properties = [
      'الكل',
      ...({...allTenants.map((e) => (e['property'] ?? 'غير معروف').toString())}
          .toList()
        ..sort(naturalCompare)),
    ];

    return Scaffold(
      backgroundColor: _C.whiteBg,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SafeArea(
          child: Column(
            children: [
              // ── AppBar أبيض ──
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: _C.whiteCard,
                  border: const Border(
                      bottom: BorderSide(color: _C.borderGray, width: 1)),
                  boxShadow: [
                    BoxShadow(
                        color: Colors.black.withValues(alpha: 0.06),
                        blurRadius: 10,
                        offset: const Offset(0, 3))
                  ],
                ),
                child: Row(
                  textDirection: TextDirection.rtl,
                  children: [
                    // زر الرجوع
                    GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.all(9),
                        decoration: BoxDecoration(
                          color: _C.surfaceGray,
                          borderRadius: BorderRadius.circular(11),
                          border: Border.all(color: _C.borderGray),
                        ),
                        child: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: _C.textBody, size: 17),
                      ),
                    ),
                    const SizedBox(width: 14),
                    // العنوان
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          const Text("المستأجرين",
                              style: TextStyle(
                                  color: _C.textDark,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800)),
                          Text("${filteredTenants.length} مستأجر",
                              style: const TextStyle(
                                  color: _C.textSub,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500)),
                        ],
                      ),
                    ),
                    const SizedBox(width: 10),
                    // شعار
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: _C.goldPrimary,
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: [
                          BoxShadow(
                              color: _C.goldPrimary.withValues(alpha: 0.35),
                              blurRadius: 10)
                        ],
                      ),
                      child: const Icon(Icons.people_alt_rounded,
                          color: _C.goldText, size: 20),
                    ),
                    const SizedBox(width: 8),
                    // زر PDF
                    GestureDetector(
                      onTap: () => PdfService.exportFilteredTenantsToPdf(
                          filteredTenants),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 8),
                        decoration: BoxDecoration(
                          color: _C.redAccent.withValues(alpha: 0.09),
                          borderRadius: BorderRadius.circular(11),
                          border:
                              Border.all(color: _C.redAccent.withValues(alpha: 0.25)),
                        ),
                        child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.picture_as_pdf_rounded,
                                  color: _C.redAccent, size: 20),
                              Text("PDF",
                                  style: TextStyle(
                                      color: _C.redAccent,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold)),
                            ]),
                      ),
                    ),
                  ],
                ),
              ),

              // ── البحث والفلتر + القائمة ──
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1300),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                          child: Column(
                            children: [
                              // حقل البحث
                              TextField(
                                style: const TextStyle(
                                    color: _C.textDark, fontSize: 14),
                                textAlign: TextAlign.right,
                                textDirection: TextDirection.rtl,
                                decoration: InputDecoration(
                                  hintText: "ابحث برقم الجوال أو رقم العقد",
                                  hintStyle: const TextStyle(
                                      color: _C.textSub, fontSize: 14),
                                  prefixIcon: const Icon(Icons.search_rounded,
                                      color: _C.goldPrimary, size: 22),
                                  filled: true,
                                  fillColor: _C.whiteCard,
                                  contentPadding: const EdgeInsets.symmetric(
                                      vertical: 14, horizontal: 18),
                                  enabledBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: const BorderSide(
                                          color: _C.borderGray)),
                                  focusedBorder: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14),
                                      borderSide: const BorderSide(
                                          color: _C.goldPrimary, width: 1.5)),
                                  border: OutlineInputBorder(
                                      borderRadius: BorderRadius.circular(14)),
                                ),
                                onChanged: (v) {
                                  searchQuery = v;
                                  applyFilters();
                                },
                              ),
                              const SizedBox(height: 10),
                              // فلتر العقار
                              Container(
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 14),
                                decoration: BoxDecoration(
                                  color: _C.whiteCard,
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: _C.borderGray),
                                ),
                                child: DropdownButtonHideUnderline(
                                  child: DropdownButton<String>(
                                    value: selectedProperty,
                                    isExpanded: true,
                                    dropdownColor: _C.whiteCard,
                                    style: const TextStyle(
                                        color: _C.textDark, fontSize: 14),
                                    icon: const Icon(
                                        Icons.keyboard_arrow_down_rounded,
                                        color: _C.goldPrimary),
                                    hint: const Text("تصفية حسب العقار",
                                        style: TextStyle(color: _C.textSub)),
                                    items: properties
                                        .map((p) => DropdownMenuItem(
                                              value: p,
                                              child: Text(p,
                                                  style: const TextStyle(
                                                      color: _C.textDark)),
                                            ))
                                        .toList(),
                                    onChanged: (v) {
                                      setState(
                                          () => selectedProperty = v ?? 'الكل');
                                      applyFilters();
                                    },
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              // ترتيب القائمة
                              SingleChildScrollView(
                                scrollDirection: Axis.horizontal,
                                child: Row(
                                  children: [
                                    _sortChip('apartment', 'رقم الشقة',
                                        Icons.format_list_numbered_rounded),
                                    _sortChip('due', 'الأقرب استحقاقاً',
                                        Icons.event_rounded),
                                    _sortChip('name', 'اسم المستأجر',
                                        Icons.sort_by_alpha_rounded),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 12),

                        // ── القائمة ──
                        Expanded(
                          child: filteredTenants.isEmpty
                              ? Center(
                                  child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(24),
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            color: _C.goldPrimary
                                                .withValues(alpha: 0.09),
                                            border: Border.all(
                                                color: _C.goldPrimary
                                                    .withValues(alpha: 0.25),
                                                width: 1.5),
                                          ),
                                          child: const Icon(
                                              Icons.people_outline_rounded,
                                              size: 60,
                                              color: _C.goldPrimary),
                                        ),
                                        const SizedBox(height: 16),
                                        const Text("لا يوجد مستأجرين",
                                            style: TextStyle(
                                                color: _C.textSub,
                                                fontSize: 18,
                                                fontWeight: FontWeight.w600)),
                                      ]),
                                )
                              : SingleChildScrollView(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 16, vertical: 6),
                                  child: LayoutBuilder(
                                    builder: (context, gridConstraints) {
                                      final crossAxisCount = _crossAxisCount(
                                          gridConstraints.maxWidth);
                                      const spacing = 16.0;
                                      final itemWidth = crossAxisCount == 1
                                          ? gridConstraints.maxWidth
                                          : (gridConstraints.maxWidth -
                                                  spacing *
                                                      (crossAxisCount - 1)) /
                                              crossAxisCount;

                                      return Wrap(
                                        spacing: spacing,
                                        runSpacing: spacing,
                                        textDirection: TextDirection.rtl,
                                        children: filteredTenants.map((t) {
                                          return SizedBox(
                                            width: itemWidth,
                                            child: buildTenantCard(t),
                                          );
                                        }).toList(),
                                      );
                                    },
                                  ),
                                ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
