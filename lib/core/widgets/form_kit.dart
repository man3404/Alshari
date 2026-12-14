import 'package:flutter/material.dart';
import 'package:hijri/hijri_calendar.dart';

import 'package:liver/core/theme/app_colors.dart';

/// ═════════════════════════════════════════════════════════════
///  مكوّنات موحّدة لصفحات النماذج (إضافة/تعديل عقد، شقة، عقار...)
///  أي صفحة نموذج جديدة تستخدم نفس المكوّنات → نفس الشكل في كل التطبيق
/// ═════════════════════════════════════════════════════════════

class FormColors {
  FormColors._();
  static const navyLight = Color(0xFF26375E);
  static const field = Color(0xFFFAF9F6);
  static const green = Color(0xFF16A34A);
  static const red = Color(0xFFDC2626);
  static const amber = Color(0xFFD97706);
}

const hijriMonthNames = [
  'محرم',
  'صفر',
  'ربيع الأول',
  'ربيع الآخر',
  'جمادى الأولى',
  'جمادى الآخرة',
  'رجب',
  'شعبان',
  'رمضان',
  'شوال',
  'ذو القعدة',
  'ذو الحجة',
];

/// أيام الشهر الهجري حسب تقويم أم القرى (مكتبة hijri) — نفس التقويم المستخدم
/// في تحويل التواريخ، حتى لا يعرض المنتقي يوم 30 في شهر عدده 29 أو العكس.
/// الجدول الحسابي (الكويتي) يُستخدم فقط خارج نطاق بيانات أم القرى.
int hijriDaysInMonth(int year, int month) {
  try {
    final days = HijriCalendar().getDaysInMonth(year, month);
    if (days == 29 || days == 30) return days;
  } catch (_) {}
  const longMonths = {1, 3, 5, 7, 9, 11};
  if (longMonths.contains(month)) return 30;
  if (month == 12) {
    const leapYears = {2, 5, 7, 10, 13, 16, 18, 21, 24, 26, 29};
    return leapYears.contains(year % 30) ? 30 : 29;
  }
  return 29;
}

// ─────────────────────────────────────────────
//  هيكل الصفحة: هيدر نيلي + محتوى + شريط حفظ ثابت
// ─────────────────────────────────────────────
class FormPageScaffold extends StatelessWidget {
  const FormPageScaffold({
    super.key,
    required this.title,
    required this.icon,
    required this.body,
    required this.bottomBar,
    this.subtitle,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final Widget body;
  final Widget bottomBar;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        body: Column(
          children: [
            _header(context),
            Expanded(child: body),
          ],
        ),
        bottomNavigationBar: bottomBar,
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [AppColors.navyDark, FormColors.navyLight],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(24)),
        boxShadow: [
          BoxShadow(
              color: Color(0x331A2744), blurRadius: 18, offset: Offset(0, 6)),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 18),
          child: Row(
            children: [
              Material(
                color: Colors.white.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => Navigator.maybePop(context),
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: Colors.white24),
                    ),
                    child: const Icon(Icons.arrow_forward_ios_rounded,
                        color: Colors.white, size: 17),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 19,
                            fontWeight: FontWeight.w800)),
                    if (subtitle != null) ...[
                      const SizedBox(height: 2),
                      Text(subtitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                              color: AppColors.goldAccent,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                    ],
                  ],
                ),
              ),
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                      colors: [AppColors.goldAccent, AppColors.goldPrimary]),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, color: AppColors.navyDark, size: 22),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// تخطيط متجاوب: عمودان على الشاشات العريضة، عمود واحد على الجوال
class ResponsiveFormBody extends StatelessWidget {
  const ResponsiveFormBody({
    super.key,
    required this.start,
    required this.end,
  });

  final List<Widget> start;
  final List<Widget> end;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 900;
      Widget col(List<Widget> items) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (int i = 0; i < items.length; i++) ...[
                if (i > 0) const SizedBox(height: 16),
                items[i],
              ],
            ],
          );

      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 18, 16, 24),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: wide
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: col(start)),
                      const SizedBox(width: 16),
                      Expanded(child: col(end)),
                    ],
                  )
                : col([...start, ...end]),
          ),
        ),
      );
    });
  }
}

// ─────────────────────────────────────────────
//  قسم (بطاقة) داخل النموذج
// ─────────────────────────────────────────────
class FormSection extends StatelessWidget {
  const FormSection({
    super.key,
    required this.icon,
    required this.title,
    required this.child,
    this.subtitle,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final Widget? trailing;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.borderGray),
        boxShadow: [
          BoxShadow(
            color: AppColors.navyDark.withValues(alpha: 0.05),
            blurRadius: 16,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppColors.goldPrimary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(icon, color: AppColors.goldPrimary, size: 19),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800)),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: const TextStyle(
                              color: AppColors.textSub, fontSize: 12)),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
          const SizedBox(height: 16),
          child,
        ],
      ),
    );
  }
}

/// صف من حقلين يتحول لعمود على الشاشات الضيقة
class FieldPair extends StatelessWidget {
  const FieldPair({super.key, required this.first, required this.second});
  final Widget first;
  final Widget second;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      if (c.maxWidth < 420) {
        return Column(children: [first, const SizedBox(height: 12), second]);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(child: first),
          const SizedBox(width: 12),
          Expanded(child: second),
        ],
      );
    });
  }
}

// ─────────────────────────────────────────────
//  حقل نص موحّد
// ─────────────────────────────────────────────
InputDecoration appInputDecoration({
  required String label,
  IconData? icon,
  String? hint,
  Widget? suffix,
  String? suffixText,
  bool muted = false,
}) {
  OutlineInputBorder b(Color c, [double w = 1]) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: c, width: w),
      );

  return InputDecoration(
    labelText: label,
    hintText: hint,
    labelStyle: const TextStyle(color: AppColors.textSub, fontSize: 13.5),
    hintStyle: const TextStyle(color: AppColors.textHint, fontSize: 13),
    prefixIcon: icon == null
        ? null
        : Icon(icon, color: AppColors.goldPrimary, size: 20),
    suffixIcon: suffix,
    suffixText: suffixText,
    suffixStyle:
        const TextStyle(color: AppColors.textSub, fontWeight: FontWeight.w600),
    filled: true,
    fillColor: muted ? AppColors.surfaceGray : FormColors.field,
    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
    enabledBorder: b(AppColors.borderGray),
    focusedBorder: b(AppColors.goldPrimary, 1.6),
    errorBorder: b(FormColors.red),
    focusedErrorBorder: b(FormColors.red, 1.5),
    border: b(AppColors.borderGray),
  );
}

class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    required this.controller,
    required this.label,
    this.icon,
    this.hint,
    this.readOnly = false,
    this.muted = false,
    this.onTap,
    this.keyboardType,
    this.maxLines = 1,
    this.validator,
    this.suffix,
    this.suffixText,
    this.textDirection,
  });

  final TextEditingController controller;
  final String label;
  final IconData? icon;
  final String? hint;
  final bool readOnly;
  final bool muted;
  final VoidCallback? onTap;
  final TextInputType? keyboardType;
  final int maxLines;
  final String? Function(String?)? validator;
  final Widget? suffix;
  final String? suffixText;
  final TextDirection? textDirection;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      readOnly: readOnly,
      onTap: onTap,
      keyboardType: keyboardType,
      maxLines: maxLines,
      validator: validator,
      textDirection: textDirection,
      style: const TextStyle(
          color: AppColors.textDark, fontWeight: FontWeight.w600, fontSize: 15),
      decoration: appInputDecoration(
        label: label,
        icon: icon,
        hint: hint,
        suffix: suffix,
        suffixText: suffixText,
        muted: muted,
      ),
    );
  }
}

String? requiredValidator(String? v) =>
    (v == null || v.trim().isEmpty) ? 'مطلوب' : null;

// ─────────────────────────────────────────────
//  خيارات على شكل شرائح (بديل القوائم المنسدلة)
// ─────────────────────────────────────────────
class ChoiceChipGroup extends StatelessWidget {
  const ChoiceChipGroup({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
    this.labelOf,
  });

  final List<String> options;
  final String? selected;
  final ValueChanged<String> onSelected;
  final String Function(String option)? labelOf;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final o in options) _chip(o, labelOf?.call(o) ?? o, o == selected),
      ],
    );
  }

  Widget _chip(String value, String label, bool isSel) {
    return Material(
      color: isSel ? AppColors.navyDark : AppColors.whiteCard,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onSelected(value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: isSel ? AppColors.navyDark : AppColors.borderGray),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (isSel) ...[
                const Icon(Icons.check_rounded,
                    color: AppColors.goldAccent, size: 16),
                const SizedBox(width: 4),
              ],
              Text(label,
                  style: TextStyle(
                    color: isSel ? Colors.white : AppColors.textBody,
                    fontWeight: isSel ? FontWeight.w800 : FontWeight.w600,
                    fontSize: 13,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

/// تسمية صغيرة فوق مجموعة الخيارات
class FieldLabel extends StatelessWidget {
  const FieldLabel(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8, right: 2),
        child: Text(text,
            style: const TextStyle(
                color: AppColors.textBody,
                fontSize: 13,
                fontWeight: FontWeight.w700)),
      );
}

// ─────────────────────────────────────────────
//  مبدّل التقويم هجري / ميلادي
// ─────────────────────────────────────────────
class CalendarToggle extends StatelessWidget {
  const CalendarToggle({
    super.key,
    required this.useHijri,
    required this.onChanged,
  });

  final bool useHijri;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    Widget seg(String label, bool value) {
      final sel = useHijri == value;
      return Expanded(
        child: GestureDetector(
          onTap: () => onChanged(value),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: sel ? AppColors.whiteCard : Colors.transparent,
              borderRadius: BorderRadius.circular(10),
              boxShadow: sel
                  ? [
                      BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 6,
                          offset: const Offset(0, 2))
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: Text(label,
                style: TextStyle(
                  color: sel ? AppColors.navyDark : AppColors.textSub,
                  fontWeight: sel ? FontWeight.w800 : FontWeight.w600,
                  fontSize: 13.5,
                )),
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
      child: Row(children: [seg('ميلادي', false), seg('هجري', true)]),
    );
  }
}

// ─────────────────────────────────────────────
//  شريط معلومات (تنبيه/ملخص)
// ─────────────────────────────────────────────
class InfoBanner extends StatelessWidget {
  const InfoBanner({
    super.key,
    required this.text,
    required this.color,
    required this.icon,
  });

  final String text;
  final Color color;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        children: [
          Icon(icon, color: color, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text,
                style: TextStyle(
                    color: color, fontSize: 12.5, fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  بطاقة قسط
// ─────────────────────────────────────────────
class InstallmentTile extends StatefulWidget {
  const InstallmentTile({
    super.key,
    required this.index,
    required this.dueDate,
    required this.amount,
    required this.onPickDate,
    required this.onAmountChanged,
    required this.onRemove,
    this.isPaid,
    this.onTogglePaid,
  });

  final int index;
  final String dueDate;
  final String amount;
  final bool? isPaid; // null = لا يظهر زر السداد (صفحة الإضافة)
  final VoidCallback onPickDate;
  final ValueChanged<String> onAmountChanged;
  final VoidCallback? onTogglePaid;
  final VoidCallback onRemove;

  @override
  State<InstallmentTile> createState() => _InstallmentTileState();
}

class _InstallmentTileState extends State<InstallmentTile> {
  late final TextEditingController _amount =
      TextEditingController(text: widget.amount);

  @override
  void didUpdateWidget(covariant InstallmentTile old) {
    super.didUpdateWidget(old);
    // تحديث المبلغ عند إعادة التوزيع التلقائي
    if (widget.amount != _amount.text) _amount.text = widget.amount;
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final paid = widget.isPaid == true;
    final accent = paid ? FormColors.green : AppColors.navyDark;

    final number = Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent,
        borderRadius: BorderRadius.circular(11),
      ),
      child: paid
          ? const Icon(Icons.check_rounded, color: Colors.white, size: 19)
          : Text('${widget.index + 1}',
              style: const TextStyle(
                  color: AppColors.goldAccent,
                  fontWeight: FontWeight.w900,
                  fontSize: 14)),
    );

    final date = Material(
      color: AppColors.whiteCard,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: widget.onPickDate,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
                color: widget.dueDate.isEmpty
                    ? FormColors.red.withValues(alpha: 0.5)
                    : AppColors.borderGray),
          ),
          child: Row(
            children: [
              const Icon(Icons.event_rounded,
                  color: AppColors.goldPrimary, size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  widget.dueDate.isEmpty ? 'اختر التاريخ' : widget.dueDate,
                  textDirection: TextDirection.ltr,
                  textAlign: TextAlign.right,
                  style: TextStyle(
                    color: widget.dueDate.isEmpty
                        ? AppColors.textHint
                        : AppColors.textDark,
                    fontWeight: FontWeight.w700,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final amount = SizedBox(
      height: 48,
      child: TextFormField(
        controller: _amount,
        keyboardType: TextInputType.number,
        onChanged: widget.onAmountChanged,
        validator: requiredValidator,
        style: const TextStyle(
            color: AppColors.textDark,
            fontWeight: FontWeight.w700,
            fontSize: 14),
        decoration: InputDecoration(
          isDense: true,
          hintText: 'المبلغ',
          suffixText: 'ريال',
          suffixStyle: const TextStyle(color: AppColors.textSub, fontSize: 12),
          filled: true,
          fillColor: AppColors.whiteCard,
          errorStyle: const TextStyle(height: 0, fontSize: 0),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: AppColors.borderGray)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide:
                  const BorderSide(color: AppColors.goldPrimary, width: 1.5)),
          errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: FormColors.red)),
          focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: FormColors.red)),
        ),
      ),
    );

    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (widget.isPaid != null) ...[
          _smallBtn(
            icon: paid ? Icons.paid_rounded : Icons.payments_outlined,
            color: paid ? FormColors.green : AppColors.textSub,
            tooltip: paid ? 'مسدد — اضغط للإلغاء' : 'تحديد كمسدد',
            onTap: widget.onTogglePaid,
            filled: paid,
          ),
          const SizedBox(width: 6),
        ],
        _smallBtn(
          icon: Icons.delete_outline_rounded,
          color: FormColors.red,
          tooltip: 'حذف القسط',
          onTap: widget.onRemove,
        ),
      ],
    );

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color:
            paid ? FormColors.green.withValues(alpha: 0.05) : FormColors.field,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
            color: paid
                ? FormColors.green.withValues(alpha: 0.30)
                : AppColors.borderGray),
      ),
      child: LayoutBuilder(builder: (context, c) {
        if (c.maxWidth >= 520) {
          return Row(
            children: [
              number,
              const SizedBox(width: 10),
              Expanded(flex: 5, child: date),
              const SizedBox(width: 8),
              Expanded(flex: 4, child: amount),
              const SizedBox(width: 8),
              actions,
            ],
          );
        }
        return Column(
          children: [
            Row(children: [
              number,
              const SizedBox(width: 10),
              Expanded(child: date),
            ]),
            const SizedBox(height: 8),
            Row(children: [
              const SizedBox(width: 46),
              Expanded(child: amount),
              const SizedBox(width: 8),
              actions,
            ]),
          ],
        );
      }),
    );
  }

  Widget _smallBtn({
    required IconData icon,
    required Color color,
    required String tooltip,
    VoidCallback? onTap,
    bool filled = false,
  }) {
    return Tooltip(
      message: tooltip,
      child: Material(
        color: color.withValues(alpha: filled ? 0.15 : 0.08),
        borderRadius: BorderRadius.circular(11),
        child: InkWell(
          borderRadius: BorderRadius.circular(11),
          onTap: onTap,
          child: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(11),
              border: Border.all(color: color.withValues(alpha: 0.25)),
            ),
            child: Icon(icon, color: color, size: 19),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  شريط الحفظ الثابت أسفل الصفحة
// ─────────────────────────────────────────────
class FormActionBar extends StatelessWidget {
  const FormActionBar({
    super.key,
    required this.label,
    required this.icon,
    required this.onPressed,
    this.loading = false,
    this.onCancel,
  });

  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  final bool loading;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.whiteCard,
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, -4),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Center(
          heightFactor: 1,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1200),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
              child: Row(
                children: [
                  if (onCancel != null) ...[
                    Expanded(
                      flex: 2,
                      child: SizedBox(
                        height: 52,
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppColors.textBody,
                            side: const BorderSide(color: AppColors.borderGray),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14)),
                          ),
                          onPressed: loading ? null : onCancel,
                          child: const Text('إلغاء',
                              style: TextStyle(
                                  fontWeight: FontWeight.w700, fontSize: 15)),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                  ],
                  Expanded(
                    flex: 3,
                    child: SizedBox(
                      height: 52,
                      child: FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.goldPrimary,
                          disabledBackgroundColor:
                              AppColors.goldPrimary.withValues(alpha: 0.6),
                          foregroundColor: AppColors.navyDark,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: loading ? null : onPressed,
                        child: loading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: AppColors.navyDark),
                              )
                            : Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(icon, size: 20),
                                  const SizedBox(width: 8),
                                  Text(label,
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16)),
                                ],
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  نافذة إدخال رقم (عدد الأيام / الأشهر)
// ─────────────────────────────────────────────
Future<int?> showNumberInputDialog(
  BuildContext context, {
  required String title,
  String? hint,
  int? initial,
  String? unit,
}) {
  final controller = TextEditingController(text: initial?.toString() ?? '');
  String? error;

  return showDialog<int>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDS) {
        void submit() {
          final v = int.tryParse(controller.text.trim());
          if (v == null || v <= 0) {
            setDS(() => error = 'أدخل رقماً صحيحاً أكبر من صفر');
            return;
          }
          Navigator.pop(ctx, v);
        }

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            backgroundColor: AppColors.whiteCard,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 380),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(title,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 17,
                            fontWeight: FontWeight.w800)),
                    const SizedBox(height: 16),
                    TextField(
                      controller: controller,
                      autofocus: true,
                      keyboardType: TextInputType.number,
                      textAlign: TextAlign.center,
                      onSubmitted: (_) => submit(),
                      style: const TextStyle(
                          fontSize: 24, fontWeight: FontWeight.w800),
                      decoration: appInputDecoration(
                        label: '',
                        hint: hint,
                        suffixText: unit,
                      ).copyWith(errorText: error),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء',
                                style: TextStyle(color: AppColors.textSub)),
                          ),
                        ),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.navyDark,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: submit,
                            child: const Text('تأكيد',
                                style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    ),
  );
}

// ─────────────────────────────────────────────
//  منتقي التاريخ الهجري
// ─────────────────────────────────────────────
Future<HijriCalendar?> showHijriPicker(
  BuildContext context, {
  HijriCalendar? initial,
}) {
  final init = initial ?? HijriCalendar.now();
  int year = init.hYear;
  int month = init.hMonth;
  int day = init.hDay;

  return showDialog<HijriCalendar>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDS) {
        final days = hijriDaysInMonth(year, month);
        if (day > days) day = days;

        void shift(int delta) => setDS(() {
              month += delta;
              if (month > 12) {
                month = 1;
                year++;
              } else if (month < 1) {
                month = 12;
                year--;
              }
            });

        return Directionality(
          textDirection: TextDirection.rtl,
          child: Dialog(
            backgroundColor: AppColors.whiteCard,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // رأس نيلي بالتاريخ المختار
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
                    color: AppColors.navyDark,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('التاريخ الهجري',
                            style:
                                TextStyle(color: Colors.white60, fontSize: 12)),
                        const SizedBox(height: 4),
                        Text('$day ${hijriMonthNames[month - 1]} $year هـ',
                            style: const TextStyle(
                                color: AppColors.goldAccent,
                                fontSize: 22,
                                fontWeight: FontWeight.w800)),
                      ],
                    ),
                  ),
                  // تنقل بين الأشهر
                  Padding(
                    padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
                    child: Row(
                      children: [
                        IconButton(
                          onPressed: () => shift(-1),
                          icon: const Icon(Icons.chevron_right_rounded),
                        ),
                        Expanded(
                          child: Text(
                            '${hijriMonthNames[month - 1]} $year',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                                fontWeight: FontWeight.w800, fontSize: 15),
                          ),
                        ),
                        IconButton(
                          onPressed: () => shift(1),
                          icon: const Icon(Icons.chevron_left_rounded),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      itemCount: days,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: 7,
                        mainAxisSpacing: 6,
                        crossAxisSpacing: 6,
                      ),
                      itemBuilder: (_, i) {
                        final d = i + 1;
                        final sel = d == day;
                        return InkWell(
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setDS(() => day = d),
                          child: Container(
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: sel
                                  ? AppColors.goldPrimary
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('$d',
                                style: TextStyle(
                                  color: sel
                                      ? AppColors.navyDark
                                      : AppColors.textDark,
                                  fontWeight:
                                      sel ? FontWeight.w900 : FontWeight.w500,
                                )),
                          ),
                        );
                      },
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                    child: Row(
                      children: [
                        Expanded(
                          child: TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء',
                                style: TextStyle(color: AppColors.textSub)),
                          ),
                        ),
                        Expanded(
                          child: FilledButton(
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.navyDark,
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12)),
                            ),
                            onPressed: () => Navigator.pop(
                              ctx,
                              HijriCalendar()
                                ..hDay = day
                                ..hMonth = month
                                ..hYear = year,
                            ),
                            child: const Text('اختيار',
                                style: TextStyle(fontWeight: FontWeight.w800)),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}
