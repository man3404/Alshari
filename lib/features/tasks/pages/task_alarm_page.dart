import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/features/tasks/data/tasks_repository.dart';
import 'package:liver/features/tasks/services/task_alarm_service.dart';

/// ═════════════════════════════════════════════════════════════
///  نافذة المنبّه — تظهر عند رنين منبّه مهمة
///  «تم الإنجاز» → المكررة تنتقل للموعد القادم، وغيرها إلى «المنجزة»
///  «تأجيل»      → يرن مرة أخرى بعد المدة المختارة
///  «إيقاف»      → يوقف الرنين وتبقى المهمة مفتوحة
/// ═════════════════════════════════════════════════════════════
class TaskAlarmPage extends StatefulWidget {
  const TaskAlarmPage({super.key, required this.data});

  /// بيانات المنبّه: id, title, body, details, property, priority,
  /// repeat, snoozes, _nid
  final Map<String, dynamic> data;

  @override
  State<TaskAlarmPage> createState() => _TaskAlarmPageState();
}

class _TaskAlarmPageState extends State<TaskAlarmPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  late final Timer _clock;
  DateTime _now = DateTime.now();
  bool _busy = false;
  String? _doneMessage;
  bool _doneOk = true;

  static const _green = Color(0xFF16A34A);

  Map<String, dynamic> get _d => widget.data;
  String _s(String k) => (_d[k] ?? '').toString();

  String get _taskId => _s('id');
  String get _title => _s('title');
  bool get _isTest => TaskAlarmService.isTest(_d);
  TaskRepeat get _repeat => TaskRepeat.of(_d['repeat'] as String?);
  TaskPriority get _priority => TaskPriority.of(_d['priority'] as String?);
  int get _snoozes => (_d['snoozes'] as num?)?.toInt() ?? 0;
  String get _property => _s('property');

  /// التفاصيل — المنبّهات القديمة لا تحوي 'details' فنعرض body
  String get _details =>
      _d.containsKey('details') ? _s('details') : _s('body');

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() => _now = DateTime.now());
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    _pulse.dispose();
    super.dispose();
  }

  Future<void> _finish(String message, {bool ok = true}) async {
    if (!mounted) return;
    setState(() {
      _doneMessage = message;
      _doneOk = ok;
    });
    await Future.delayed(Duration(milliseconds: ok ? 1200 : 2200));
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _markDone() async {
    if (_busy) return;
    HapticFeedback.mediumImpact();
    setState(() => _busy = true);
    final needResync = await TaskAlarmService.stopRinging(_d);
    if (_isTest) {
      await _finish('تمت التجربة بنجاح ✓\nهكذا سيرن منبّه مهامك');
      return;
    }
    // المكررة → الموعد القادم، وغيرها → «المنجزة»
    final after = await TasksRepository.completeById(_taskId);
    if (after == null) {
      // المهمة محذوفة أو تعذر الوصول إليها
      if (needResync) TasksRepository.syncAlarms();
      await _finish('تعذر العثور على المهمة\nتم إيقاف المنبّه', ok: false);
      return;
    }
    await _finish(!after.isDone && after.dueDate != null
        ? 'أحسنت ✓\nالموعد القادم: ${Fmt.date(after.dueDate!)}'
        : 'تم نقل المهمة إلى «المنجزة» ✓');
  }

  Future<void> _snooze(int minutes) async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    final needResync = await TaskAlarmService.stopRinging(_d);
    await TaskAlarmService.snooze(_d, minutes);
    // منبّه مكرر أُوقف رنينه → إعادة جدولة موعده القادم
    if (needResync) TasksRepository.syncAlarms();
    await _finish(
        'سيرن مرة أخرى بعد ${TaskAlarmService.minutesLabel(minutes)} ⏰');
  }

  Future<void> _dismiss() async {
    if (_busy) return;
    HapticFeedback.lightImpact();
    setState(() => _busy = true);
    final needResync = await TaskAlarmService.stopRinging(_d);
    if (needResync) TasksRepository.syncAlarms();
    await _finish(
      _repeat.isRecurring
          ? 'تم إيقاف المنبّه\nسيرن ${_repeat.adverb} في موعده'
          : 'تم إيقاف المنبّه\nالمهمة ما زالت مفتوحة',
    );
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false, // لازم تختار: تم / تأجيل / إيقاف
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Container(
            width: double.infinity,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [AppColors.navyDark, AppColors.navyGradientEnd],
              ),
            ),
            child: SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 250),
                      child: _doneMessage != null ? _doneView() : _alarmView(),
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

  Widget _doneView() => Column(
        key: const ValueKey('done'),
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            _doneOk ? Icons.check_circle_rounded : Icons.info_rounded,
            color: _doneOk ? Colors.white : AppColors.goldAccent,
            size: 84,
          ),
          const SizedBox(height: 16),
          Text(
            _doneMessage!,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 19,
                fontWeight: FontWeight.w900,
                height: 1.6),
          ),
        ],
      );

  Widget _alarmView() {
    final snoozeOptions = TaskAlarmService.snoozeOptions;
    return LayoutBuilder(
      key: const ValueKey('alarm'),
      builder: (context, c) {
        final compact = c.maxHeight < 620;
        return Column(
          children: [
            SizedBox(height: compact ? 0 : 12),
            Text(
              Fmt.time(_now),
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 44 : 56,
                fontWeight: FontWeight.w900,
                height: 1.1,
              ),
            ),
            Text(
              '${Fmt.weekDay(_now)} • ${Fmt.date(_now)}',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.92),
                  fontSize: 15,
                  fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            // أيقونة المنبّه النابضة
            ScaleTransition(
              scale: Tween(begin: 0.9, end: 1.1).animate(
                  CurvedAnimation(parent: _pulse, curve: Curves.easeInOut)),
              child: Container(
                width: compact ? 96 : 120,
                height: compact ? 96 : 120,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.goldPrimary.withValues(alpha: 0.18),
                  border: Border.all(color: AppColors.goldPrimary, width: 3),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.goldPrimary.withValues(alpha: 0.35),
                      blurRadius: 28,
                      spreadRadius: 2,
                    ),
                  ],
                ),
                child: Icon(Icons.alarm_rounded,
                    color: AppColors.goldAccent, size: compact ? 52 : 64),
              ),
            ),
            SizedBox(height: compact ? 18 : 28),
            Text(
              _title.isEmpty ? 'تذكير بمهمة' : _title,
              textAlign: TextAlign.center,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  height: 1.35),
            ),
            if (_details.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                _details,
                textAlign: TextAlign.center,
                maxLines: compact ? 2 : 4,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.95),
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    height: 1.5),
              ),
            ],
            const SizedBox(height: 12),
            _chips(),
            const Spacer(),
            // تأجيل
            Text(
              'تأجيل',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.95),
                  fontSize: 15,
                  fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                for (var i = 0; i < snoozeOptions.length; i++) ...[
                  if (i > 0) const SizedBox(width: 8),
                  Expanded(child: _snoozeButton(snoozeOptions[i])),
                ],
              ],
            ),
            const SizedBox(height: 16),
            // تم الإنجاز
            SizedBox(
              width: double.infinity,
              height: 60,
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: _green,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: _green.withValues(alpha: 0.5),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18)),
                ),
                onPressed: _busy ? null : _markDone,
                icon: _busy
                    ? const SizedBox(
                        width: 22,
                        height: 22,
                        child: CircularProgressIndicator(
                            strokeWidth: 2.6, color: Colors.white),
                      )
                    : const Icon(Icons.check_rounded, size: 28),
                label: const Text('تم الإنجاز',
                    style:
                        TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
              ),
            ),
            const SizedBox(height: 4),
            // إيقاف بدون إنجاز
            TextButton(
              onPressed: _busy ? null : _dismiss,
              style: TextButton.styleFrom(
                  foregroundColor: Colors.white.withValues(alpha: 0.9)),
              child: const Text('إيقاف المنبّه بدون إنجاز',
                  style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      decoration: TextDecoration.underline,
                      decorationColor: Colors.white54)),
            ),
          ],
        );
      },
    );
  }

  /// شارات: الأولوية / التكرار / العقار / عدد مرات التأجيل
  Widget _chips() {
    final chips = <Widget>[
      if (_isTest) _chip(Icons.science_outlined, 'تجربة', AppColors.goldAccent),
      if (_priority == TaskPriority.high)
        _chip(Icons.flag_rounded, 'أولوية ${_priority.label}',
            const Color(0xFFF87171)),
      if (_repeat.isRecurring)
        _chip(Icons.repeat_rounded, _repeat.label, const Color(0xFF5EEAD4)),
      if (_property.isNotEmpty)
        _chip(Icons.apartment_rounded, _property, Colors.white),
      if (_snoozes > 0)
        _chip(
            Icons.snooze_rounded,
            _snoozes == 1
                ? 'أُجّل مرة'
                : (_snoozes == 2 ? 'أُجّل مرتين' : 'أُجّل $_snoozes مرات'),
            Colors.white),
    ];
    if (chips.isEmpty) return const SizedBox.shrink();
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: chips,
    );
  }

  Widget _chip(IconData icon, String label, Color color) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.16),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: color.withValues(alpha: 0.6), width: 1.2),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 180),
              child: Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      color: color,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      );

  Widget _snoozeButton(int minutes) => SizedBox(
        height: 54,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: Colors.white,
            side: BorderSide(
                color: Colors.white.withValues(alpha: 0.75), width: 1.5),
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16)),
          ),
          onPressed: _busy ? null : () => _snooze(minutes),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text('$minutes',
                  style: const TextStyle(
                      fontSize: 20, fontWeight: FontWeight.w900, height: 1)),
              Text(TaskAlarmService.minutesUnit(minutes),
                  style: const TextStyle(
                      fontSize: 12, fontWeight: FontWeight.w700)),
            ],
          ),
        ),
      );
}
