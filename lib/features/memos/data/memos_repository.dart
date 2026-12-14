import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:liver/core/data/app_db.dart';
import 'package:liver/features/memos/services/memo_alarm_service.dart';
import 'package:liver/features/memos/utils/hijri_date.dart';

/// تقويم موعد المذكرة: ميلادي أو هجري (أم القرى)
/// يحدد طريقة عرض التاريخ، وطريقة حساب التكرار الشهري والسنوي.
class MemoCalendar {
  MemoCalendar._();

  static const gregorian = 'gregorian';
  static const hijri = 'hijri';

  static const all = [gregorian, hijri];

  static String label(String c) => c == hijri ? 'هجري' : 'ميلادي';

  static String _pad(int v) => v.toString().padLeft(2, '0');

  /// 2026/12/07
  static String gregorianText(DateTime d) =>
      '${d.year}/${_pad(d.month)}/${_pad(d.day)}';

  /// 1448/06/27هـ (أو 27 جمادى الآخرة 1448هـ مع [long])
  /// خارج نطاق التقويم الهجري → الميلادي
  static String hijriText(DateTime d, {bool long = false}) {
    final h = HijriDate.tryFromDate(d);
    if (h == null) return gregorianText(d);
    return long ? h.formatLong() : h.formatNumeric();
  }

  /// التاريخ بتقويم المذكرة
  static String format(DateTime d, String calendar, {bool long = false}) =>
      calendar == hijri ? hijriText(d, long: long) : gregorianText(d);

  /// التاريخ بالتقويم الآخر (للعرض المساعد)
  static String formatOther(DateTime d, String calendar, {bool long = false}) =>
      calendar == hijri ? '${gregorianText(d)}م' : hijriText(d, long: long);

  /// التاريخان معاً: الأساسي • الآخر
  static String formatBoth(DateTime d, String calendar) =>
      '${format(d, calendar)} • ${formatOther(d, calendar)}';

  /// يوم الشهر بتقويم المذكرة (للتكرار الشهري/السنوي)
  static int dayOf(DateTime d, String calendar) =>
      calendar == hijri ? (HijriDate.tryFromDate(d)?.day ?? d.day) : d.day;
}

/// أنواع المذكرة
class MemoType {
  MemoType._();

  static const salaries = 'رواتب';
  static const monthlyCharity = 'صدقات شهرية';
  static const monthlyZakat = 'زكاة شهرية';
  static const monthlySponsorship = 'كفالة شهرية';
  static const yearlySponsorship = 'كفالة سنوية';
  static const misc = 'نفقات متفرقة';
  static const others = 'تنبيهات أخرى';

  /// أنواع المبلغ فيها اختياري (ليست نفقة)
  static bool amountOptional(String? type) => type == others;

  static const all = [
    salaries,
    monthlyCharity,
    monthlyZakat,
    monthlySponsorship,
    yearlySponsorship,
    misc,
    others,
  ];
}

/// تكرار المهمة
class MemoRepeat {
  MemoRepeat._();

  static const none = 'none';
  static const daily = 'daily';
  static const monthly = 'monthly';
  static const yearly = 'yearly';

  static const all = [none, daily, monthly, yearly];

  static String label(String r) {
    switch (r) {
      case daily:
        return 'يومي';
      case monthly:
        return 'شهري';
      case yearly:
        return 'سنوي';
      default:
        return 'بدون تكرار';
    }
  }

  /// التكرار الافتراضي حسب نوع المذكرة
  static String defaultFor(String? type) {
    switch (type) {
      case MemoType.salaries:
      case MemoType.monthlyCharity:
      case MemoType.monthlyZakat:
      case MemoType.monthlySponsorship:
        return monthly;
      case MemoType.yearlySponsorship:
        return yearly;
      default:
        return none;
    }
  }

  /// متى يعود التذكير: غداً / الشهر القادم / السنة القادمة
  static String nextLabel(String r) => switch (r) {
        daily => 'غداً',
        yearly => 'السنة القادمة',
        _ => 'الشهر القادم',
      };

  /// الدورة الحالية: هذا اليوم / هذا الشهر / هذه السنة
  static String periodLabel(String r) => switch (r) {
        daily => 'اليوم',
        yearly => 'هذه السنة',
        _ => 'هذا الشهر',
      };

  /// كل يوم / كل شهر / كل سنة
  static String everyLabel(String r) => switch (r) {
        daily => 'كل يوم',
        yearly => 'كل سنة',
        _ => 'كل شهر',
      };

  /// الموعد السابق (بداية الدورة الحالية) — لشريط تقدّم العدّاد
  static DateTime previous(DateTime from, String repeat, int? anchorDay,
      {String calendar = MemoCalendar.gregorian}) {
    if (calendar == MemoCalendar.hijri && repeat != daily) {
      final h = _hijriShift(from, repeat == yearly ? -12 : -1, anchorDay);
      if (h != null) return h;
    }
    if (repeat == daily) {
      return DateTime(
          from.year, from.month, from.day - 1, from.hour, from.minute);
    }
    final day = anchorDay ?? from.day;
    int y = from.year, m = from.month;
    if (repeat == yearly) {
      y -= 1;
    } else {
      m -= 1;
      if (m < 1) {
        m = 12;
        y -= 1;
      }
    }
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day > last ? last : day, from.hour, from.minute);
  }

  /// الموعد التالي: نفس الوقت غداً / نفس اليوم في الشهر أو السنة التالية
  /// [anchorDay] يمنع انزلاق اليوم (31 → 30 → 30...): يرجع 31 متى أمكن
  static DateTime next(DateTime from, String repeat, int? anchorDay,
      {String calendar = MemoCalendar.gregorian}) {
    if (calendar == MemoCalendar.hijri && repeat != daily) {
      final h = _hijriShift(from, repeat == yearly ? 12 : 1, anchorDay);
      if (h != null) return h;
    }
    if (repeat == daily) {
      return DateTime(
          from.year, from.month, from.day + 1, from.hour, from.minute);
    }
    final day = anchorDay ?? from.day;
    int y = from.year, m = from.month;
    if (repeat == yearly) {
      y += 1;
    } else {
      m += 1;
      if (m > 12) {
        m = 1;
        y += 1;
      }
    }
    final last = DateTime(y, m + 1, 0).day;
    return DateTime(y, m, day > last ? last : day, from.hour, from.minute);
  }

  /// نقل الموعد [months] شهراً هجرياً مع الحفاظ على الوقت
  /// [anchorDay] = اليوم الهجري الأصلي (30 يرجع 30 متى كان الشهر 30 يوماً)
  /// null = خارج نطاق التقويم الهجري → يُحسب ميلادياً
  static DateTime? _hijriShift(DateTime from, int months, int? anchorDay) {
    final h = HijriDate.tryFromDate(from);
    if (h == null) return null;
    final g = h.addMonths(months, anchorDay: anchorDay).tryToDate();
    if (g == null) return null;
    return DateTime(g.year, g.month, g.day, from.hour, from.minute);
  }
}

/// درجات أهمية المذكرة
class MemoPriority {
  MemoPriority._();

  static const normal = 'عادي';
  static const important = 'مهم';
  static const urgent = 'عاجل';

  static const all = [normal, important, urgent];
}

/// حالة المنبه بعد أن يرنّ
class MemoAlarmStatus {
  MemoAlarmStatus._();

  /// ضغط "تم" أو "إنجاز"
  static const done = 'done';

  /// ضغط "تأجيل"
  static const snoozed = 'snoozed';
}

/// مذكرة واحدة
class Memo {
  const Memo({
    required this.id,
    required this.type,
    required this.amount,
    this.sadaqahAmount = 0,
    this.zakatAmount = 0,
    required this.content,
    required this.priority,
    required this.pinned,
    this.legacyTitle = '',
    this.remindAt,
    this.hasRemindTime = false,
    this.repeat = MemoRepeat.none,
    this.repeatDay,
    this.calendar = MemoCalendar.gregorian,
    this.prevRemindAt,
    this.alarmStatus,
    this.alarmStatusAt,
    this.snoozedUntil,
    this.lastDoneAt,
    this.lastCompletionId,
    this.createdAt,
    this.updatedAt,
  });

  final String id;

  /// نوع المذكرة — null للمذكرات القديمة التي كانت بعنوان
  final String? type;

  /// مبلغ النفقة
  final double amount;

  /// مبلغ مضاف كصدقة (0 = لا يوجد)
  final double sadaqahAmount;

  /// مبلغ مضاف كزكاة (0 = لا يوجد)
  final double zakatAmount;

  /// النفقة + الصدقة + الزكاة
  double get totalAmount => amount + sadaqahAmount + zakatAmount;

  bool get hasExtraAmounts => sadaqahAmount > 0 || zakatAmount > 0;

  final String content;
  final String priority;
  final bool pinned;

  /// عنوان المذكرات القديمة (قبل إضافة النوع)
  final String legacyTitle;

  /// تاريخ التذكير (ومعه الوقت إن كان hasRemindTime)
  /// في المهام المتكررة = موعد الدورة الحالية/القادمة
  final DateTime? remindAt;
  final bool hasRemindTime;

  /// none / daily / monthly / yearly
  final String repeat;

  /// يوم الشهر الأصلي للتكرار (هجري إن كان التقويم هجرياً)
  final int? repeatDay;

  /// gregorian / hijri
  final String calendar;

  bool get isHijri => calendar == MemoCalendar.hijri;

  /// موعد الدورة السابقة (للتراجع عن الإنجاز)
  final DateTime? prevRemindAt;

  /// المخزّن: done / snoozed / null
  final String? alarmStatus;

  /// متى ضُغط "تم" أو "تأجيل"
  final DateTime? alarmStatusAt;

  /// موعد الرنين بعد التأجيل
  final DateTime? snoozedUntil;

  final DateTime? createdAt;
  final DateTime? updatedAt;

  bool get isRecurring => repeat != MemoRepeat.none && remindAt != null;

  /// منجزة الآن؟
  /// المتكررة: منجزة حتى يحين يوم موعدها التالي، ثم تعود غير منجزة تلقائياً
  /// آخر إنجاز (يُحفظ تفصيله في سجل المنجزة)
  final DateTime? lastDoneAt;

  /// رقم سجل الإنجاز الأخير (للتراجع)
  final String? lastCompletionId;

  /// منجزة؟ — للمهام غير المتكررة فقط.
  /// المتكررة لا تكون "منجزة" أبداً: كل إنجاز يُحفظ في سجل المنجزة
  /// وتنتقل المهمة لدورتها القادمة تحت "غير منجزة".
  bool get isDone => !isRecurring && alarmStatus == MemoAlarmStatus.done;

  bool get isSnoozed => alarmStatus == MemoAlarmStatus.snoozed;

  /// موعد الترتيب الفعلي (التاريخ + الساعة):
  /// المؤجلة = موعد الرنين بعد التأجيل،
  /// وبدون ساعة = ساعة المنبه الافتراضية لذلك اليوم.
  DateTime? get sortAt {
    if (isSnoozed && snoozedUntil != null) return snoozedUntil;
    return MemoAlarmService.fireTime(remindAt, hasRemindTime);
  }

  /// ترتيب حسب الموعد: الأقرب أولاً، وبدون موعد في الأخير
  static int compareByDate(Memo a, Memo b) {
    final ar = a.sortAt, br = b.sortAt;
    if (ar == null && br == null) return 0;
    if (ar == null) return 1;
    if (br == null) return -1;
    return ar.compareTo(br);
  }

  /// الحالة الظاهرة على الكرت: done / snoozed / null
  String? get effectiveStatus => isDone
      ? MemoAlarmStatus.done
      : isSnoozed
          ? MemoAlarmStatus.snoozed
          : null;

  /// الاسم الظاهر على البطاقة
  String get displayTitle {
    if (type != null) return type!;
    if (legacyTitle.trim().isNotEmpty) return legacyTitle.trim();
    return 'مذكرة';
  }

  factory Memo.fromDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) =>
      Memo.fromMap(doc.id, doc.data());

  factory Memo.fromMap(String id, Map<String, dynamic> d) {
    DateTime? ts(dynamic v) => v is Timestamp ? v.toDate() : null;
    final p = (d['priority'] ?? '').toString();
    final t = (d['type'] ?? '').toString();
    final a = d['amount'];
    double num0(dynamic v) => v is num
        ? v.toDouble()
        : double.tryParse((v ?? '').toString().replaceAll(',', '')) ?? 0;
    final s = d['alarmStatus'];
    final r = (d['repeat'] ?? '').toString();
    final rd = d['repeatDay'];
    final cal = (d['calendar'] ?? '').toString();

    return Memo(
      id: id,
      type: MemoType.all.contains(t) ? t : null,
      amount: a is num
          ? a.toDouble()
          : double.tryParse((a ?? '').toString().replaceAll(',', '')) ?? 0,
      sadaqahAmount: num0(d['sadaqahAmount']),
      zakatAmount: num0(d['zakatAmount']),
      content: (d['content'] ?? '').toString(),
      priority: MemoPriority.all.contains(p) ? p : MemoPriority.normal,
      pinned: d['pinned'] == true,
      legacyTitle: (d['title'] ?? '').toString(),
      remindAt: ts(d['remindAt']),
      hasRemindTime: d['hasRemindTime'] == true,
      repeat: MemoRepeat.all.contains(r) ? r : MemoRepeat.none,
      repeatDay: rd is num ? rd.toInt() : null,
      calendar: MemoCalendar.all.contains(cal) ? cal : MemoCalendar.gregorian,
      prevRemindAt: ts(d['prevRemindAt']),
      alarmStatus: (s == MemoAlarmStatus.done || s == MemoAlarmStatus.snoozed)
          ? s as String
          : null,
      alarmStatusAt: ts(d['alarmStatusAt']),
      snoozedUntil: ts(d['snoozedUntil']),
      lastDoneAt: ts(d['lastDoneAt']),
      lastCompletionId: d['lastCompletionId'] as String?,
      createdAt: ts(d['createdAt']),
      updatedAt: ts(d['updatedAt']) ?? ts(d['createdAt']),
    );
  }
}

/// سجل إنجاز: نسخة من المهمة لحظة إنجازها (مجموعة memo_completions)
class CompletionRecord {
  const CompletionRecord({
    required this.id,
    required this.memoId,
    required this.title,
    required this.type,
    required this.amount,
    required this.sadaqahAmount,
    required this.zakatAmount,
    required this.content,
    required this.repeat,
    required this.doneAt,
    this.cycleDate,
    this.calendar = MemoCalendar.gregorian,
  });

  final String id;
  final String memoId;
  final String title;
  final String? type;
  final double amount;
  final double sadaqahAmount;
  final double zakatAmount;
  final String content;
  final String repeat;

  /// متى أُنجزت
  final DateTime doneAt;

  /// موعد الدورة التي أُنجزت (موعد التذكير وقتها)
  final DateTime? cycleDate;

  /// تقويم المذكرة وقت الإنجاز
  final String calendar;

  double get totalAmount => amount + sadaqahAmount + zakatAmount;
  bool get hasExtraAmounts => sadaqahAmount > 0 || zakatAmount > 0;

  factory CompletionRecord.fromDoc(
      QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data();
    DateTime? ts(dynamic v) => v is Timestamp ? v.toDate() : null;
    double num0(dynamic v) => v is num
        ? v.toDouble()
        : double.tryParse((v ?? '').toString().replaceAll(',', '')) ?? 0;
    final t = (d['type'] ?? '').toString();
    final r = (d['repeat'] ?? '').toString();
    final cal = (d['calendar'] ?? '').toString();
    return CompletionRecord(
      id: doc.id,
      memoId: (d['memoId'] ?? '').toString(),
      title: (d['title'] ?? 'مذكرة').toString(),
      type: MemoType.all.contains(t) ? t : null,
      amount: num0(d['amount']),
      sadaqahAmount: num0(d['sadaqahAmount']),
      zakatAmount: num0(d['zakatAmount']),
      content: (d['content'] ?? '').toString(),
      repeat: MemoRepeat.all.contains(r) ? r : MemoRepeat.none,
      doneAt: ts(d['doneAt']) ?? ts(d['createdAt']) ?? DateTime.now(),
      cycleDate: ts(d['cycleDate']),
      calendar: MemoCalendar.all.contains(cal) ? cal : MemoCalendar.gregorian,
    );
  }

  /// لاستخدام تقرير المذكرات نفسه: التاريخ = تاريخ الإنجاز
  Memo toReportMemo() => Memo(
        id: id,
        type: type,
        legacyTitle: title,
        amount: amount,
        sadaqahAmount: sadaqahAmount,
        zakatAmount: zakatAmount,
        content: [
          if (repeat != MemoRepeat.none && cycleDate != null)
            'دورة ${MemoCalendar.format(cycleDate!, calendar)} (${MemoRepeat.label(repeat)})',
          if (content.trim().isNotEmpty) content.trim(),
        ].join(' — '),
        priority: MemoPriority.normal,
        pinned: false,
        remindAt: doneAt,
        hasRemindTime: true,
        calendar: calendar,
        alarmStatus: MemoAlarmStatus.done,
      );
}

/// كل التعامل مع Firestore لقسم المذكرات
/// المجموعة: memos — كل مذكرة مربوطة بـ userId
class MemosRepository {
  MemosRepository._();

  static CollectionReference<Map<String, dynamic>> get _col =>
      AppDb.instance.collection('memos');

  static String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  /// سجل المنجزة
  static CollectionReference<Map<String, dynamic>> get _doneCol =>
      AppDb.instance.collection('memo_completions');

  /// كل ما أُنجز: الأحدث أولاً
  static Stream<List<CompletionRecord>> watchCompletions() =>
      _doneCol.where('userId', isEqualTo: _uid).snapshots().map((snap) {
        final list = snap.docs.map(CompletionRecord.fromDoc).toList();
        list.sort((a, b) => b.doneAt.compareTo(a.doneAt));
        return list;
      });

  static Future<void> deleteCompletion(String id) => _doneCol.doc(id).delete();

  static Timestamp? _ts(DateTime? d) =>
      d == null ? null : Timestamp.fromDate(d);

  /// كل مذكرات المستخدم: غير المنجزة أولاً، ثم المثبتة،
  /// ثم حسب الموعد (التاريخ والساعة) من الأقرب إلى الأبعد،
  /// والتي بلا موعد في الأخير (الأحدث تعديلاً أولاً)
  /// (الترتيب هنا وليس في الاستعلام حتى لا نحتاج فهرساً مركّباً)
  static Stream<List<Memo>> watchAll() => _col
      .where('userId', isEqualTo: _uid)
      .snapshots()
      .map((snap) => _sorted(snap.docs.map(Memo.fromDoc).toList()));

  static List<Memo> _sorted(List<Memo> list) {
    final now = DateTime.now();
    list.sort((a, b) {
      // المنجزة في الأسفل
      if (a.isDone != b.isDone) return a.isDone ? 1 : -1;
      if (a.pinned != b.pinned) return a.pinned ? -1 : 1;
      // الأقرب موعداً (مع الساعة) أولاً
      final byDate = Memo.compareByDate(a, b);
      if (byDate != 0) return byDate;
      // التاريخ الفارغ = حفظ قيد الإرسال = الأحدث
      return (b.updatedAt ?? now).compareTo(a.updatedAt ?? now);
    });
    return list;
  }

  /// قراءة مرة واحدة (لمزامنة المنبهات)
  static Future<List<Memo>> fetchAll() async {
    final snap = await _col.where('userId', isEqualTo: _uid).get();
    return _sorted(snap.docs.map(Memo.fromDoc).toList());
  }

  /// إعادة جدولة منبهات كل المذكرات على هذا الجهاز
  static Future<void> syncAlarms() async {
    if (!MemoAlarmService.supported || _uid.isEmpty) return;
    try {
      await MemoAlarmService.syncAll(await fetchAll());
    } catch (e) {
      debugPrint('syncAlarms error: $e');
    }
  }

  /// عدد المذكرات العاجلة غير المنجزة — يظهر كشارة على بطاقة القسم
  static Stream<int> watchUrgentCount() => watchAll().map((l) =>
      l.where((m) => m.priority == MemoPriority.urgent && !m.isDone).length);

  /// إضافة (بدون id) أو تعديل (مع id)
  /// [resetAlarmStatus]: تغيّر موعد التذكير → نمسح "تم/مؤجل" السابقة
  /// [isDone]: المذكرة منجزة (غير متكررة) → لا نعيد جدولة المنبه
  static Future<void> save({
    String? id,
    required String type,
    required double amount,
    double sadaqahAmount = 0,
    double zakatAmount = 0,
    required String content,
    required String priority,
    required bool pinned,
    DateTime? remindAt,
    bool hasRemindTime = false,
    String repeat = MemoRepeat.none,
    String calendar = MemoCalendar.gregorian,
    bool resetAlarmStatus = false,
    bool isDone = false,
  }) async {
    final repeatValue = remindAt == null ? MemoRepeat.none : repeat;
    final data = <String, dynamic>{
      'type': type,
      'amount': amount,
      'sadaqahAmount': sadaqahAmount,
      'zakatAmount': zakatAmount,
      'content': content,
      'priority': priority,
      'pinned': pinned,
      'remindAt': _ts(remindAt),
      'hasRemindTime': remindAt != null && hasRemindTime,
      'repeat': repeatValue,
      // يوم التكرار بتقويم المذكرة (اليوم الهجري للتقويم الهجري)
      'repeatDay':
          remindAt == null ? null : MemoCalendar.dayOf(remindAt, calendar),
      'calendar': calendar,
      'updatedAt': FieldValue.serverTimestamp(),
      if (id == null || resetAlarmStatus) ...{
        'alarmStatus': null,
        'alarmStatusAt': null,
        'snoozedUntil': null,
        'prevRemindAt': null,
      },
    };

    String memoId;
    if (id == null) {
      final ref = await _col.add({
        ...data,
        'userId': _uid,
        'createdAt': FieldValue.serverTimestamp(),
      });
      memoId = ref.id;
    } else {
      await _col.doc(id).update(data);
      memoId = id;
    }

    // المنبه: فشل الجدولة لا يُفشل حفظ المذكرة
    try {
      if (resetAlarmStatus && id != null) {
        await MemoAlarmService.cancel(id); // يلغي التأجيل القديم أيضاً
      }
      // مهمة منجزة (غير متكررة) ولم يتغير موعدها → لا منبه
      if (isDone && !resetAlarmStatus && repeatValue == MemoRepeat.none) {
        await MemoAlarmService.cancel(memoId);
        return;
      }
      await MemoAlarmService.schedule(
        memoId: memoId,
        type: type,
        amount: amount,
        content: content,
        remindAt: remindAt,
        hasTime: remindAt != null && hasRemindTime,
        repeat: repeatValue,
        calendar: calendar,
      );
    } catch (e) {
      debugPrint('MemoAlarm schedule error: $e');
    }
  }

  /// تسجيل "تأجيل" على المذكرة
  static Future<void> setAlarmStatus(
    String id, {
    required String status,
    required DateTime at,
    DateTime? snoozedUntil,
  }) =>
      _col.doc(id).update({
        'alarmStatus': status,
        'alarmStatusAt': Timestamp.fromDate(at),
        'snoozedUntil': _ts(snoozedUntil),
      });

  /// إنجاز الدورة الحالية (من الكرت أو من زر "تم" في المنبه)
  /// - غير المتكررة: "تم إنجاز المهمة" + إيقاف المنبه
  /// - المتكررة: نفس الشيء + نقل التذكير للشهر/السنة التالية وجدولة منبهه
  ///
  /// [occurrence]: موعد الدورة التي أُنجزت. إذا كانت المذكرة قد انتقلت لدورة
  /// أخرى (ضغط مكرر / طابور بدون إنترنت) لا ننقلها مرة ثانية.
  static Future<void> completeOccurrence(
    String id, {
    DateTime? occurrence,
    DateTime? at,
  }) async {
    final ref = _col.doc(id);
    final snap = await ref.get();
    final d = snap.data();
    if (d == null) return; // محذوفة
    final m = Memo.fromMap(id, d);
    final now = at ?? DateTime.now();

    // الحماية من الإنجاز المكرر (ضغط مرتين / طابور بدون إنترنت)
    if (m.isRecurring) {
      final sameCycle =
          occurrence == null || occurrence.isAtSameMomentAs(m.remindAt!);
      if (!sameCycle) return; // انتقلت لدورة أخرى أصلاً
    } else if (m.alarmStatus == MemoAlarmStatus.done) {
      return; // منجزة أصلاً
    }

    // 1) سجل الإنجاز — نسخة مستقلة بتاريخها
    final rec = _doneCol.doc();
    final record = <String, dynamic>{
      // userId من المذكرة نفسها (يعمل أيضاً من زر "تم" والتطبيق مغلق)
      'userId': d['userId'] ?? _uid,
      'memoId': id,
      'title': m.displayTitle,
      'type': m.type,
      'amount': m.amount,
      'sadaqahAmount': m.sadaqahAmount,
      'zakatAmount': m.zakatAmount,
      'content': m.content,
      'repeat': m.repeat,
      'cycleDate': _ts(m.remindAt),
      'calendar': m.calendar,
      'doneAt': Timestamp.fromDate(now),
      'createdAt': FieldValue.serverTimestamp(),
    };

    // 2) المذكرة نفسها
    final update = <String, dynamic>{
      'snoozedUntil': null,
      'lastDoneAt': Timestamp.fromDate(now),
      'lastCompletionId': rec.id,
    };
    DateTime? nextAt;
    if (m.isRecurring) {
      // المتكررة: تنتقل للدورة القادمة وتبقى "غير منجزة"
      var n = MemoRepeat.next(m.remindAt!, m.repeat, m.repeatDay,
          calendar: m.calendar);
      // اليومي: الأيام الفائتة لا تتراكم — الموعد التالي يكون من الغد
      if (m.repeat == MemoRepeat.daily) {
        final today = DateTime(now.year, now.month, now.day);
        while (!DateTime(n.year, n.month, n.day).isAfter(today)) {
          n = MemoRepeat.next(n, m.repeat, m.repeatDay, calendar: m.calendar);
        }
      }
      nextAt = n;
      update['remindAt'] = Timestamp.fromDate(n);
      update['prevRemindAt'] = Timestamp.fromDate(m.remindAt!);
      update['alarmStatus'] = null;
      update['alarmStatusAt'] = null;
    } else {
      update['alarmStatus'] = MemoAlarmStatus.done;
      update['alarmStatusAt'] = Timestamp.fromDate(now);
    }

    final batch = AppDb.instance.batch();
    batch.set(rec, record);
    batch.update(ref, update);
    await batch.commit();

    try {
      await MemoAlarmService.cancel(id);
      if (m.isRecurring) {
        await MemoAlarmService.schedule(
          memoId: id,
          type: m.displayTitle,
          amount: m.amount,
          content: m.content,
          remindAt: nextAt,
          hasTime: m.hasRemindTime,
          repeat: m.repeat,
          calendar: m.calendar,
        );
      }
    } catch (e) {
      debugPrint('MemoAlarm complete error: $e');
    }
  }

  /// إنجاز يدوي من الكرت
  /// [force]: بدون حماية الدورة (لزر "تراجع" بعد إلغاء الإنجاز)
  static Future<void> markDone(Memo m, {bool force = false}) =>
      completeOccurrence(m.id, occurrence: force ? null : m.remindAt);

  /// التراجع عن الإنجاز: تعود المهمة غير منجزة
  /// المتكررة: يرجع التذكير لموعد الدورة التي أُنجزت
  static Future<void> undoDone(String id) async {
    final ref = _col.doc(id);
    final snap = await ref.get();
    final d = snap.data();
    if (d == null) return;
    final m = Memo.fromMap(id, d);

    final update = <String, dynamic>{
      'alarmStatus': null,
      'alarmStatusAt': null,
      'snoozedUntil': null,
      'lastDoneAt': null,
      'lastCompletionId': null,
    };
    var remindAt = m.remindAt;
    final completed =
        m.lastCompletionId != null || m.alarmStatus == MemoAlarmStatus.done;
    if (m.repeat != MemoRepeat.none && completed && m.prevRemindAt != null) {
      // المتكررة: ترجع لموعد الدورة التي أُنجزت
      remindAt = m.prevRemindAt;
      update['remindAt'] = Timestamp.fromDate(remindAt!);
      update['prevRemindAt'] = null;
    }
    final batch = AppDb.instance.batch();
    batch.update(ref, update);
    if (m.lastCompletionId != null) {
      batch.delete(_doneCol.doc(m.lastCompletionId)); // حذف سجل الإنجاز
    }
    await batch.commit();

    try {
      await MemoAlarmService.cancel(id);
      await MemoAlarmService.schedule(
        memoId: id,
        type: m.displayTitle,
        amount: m.amount,
        content: m.content,
        remindAt: remindAt,
        hasTime: m.hasRemindTime,
        repeat: m.repeat,
        calendar: m.calendar,
      );
    } catch (e) {
      debugPrint('MemoAlarm schedule error: $e');
    }
  }

  static Future<void> setPinned(String id, bool pinned) =>
      _col.doc(id).update({'pinned': pinned});

  static Future<void> delete(String id) async {
    await _col.doc(id).delete();
    try {
      await MemoAlarmService.cancel(id);
    } catch (e) {
      debugPrint('MemoAlarm cancel error: $e');
    }
  }
}
