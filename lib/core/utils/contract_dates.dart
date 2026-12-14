import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hijri/hijri_calendar.dart';

/// ═════════════════════════════════════════════════════════════
///  التعامل الموحّد مع تواريخ العقود (هجري + ميلادي)
///
///  يتعرّف على الصيغة من التاريخ نفسه، لا من calendarType فقط:
///   - 15/03/1448  أو 1448-03-15  → هجري (السنة أقل من 1700)
///   - 2026-09-08  أو 08/09/2026  → ميلادي
///   - Timestamp / DateTime        → ميلادي
///  التحويل يستخدم تقويم أم القرى (مكتبة hijri) مثل باقي التطبيق.
/// ═════════════════════════════════════════════════════════════
class ContractDates {
  ContractDates._();

  /// أي سنة أقل من هذا الرقم تُعتبر هجرية
  static const int _hijriYearLimit = 1700;

  /// اليوم بدون وقت (حتى يكون حساب الأيام دقيقاً)
  static DateTime get today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  /// تحويل أي قيمة تاريخ إلى DateTime ميلادي (بدون وقت)
  static DateTime? parse(dynamic value) {
    if (value == null) return null;
    if (value is Timestamp) return _dateOnly(value.toDate());
    if (value is DateTime) return _dateOnly(value);

    final c = _components(value.toString());
    if (c == null) {
      final d = DateTime.tryParse(value.toString().trim());
      return d == null ? null : _dateOnly(d);
    }
    return c.hijri
        ? _hijriToGregorian(c.y, c.m, c.d)
        : _gregorian(c.y, c.m, c.d);
  }

  /// هل النص تاريخ هجري؟
  static bool isHijri(dynamic value) {
    if (value == null || value is Timestamp || value is DateTime) return false;
    return _components(value.toString())?.hijri ?? false;
  }

  /// عدد الأيام المتبقية (سالب = متأخر)
  static int daysUntil(DateTime date) =>
      _dateOnly(date).difference(today).inDays;

  /// 2026-09-08
  static String gregorianString(DateTime g) =>
      '${g.year}-${_2(g.month)}-${_2(g.day)}';

  /// 15/03/1448
  static String hijriString(DateTime g) {
    final h = HijriCalendar.fromDate(g);
    return '${_2(h.hDay)}/${_2(h.hMonth)}/${h.hYear}';
  }

  /// الصيغة الأصلية أولاً ثم المقابل لها:
  /// "15/03/1448 هـ" و "2026-09-08 م"
  static ({String primary, String secondary}) bothCalendars(
      dynamic original, DateTime g) {
    final h = '${hijriString(g)} هـ';
    final m = '${gregorianString(g)} م';
    return isHijri(original)
        ? (primary: h, secondary: m)
        : (primary: m, secondary: h);
  }

  /// أشهر كل دفعة حسب نوع الإيجار (null = يومي أو غير معروف)
  static int? monthsPerPayment(String rentType) {
    switch (rentType) {
      case 'شهري':
        return 1;
      case 'ربع سنوي':
        return 3;
      case 'ثلث سنوي':
        return 4;
      case 'نصف سنوي':
        return 6;
      case 'سنوي':
        return 12;
      default:
        return null;
    }
  }

  /// أول استحقاق قادم (اليوم أو بعده) انطلاقاً من تاريخ بداية العقد.
  /// يمشي بالأشهر الهجرية إذا كان تاريخ البداية هجرياً، وبالميلادية إذا كان ميلادياً.
  static DateTime? nextDueFromStart(dynamic start, String rentType) {
    final step = monthsPerPayment(rentType);
    if (step == null || start == null) return null;

    final c = (start is Timestamp || start is DateTime)
        ? null
        : _components(start.toString());

    // ميلادي (أو Timestamp)
    if (c == null || !c.hijri) {
      final base = parse(start);
      if (base == null) return null;
      var i = 0;
      var due = base;
      while (due.isBefore(today) && i < 1200) {
        i++;
        due = _addGregorianMonths(base, step * i);
      }
      return due;
    }

    // هجري
    var i = 0;
    DateTime? due = _hijriToGregorian(c.y, c.m, c.d);
    while (due != null && due.isBefore(today) && i < 1200) {
      i++;
      final total = (c.m - 1) + step * i;
      final y = c.y + total ~/ 12;
      final m = total % 12 + 1;
      due = _hijriToGregorian(y, m, c.d);
    }
    return due;
  }

  // ─────────────────────────────────────────────
  //  داخلي
  // ─────────────────────────────────────────────
  static ({int y, int m, int d, bool hijri})? _components(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final parts = s.split(RegExp(r'[/\-.]'));
    if (parts.length != 3) return null;
    final n = parts.map((p) => int.tryParse(p.trim())).toList();
    if (n.any((x) => x == null)) return null;

    int y, m, d;
    if (n[0]! > 31) {
      // yyyy-MM-dd
      y = n[0]!;
      m = n[1]!;
      d = n[2]!;
    } else {
      // dd/MM/yyyy
      d = n[0]!;
      m = n[1]!;
      y = n[2]!;
    }
    if (m < 1 || m > 12 || d < 1 || d > 31) return null;
    return (y: y, m: m, d: d, hijri: y < _hijriYearLimit);
  }

  static DateTime? _hijriToGregorian(int y, int m, int d) {
    try {
      final maxDay = _hijriDaysInMonth(y, m);
      final g = HijriCalendar().hijriToGregorian(y, m, d > maxDay ? maxDay : d);
      return DateTime(g.year, g.month, g.day);
    } catch (_) {
      return null;
    }
  }

  static DateTime? _gregorian(int y, int m, int d) {
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, d > last ? last : d);
  }

  static DateTime _addGregorianMonths(DateTime base, int months) {
    final total = base.month - 1 + months;
    final y = base.year + total ~/ 12;
    final m = total % 12 + 1;
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, base.day > last ? last : base.day);
  }

  static int _hijriDaysInMonth(int year, int month) {
    try {
      return HijriCalendar().getDaysInMonth(year, month);
    } catch (_) {
      return month.isOdd ? 30 : 29;
    }
  }

  static DateTime _dateOnly(DateTime d) => DateTime(d.year, d.month, d.day);
  static String _2(int v) => v.toString().padLeft(2, '0');
}
