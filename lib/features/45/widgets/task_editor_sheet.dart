import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contract_dates.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/core/widgets/property_picker.dart';
import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/features/tasks/data/tasks_repository.dart';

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
  bool _saving = false;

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

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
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
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800)),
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
                              onTap: () => setState(() => _due = null),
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
                                    fontWeight: FontWeight.w800, fontSize: 16)),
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
