import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/features/memos/data/memos_repository.dart';
import 'package:liver/features/memos/services/memo_alarm_service.dart';
import 'package:liver/features/memos/utils/hijri_date.dart';
import 'package:liver/features/memos/widgets/memo_date_picker.dart';

/// أيقونة كل نوع مذكرة (مستخدمة في القائمة والبطاقات)
IconData memoTypeIcon(String? type) {
  switch (type) {
    case MemoType.salaries:
      return Icons.payments_outlined;
    case MemoType.monthlyCharity:
      return Icons.volunteer_activism_outlined;
    case MemoType.monthlyZakat:
      return Icons.savings_outlined;
    case MemoType.monthlySponsorship:
    case MemoType.yearlySponsorship:
      return Icons.family_restroom_rounded;
    case MemoType.misc:
      return Icons.receipt_long_outlined;
    case MemoType.others:
      return Icons.notifications_active_outlined;
    default:
      return Icons.sticky_note_2_outlined;
  }
}

/// تنسيق الوقت بنظام 12 ساعة: 4:30 م
String formatMemoTime(int hour, int minute) {
  final h = hour % 12 == 0 ? 12 : hour % 12;
  final m = minute.toString().padLeft(2, '0');
  return '$h:$m ${hour < 12 ? 'ص' : 'م'}';
}

/// نافذة تأكيد حذف مذكرة (مستخدمة في القائمة وصفحة التعديل)
Future<bool> confirmMemoDelete(BuildContext context) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: AppColors.whiteCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('حذف المذكرة',
            style: TextStyle(
                color: AppColors.textDark,
                fontSize: 18,
                fontWeight: FontWeight.w800)),
        content: const Text('سيتم حذف المذكرة نهائياً، هل أنت متأكد؟',
            style: TextStyle(color: AppColors.textSub, height: 1.5)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child:
                const Text('إلغاء', style: TextStyle(color: AppColors.textSub)),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: FormColors.red,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10)),
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف',
                style: TextStyle(fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    ),
  );
  return ok == true;
}

/// إضافة مذكرة جديدة أو تعديل مذكرة موجودة
class MemoFormPage extends StatefulWidget {
  const MemoFormPage({super.key, this.memo});

  /// null = مذكرة جديدة
  final Memo? memo;

  @override
  State<MemoFormPage> createState() => _MemoFormPageState();
}

class _MemoFormPageState extends State<MemoFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amountCtrl;
  late final TextEditingController _contentCtrl;
  final _dateCtrl = TextEditingController();
  final _timeCtrl = TextEditingController();

  String? _type;

  /// مبالغ مضافة للمذكرة من زر "إضافة مبلغ"
  double _sadaqah = 0;
  double _zakat = 0;
  late String _repeat;

  /// غيّر المستخدم التكرار بنفسه → لا نغيّره تلقائياً مع النوع
  bool _repeatTouched = false;
  late String _priority;
  late bool _pinned;
  DateTime? _date;
  TimeOfDay? _time;

  /// تقويم الموعد: ميلادي / هجري
  late String _calendar;
  bool _saving = false;

  bool get _isEdit => widget.memo != null;

  @override
  void initState() {
    super.initState();
    MemoAlarmService.loadTone().then((_) {
      if (mounted) setState(() => _toneTitle = MemoAlarmService.toneTitle);
    });
    final m = widget.memo;
    _type = m?.type;
    _repeat = m?.repeat ?? MemoRepeat.none;
    _repeatTouched = m != null;
    _sadaqah = m?.sadaqahAmount ?? 0;
    _zakat = m?.zakatAmount ?? 0;
    _amountCtrl = TextEditingController(
      text: (m == null || m.amount == 0)
          ? ''
          : (m.amount == m.amount.roundToDouble()
              ? m.amount.toInt().toString()
              : m.amount.toString()),
    );
    _contentCtrl = TextEditingController(text: m?.content ?? '');
    _priority = m?.priority ?? MemoPriority.normal;
    // تحديث الإجمالي تحت زر "إضافة مبلغ" أثناء الكتابة
    _amountCtrl.addListener(() {
      if (mounted && (_sadaqah > 0 || _zakat > 0)) setState(() {});
    });
    _pinned = m?.pinned ?? false;

    _calendar = m?.calendar ?? MemoCalendar.gregorian;
    final r = m?.remindAt;
    _setDate(r == null ? null : DateTime(r.year, r.month, r.day));
    _setTime((r != null && m!.hasRemindTime)
        ? TimeOfDay(hour: r.hour, minute: r.minute)
        : null);
  }

  @override
  void dispose() {
    _amountCtrl.dispose();
    _contentCtrl.dispose();
    _dateCtrl.dispose();
    _timeCtrl.dispose();
    super.dispose();
  }

  void _setDate(DateTime? d) {
    _date = d;
    _dateCtrl.text =
        d == null ? '' : MemoCalendar.format(d, _calendar, long: true);
    if (d == null) _setTime(null); // لا وقت بدون تاريخ
  }

  void _setTime(TimeOfDay? t) {
    _time = t;
    _timeCtrl.text = t == null ? '' : formatMemoTime(t.hour, t.minute);
  }

  /// اختيار التاريخ بالتقويم الميلادي أو الهجري
  Future<void> _pickDate() async {
    final picked = await showMemoDatePicker(
      context,
      initialDate: _date,
      calendar: _calendar,
    );
    if (picked == null) return;
    setState(() {
      _calendar = picked.calendar;
      _setDate(picked.date);
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _time ?? const TimeOfDay(hour: 9, minute: 0),
      builder: (ctx, child) => Directionality(
        textDirection: TextDirection.rtl,
        child: child!,
      ),
    );
    if (picked == null) return;
    setState(() {
      // اختيار وقت بدون تاريخ = اليوم
      if (_date == null) {
        final n = DateTime.now();
        _setDate(DateTime(n.year, n.month, n.day));
      }
      _setTime(picked);
    });
  }

  // ── نغمة المنبه ─────────────────────────────
  String _toneTitle = MemoAlarmService.toneTitle;

  Widget _toneTile() {
    const c = AppColors.navyDark;
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _chooseTone,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: c.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: c.withValues(alpha: 0.2)),
        ),
        child: Row(
          children: [
            const Icon(Icons.music_note_rounded, color: c, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('نغمة المنبه',
                      style: TextStyle(
                          color: AppColors.textSub,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600)),
                  Text(_toneTitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                          color: AppColors.textDark,
                          fontSize: 13.5,
                          fontWeight: FontWeight.w800)),
                ],
              ),
            ),
            const Text('تغيير',
                style: TextStyle(
                    color: c, fontSize: 12.5, fontWeight: FontWeight.w800)),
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.only(bottom: 8),
                child: Text('نغمة منبه المذكرات',
                    style:
                        TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              ),
              ListTile(
                leading: const Icon(Icons.folder_open_rounded,
                    color: AppColors.navyDark),
                title: const Text('اختيار من ملفات الجوال'),
                subtitle: const Text('دعاء، تلاوة، أو أي ملف صوتي'),
                onTap: () => Navigator.pop(ctx, 'file'),
              ),
              ListTile(
                leading: const Icon(Icons.library_music_rounded,
                    color: AppColors.navyDark),
                title: const Text('نغمات المنبه في الجوال'),
                onTap: () => Navigator.pop(ctx, 'system'),
              ),
              if (!MemoAlarmService.isDefaultTone)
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
    );
    if (choice == null || !mounted) return;

    try {
      String? title;
      if (choice == 'file') {
        title = await MemoAlarmService.pickToneFromFiles();
      } else if (choice == 'system') {
        title = await MemoAlarmService.pickToneFromPhone();
      } else {
        await MemoAlarmService.setTone(null, null);
        title = MemoAlarmService.toneTitle;
      }
      if (title == null || !mounted) return;
      setState(() => _toneTitle = title!);
      _snack('تم تغيير نغمة المنبه: $title', const Color(0xFF16A34A));
    } catch (e) {
      if (mounted) _snack('تعذر اختيار النغمة', FormColors.red);
    }
  }

  void _snack(String msg, Color color) {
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

  double? _parseAmount(String? v) =>
      double.tryParse((v ?? '').trim().replaceAll(',', ''));

  bool _reminderChanged(DateTime? newAt) {
    final m = widget.memo;
    if (m == null) return false;
    final oldAt = m.remindAt;
    if (oldAt == null || newAt == null) return oldAt != newAt;
    return !oldAt.isAtSameMomentAs(newAt) ||
        m.hasRemindTime != (_time != null) ||
        m.calendar != _calendar;
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_repeat != MemoRepeat.none && _date == null) {
      _snack('حدد تاريخ التذكير للمهمة المتكررة', FormColors.red);
      return;
    }

    DateTime? remindAt;
    if (_date != null) {
      remindAt = DateTime(_date!.year, _date!.month, _date!.day,
          _time?.hour ?? 0, _time?.minute ?? 0);
    }

    setState(() => _saving = true);
    try {
      // أذونات الإشعار والمنبه (تظهر مرة واحدة فقط)
      if (remindAt != null) await MemoAlarmService.requestPermissions();

      await MemosRepository.save(
        id: widget.memo?.id,
        type: _type!,
        amount: _parseAmount(_amountCtrl.text) ?? 0,
        sadaqahAmount: _sadaqah,
        zakatAmount: _zakat,
        content: _contentCtrl.text.trim(),
        priority: _priority,
        pinned: _pinned,
        remindAt: remindAt,
        hasRemindTime: _time != null,
        // موعد جديد → تختفي "تم/مؤجل" السابقة ويبدأ منبه جديد
        repeat: _repeat,
        calendar: _calendar,
        resetAlarmStatus: _reminderChanged(remindAt),
        isDone: widget.memo?.isDone ?? false,
      );
      if (!mounted) return;
      _snack(
          _isEdit ? 'تم تعديل المذكرة' : 'تمت إضافة المذكرة', FormColors.green);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack('خطأ: $e', FormColors.red);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _delete() async {
    if (!await confirmMemoDelete(context)) return;
    try {
      await MemosRepository.delete(widget.memo!.id);
      if (!mounted) return;
      _snack('تم حذف المذكرة', AppColors.navyDark);
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack('خطأ في الحذف: $e', FormColors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormPageScaffold(
      title: _isEdit ? 'تعديل مذكرة' : 'مذكرة جديدة',
      subtitle: 'مذكرات مهمة',
      icon: Icons.push_pin_rounded,
      bottomBar: FormActionBar(
        label: 'حفظ المذكرة',
        icon: Icons.save_rounded,
        loading: _saving,
        onPressed: _save,
        onCancel: () => Navigator.maybePop(context),
      ),
      body: Form(
        key: _formKey,
        child: ResponsiveFormBody(
          start: [_buildContentSection()],
          end: [_buildOptionsSection()],
        ),
      ),
    );
  }

  OutlineInputBorder _border(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: c, width: w),
      );

  // ── نوع المذكرة ────────────────────────────
  Widget _buildTypeDropdown() {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: DropdownButtonFormField<String>(
        value: _type,
        isExpanded: true,
        dropdownColor: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(12),
        menuMaxHeight: 380,
        icon: const Icon(Icons.keyboard_arrow_down_rounded,
            color: AppColors.goldPrimary),
        style: const TextStyle(
          color: AppColors.textDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        items: MemoType.all
            .map((t) => DropdownMenuItem<String>(
                  value: t,
                  child: Row(
                    children: [
                      Icon(memoTypeIcon(t),
                          size: 19, color: AppColors.goldPrimary),
                      const SizedBox(width: 10),
                      Text(t),
                    ],
                  ),
                ))
            .toList(),
        // العنصر المختار يظهر نصاً فقط (الأيقونة موجودة في prefixIcon)
        selectedItemBuilder: (_) => MemoType.all.map((t) => Text(t)).toList(),
        onChanged: (v) => setState(() {
          _type = v;
          if (!_repeatTouched) _repeat = MemoRepeat.defaultFor(v);
        }),
        validator: (v) => v == null ? 'اختر نوع المذكرة' : null,
        decoration: InputDecoration(
          labelText: 'نوع المذكرة',
          labelStyle: const TextStyle(color: AppColors.textSub),
          prefixIcon:
              Icon(memoTypeIcon(_type), color: AppColors.goldPrimary, size: 21),
          filled: true,
          fillColor: FormColors.field,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: _border(AppColors.borderGray),
          enabledBorder: _border(AppColors.borderGray),
          focusedBorder: _border(AppColors.goldPrimary, 1.6),
          errorBorder: _border(FormColors.red),
          focusedErrorBorder: _border(FormColors.red, 1.6),
        ),
      ),
    );
  }

  // ── التكرار ───────────────────────────────
  Widget _buildRepeatDropdown() {
    final repeating = _repeat != MemoRepeat.none;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Directionality(
          textDirection: TextDirection.rtl,
          child: DropdownButtonFormField<String>(
            value: _repeat,
            isExpanded: true,
            dropdownColor: AppColors.whiteCard,
            borderRadius: BorderRadius.circular(12),
            icon: const Icon(Icons.keyboard_arrow_down_rounded,
                color: AppColors.goldPrimary),
            style: const TextStyle(
              color: AppColors.textDark,
              fontSize: 15,
              fontWeight: FontWeight.w600,
            ),
            items: MemoRepeat.all
                .map((r) => DropdownMenuItem<String>(
                      value: r,
                      child: Text(MemoRepeat.label(r)),
                    ))
                .toList(),
            onChanged: (v) => setState(() {
              _repeat = v ?? MemoRepeat.none;
              _repeatTouched = true;
            }),
            decoration: InputDecoration(
              labelText: 'التكرار',
              labelStyle: const TextStyle(color: AppColors.textSub),
              prefixIcon: const Icon(Icons.repeat_rounded,
                  color: AppColors.goldPrimary, size: 21),
              filled: true,
              fillColor: FormColors.field,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              border: _border(AppColors.borderGray),
              enabledBorder: _border(AppColors.borderGray),
              focusedBorder: _border(AppColors.goldPrimary, 1.6),
            ),
          ),
        ),
        if (repeating) ...[
          const SizedBox(height: 8),
          InfoBanner(
            text: _date == null
                ? 'حدد تاريخ البداية: بعد كل إنجاز ينتقل التذكير تلقائياً إلى ${MemoRepeat.nextLabel(_repeat)}'
                : _repeat == MemoRepeat.daily
                    ? 'بعد الإنجاز تعود المهمة غير منجزة كل يوم مع منبه جديد${_time == null ? '' : ' الساعة ${_timeCtrl.text}'}'
                    : 'بعد الإنجاز تعود المهمة غير منجزة ${MemoRepeat.everyLabel(_repeat)} يوم ${MemoCalendar.dayOf(_date!, _calendar)}${_repeat == MemoRepeat.yearly ? ' ${_monthName(_date!)}' : ''} (${MemoCalendar.label(_calendar)}) مع منبه جديد، وتنبيه قبل الموعد بـ ${MemoAlarmService.preAlertDays} أيام في نفس الوقت',
            color: AppColors.navyDark,
            icon: Icons.event_repeat_rounded,
          ),
        ],
      ],
    );
  }

  static const _gMonths = [
    'يناير', 'فبراير', 'مارس', 'أبريل', 'مايو', 'يونيو', //
    'يوليو', 'أغسطس', 'سبتمبر', 'أكتوبر', 'نوفمبر', 'ديسمبر',
  ];

  /// اسم الشهر بتقويم المذكرة (للتكرار السنوي)
  String _monthName(DateTime d) {
    if (_calendar == MemoCalendar.hijri) {
      final h = HijriDate.tryFromDate(d);
      if (h != null) return h.monthName;
    }
    return _gMonths[d.month - 1];
  }

  // ── إضافة مبلغ: صدقة / زكاة / الكل ──────────
  static const _sadaqahColor = Color(0xFF1D4ED8);

  String _money(num v) => '${NumberFormat('#,##0.##', 'en').format(v)} ر.س';

  Future<void> _openAddAmount() async {
    final res = await showModalBottomSheet<({double? sadaqah, double? zakat})>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ExtraAmountSheet(sadaqah: _sadaqah, zakat: _zakat),
    );
    if (res == null || !mounted) return;
    setState(() {
      if (res.sadaqah != null) _sadaqah = res.sadaqah!;
      if (res.zakat != null) _zakat = res.zakat!;
    });
  }

  Widget _extraRow(String label, double value, Color color, IconData icon,
          VoidCallback onRemove) =>
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.fromLTRB(12, 6, 4, 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 20, color: color),
            const SizedBox(width: 8),
            Text(label,
                style: TextStyle(
                    color: color, fontSize: 14, fontWeight: FontWeight.w800)),
            const Spacer(),
            Text(_money(value),
                style: const TextStyle(
                    color: AppColors.textDark,
                    fontSize: 14.5,
                    fontWeight: FontWeight.w900)),
            IconButton(
              tooltip: 'تعديل',
              visualDensity: VisualDensity.compact,
              onPressed: _openAddAmount,
              icon: const Icon(Icons.edit_outlined,
                  size: 18, color: AppColors.textSub),
            ),
            IconButton(
              tooltip: 'حذف',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded,
                  size: 18, color: FormColors.red),
            ),
          ],
        ),
      );

  Widget _buildExtraAmounts() {
    final expense = _parseAmount(_amountCtrl.text) ?? 0;
    final hasExtra = _sadaqah > 0 || _zakat > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_sadaqah > 0)
          _extraRow('صدقة', _sadaqah, _sadaqahColor,
              Icons.volunteer_activism_rounded,
              () => setState(() => _sadaqah = 0)),
        if (_zakat > 0)
          _extraRow('زكاة', _zakat, FormColors.green, Icons.savings_rounded,
              () => setState(() => _zakat = 0)),
        OutlinedButton.icon(
          onPressed: _openAddAmount,
          icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
          label: Text(hasExtra ? 'إضافة / تعديل مبلغ' : 'إضافة مبلغ',
              style: const TextStyle(fontWeight: FontWeight.w800)),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.goldDark,
            side: const BorderSide(color: AppColors.goldPrimary),
            padding: const EdgeInsets.symmetric(vertical: 11),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (hasExtra) ...[
          const SizedBox(height: 8),
          Text(
            'الإجمالي: ${_money(expense + _sadaqah + _zakat)}',
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: AppColors.navyDark,
                fontSize: 13.5,
                fontWeight: FontWeight.w800),
          ),
        ],
      ],
    );
  }

  // ── بيانات المذكرة ─────────────────────────
  Widget _buildContentSection() {
    return FormSection(
      icon: Icons.sticky_note_2_outlined,
      title: 'المذكرة',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildTypeDropdown(),
          const SizedBox(height: 12),
          AppTextField(
            controller: _amountCtrl,
            label: MemoType.amountOptional(_type)
                ? 'المبلغ (اختياري)'
                : 'مبلغ النفقة',
            icon: Icons.account_balance_wallet_outlined,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            suffixText: 'ريال',
            validator: (v) {
              if ((v ?? '').trim().isEmpty) {
                // تنبيهات أخرى: بدون مبلغ
                return MemoType.amountOptional(_type)
                    ? null
                    : 'أدخل مبلغ النفقة';
              }
              final n = _parseAmount(v);
              if (n == null || n < 0) return 'أدخل مبلغاً صحيحاً';
              return null;
            },
          ),
          const SizedBox(height: 10),
          _buildExtraAmounts(),
          const SizedBox(height: 12),
          TextFormField(
            controller: _contentCtrl,
            minLines: 5,
            maxLines: 14,
            keyboardType: TextInputType.multiline,
            textDirection: TextDirection.rtl,
            style: const TextStyle(
                color: AppColors.textDark, fontSize: 15, height: 1.6),
            decoration: InputDecoration(
              hintText: 'تفاصيل (اختياري): لمن، طريقة الدفع، ملاحظات...',
              hintStyle: const TextStyle(color: AppColors.textHint),
              alignLabelWithHint: true,
              filled: true,
              fillColor: FormColors.field,
              contentPadding: const EdgeInsets.all(14),
              border: _border(AppColors.borderGray),
              enabledBorder: _border(AppColors.borderGray),
              focusedBorder: _border(AppColors.goldPrimary, 1.6),
            ),
          ),
        ],
      ),
    );
  }

  // ── الإعدادات ──────────────────────────────
  Widget _buildOptionsSection() {
    return FormSection(
      icon: Icons.tune_rounded,
      title: 'الإعدادات',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // التذكير
          const FieldLabel('التذكير (اختياري)'),
          FieldPair(
            first: AppTextField(
              controller: _dateCtrl,
              label: 'تاريخ التذكير (${MemoCalendar.label(_calendar)})',
              icon: _calendar == MemoCalendar.hijri
                  ? Icons.nightlight_round
                  : Icons.event_rounded,
              readOnly: true,
              onTap: _pickDate,
            ),
            second: AppTextField(
              controller: _timeCtrl,
              label: 'وقت التذكير',
              icon: Icons.access_time_rounded,
              readOnly: true,
              onTap: _pickTime,
            ),
          ),
          if (_date != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(top: 6, start: 4),
              child: Text(
                'يوافق ${MemoCalendar.formatOther(_date!, _calendar, long: true)}',
                style: const TextStyle(
                    color: AppColors.textSub,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600),
              ),
            ),
          if (_date != null && MemoAlarmService.supported)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: InfoBanner(
                text: _time == null
                    ? 'سيرنّ الجوال كالمنبه الساعة ${MemoAlarmService.defaultHour}:00 صباحاً في هذا التاريخ'
                    : 'سيرنّ الجوال كالمنبه في هذا الموعد',
                color: AppColors.navyDark,
                icon: Icons.alarm_on_rounded,
              ),
            ),
          if (_date != null &&
              MemoAlarmService.supported &&
              Theme.of(context).platform == TargetPlatform.android)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: _toneTile(),
            ),
          if (_date != null)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Wrap(
                children: [
                  TextButton.icon(
                    onPressed: () => setState(() => _setDate(null)),
                    icon: const Icon(Icons.close_rounded, size: 16),
                    label: const Text('إزالة التذكير'),
                    style: TextButton.styleFrom(
                        foregroundColor: AppColors.textSub),
                  ),
                  if (_time != null)
                    TextButton.icon(
                      onPressed: () => setState(() => _setTime(null)),
                      icon: const Icon(Icons.timer_off_outlined, size: 16),
                      label: const Text('إزالة الوقت'),
                      style: TextButton.styleFrom(
                          foregroundColor: AppColors.textSub),
                    ),
                ],
              ),
            ),
          const SizedBox(height: 16),
          _buildRepeatDropdown(),
          const SizedBox(height: 16),

          const FieldLabel('درجة الأهمية'),
          ChoiceChipGroup(
            options: MemoPriority.all,
            selected: _priority,
            onSelected: (v) => setState(() => _priority = v),
          ),
          const SizedBox(height: 16),

          // تثبيت في الأعلى
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: FormColors.field,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderGray),
            ),
            child: Row(
              children: [
                const Icon(Icons.push_pin_outlined,
                    color: AppColors.goldPrimary, size: 21),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('تثبيت المذكرة في الأعلى',
                      style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 14,
                          fontWeight: FontWeight.w600)),
                ),
                Switch(
                  value: _pinned,
                  activeColor: AppColors.goldPrimary,
                  onChanged: (v) => setState(() => _pinned = v),
                ),
              ],
            ),
          ),

          if (_isEdit) ...[
            const SizedBox(height: 20),
            OutlinedButton.icon(
              onPressed: _delete,
              icon: const Icon(Icons.delete_outline_rounded, size: 19),
              label: const Text('حذف المذكرة',
                  style: TextStyle(fontWeight: FontWeight.w700)),
              style: OutlinedButton.styleFrom(
                foregroundColor: FormColors.red,
                side: BorderSide(color: FormColors.red.withValues(alpha: 0.4)),
                padding: const EdgeInsets.symmetric(vertical: 12),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

// ═══════════════════════════════════════════════
//  نافذة إضافة مبلغ: صدقة / زكاة / الكل
// ═══════════════════════════════════════════════
class _ExtraAmountSheet extends StatefulWidget {
  const _ExtraAmountSheet({required this.sadaqah, required this.zakat});

  final double sadaqah;
  final double zakat;

  @override
  State<_ExtraAmountSheet> createState() => _ExtraAmountSheetState();
}

class _ExtraAmountSheetState extends State<_ExtraAmountSheet> {
  static const _kSadaqah = 'صدقة';
  static const _kZakat = 'زكاة';
  static const _kBoth = 'الكل';
  static const _sadaqahColor = Color(0xFF1D4ED8);

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _sadaqahCtrl;
  late final TextEditingController _zakatCtrl;
  String? _kind;

  String _txt(double v) => v <= 0
      ? ''
      : (v == v.roundToDouble() ? v.toInt().toString() : v.toString());

  @override
  void initState() {
    super.initState();
    _sadaqahCtrl = TextEditingController(text: _txt(widget.sadaqah));
    _zakatCtrl = TextEditingController(text: _txt(widget.zakat));
  }

  @override
  void dispose() {
    _sadaqahCtrl.dispose();
    _zakatCtrl.dispose();
    super.dispose();
  }

  double? _parse(String? v) =>
      double.tryParse((v ?? '').trim().replaceAll(',', ''));

  String? _validate(String? v) {
    if ((v ?? '').trim().isEmpty) return 'أدخل المبلغ';
    final n = _parse(v);
    if (n == null || n <= 0) return 'أدخل مبلغاً صحيحاً';
    return null;
  }

  void _save() {
    if (_kind == null) return;
    if (!_formKey.currentState!.validate()) return;
    final showSadaqah = _kind == _kSadaqah || _kind == _kBoth;
    final showZakat = _kind == _kZakat || _kind == _kBoth;
    Navigator.pop(context, (
      sadaqah: showSadaqah ? _parse(_sadaqahCtrl.text) : null,
      zakat: showZakat ? _parse(_zakatCtrl.text) : null,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;
    final showSadaqah = _kind == _kSadaqah || _kind == _kBoth;
    final showZakat = _kind == _kZakat || _kind == _kBoth;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: Container(
          decoration: const BoxDecoration(
            color: AppColors.whiteCard,
            borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
          ),
          child: SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Form(
                    key: _formKey,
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
                            Icon(Icons.add_card_rounded,
                                color: AppColors.goldPrimary, size: 24),
                            SizedBox(width: 8),
                            Text('إضافة مبلغ',
                                style: TextStyle(
                                    color: AppColors.textDark,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w900)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text('اختر نوع المبلغ',
                            style: TextStyle(
                                color: AppColors.textSub, fontSize: 13)),
                        const SizedBox(height: 14),

                        // ── صدقة / زكاة / الكل ──
                        Row(
                          children: [
                            Expanded(
                                child: _kindCard(_kSadaqah,
                                    Icons.volunteer_activism_rounded)),
                            const SizedBox(width: 8),
                            Expanded(
                                child:
                                    _kindCard(_kZakat, Icons.savings_rounded)),
                            const SizedBox(width: 8),
                            Expanded(
                                child: _kindCard(
                                    _kBoth, Icons.library_add_rounded)),
                          ],
                        ),

                        if (showSadaqah) ...[
                          const SizedBox(height: 14),
                          AppTextField(
                            controller: _sadaqahCtrl,
                            label: 'مبلغ الصدقة',
                            icon: Icons.volunteer_activism_outlined,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            suffixText: 'ريال',
                            validator: _validate,
                          ),
                        ],
                        if (showZakat) ...[
                          const SizedBox(height: 12),
                          AppTextField(
                            controller: _zakatCtrl,
                            label: 'مبلغ الزكاة',
                            icon: Icons.savings_outlined,
                            keyboardType:
                                const TextInputType.numberWithOptions(
                                    decimal: true),
                            suffixText: 'ريال',
                            validator: _validate,
                          ),
                        ],

                        const SizedBox(height: 18),
                        SizedBox(
                          height: 52,
                          child: FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.goldPrimary,
                              foregroundColor: AppColors.navyDark,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14)),
                            ),
                            onPressed: _kind == null ? null : _save,
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('حفظ',
                                style: TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800)),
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

  Widget _kindCard(String k, IconData icon) {
    final selected = _kind == k;
    final color = k == _kZakat
        ? FormColors.green
        : k == _kSadaqah
            ? _sadaqahColor
            : AppColors.goldDark;
    return Material(
      color: selected ? AppColors.navyDark : FormColors.field,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => setState(() => _kind = k),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? AppColors.navyDark : AppColors.borderGray,
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            children: [
              Icon(icon,
                  size: 28, color: selected ? AppColors.goldAccent : color),
              const SizedBox(height: 6),
              Text(k,
                  style: TextStyle(
                      color: selected ? Colors.white : AppColors.textDark,
                      fontSize: 15,
                      fontWeight: FontWeight.w900)),
            ],
          ),
        ),
      ),
    );
  }
}
