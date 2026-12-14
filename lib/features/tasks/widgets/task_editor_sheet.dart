import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contract_dates.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/core/widgets/property_picker.dart';
import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/features/tasks/data/tasks_repository.dart';
import 'package:liver/features/tasks/services/task_alarm_service.dart';

/// نافذة سفلية لإضافة/تعديل مهمة
Future<void> showTaskEditor(BuildContext context, {TaskItem? task}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _TaskEditorSheet(task: task),
  );
}

class _TaskEditorSheet extends StatefulWidget {
  const _TaskEditorSheet({this.task});
  final TaskItem? task;

  @override
  State<_TaskEditorSheet> createState() => _TaskEditorSheetState();
}

class _TaskEditorSheetState extends State<_TaskEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title =
      TextEditingController(text: widget.task?.title ?? '');
  late final TextEditingController _details =
      TextEditingController(text: widget.task?.details ?? '');
  late TaskPriority _priority = widget.task?.priority ?? TaskPriority.normal;
  late DateTime? _due = widget.task?.dueDate;
  late String? _propertyId = widget.task?.propertyId;
  late String? _propertyName = widget.task?.propertyName;
  late TimeOfDay? _alarmTime = widget.task?.alarmAt == null
      ? null
      : TimeOfDay.fromDateTime(widget.task!.alarmAt!);
  late TaskRepeat _repeat = widget.task?.repeat ?? TaskRepeat.none;
  late int _remind = widget.task?.remindBefore ?? 0;
  bool _saving = false;

  /// حالة صلاحيات المنبّه (null = لم تُفحص بعد)
  AlarmHealth? _health;

  static const _alarmColor = Color(0xFF7C3AED);
  static const _repeatColor = Color(0xFF0D9488);

  void _setRepeat(TaskRepeat r) => setState(() {
        _repeat = r;
        // المهمة المكررة تحتاج موعداً تبدأ منه
        if (r.isRecurring && _due == null) _due = ContractDates.today;
      });

  /// وقت المنبّه الكامل = تاريخ المهمة (أو اليوم) + الساعة المختارة
  DateTime? get _alarmAt {
    final t = _alarmTime;
    if (t == null) return null;
    final d = _due ?? ContractDates.today;
    return DateTime(d.year, d.month, d.day, t.hour, t.minute);
  }

  bool get _isEdit => widget.task != null;

  @override
  void dispose() {
    _title.dispose();
    _details.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = ContractDates.today;
    final picked = await showDatePicker(
      context: context,
      initialDate: _due ?? today,
      firstDate: DateTime(today.year - 1),
      lastDate: DateTime(today.year + 5),
      helpText: 'موعد المهمة',
      confirmText: 'اختيار',
      cancelText: 'إلغاء',
    );
    if (picked != null) setState(() => _due = picked);
  }

  Future<void> _pickAlarmTime() async {
    final now = TimeOfDay.now();
    final picked = await showTimePicker(
      context: context,
      initialTime: _alarmTime ?? TimeOfDay(hour: (now.hour + 1) % 24, minute: 0),
      helpText: 'وقت التنبيه',
      confirmText: 'اختيار',
      cancelText: 'إلغاء',
    );
    if (picked == null) return;
    setState(() {
      _alarmTime = picked;
      // بدون موعد → اليوم، أو غداً إذا كان الوقت قد مضى
      if (_due == null) {
        final n = DateTime.now();
        final todayAt =
            DateTime(n.year, n.month, n.day, picked.hour, picked.minute);
        _due = todayAt.isAfter(n)
            ? ContractDates.today
            : ContractDates.today.add(const Duration(days: 1));
      }
    });
    await TaskAlarmService.ensurePermissions();
    _refreshHealth();
  }

  Future<void> _refreshHealth() async {
    final h = await TaskAlarmService.checkHealth();
    if (mounted) setState(() => _health = h);
  }

  // ─────────────── نغمة المنبّه ───────────────

  String _toneTitle = TaskAlarmService.toneTitle;
  int _snooze = TaskAlarmService.snoozeDefault;

  @override
  void initState() {
    super.initState();
    TaskAlarmService.loadSettings().then((_) {
      if (!mounted) return;
      setState(() {
        _toneTitle = TaskAlarmService.toneTitle;
        _snooze = TaskAlarmService.snoozeDefault;
      });
    });
    if (_alarmTime != null) _refreshHealth();
  }

  // ─────────────── التذكير المسبق ───────────────

  Widget _reminderPills() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        FilterPill(
          label: 'بدون',
          icon: Icons.notifications_none_rounded,
          selected: _remind == 0,
          onTap: () => setState(() => _remind = 0),
        ),
        for (final m in TaskAlarmService.remindOptions)
          FilterPill(
            label: TaskAlarmService.remindLabel(m),
            icon: Icons.notifications_active_outlined,
            color: _alarmColor,
            selected: _remind == m,
            onTap: () => setState(() => _remind = m),
          ),
      ],
    );
  }

  // ─────────────── تنبيه الصلاحيات ───────────────

  Widget _healthBanner() {
    final h = _health;
    if (h == null || (h.notifications && h.exact)) {
      return const SizedBox.shrink();
    }
    const orange = Color(0xFFD97706);
    final msg = !h.notifications
        ? 'الإشعارات متوقفة لهذا التطبيق — لن يرن المنبّه.'
        : 'إذن «المنبّهات الدقيقة» غير مفعّل — قد يتأخر الرنين.';
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
        decoration: BoxDecoration(
          color: orange.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: orange.withValues(alpha: 0.35)),
        ),
        child: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: orange, size: 22),
            const SizedBox(width: 8),
            Expanded(
              child: Text(msg,
                  style: const TextStyle(
                      color: AppColors.textDark,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w800)),
            ),
            TextButton(
              onPressed: () async {
                await TaskAlarmService.ensurePermissions(force: true);
                _refreshHealth();
              },
              child: const Text('تفعيل',
                  style: TextStyle(
                      color: orange, fontWeight: FontWeight.w800)),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _testAlarm() async {
    await TaskAlarmService.testAlarm(seconds: 5);
    if (!mounted) return;
    _refreshHealth();
    showAppSnack(context, 'سيرن المنبّه التجريبي بعد 5 ثوانٍ ⏰',
        color: _alarmColor);
  }

  Widget _toneTile() {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _chooseTone,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: _alarmColor.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _alarmColor.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            const Icon(Icons.music_note_rounded, color: _alarmColor, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('إعدادات المنبّه',
                      style: TextStyle(
                          color: AppColors.textSub,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                  Text(_toneTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w900)),
                  Text('التأجيل: ${TaskAlarmService.minutesLabel(_snooze)}',
                      style: const TextStyle(
                          color: AppColors.textSub,
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: _testAlarm,
              style: TextButton.styleFrom(
                foregroundColor: _alarmColor,
                visualDensity: VisualDensity.compact,
              ),
              icon: const Icon(Icons.play_circle_outline_rounded, size: 20),
              label: const Text('تجربة',
                  style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            const Icon(Icons.tune_rounded, color: _alarmColor, size: 20),
          ],
        ),
      ),
    );
  }

  Future<void> _chooseTone() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Padding(
                  padding: EdgeInsets.only(bottom: 8),
                  child: Text('إعدادات منبّه المهام',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('مدة التأجيل من زر الإشعار',
                          style: TextStyle(
                              color: AppColors.textSub,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w800)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final m in TaskAlarmService.snoozeOptions)
                            FilterPill(
                              label: TaskAlarmService.minutesLabel(m),
                              icon: Icons.snooze_rounded,
                              color: _alarmColor,
                              selected: _snooze == m,
                              onTap: () => Navigator.pop(ctx, 'snooze:$m'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
                const Divider(height: 8),
                ListTile(
                  leading: const Icon(Icons.folder_open_rounded,
                      color: _alarmColor),
                  title: const Text('اختيار من ملفات الجوال'),
                  subtitle: const Text('دعاء، تلاوة، أو أي ملف صوتي'),
                  onTap: () => Navigator.pop(ctx, 'file'),
                ),
                ListTile(
                  leading: const Icon(Icons.library_music_rounded,
                      color: _alarmColor),
                  title: const Text('نغمات المنبّه في الجوال'),
                  onTap: () => Navigator.pop(ctx, 'system'),
                ),
                if (!TaskAlarmService.isDefaultTone)
                  ListTile(
                    leading: const Icon(Icons.restart_alt_rounded,
                        color: AppColors.textSub),
                    title: const Text('الرجوع للنغمة الافتراضية'),
                    onTap: () => Navigator.pop(ctx, 'default'),
                  ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
      ),
    );
    if (choice == null || !mounted) return;

    if (choice.startsWith('snooze:')) {
      final m = int.parse(choice.substring(7));
      await TaskAlarmService.setSnoozeDefault(m);
      if (!mounted) return;
      setState(() => _snooze = TaskAlarmService.snoozeDefault);
      // تحديث نص زر «تأجيل» في المنبّهات المجدولة
      TasksRepository.syncAlarms();
      showAppSnack(context,
          'مدة التأجيل: ${TaskAlarmService.minutesLabel(_snooze)}',
          color: const Color(0xFF16A34A));
      return;
    }

    try {
      String? title;
      if (choice == 'file') {
        title = await TaskAlarmService.pickToneFromFiles();
      } else if (choice == 'system') {
        title = await TaskAlarmService.pickToneFromPhone();
      } else {
        await TaskAlarmService.setTone(null, null);
        title = TaskAlarmService.toneTitle;
      }
      if (title == null || !mounted) return;
      setState(() => _toneTitle = title!);
      // إعادة جدولة كل المنبّهات بالنغمة الجديدة
      TasksRepository.syncAlarms();
      showAppSnack(context, 'تم تغيير نغمة المنبّه: $title',
          color: const Color(0xFF16A34A));
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر اختيار النغمة', color: FormColors.red);
      }
    }
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final alarmAt = _alarmAt;
    final alarmChanged = alarmAt != widget.task?.alarmAt ||
        _repeat != (widget.task?.repeat ?? TaskRepeat.none);
    if (alarmAt != null &&
        alarmChanged &&
        _repeat == TaskRepeat.none &&
        !alarmAt.isAfter(DateTime.now())) {
      showAppSnack(context, 'وقت التنبيه مضى، اختر وقتاً لاحقاً',
          color: FormColors.red);
      return;
    }
    setState(() => _saving = true);
    final t = TaskItem(
      id: widget.task?.id ?? '',
      title: _title.text.trim(),
      details: _details.text.trim(),
      dueDate: _due,
      priority: _priority,
      isDone: widget.task?.isDone ?? false,
      propertyId: _propertyId,
      propertyName: _propertyName,
      alarmAt: alarmAt,
      repeat: _due == null ? TaskRepeat.none : _repeat,
      // نحافظ على يوم الشهر الأصلي إذا لم يتغير الموعد (مثلاً 31 ← 28 فبراير)
      repeatDay: _due == null
          ? null
          : (_due == widget.task?.dueDate
              ? (widget.task?.repeatDay ?? _due!.day)
              : _due!.day),
      completedCount: widget.task?.completedCount ?? 0,
      lastDoneAt: widget.task?.lastDoneAt,
      remindBefore: alarmAt == null ? 0 : _remind,
    );
    try {
      if (_isEdit) {
        await TasksRepository.updateTask(t);
      } else {
        await TasksRepository.addTask(t);
      }
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnack(context, 'تعذر الحفظ: $e', color: FormColors.red);
    }
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(context,
        title: 'حذف المهمة', message: 'هل تريد حذف هذه المهمة؟');
    if (!ok) return;
    await TasksRepository.deleteTask(widget.task!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final today = ContractDates.today;
    final tomorrow = today.add(const Duration(days: 1));
    bool same(DateTime? a, DateTime b) =>
        a != null && a.year == b.year && a.month == b.month && a.day == b.day;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: Container(
              decoration: const BoxDecoration(
                color: AppColors.whiteCard,
                borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
              ),
              child: SafeArea(
                top: false,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 18),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 14),
                            decoration: BoxDecoration(
                              color: AppColors.borderGray,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            Icon(
                                _isEdit
                                    ? Icons.edit_note_rounded
                                    : Icons.add_task_rounded,
                                color: AppColors.goldPrimary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(_isEdit ? 'تعديل المهمة' : 'مهمة جديدة',
                                  style: const TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: 19,
                                      fontWeight: FontWeight.w900)),
                            ),
                            if (_isEdit)
                              IconButton(
                                tooltip: 'حذف',
                                onPressed: _saving ? null : _delete,
                                icon: const Icon(Icons.delete_outline_rounded,
                                    color: FormColors.red),
                              ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        AppTextField(
                          controller: _title,
                          label: 'عنوان المهمة',
                          hint: 'مثال: متابعة تجديد عقد الشقة 3',
                          icon: Icons.task_alt_rounded,
                          validator: requiredValidator,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _details,
                          label: 'تفاصيل (اختياري)',
                          icon: Icons.notes_rounded,
                          maxLines: 3,
                        ),
                        const SizedBox(height: 16),
                        const FieldLabel('الأولوية'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final p in TaskPriority.values)
                              FilterPill(
                                label: p.label,
                                icon: Icons.flag_rounded,
                                color: p.color,
                                selected: _priority == p,
                                onTap: () => setState(() => _priority = p),
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const FieldLabel('الموعد'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilterPill(
                              label: 'بدون موعد',
                              selected: _due == null,
                              onTap: () => setState(() {
                                _due = null;
                                _alarmTime = null;
                                _repeat = TaskRepeat.none;
                              }),
                            ),
                            FilterPill(
                              label: 'اليوم',
                              selected: same(_due, today),
                              onTap: () => setState(() => _due = today),
                            ),
                            FilterPill(
                              label: 'غداً',
                              selected: same(_due, tomorrow),
                              onTap: () => setState(() => _due = tomorrow),
                            ),
                            FilterPill(
                              icon: Icons.calendar_month_rounded,
                              label: _due != null &&
                                      !same(_due, today) &&
                                      !same(_due, tomorrow)
                                  ? Fmt.date(_due!)
                                  : 'تاريخ آخر',
                              selected: _due != null &&
                                  !same(_due, today) &&
                                  !same(_due, tomorrow),
                              onTap: _pickDate,
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        const FieldLabel('التكرار'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final r in TaskRepeat.values)
                              FilterPill(
                                label: r.label,
                                icon: r.isRecurring
                                    ? Icons.repeat_rounded
                                    : Icons.looks_one_rounded,
                                color: r.isRecurring ? _repeatColor : null,
                                selected: _repeat == r,
                                onTap: () => _setRepeat(r),
                              ),
                          ],
                        ),
                        if (_repeat.isRecurring && _due != null) ...[
                          const SizedBox(height: 6),
                          Text(
                            'عند الإنجاز تنتقل المهمة تلقائياً للموعد القادم: '
                            '${Fmt.date(_repeat.advance(_due!, anchorDay: _due!.day))}',
                            style: const TextStyle(
                                color: _repeatColor,
                                fontSize: 13,
                                fontWeight: FontWeight.w800),
                          ),
                        ],
                        const SizedBox(height: 16),
                        const FieldLabel('التنبيه (منبّه)'),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FilterPill(
                              label: 'بدون تنبيه',
                              icon: Icons.notifications_off_outlined,
                              selected: _alarmTime == null,
                              onTap: () => setState(() => _alarmTime = null),
                            ),
                            FilterPill(
                              label: _alarmTime == null
                                  ? 'اختر وقت التنبيه'
                                  : Fmt.time(_alarmAt!),
                              icon: Icons.alarm_rounded,
                              color: _alarmColor,
                              selected: _alarmTime != null,
                              onTap: _pickAlarmTime,
                            ),
                          ],
                        ),
                        if (_alarmTime != null) ...[
                          const SizedBox(height: 8),
                          Text(
                            _repeat == TaskRepeat.none
                                ? 'سيرن الجوال بصوت المنبّه ${Fmt.dueLabel(_alarmAt!)} الساعة ${Fmt.time(_alarmAt!)} حتى تضغط «تم الإنجاز» أو «تأجيل».'
                                : 'سيرن الجوال ${_repeat.adverb} الساعة ${Fmt.time(_alarmAt!)} مع موعد المهمة.',
                            style: const TextStyle(
                                color: AppColors.textDark,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                height: 1.5),
                          ),
                          _healthBanner(),
                          const SizedBox(height: 14),
                          const FieldLabel('تذكير مسبق'),
                          _reminderPills(),
                          const SizedBox(height: 12),
                          _toneTile(),
                        ],
                        const SizedBox(height: 16),
                        PropertyPickerField(
                          label: 'مرتبطة بعقار (اختياري)',
                          propertyId: _propertyId,
                          propertyName: _propertyName,
                          onChanged: (p) => setState(() {
                            _propertyId = p?.id;
                            _propertyName = p?.name;
                          }),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          height: 52,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.goldPrimary,
                              foregroundColor: AppColors.navyDark,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _saving ? null : _save,
                            icon: _saving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                        strokeWidth: 2.4,
                                        color: AppColors.navyDark),
                                  )
                                : const Icon(Icons.check_rounded),
                            label: Text(_isEdit ? 'حفظ التعديلات' : 'إضافة المهمة',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w900, fontSize: 17)),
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
