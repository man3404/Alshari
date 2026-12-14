import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/features/memos/data/memos_repository.dart';
import 'package:liver/features/memos/utils/hijri_date.dart';

/// نتيجة اختيار التاريخ: التاريخ (ميلادي داخلياً) + التقويم المختار
typedef MemoPickedDate = ({DateTime date, String calendar});

/// نافذة اختيار تاريخ بالتقويمين: ميلادي أو هجري (أم القرى)
/// التاريخ يُحفظ دائماً ميلادياً، والتقويم يحدد العرض والتكرار.
Future<MemoPickedDate?> showMemoDatePicker(
  BuildContext context, {
  DateTime? initialDate,
  String calendar = MemoCalendar.gregorian,
}) {
  return showDialog<MemoPickedDate>(
    context: context,
    builder: (_) => _MemoDatePickerDialog(
      initialDate: initialDate,
      calendar: calendar,
    ),
  );
}

class _MemoDatePickerDialog extends StatefulWidget {
  const _MemoDatePickerDialog({this.initialDate, required this.calendar});

  final DateTime? initialDate;
  final String calendar;

  @override
  State<_MemoDatePickerDialog> createState() => _MemoDatePickerDialogState();
}

class _MemoDatePickerDialogState extends State<_MemoDatePickerDialog> {
  // حدود الاختيار = نطاق تقويم أم القرى (كي يعمل التقويمان على نفس المدى)
  static final _first = DateTime(2000, 1, 1);
  static final _last = DateTime(2077, 11, 16);

  late String _calendar;
  late DateTime _selected;

  /// الشهر الهجري المعروض
  late HijriDate _hMonth;

  DateTime get _today {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day);
  }

  @override
  void initState() {
    super.initState();
    _calendar = widget.calendar;
    final init = widget.initialDate ?? _today;
    _selected = DateTime(init.year, init.month, init.day);
    if (_selected.isBefore(_first)) _selected = _first;
    if (_selected.isAfter(_last)) _selected = _last;
    _hMonth = HijriDate.fromDate(_selected).firstOfMonth;
  }

  void _switchCalendar(String c) {
    if (c == _calendar) return;
    setState(() {
      _calendar = c;
      _hMonth = HijriDate.fromDate(_selected).firstOfMonth;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        backgroundColor: AppColors.whiteCard,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(14, 16, 14, 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _calendarSwitch(),
                const SizedBox(height: 12),
                _selectedHeader(),
                const SizedBox(height: 6),
                if (_calendar == MemoCalendar.hijri)
                  _hijriGrid()
                else
                  Localizations.override(
                    context: context,
                    locale: const Locale('ar', 'SA'),
                    child: CalendarDatePicker(
                      key: const ValueKey('greg'),
                      initialDate: _selected,
                      firstDate: _first,
                      lastDate: _last,
                      onDateChanged: (d) => setState(() => _selected = d),
                    ),
                  ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        _selected = _today;
                        _hMonth = HijriDate.fromDate(_today).firstOfMonth;
                      }),
                      child: const Text('اليوم',
                          style: TextStyle(
                              color: AppColors.navyDark,
                              fontWeight: FontWeight.w700)),
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('إلغاء',
                          style: TextStyle(color: AppColors.textSub)),
                    ),
                    const SizedBox(width: 4),
                    FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.goldPrimary,
                        foregroundColor: AppColors.navyDark,
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => Navigator.pop<MemoPickedDate>(
                          context, (date: _selected, calendar: _calendar)),
                      child: const Text('تم',
                          style: TextStyle(fontWeight: FontWeight.w800)),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── ميلادي | هجري ──
  Widget _calendarSwitch() {
    Widget seg(String c) {
      final sel = _calendar == c;
      return Expanded(
        child: Material(
          color: sel ? AppColors.navyDark : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          child: InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _switchCalendar(c),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 9),
              child: Text(
                MemoCalendar.label(c),
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: sel ? Colors.white : AppColors.textBody,
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(
        color: AppColors.surfaceGray,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Row(children: [
        seg(MemoCalendar.gregorian),
        const SizedBox(width: 4),
        seg(MemoCalendar.hijri),
      ]),
    );
  }

  // ── التاريخ المختار بالتقويمين ──
  Widget _selectedHeader() {
    final primary = MemoCalendar.format(_selected, _calendar, long: true);
    final other = MemoCalendar.formatOther(_selected, _calendar, long: true);
    return Column(
      children: [
        Text(primary,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: AppColors.textDark,
                fontSize: 18,
                fontWeight: FontWeight.w900)),
        const SizedBox(height: 2),
        Text('يوافق $other',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: AppColors.textSub,
                fontSize: 12.5,
                fontWeight: FontWeight.w600)),
      ],
    );
  }

  // ── شبكة الشهر الهجري ──
  static const _weekDays = ['أحد', 'إثنين', 'ثلاثاء', 'أربعاء', 'خميس', 'جمعة', 'سبت'];

  bool _canGo(int n) {
    final m = _hMonth.addMonths(n, anchorDay: 1);
    if (m.year < HijriDate.minYear || m.year > HijriDate.maxYear) return false;
    final start = m.tryToDate();
    if (start == null) return false;
    final end = HijriDate(m.year, m.month, m.lengthOfMonth).tryToDate()!;
    return !end.isBefore(_first) && !start.isAfter(_last);
  }

  Widget _hijriGrid() {
    final len = _hMonth.lengthOfMonth;
    final firstG = _hMonth.toDate();
    // DateTime.weekday: الإثنين = 1 ... الأحد = 7 → الأحد أول الأسبوع
    final lead = firstG.weekday % 7;
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox.shrink(),
      for (var d = 1; d <= len; d++)
        _dayCell(d, DateTime(firstG.year, firstG.month, firstG.day + d - 1)),
    ];

    return Column(
      children: [
        Row(
          children: [
            IconButton(
              tooltip: 'الشهر السابق',
              onPressed: _canGo(-1)
                  ? () => setState(
                      () => _hMonth = _hMonth.addMonths(-1, anchorDay: 1))
                  : null,
              icon: const Icon(Icons.chevron_right_rounded),
            ),
            Expanded(
              child: Column(
                children: [
                  Text('${_hMonth.monthName} ${_hMonth.year}هـ',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: AppColors.navyDark,
                          fontSize: 15.5,
                          fontWeight: FontWeight.w900)),
                  Text(_gregorianSpan(firstG, len),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: AppColors.textHint, fontSize: 11.5)),
                ],
              ),
            ),
            IconButton(
              tooltip: 'الشهر التالي',
              onPressed: _canGo(1)
                  ? () => setState(
                      () => _hMonth = _hMonth.addMonths(1, anchorDay: 1))
                  : null,
              icon: const Icon(Icons.chevron_left_rounded),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            for (final w in _weekDays)
              Expanded(
                child: Text(w,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        color: AppColors.textSub,
                        fontSize: 11,
                        fontWeight: FontWeight.w700)),
              ),
          ],
        ),
        const SizedBox(height: 4),
        GridView.count(
          crossAxisCount: 7,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          childAspectRatio: 0.95,
          children: cells,
        ),
      ],
    );
  }

  static const _gMonths = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', //
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  /// "نوفمبر – ديسمبر 2026م"
  String _gregorianSpan(DateTime first, int len) {
    final last = DateTime(first.year, first.month, first.day + len - 1);
    final a = _gMonths[first.month - 1];
    final b = _gMonths[last.month - 1];
    if (first.year != last.year) {
      return '$a ${first.year} – $b ${last.year}م';
    }
    return a == b ? '$a ${first.year}م' : '$a – $b ${first.year}م';
  }

  Widget _dayCell(int hDay, DateTime g) {
    final enabled = !g.isBefore(_first) && !g.isAfter(_last);
    final sel = g == _selected;
    final today = g == _today;
    return Padding(
      padding: const EdgeInsets.all(2),
      child: Material(
        color: sel ? AppColors.navyDark : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: today && !sel
              ? const BorderSide(color: AppColors.goldPrimary, width: 1.4)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: enabled ? () => setState(() => _selected = g) : null,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$hDay',
                  style: TextStyle(
                    color: !enabled
                        ? AppColors.textHint
                        : sel
                            ? Colors.white
                            : AppColors.textDark,
                    fontSize: 15,
                    height: 1.1,
                    fontWeight: FontWeight.w800,
                  )),
              Text('${g.day}',
                  style: TextStyle(
                    color: sel ? Colors.white70 : AppColors.textHint,
                    fontSize: 9.5,
                    height: 1.1,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}
