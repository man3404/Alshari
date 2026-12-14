import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/services/phone_index.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/phone_utils.dart';
import 'package:liver/core/widgets/portal_ui.dart';

/// ═════════════════════════════════════════════════════════════
///  إنشاء حساب مالك / مكتب — اشتراك تجريبي 3 أشهر
///  رقم الجوال يُحفظ ويُفهرس ليتمكن المالك من الدخول به
/// ═════════════════════════════════════════════════════════════
class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  final _phoneController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  void _snack(String msg, {bool error = true}) =>
      showPortalSnack(context, msg, error: error);

  String? _required(String? v) =>
      (v == null || v.trim().isEmpty) ? 'هذا الحقل مطلوب' : null;

  /// نهاية الاشتراك: 3 أشهر فعلية (وليس 90 يوماً)
  static DateTime _subscriptionEnd(DateTime now) {
    final targetMonth = DateTime(now.year, now.month + 3, 1);
    final lastDayOfTarget =
        DateTime(targetMonth.year, targetMonth.month + 1, 0).day;
    return DateTime(
      targetMonth.year,
      targetMonth.month,
      now.day > lastDayOfTarget ? lastDayOfTarget : now.day,
      now.hour,
      now.minute,
      now.second,
    );
  }

  Future<void> _signUp() async {
    FocusScope.of(context).unfocus();
    if (!_formKey.currentState!.validate()) return;

    final name = _nameController.text.trim();
    final phone = PhoneUtils.normalize(_phoneController.text);
    final email = _emailController.text.trim();
    final password = _passwordController.text.trim();

    setState(() => _isLoading = true);
    try {
      if (await PhoneIndex.isTaken(phone)) {
        _snack('رقم الجوال مسجّل لحساب آخر');
        return;
      }

      final cred = await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      final uid = cred.user!.uid;
      final now = DateTime.now();

      await AppDb.instance.collection('users').doc(uid).set({
        'name': name,
        'email': email,
        'phone': phone,
        'role': 'user',
        'isBlocked': false,
        'createdAt': FieldValue.serverTimestamp(),
        'lastLogin': FieldValue.serverTimestamp(),
        // حقول الاشتراك التلقائي
        'subscriptionPlan': 'quarterly', // 3 أشهر
        'subscriptionStatus': 'active',
        'subscriptionStart': Timestamp.fromDate(now),
        'subscriptionEnd': Timestamp.fromDate(_subscriptionEnd(now)),
      });

      await PhoneIndex.save(phone: phone, email: email, uid: uid);
      await cred.user!.updateDisplayName(name);
      await FirebaseAuth.instance.signOut();

      if (!mounted) return;
      _snack('تم إنشاء الحساب بنجاح ✓ (اشتراك 3 أشهر)', error: false);
      Navigator.pop(context);
    } on FirebaseAuthException catch (e) {
      _snack(switch (e.code) {
        'email-already-in-use' => 'البريد الإلكتروني مستخدم لحساب آخر',
        'invalid-email' => 'صيغة البريد الإلكتروني غير صحيحة',
        'weak-password' => 'كلمة المرور ضعيفة (6 أحرف على الأقل)',
        'network-request-failed' => 'تحقق من اتصالك بالإنترنت',
        _ => e.message ?? 'حدث خطأ، حاول مرة أخرى',
      });
    } catch (e) {
      debugPrint('❌ signUp error: $e');
      _snack('حدث خطأ، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Widget _eye(bool obscure, VoidCallback onTap) => IconButton(
        tooltip: obscure ? 'إظهار' : 'إخفاء',
        icon: Icon(
          obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          color: AppColors.textHint,
          size: 20,
        ),
        onPressed: onTap,
      );

  @override
  Widget build(BuildContext context) {
    return PortalAuthScaffold(
      title: 'إنشاء حساب جديد',
      subtitle: 'أنشئ حسابك وابدأ بإدارة عقاراتك بسهولة',
      children: [
        Form(
          key: _formKey,
          child: AutofillGroup(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PortalField(
                  label: 'الاسم الكامل',
                  controller: _nameController,
                  hint: 'اسم المالك أو المكتب',
                  action: TextInputAction.next,
                  autofillHints: const [AutofillHints.name],
                  validator: _required,
                ),
                const SizedBox(height: 20),
                PortalField(
                  label: 'رقم الجوال',
                  controller: _phoneController,
                  hint: '05xxxxxxxx',
                  keyboardType: TextInputType.phone,
                  textDirection: TextDirection.ltr,
                  action: TextInputAction.next,
                  autofillHints: const [AutofillHints.telephoneNumber],
                  validator: (v) => PhoneUtils.isValidMobile(v ?? '')
                      ? null
                      : 'أدخل رقم جوال صحيح (05xxxxxxxx)',
                ),
                const SizedBox(height: 20),
                PortalField(
                  label: 'البريد الإلكتروني',
                  controller: _emailController,
                  hint: 'name@example.com',
                  keyboardType: TextInputType.emailAddress,
                  textDirection: TextDirection.ltr,
                  action: TextInputAction.next,
                  autofillHints: const [AutofillHints.email],
                  validator: (v) => RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$')
                          .hasMatch((v ?? '').trim())
                      ? null
                      : 'أدخل بريداً إلكترونياً صحيحاً',
                ),
                const SizedBox(height: 20),
                PortalField(
                  label: 'كلمة المرور',
                  controller: _passwordController,
                  hint: '••••••••',
                  obscure: _obscurePassword,
                  action: TextInputAction.next,
                  autofillHints: const [AutofillHints.newPassword],
                  suffix: _eye(_obscurePassword,
                      () => setState(() => _obscurePassword = !_obscurePassword)),
                  validator: (v) => (v ?? '').trim().length < 6
                      ? 'كلمة المرور 6 أحرف على الأقل'
                      : null,
                ),
                const SizedBox(height: 20),
                PortalField(
                  label: 'تأكيد كلمة المرور',
                  controller: _confirmPasswordController,
                  hint: '••••••••',
                  obscure: _obscureConfirmPassword,
                  action: TextInputAction.done,
                  onSubmitted: (_) => _isLoading ? null : _signUp(),
                  suffix: _eye(
                      _obscureConfirmPassword,
                      () => setState(() =>
                          _obscureConfirmPassword = !_obscureConfirmPassword)),
                  validator: (v) => (v ?? '') != _passwordController.text
                      ? 'كلمات المرور غير متطابقة'
                      : null,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 30),
        PortalButton(
          label: 'إنشاء الحساب',
          loading: _isLoading,
          onPressed: _signUp,
        ),
        const SizedBox(height: 32),
        PortalPromptLink(
          prompt: 'لديك حساب بالفعل؟',
          link: 'تسجيل الدخول',
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}
