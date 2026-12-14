import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/core/widgets/property_picker.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';

/// نافذة "طلب صيانة" داخل المحادثة — ترجع الطلب أو null عند الإلغاء
Future<MaintenanceRequest?> showMaintenanceRequestSheet(
  BuildContext context, {
  required String professionLabel,
}) {
  return showModalBottomSheet<MaintenanceRequest>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _RequestSheet(professionLabel: professionLabel),
  );
}

class _RequestSheet extends StatefulWidget {
  const _RequestSheet({required this.professionLabel});
  final String professionLabel;

  @override
  State<_RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<_RequestSheet> {
  final _formKey = GlobalKey<FormState>();
  final _description = TextEditingController();
  final _unit = TextEditingController();
  final _time = TextEditingController();
  String _urgency = 'normal';
  String? _propertyId;
  String? _propertyName;

  @override
  void dispose() {
    _description.dispose();
    _unit.dispose();
    _time.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_formKey.currentState!.validate()) return;
    Navigator.of(context).pop(MaintenanceRequest(
      description: _description.text.trim(),
      propertyId: _propertyId,
      propertyName: _propertyName ?? '',
      unit: _unit.text.trim(),
      urgency: _urgency,
      preferredTime: _time.text.trim(),
    ));
  }

  @override
  Widget build(BuildContext context) {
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
                            const Icon(Icons.home_repair_service_rounded,
                                color: AppColors.goldPrimary),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                  'طلب صيانة • ${widget.professionLabel}',
                                  style: const TextStyle(
                                      color: AppColors.textDark,
                                      fontSize: 18,
                                      fontWeight: FontWeight.w800)),
                            ),
                          ],
                        ),
                        const SizedBox(height: 14),
                        PropertyPickerField(
                          propertyId: _propertyId,
                          propertyName: _propertyName,
                          onChanged: (p) => setState(() {
                            _propertyId = p?.id;
                            _propertyName = p?.name;
                          }),
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _unit,
                          label: 'رقم الشقة / مكان العطل (اختياري)',
                          hint: 'مثال: شقة 4 - المطبخ',
                          icon: Icons.door_front_door_rounded,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _description,
                          label: 'وصف المشكلة',
                          hint: 'مثال: تسريب ماء تحت المغسلة',
                          icon: Icons.description_rounded,
                          maxLines: 3,
                          validator: requiredValidator,
                        ),
                        const SizedBox(height: 16),
                        const FieldLabel('درجة الاستعجال'),
                        Wrap(
                          spacing: 8,
                          children: [
                            for (final e in requestUrgencies.entries)
                              FilterPill(
                                label: e.value,
                                selected: _urgency == e.key,
                                color: MaintenanceRequest(
                                        description: '', urgency: e.key)
                                    .urgencyColor,
                                onTap: () => setState(() => _urgency = e.key),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _time,
                          label: 'الوقت المناسب للزيارة (اختياري)',
                          hint: 'مثال: بعد العصر',
                          icon: Icons.schedule_rounded,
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
                            onPressed: _submit,
                            icon: const Icon(Icons.send_rounded),
                            label: const Text('إرسال الطلب',
                                style: TextStyle(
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
