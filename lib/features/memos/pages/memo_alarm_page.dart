import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/features/memos/pages/memo_form_page.dart'
    show formatMemoTime;
import 'package:liver/features/memos/data/memos_repository.dart'
    show MemoCalendar;
import 'package:liver/features/memos/services/memo_alarm_service.dart';

// ═════════════════════════════════════════════
//  نافذة اختيار مدة التأجيل
// ═════════════════════════════════════════════
const _snoozeOptions = <(String, Duration, IconData)>[
  ('10 دقائق', Duration(minutes: 10), Icons.timer_outlined),
  ('20 دقيقة', Duration(minutes: 20), Icons.timer_outlined),
  ('ساعة', Duration(hours: 1), Icons.schedule_rounded),
  ('3 ساعات', Duration(hours: 3), Icons.schedule_rounded),
  ('يوم', Duration(days: 1), Icons.today_rounded),
  ('3 أيام', Duration(days: 3), Icons.date_range_rounded),
  ('أسبوع', Duration(days: 7), Icons.event_repeat_rounded),
];

/// نص موعد التأجيل: "اليوم 4:30 م" / "غداً 9:00 ص" / "2026/12/08 9:00 ص"
String describeSnoozeTime(DateTime d) {
  final now = DateTime.now();
  final today = DateTime(now.year, now.month, now.day);
  final day = DateTime(d.year, d.month, d.day);
  final t = formatMemoTime(d.hour, d.minute);
  final diff = day.difference(today).inDays;
  if (diff == 0) return 'اليوم $t';
  if (diff == 1) return 'غداً $t';
  return '${DateFormat('yyyy/MM/dd', 'en').format(d)} $t';
}

/// تُرجع موعد التأجيل المختار، أو null عند الإلغاء
Future<DateTime?> showSnoozePicker(BuildContext context) {
  return showModalBottomSheet<DateTime>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        decoration: const BoxDecoration(
          color: AppColors.whiteCard,
          borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 42,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.borderGray,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                const Row(
                  children: [
                    Icon(Icons.snooze_rounded,
                        color: AppColors.goldPrimary, size: 24),
                    SizedBox(width: 8),
                    Text('تأجيل التذكير',
                        style: TextStyle(
                            color: AppColors.textDark,
                            fontSize: 18,
                            fontWeight: FontWeight.w900)),
                  ],
                ),
                const SizedBox(height: 4),
                const Text('اختر متى يرنّ المنبه مرة أخرى',
                    style: TextStyle(color: AppColors.textSub, fontSize: 13)),
                const SizedBox(height: 14),
                LayoutBuilder(builder: (context, cons) {
                  const gap = 8.0;
                  final cols = cons.maxWidth >= 420 ? 3 : 2;
                  final w = (cons.maxWidth - gap * (cols - 1)) / cols;
                  final now = DateTime.now();
                  return Wrap(
                    spacing: gap,
                    runSpacing: gap,
                    children: [
                      for (final (label, dur, icon) in _snoozeOptions)
                        SizedBox(
                          width: w,
                          child: _SnoozeTile(
                            label: label,
                            sub: describeSnoozeTime(now.add(dur)),
                            icon: icon,
                            onTap: () =>
                                Navigator.pop(ctx, DateTime.now().add(dur)),
                          ),
                        ),
                    ],
                  );
                }),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.navyDark,
                    side: const BorderSide(color: AppColors.goldPrimary),
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14)),
                  ),
                  onPressed: () async {
                    final now = DateTime.now();
                    final date = await showDatePicker(
                      context: ctx,
                      initialDate: now,
                      firstDate: DateTime(now.year, now.month, now.day),
                      lastDate: DateTime(now.year + 2),
                      locale: const Locale('ar', 'SA'),
                    );
                    if (date == null || !ctx.mounted) return;
                    final time = await showTimePicker(
                      context: ctx,
                      initialTime: TimeOfDay.fromDateTime(
                          now.add(const Duration(hours: 1))),
                      builder: (c, child) => Directionality(
                          textDirection: TextDirection.rtl, child: child!),
                    );
                    if (time == null || !ctx.mounted) return;
                    final at = DateTime(date.year, date.month, date.day,
                        time.hour, time.minute);
                    if (!at.isAfter(DateTime.now())) {
                      ScaffoldMessenger.maybeOf(ctx)?.showSnackBar(
                          const SnackBar(
                              content: Text('اختر وقتاً في المستقبل')));
                      return;
                    }
                    Navigator.pop(ctx, at);
                  },
                  icon: const Icon(Icons.edit_calendar_rounded, size: 20),
                  label: const Text('تاريخ ووقت محدد',
                      style: TextStyle(fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}

class _SnoozeTile extends StatelessWidget {
  const _SnoozeTile({
    required this.label,
    required this.sub,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String sub;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FormColors.field,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderGray),
          ),
          child: Row(
            children: [
              Icon(icon, color: AppColors.goldPrimary, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 15,
                            fontWeight: FontWeight.w800)),
                    Text(sub,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.textSub, fontSize: 11)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شاشة المنبه بملء الشاشة: تأجيل 20 دقيقة / تم
class MemoAlarmPage extends StatefulWidget {
  const MemoAlarmPage({
    super.key,
    required this.payload,
    this.openSnoozePicker = false,
  });

  final MemoAlarmPayload payload;

  /// فُتحت من زر "تأجيل لمدة أخرى" في الإشعار
  final bool openSnoozePicker;

  @override
  State<MemoAlarmPage> createState() => _MemoAlarmPageState();
}

class _MemoAlarmPageState extends State<MemoAlarmPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late Timer _clock;
  DateTime _now = DateTime.now();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 5), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
    if (widget.openSnoozePicker) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _act(snooze: true));
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    _clock.cancel();
    super.dispose();
  }

  String get _time {
    final h = _now.hour % 12 == 0 ? 12 : _now.hour % 12;
    final m = _now.minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  String get _amPm => _now.hour < 12 ? 'صباحاً' : 'مساءً';

  Future<void> _act({required bool snooze}) async {
    if (_busy) return;

    // التأجيل: نافذة اختيار المدة أولاً
    DateTime? until;
    if (snooze) {
      until = await showSnoozePicker(context);
      if (until == null || !mounted) return; // أُغلقت النافذة بدون اختيار
    }

    setState(() => _busy = true);

    final messenger = ScaffoldMessenger.maybeOf(context);
    try {
      if (snooze) {
        await MemoAlarmService.snooze(widget.payload, until: until);
      } else {
        await MemoAlarmService.done(widget.payload);
      }
    } catch (e) {
      debugPrint('MemoAlarmPage action error: $e');
    }
    if (!mounted) return;
    Navigator.of(context).pop();

    messenger?.showSnackBar(SnackBar(
      content: Text(
        snooze
            ? 'تم التأجيل — سيرنّ المنبه ${describeSnoozeTime(until!)}'
            : 'تم إيقاف المنبه',
        style:
            const TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
      ),
      backgroundColor: snooze ? AppColors.navyDark : FormColors.green,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      margin: const EdgeInsets.all(16),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.payload;
    // العنوان بدون رمز المنبه (الرمز يظهر كأيقونة كبيرة)
    final title = p.title.replaceFirst('⏰', '').trim();

    return PopScope(
      // لا يُغلق بزر الرجوع — لازم تأجيل أو تم حتى يتوقف الرنين
      canPop: false,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.navyDark, FormColors.navyLight],
              ),
            ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 28, 24, 24),
                    child: Column(
                      children: [
                        // ── الساعة ──
                        Text(
                          '${DateFormat('yyyy/MM/dd', 'en').format(_now)}'
                          '  •  ${MemoCalendar.hijriText(_now, long: true)}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 14,
                              fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.baseline,
                          textBaseline: TextBaseline.alphabetic,
                          children: [
                            Text(
                              _time,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 64,
                                fontWeight: FontWeight.w900,
                                height: 1.1,
                                fontFeatures: [FontFeature.tabularFigures()],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(_amPm,
                                style: const TextStyle(
                                    color: AppColors.goldAccent,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700)),
                          ],
                        ),

                        const Spacer(),

                        // ── أيقونة نابضة ──
                        AnimatedBuilder(
                          animation: _pulse,
                          builder: (_, child) {
                            final t = Curves.easeInOut.transform(_pulse.value);
                            return Container(
                              padding: EdgeInsets.all(26 + 10 * t),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.goldPrimary
                                    .withValues(alpha: 0.10 + 0.08 * t),
                                border: Border.all(
                                  color: AppColors.goldPrimary
                                      .withValues(alpha: 0.35 + 0.4 * t),
                                  width: 2,
                                ),
                              ),
                              child: child,
                            );
                          },
                          child: const Icon(Icons.alarm_rounded,
                              size: 74, color: AppColors.goldAccent),
                        ),
                        const SizedBox(height: 28),

                        // ── المذكرة ──
                        Text(
                          title.isEmpty ? 'تذكير' : title,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 26,
                              fontWeight: FontWeight.w900),
                        ),
                        if (p.body.trim().isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.12)),
                            ),
                            child: Text(
                              p.body,
                              textAlign: TextAlign.center,
                              maxLines: 6,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                  color: Colors.white70,
                                  fontSize: 15.5,
                                  height: 1.6,
                                  fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],

                        const Spacer(flex: 2),

                        // ── الأزرار ──
                        SizedBox(
                          width: double.infinity,
                          height: 60,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.goldPrimary,
                              foregroundColor: AppColors.navyDark,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18)),
                            ),
                            onPressed: _busy ? null : () => _act(snooze: false),
                            icon: const Icon(Icons.check_circle_rounded,
                                size: 26),
                            label: const Text('تم',
                                style: TextStyle(
                                    fontSize: 20, fontWeight: FontWeight.w900)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 56,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: Colors.white,
                              side: const BorderSide(
                                  color: Colors.white38, width: 1.4),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18)),
                            ),
                            onPressed: _busy ? null : () => _act(snooze: true),
                            icon: const Icon(Icons.snooze_rounded, size: 24),
                            label: const Text(
                              'تأجيل',
                              style: TextStyle(
                                  fontSize: 17, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
