import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/core/widgets/property_picker.dart';
import 'package:liver/features/expenses/data/expense.dart';
import 'package:liver/features/expenses/data/expenses_repository.dart';

/// إضافة / تعديل مصروف (نفس مكوّنات نماذج العقود والعقارات)
class ExpenseFormPage extends StatefulWidget {
  const ExpenseFormPage({super.key, this.expense});

  /// null = إضافة جديد
  final Expense? expense;

  @override
  State<ExpenseFormPage> createState() => _ExpenseFormPageState();
}

class _ExpenseFormPageState extends State<ExpenseFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _title;
  late final TextEditingController _vendor;
  late final TextEditingController _note;

  late String _category;
  late String _payment;
  late DateTime _date;
  String? _propertyId;
  String? _propertyName;
  bool _saving = false;

  bool get _isEdit => widget.expense != null;

  @override
  void initState() {
    super.initState();
    final e = widget.expense;
    _amount = TextEditingController(
        text: e == null ? '' : Fmt.number(e.amount).replaceAll(',', ''));
    _title = TextEditingController(text: e?.title ?? '');
    _vendor = TextEditingController(text: e?.vendor ?? '');
    _note = TextEditingController(text: e?.note ?? '');
    _category = e?.category ?? 'maintenance';
    _payment = e?.paymentMethod ?? 'cash';
    _date = e?.date ?? DateTime.now();
    _propertyId = e?.propertyId;
    _propertyName = e?.propertyName;
  }

  @override
  void dispose() {
    _amount.dispose();
    _title.dispose();
    _vendor.dispose();
    _note.dispose();
    super.dispose();
  }

  double? _parseAmount() {
    // يقبل الأرقام العربية والفواصل
    const ar = '٠١٢٣٤٥٦٧٨٩';
    var t = _amount.text.trim();
    for (var i = 0; i < ar.length; i++) {
      t = t.replaceAll(ar[i], '$i');
    }
    t = t.replaceAll('٫', '.').replaceAll(',', '').replaceAll('،', '');
    return double.tryParse(t);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'تاريخ المصروف',
      confirmText: 'اختيار',
      cancelText: 'إلغاء',
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    final amount = _parseAmount();
    if (amount == null || amount <= 0) return;

    setState(() => _saving = true);
    final e = Expense(
      id: widget.expense?.id ?? '',
      userId: ExpensesRepository.uid,
      category: _category,
      amount: amount,
      date: _date,
      title: _title.text.trim(),
      propertyId: _propertyId,
      propertyName: _propertyName,
      paymentMethod: _payment,
      vendor: _vendor.text.trim(),
      note: _note.text.trim(),
    );

    try {
      if (_isEdit) {
        await ExpensesRepository.update(e);
      } else {
        await ExpensesRepository.add(e);
      }
      if (!mounted) return;
      showAppSnack(context, _isEdit ? 'تم تحديث المصروف' : 'تم حفظ المصروف',
          color: FormColors.green);
      Navigator.of(context).pop();
    } catch (err) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnack(context, 'تعذر الحفظ: $err', color: FormColors.red);
    }
  }

  Future<void> _delete() async {
    final e = widget.expense;
    if (e == null) return;
    final ok = await showConfirmDialog(
      context,
      title: 'حذف المصروف',
      message: 'هل تريد حذف هذا المصروف نهائياً؟',
    );
    if (!ok) return;
    try {
      await ExpensesRepository.delete(e.id);
      if (mounted) Navigator.of(context).pop();
    } catch (err) {
      if (mounted) {
        showAppSnack(context, 'تعذر الحذف: $err', color: FormColors.red);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FormPageScaffold(
      title: _isEdit ? 'تعديل مصروف' : 'إضافة مصروف',
      subtitle: 'قسم المصروفات',
      icon: Icons.receipt_long_rounded,
      bottomBar: FormActionBar(
        label: _isEdit ? 'حفظ التعديلات' : 'حفظ المصروف',
        icon: Icons.check_rounded,
        loading: _saving,
        onPressed: _save,
        onCancel: () => Navigator.of(context).maybePop(),
      ),
      body: Form(
        key: _formKey,
        child: ResponsiveFormBody(
          start: [
            FormSection(
              icon: Icons.payments_rounded,
              title: 'المبلغ والتصنيف',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AppTextField(
                    controller: _amount,
                    label: 'المبلغ',
                    icon: Icons.attach_money_rounded,
                    suffixText: 'ر.س',
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    validator: (_) {
                      final v = _parseAmount();
                      if (v == null) return 'أدخل مبلغاً صحيحاً';
                      if (v <= 0) return 'المبلغ يجب أن يكون أكبر من صفر';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  AppTextField(
                    controller: _title,
                    label: 'وصف مختصر (اختياري)',
                    hint: 'مثال: تغيير مضخة الماء',
                    icon: Icons.short_text_rounded,
                  ),
                  const SizedBox(height: 16),
                  const FieldLabel('التصنيف'),
                  ChoiceChipGroup(
                    options: [for (final c in ExpenseCategory.all) c.key],
                    selected: _category,
                    labelOf: (k) => ExpenseCategory.of(k).label,
                    onSelected: (k) => setState(() => _category = k),
                  ),
                ],
              ),
            ),
          ],
          end: [
            FormSection(
              icon: Icons.event_note_rounded,
              title: 'التاريخ والعقار',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _DateField(date: _date, onTap: _pickDate),
                  const SizedBox(height: 12),
                  PropertyPickerField(
                    propertyId: _propertyId,
                    propertyName: _propertyName,
                    onChanged: (p) => setState(() {
                      _propertyId = p?.id;
                      _propertyName = p?.name;
                    }),
                  ),
                  const SizedBox(height: 16),
                  const FieldLabel('طريقة الدفع'),
                  ChoiceChipGroup(
                    options: expensePaymentMethods.keys.toList(),
                    selected: _payment,
                    labelOf: (k) => expensePaymentMethods[k] ?? k,
                    onSelected: (k) => setState(() => _payment = k),
                  ),
                  const SizedBox(height: 16),
                  AppTextField(
                    controller: _vendor,
                    label: 'الجهة / المورد (اختياري)',
                    hint: 'مثال: شركة الكهرباء، فني السباكة',
                    icon: Icons.storefront_rounded,
                  ),
                ],
              ),
            ),
            FormSection(
              icon: Icons.sticky_note_2_rounded,
              title: 'ملاحظات',
              child: AppTextField(
                controller: _note,
                label: 'ملاحظات (اختياري)',
                icon: Icons.notes_rounded,
                maxLines: 3,
              ),
            ),
            if (_isEdit)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: FormColors.red),
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('حذف هذا المصروف',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
          ],
        ),
      ),
    );
  }
}

/// حقل التاريخ (ميلادي + المقابل الهجري)
class _DateField extends StatelessWidget {
  const _DateField({required this.date, required this.onTap});

  final DateTime date;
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
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderGray),
          ),
          child: Row(
            children: [
              const Icon(Icons.calendar_month_rounded,
                  color: AppColors.goldPrimary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('تاريخ المصروف',
                        style:
                            TextStyle(color: AppColors.textSub, fontSize: 12)),
                    const SizedBox(height: 2),
                    Text(Fmt.dateWithHijri(date),
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontWeight: FontWeight.w700,
                            fontSize: 14.5)),
                  ],
                ),
              ),
              const Icon(Icons.edit_calendar_rounded,
                  color: AppColors.textSub, size: 20),
            ],
          ),
        ),
      ),
    );
  }
}
