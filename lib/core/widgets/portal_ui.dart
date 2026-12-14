import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';

/// ═════════════════════════════════════════════════════════════
///  مكوّنات واجهات البوابات — صفحة الترحيب، صفحات الدخول،
///  لوحة تحكم المالك، بوابة المستأجر، بوابة مزود الخدمة.
///  تصميم موحّد: رأس كحلي + جسم أبيض + بطاقات بحدود ناعمة + أيقونات إيموجي
/// ═════════════════════════════════════════════════════════════

/// أقصى عرض لمحتوى صفحات الدخول على الشاشات العريضة
const double kPortalFormWidth = 520;

/// إيموجي كأيقونة
class EmojiIcon extends StatelessWidget {
  const EmojiIcon(this.emoji, {super.key, this.size = 30});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Text(
      emoji,
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
      style: TextStyle(
        fontSize: size,
        fontFamilyFallback: const [
          'Apple Color Emoji',
          'Segoe UI Emoji',
          'Noto Color Emoji',
        ],
      ),
    );
  }
}

/// إيموجي داخل مربع بخلفية زرقاء فاتحة (بطاقات صفحة الترحيب)
class EmojiBox extends StatelessWidget {
  const EmojiBox(this.emoji, {super.key, this.size = 56});

  final String emoji;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.softBlue,
        borderRadius: BorderRadius.circular(size * 0.25),
      ),
      child: EmojiIcon(emoji, size: size * 0.46),
    );
  }
}

/// يحدّ عرض المحتوى ويوسّطه أفقياً
class _Centered extends StatelessWidget {
  // ignore: unused_element_parameter
  const _Centered({required this.child, this.maxWidth = kPortalFormWidth});

  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: SizedBox(width: double.infinity, child: child),
      ),
    );
  }
}

/// زر الرجوع (سهم إيموجي) أعلى رأس صفحات الدخول
class PortalBackButton extends StatelessWidget {
  const PortalBackButton({super.key});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'رجوع',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: () => Navigator.of(context).maybePop(),
          child: const Padding(
            padding: EdgeInsets.all(4),
            child: EmojiIcon('➡️', size: 24),
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
///  هيكل صفحات الدخول: رأس كحلي (رجوع + عنوان + وصف) ثم نموذج أبيض
/// ─────────────────────────────────────────────────────────────
class PortalAuthScaffold extends StatelessWidget {
  const PortalAuthScaffold({
    super.key,
    required this.title,
    required this.subtitle,
    required this.children,
    this.showBack = true,
  });

  final String title;
  final String subtitle;
  final List<Widget> children;
  final bool showBack;

  @override
  Widget build(BuildContext context) {
    final canPop = showBack && Navigator.of(context).canPop();
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light
            .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: Colors.white,
          body: SingleChildScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: AppColors.navyDark,
                  child: SafeArea(
                    bottom: false,
                    child: _Centered(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(24, 16, 24, 30),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (canPop) ...[
                              const PortalBackButton(),
                              const SizedBox(height: 10),
                            ] else
                              const SizedBox(height: 14),
                            Text(
                              title,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 25,
                                fontWeight: FontWeight.w800,
                                height: 1.35,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              subtitle,
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.9),
                                fontSize: 16,
                                fontWeight: FontWeight.w500,
                                height: 1.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                SafeArea(
                  top: false,
                  child: _Centered(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(24, 34, 24, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
///  هيكل لوحات التحكم: شريط كحلي (العنوان يمين + خروج يسار) وجسم أبيض
/// ─────────────────────────────────────────────────────────────
class PortalDashboardScaffold extends StatelessWidget {
  const PortalDashboardScaffold({
    super.key,
    required this.title,
    required this.onLogout,
    required this.body,
    this.actions = const [],
    this.header,
  });

  final String title;
  final VoidCallback onLogout;
  final Widget body;

  /// محتوى إضافي داخل الشريط الكحلي أسفل العنوان (الترحيب بالمستخدم)
  final Widget? header;

  /// أزرار إضافية قبل زر الخروج (الإشعارات، القائمة...)
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: SystemUiOverlayStyle.light
            .copyWith(statusBarColor: Colors.transparent),
        child: Scaffold(
          backgroundColor: Colors.white,
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                color: AppColors.navyDark,
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: EdgeInsetsDirectional.fromSTEB(
                        20, 12, 14, header == null ? 14 : 22),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          height: 46,
                          child: Row(
                            children: [
                              Expanded(
                                child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  alignment: AlignmentDirectional.centerStart,
                                  child: Text(
                                    title,
                                    maxLines: 1,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 20,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                              ...actions,
                              const SizedBox(width: 6),
                              PortalExitButton(onPressed: onLogout),
                            ],
                          ),
                        ),
                        if (header != null)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(
                                top: 14, end: 6),
                            child: header!,
                          ),
                      ],
                    ),
                  ),
                ),
              ),
              Expanded(child: body),
            ],
          ),
        ),
      ),
    );
  }
}

/// الترحيب بالمستخدم داخل شريط لوحة التحكم:
/// مرحباً، الاسم ← التاريخ الميلادي والهجري ← سطر توجيهي ذهبي
class PortalGreeting extends StatelessWidget {
  const PortalGreeting({super.key, required this.name, this.hint});

  final String name;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final n = name.trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          n.isEmpty ? 'مرحباً بك' : 'مرحباً، $n',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 23,
            fontWeight: FontWeight.w900,
            height: 1.35,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          '${Fmt.weekDay(now)} ${Fmt.dateWithHijri(now)}',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.6),
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (hint != null) ...[
          const SizedBox(height: 10),
          Text(
            hint!,
            style: const TextStyle(
              color: AppColors.goldAccent,
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ],
    );
  }
}

/// زر "خروج" الشفاف في شريط لوحات التحكم
class PortalExitButton extends StatelessWidget {
  const PortalExitButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return TextButton(
      onPressed: onPressed,
      style: TextButton.styleFrom(
        backgroundColor: Colors.white.withValues(alpha: 0.16),
        foregroundColor: Colors.white,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        minimumSize: const Size(0, 36),
        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      child: const Text(
        'خروج',
        style: TextStyle(
          color: Colors.white,
          fontSize: 13.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// أيقونة بيضاء صغيرة لشريط لوحات التحكم (مع شارة عدد اختيارية)
class PortalBarIcon extends StatelessWidget {
  const PortalBarIcon({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.count = 0,
  });

  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final int count;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      icon: Stack(
        clipBehavior: Clip.none,
        children: [
          Icon(icon, color: Colors.white, size: 23),
          if (count > 0)
            PositionedDirectional(
              top: -6,
              end: -8,
              child: CountBadge(count),
            ),
        ],
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
///  حقل إدخال: عنوان فوق الحقل + حدود رمادية بزوايا دائرية
/// ─────────────────────────────────────────────────────────────
class PortalField extends StatelessWidget {
  const PortalField({
    super.key,
    required this.label,
    required this.controller,
    this.hint,
    this.keyboardType,
    this.obscure = false,
    this.suffix,
    this.textDirection,
    this.textAlign = TextAlign.start,
    this.inputFormatters,
    this.onSubmitted,
    this.onChanged,
    this.action,
    this.autofillHints,
    this.validator,
    this.focusNode,
    this.maxLength,
    this.autofocus = false,
    this.enabled = true,
    this.letterSpacing,
    this.helper,
  });

  final String label;
  final TextEditingController controller;
  final String? hint;
  final TextInputType? keyboardType;
  final bool obscure;
  final Widget? suffix;
  final TextDirection? textDirection;
  final TextAlign textAlign;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onSubmitted;
  final ValueChanged<String>? onChanged;
  final TextInputAction? action;
  final Iterable<String>? autofillHints;
  final FormFieldValidator<String>? validator;
  final FocusNode? focusNode;
  final int? maxLength;
  final bool autofocus;
  final bool enabled;
  final double? letterSpacing;

  /// سطر توضيحي تحت العنوان (اختياري)
  final String? helper;

  static OutlineInputBorder _border(Color color, [double width = 1]) =>
      OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: BorderSide(color: color, width: width),
      );

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: AppColors.navyDark,
            fontSize: 15.5,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (helper != null) ...[
          const SizedBox(height: 2),
          Text(
            helper!,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
          ),
        ],
        const SizedBox(height: 10),
        TextFormField(
          controller: controller,
          focusNode: focusNode,
          obscureText: obscure,
          keyboardType: keyboardType,
          textInputAction: action,
          onFieldSubmitted: onSubmitted,
          onChanged: onChanged,
          autofillHints: autofillHints,
          validator: validator,
          inputFormatters: inputFormatters,
          maxLength: maxLength,
          autofocus: autofocus,
          enabled: enabled,
          textDirection: textDirection,
          textAlign: textAlign,
          cursorColor: AppColors.navyDark,
          style: TextStyle(
            color: AppColors.textDark,
            fontSize: 16,
            fontWeight: FontWeight.w600,
            letterSpacing: letterSpacing,
          ),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: const TextStyle(
              color: Color(0xFF8A8A8A),
              fontSize: 15.5,
              fontWeight: FontWeight.w400,
              letterSpacing: 0,
            ),
            counterText: '',
            suffixIcon: suffix,
            filled: true,
            fillColor: Colors.white,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 18, vertical: 17),
            border: _border(AppColors.fieldBorder),
            enabledBorder: _border(AppColors.fieldBorder),
            disabledBorder: _border(AppColors.tileBorder),
            focusedBorder: _border(AppColors.navyDark, 1.6),
            errorBorder: _border(AppColors.danger),
            focusedErrorBorder: _border(AppColors.danger, 1.6),
            errorStyle: const TextStyle(
              color: AppColors.danger,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

/// زر أساسي كحلي بعرض كامل
class PortalButton extends StatelessWidget {
  const PortalButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.height = 56,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool loading;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      width: double.infinity,
      child: FilledButton(
        onPressed: loading ? null : onPressed,
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith((states) {
            if (states.contains(WidgetState.disabled)) {
              return AppColors.navyDark.withValues(alpha: loading ? 0.9 : 0.45);
            }
            if (states.contains(WidgetState.hovered) ||
                states.contains(WidgetState.pressed)) {
              return AppColors.navyHover;
            }
            return AppColors.navyDark;
          }),
          foregroundColor: WidgetStateProperty.all(Colors.white),
          overlayColor:
              WidgetStateProperty.all(Colors.white.withValues(alpha: 0.06)),
          elevation: WidgetStateProperty.all(0),
          shape: WidgetStateProperty.all(
            RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
        ),
        child: loading
            ? const SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  color: Colors.white,
                  strokeWidth: 2.4,
                ),
              )
            : Text(
                label,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                ),
              ),
      ),
    );
  }
}

/// سطر "سؤال + رابط" مثل: ليس لديك حساب؟ إنشاء حساب جديد
class PortalPromptLink extends StatelessWidget {
  const PortalPromptLink({
    super.key,
    required this.prompt,
    required this.link,
    required this.onTap,
  });

  final String prompt;
  final String link;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          '$prompt ',
          style: const TextStyle(color: AppColors.textMuted, fontSize: 14.5),
        ),
        PortalTextLink(link, onTap: onTap, fontSize: 14.5),
      ],
    );
  }
}

/// رابط نصي أزرق
class PortalTextLink extends StatelessWidget {
  const PortalTextLink(
    this.label, {
    super.key,
    required this.onTap,
    this.fontSize = 14,
    this.color = AppColors.link,
  });

  final String label;
  final VoidCallback? onTap;
  final double fontSize;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
          child: Text(
            label,
            style: TextStyle(
              color: onTap == null ? AppColors.textHint : color,
              fontSize: fontSize,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
    );
  }
}

/// ─────────────────────────────────────────────────────────────
///  بطاقة بيضاء قابلة للضغط — حدود ناعمة تتحول للأزرق عند التمرير/الضغط
/// ─────────────────────────────────────────────────────────────
class PortalCard extends StatefulWidget {
  const PortalCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = const EdgeInsets.all(16),
    this.radius = 18,
    this.borderColor = AppColors.tileBorder,
    this.borderWidth = 1.2,
    this.shadow = true,
    this.color = Colors.white,
  });

  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry padding;
  final double radius;
  final Color borderColor;
  final double borderWidth;
  final bool shadow;
  final Color color;

  @override
  State<PortalCard> createState() => _PortalCardState();
}

class _PortalCardState extends State<PortalCard> {
  bool _hover = false;
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final active = widget.onTap != null && (_hover || _pressed);
    final radius = BorderRadius.circular(widget.radius);
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: active ? AppColors.tileHoverBg : widget.color,
        borderRadius: radius,
        border: Border.all(
          color: active ? AppColors.tileHoverBorder : widget.borderColor,
          width: widget.borderWidth,
        ),
        boxShadow: widget.shadow
            ? const [
                BoxShadow(
                  color: Color(0x0F0D233A),
                  blurRadius: 16,
                  offset: Offset(0, 5),
                ),
              ]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: radius,
          onTap: widget.onTap,
          onHover: (h) => setState(() => _hover = h),
          onHighlightChanged: (h) => setState(() => _pressed = h),
          child: Padding(padding: widget.padding, child: widget.child),
        ),
      ),
    );
  }
}

/// بطاقة اختيار نوع الدخول (صفحة الترحيب)
class RoleOptionCard extends StatelessWidget {
  const RoleOptionCard({
    super.key,
    required this.emoji,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return PortalCard(
      onTap: onTap,
      borderColor: AppColors.borderGray,
      borderWidth: 1.5,
      shadow: false,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
      child: Row(
        children: [
          EmojiBox(emoji, size: 54),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.navyDark,
                    fontSize: 18.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: const TextStyle(
                    color: AppColors.textMuted,
                    fontSize: 13.5,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// بطاقة قسم في الشبكة (إيموجي + عنوان في المنتصف)
class PortalTile extends StatelessWidget {
  const PortalTile({
    super.key,
    required this.emoji,
    required this.title,
    required this.onTap,
    this.badge = 0,
    this.height = 124,
  });

  final String emoji;
  final String title;
  final VoidCallback onTap;
  final int badge;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: height,
      child: PortalCard(
        onTap: onTap,
        padding: const EdgeInsets.all(12),
        child: Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  EmojiIcon(emoji, size: 32),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AppColors.navyDark,
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
            if (badge > 0)
              PositionedDirectional(
                top: 0,
                end: 0,
                child: CountBadge(badge),
              ),
          ],
        ),
      ),
    );
  }
}

/// شبكة بطاقات الأقسام: عمودان على الجوال، 4 أعمدة على الشاشات العريضة
class PortalGrid extends StatelessWidget {
  const PortalGrid({super.key, required this.children, this.spacing = 16});

  final List<Widget> children;
  final double spacing;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final wide = c.maxWidth >= 860 ? 4 : 2;
      final cols = math.max(1, math.min(wide, children.length));
      // floor: يمنع انتقال آخر بطاقة لسطر جديد بسبب كسور البكسل
      final w = ((c.maxWidth - spacing * (cols - 1)) / cols).floorToDouble();
      return Wrap(
        spacing: spacing,
        runSpacing: spacing,
        children: [
          for (final child in children) SizedBox(width: w, child: child),
        ],
      );
    });
  }
}

/// بطاقة صف (إيموجي + عنوان + وصف) مثل "الطلبات المسجلة"
class PortalListCard extends StatelessWidget {
  const PortalListCard({
    super.key,
    required this.emoji,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.badge = 0,
    this.subtitleColor = AppColors.textMuted,
  });

  final String emoji;
  final String title;
  final String subtitle;
  final VoidCallback? onTap;
  final int badge;
  final Color subtitleColor;

  @override
  Widget build(BuildContext context) {
    return PortalCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: Row(
        children: [
          EmojiIcon(emoji, size: 30),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: AppColors.navyDark,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: TextStyle(color: subtitleColor, fontSize: 13.5),
                ),
              ],
            ),
          ),
          if (badge > 0) ...[
            const SizedBox(width: 10),
            CountBadge(badge),
          ],
        ],
      ),
    );
  }
}

/// صندوق تنبيه ناعم (لا توجد بيانات، قيد المراجعة...)
class PortalNotice extends StatelessWidget {
  const PortalNotice({
    super.key,
    required this.emoji,
    required this.title,
    this.message,
    this.action,
  });

  final String emoji;
  final String title;
  final String? message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.softBlue,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              EmojiIcon(emoji, size: 26),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        color: AppColors.textStrong,
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (message != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        message!,
                        style: const TextStyle(
                          color: AppColors.textMuted,
                          fontSize: 13.5,
                          height: 1.6,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (action != null) ...[
            const SizedBox(height: 16),
            action!,
          ],
        ],
      ),
    );
  }
}

/// رسالة سفلية بنمط البوابات
void showPortalSnack(BuildContext context, String message,
    {bool error = false}) {
  showAppSnack(
    context,
    message,
    color: error ? AppColors.danger : AppColors.navyDark,
  );
}

/// تأكيد تسجيل الخروج — ترجع true عند التأكيد
Future<bool> confirmPortalLogout(BuildContext context) => showConfirmDialog(
      context,
      title: 'تسجيل الخروج',
      message: 'هل تريد تسجيل الخروج؟',
      confirmLabel: 'خروج',
    );
