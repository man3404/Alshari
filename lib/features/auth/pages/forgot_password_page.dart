import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/services/phone_index.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/phone_utils.dart';
import 'package:liver/core/widgets/portal_ui.dart';

/// استعادة كلمة مرور المالك — رابط إعادة التعيين يصل للبريد
/// (يقبل البريد أو رقم الجوال المرتبط بالحساب)
class ForgotPasswordPage extends StatefulWidget {
  const ForgotPasswordPage({super.key});

  @override
  State<ForgotPasswordPage> createState() => _ForgotPasswordPageState();
}

class _ForgotPasswordPageState extends State<ForgotPasswordPage> {
  final _idController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;

  @override
  void dispose() {
    _idController.dispose();
    super.dispose();
  }

  String? _validate(String? value) {
    final v = PhoneUtils.latinDigits(value?.trim() ?? '');
    if (v.isEmpty) return 'أدخل البريد الإلكتروني أو رقم الجوال';
    if (v.contains('@')) {
      return RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(v)
          ? null
          : 'أدخل بريداً إلكترونياً صحيحاً';
    }
    return PhoneUtils.isValidMobile(v) ? null : 'أدخل رقم جوال صحيح (05xxxxxxxx)';
  }

  String _mapFirebaseError(FirebaseAuthException e) {
    switch (e.code) {
      case 'invalid-email':
        return 'صيغة البريد الإلكتروني غير صحيحة';
      case 'missing-email':
        return 'أدخل البريد الإلكتروني';
      case 'user-not-found':
        return 'لا يوجد حساب مرتبط بهذا البريد الإلكتروني';
      case 'too-many-requests':
        return 'تمت محاولات كثيرة، حاول مرة أخرى بعد قليل';
      case 'network-request-failed':
        return 'تعذر الاتصال بالإنترنت، تحقق من الشبكة ثم أعد المحاولة';
      default:
        return e.message ?? 'حدث خطأ أثناء إرسال رابط الاستعادة';
    }
  }

  Future<void> _resetPassword() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    setState(() => _isLoading = true);
    try {
      var email = PhoneUtils.latinDigits(_idController.text.trim());
      if (!email.contains('@')) {
        String? found;
        try {
          found = await PhoneIndex.emailFor(email);
        } catch (_) {}
        if (found == null) {
          if (mounted) {
            showPortalSnack(context,
                'لا يوجد حساب مرتبط برقم الجوال هذا، استخدم البريد الإلكتروني',
                error: true);
          }
          return;
        }
        email = found;
      }

      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      await _showSuccessDialog(email);
    } on FirebaseAuthException catch (e) {
      if (mounted) showPortalSnack(context, _mapFirebaseError(e), error: true);
    } catch (_) {
      if (mounted) {
        showPortalSnack(context, 'حدث خطأ غير متوقع، حاول مرة أخرى',
            error: true);
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _showSuccessDialog(String email) {
    return showDialog<void>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.white,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: const Column(
            children: [
              EmojiIcon('📩', size: 40),
              SizedBox(height: 12),
              Text(
                'تم إرسال الرابط',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: AppColors.navyDark,
                  fontWeight: FontWeight.w800,
                  fontSize: 20,
                ),
              ),
            ],
          ),
          content: Text(
            'أرسلنا رابط إعادة تعيين كلمة المرور إلى:\n$email\n\nإذا لم تجد الرسالة، تحقق من مجلد البريد غير الهام (Spam).',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: AppColors.textMuted,
              height: 1.7,
              fontSize: 14,
            ),
          ),
          actions: [
            PortalButton(
              label: 'العودة لتسجيل الدخول',
              height: 50,
              onPressed: () {
                Navigator.of(dialogContext).pop();
                Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PortalAuthScaffold(
      title: 'استعادة كلمة المرور',
      subtitle: 'سنرسل رابط إعادة التعيين إلى بريدك الإلكتروني',
      children: [
        Form(
          key: _formKey,
          child: PortalField(
            label: 'البريد الإلكتروني أو رقم الجوال',
            controller: _idController,
            hint: 'name@example.com أو 05xxxxxxxx',
            keyboardType: TextInputType.emailAddress,
            action: TextInputAction.done,
            autofillHints: const [AutofillHints.email],
            validator: _validate,
            onSubmitted: (_) => _isLoading ? null : _resetPassword(),
          ),
        ),
        const SizedBox(height: 30),
        PortalButton(
          label: 'إرسال رابط الاستعادة',
          loading: _isLoading,
          onPressed: _resetPassword,
        ),
        const SizedBox(height: 28),
        Center(
          child: PortalTextLink(
            'العودة لتسجيل الدخول',
            onTap: () => Navigator.of(context).maybePop(),
          ),
        ),
      ],
    );
  }
}
