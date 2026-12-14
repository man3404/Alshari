import 'package:flutter/material.dart';

import 'package:liver/core/data/property_lookup.dart';
import 'package:liver/core/theme/app_colors.dart';

/// نتيجة الاختيار: null = أُغلقت النافذة، property = null يعني "بدون عقار"
typedef PropertyPick = ({PropertyRef? property});

/// نافذة سفلية لاختيار عقار من عقارات المستخدم
Future<PropertyPick?> showPropertyPicker(
  BuildContext context, {
  String? selectedId,
  String noneLabel = 'بدون ربط بعقار',
}) {
  // يُجلب مرة واحدة (منشئ DraggableScrollableSheet يُعاد استدعاؤه مع السحب)
  final future = PropertyLookup.fetch();
  return showModalBottomSheet<PropertyPick>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.6,
        minChildSize: 0.35,
        maxChildSize: 0.9,
        builder: (ctx, scroll) => Container(
          decoration: const BoxDecoration(
            color: AppColors.whiteCard,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: FutureBuilder<List<PropertyRef>>(
            future: future,
            builder: (ctx, snap) {
              final items = snap.data ?? const <PropertyRef>[];
              return ListView(
                controller: scroll,
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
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
                  const Padding(
                    padding: EdgeInsets.fromLTRB(8, 0, 8, 10),
                    child: Text('اختر العقار',
                        style: TextStyle(
                            color: AppColors.textDark,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                  ),
                  _tile(
                    ctx,
                    icon: Icons.block_rounded,
                    title: noneLabel,
                    selected: selectedId == null,
                    onTap: () => Navigator.pop(ctx, (property: null)),
                  ),
                  if (snap.connectionState != ConnectionState.done)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (items.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text('لا توجد عقارات مضافة بعد',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.textSub)),
                    )
                  else
                    for (final p in items)
                      _tile(
                        ctx,
                        icon: Icons.apartment_rounded,
                        title: p.name,
                        subtitle: p.district.isEmpty ? null : p.district,
                        selected: p.id == selectedId,
                        onTap: () => Navigator.pop(ctx, (property: p)),
                      ),
                ],
              );
            },
          ),
        ),
      ),
    ),
  );
}

Widget _tile(
  BuildContext context, {
  required IconData icon,
  required String title,
  String? subtitle,
  required bool selected,
  required VoidCallback onTap,
}) {
  return Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Material(
      color: selected
          ? AppColors.goldPrimary.withValues(alpha: 0.10)
          : Colors.transparent,
      borderRadius: BorderRadius.circular(14),
      child: ListTile(
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
              color: selected ? AppColors.goldPrimary : AppColors.borderGray),
        ),
        leading: Icon(icon,
            color: selected ? AppColors.goldPrimary : AppColors.textSub),
        title: Text(title,
            style: const TextStyle(
                color: AppColors.textDark, fontWeight: FontWeight.w700)),
        subtitle: subtitle == null
            ? null
            : Text(subtitle,
                style: const TextStyle(color: AppColors.textSub, fontSize: 12)),
        trailing: selected
            ? const Icon(Icons.check_circle_rounded,
                color: AppColors.goldPrimary)
            : null,
        onTap: onTap,
      ),
    ),
  );
}

/// حقل اختيار عقار بنفس شكل حقول النماذج
class PropertyPickerField extends StatelessWidget {
  const PropertyPickerField({
    super.key,
    required this.propertyId,
    required this.propertyName,
    required this.onChanged,
    this.label = 'العقار',
  });

  final String? propertyId;
  final String? propertyName;
  final ValueChanged<PropertyRef?> onChanged;
  final String label;

  @override
  Widget build(BuildContext context) {
    final has = propertyId != null && (propertyName ?? '').isNotEmpty;
    return Material(
      color: const Color(0xFFFAF9F6),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () async {
          final pick = await showPropertyPicker(context, selectedId: propertyId);
          if (pick != null) onChanged(pick.property);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderGray),
          ),
          child: Row(
            children: [
              const Icon(Icons.apartment_rounded,
                  color: AppColors.goldPrimary, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label,
                        style: const TextStyle(
                            color: AppColors.textSub, fontSize: 12)),
                    const SizedBox(height: 2),
                    Text(
                      has ? propertyName! : 'بدون ربط بعقار',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: has ? AppColors.textDark : AppColors.textHint,
                        fontWeight: FontWeight.w700,
                        fontSize: 14.5,
                      ),
                    ),
                  ],
                ),
              ),
              if (has)
                IconButton(
                  tooltip: 'إزالة',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged(null),
                  icon: const Icon(Icons.close_rounded,
                      color: AppColors.textSub, size: 18),
                )
              else
                const Icon(Icons.keyboard_arrow_down_rounded,
                    color: AppColors.textSub),
            ],
          ),
        ),
      ),
    );
  }
}
