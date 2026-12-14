import 'package:intl/intl.dart';

import 'package:liver/core/utils/contract_dates.dart';

/// تنسيق موحّد للمبالغ والتواريخ في الأقسام الجديدة
class Fmt {
  Fmt._();

  static final NumberFormat _num = NumberFormat('#,##0.##', 'en');

  static const List<String> gregorianMonths = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static const List<String> weekDays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];

  /// 12,500.5 ر.س
  static String money(num v) => '${_num.format(v)} ر.س';

  /// 12,500.5
  static String number(num v) => _num.format(v);

  /// 12 أكتوبر 2026
  static String date(DateTime d) =>
      '${d.day} ${gregorianMonths[d.month - 1]} ${d.year}';

  /// 12 أكتوبر 2026 • 20/04/1448 هـ
  static String dateWithHijri(DateTime d) =>
      '${date(d)} • ${ContractDates.hijriString(d)} هـ';

  /// أكتوبر 2026
  static String monthYear(DateTime d) =>
      '${gregorianMonths[d.month - 1]} ${d.year}';

  /// الاثنين
  static String weekDay(DateTime d) => weekDays[d.weekday - 1];

  /// 3:20 م
  static String time(DateTime d) {
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final m = d.minute.toString().padLeft(2, '0');
    return '$h:$m ${d.hour < 12 ? 'ص' : 'م'}';
  }

  /// للمحادثات: الوقت إن كان اليوم، "أمس"، أو التاريخ
  static String chatStamp(DateTime d) {
    final today = ContractDates.today;
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return time(d);
    if (diff == 1) return 'أمس';
    if (diff < 7) return weekDay(d);
    return '${d.day}/${d.month}/${d.year}';
  }

  /// عنوان فاصل الأيام داخل المحادثة
  static String dayLabel(DateTime d) {
    final today = ContractDates.today;
    final day = DateTime(d.year, d.month, d.day);
    final diff = today.difference(day).inDays;
    if (diff == 0) return 'اليوم';
    if (diff == 1) return 'أمس';
    return '${weekDay(d)} ${date(d)}';
  }

  /// موعد مهمة: اليوم / غداً / بعد 3 أيام / متأخرة يومين
  static String dueLabel(DateTime due) {
    final days = ContractDates.daysUntil(due);
    if (days == 0) return 'اليوم';
    if (days == 1) return 'غداً';
    if (days == -1) return 'متأخرة يوماً';
    if (days < 0) return 'متأخرة ${-days} يوم';
    if (days <= 7) return 'بعد $days أيام';
    return date(due);
  }
}
