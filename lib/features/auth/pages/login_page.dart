import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:liver/core/services/biometric_login.dart';
import 'package:liver/core/services/notification_service.dart';
import 'package:liver/core/services/phone_index.dart';
import 'package:liver/core/services/portal_session.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/phone_utils.dart';
import 'package:liver/core/widgets/portal_ui.dart';
import 'package:liver/features/auth/pages/forgot_password_page.dart';
import 'package:liver/features/auth/pages/signup_page.dart';
import 'package:liver/main.dart' show AuthChecker;

/// ═════════════════════════════════════════════════════════════
///  تسجيل دخول المالك / المكتب — برقم الجوال أو البريد + كلمة المرور
///  بعد الدخول يرجع لـ AuthChecker (فحص الجهاز ← الحظر ← الاشتراك)
/// ═════════════════════════════════════════════════════════════
class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _idController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _isLoading = false;
  bool _obscurePassword = true;

  /// البريد المحفوظ للدخول بالبصمة (null = لا يظهر زر البصمة)
  String? _bioEmail;

  @override
  void initState() {
    super.initState();
    _resetUseAnother();
    _loadBiometric();
  }

  @override
  void dispose() {
    _idController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _resetUseAnother() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('useAnother', false);
  }

  Future<void> _loadBiometric() async {
    if (kIsWeb || !await BiometricLogin.isAvailable()) return;
    final email = await BiometricLogin.savedEmail();
    if (!mounted || email == null) return;
    setState(() {
      _bioEmail = email;
      if (_idController.text.isEmpty) _idController.text = email;
    });
  }

  void _snack(String msg, {bool error = true}) =>
      showPortalSnack(context, msg, error: error);

  /// ما يتم بعد أي دخول ناجح
  Future<void> _afterSignIn() async {
    // دخول المالك ينهي أي جلسة بوابة سابقة على نفس الجهاز
    await PortalSession.clear();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('useAnother', false);

    NotificationService().sendBackgroundNotifications().catchError((e) {
      debugPrint('❌ sendBackgroundNotifications: $e');
    });
    PhoneIndex.syncCurrentUser();

    if (!mounted) return;

    // ✅ الرجوع إلى AuthChecker ليفحص (الجهاز ← الحظر ← الاشتراك)
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AuthChecker()),
      (route) => false,
    );
  }

  /// البريد من المدخل: بريد كما هو، أو رقم جوال → البريد المرتبط به
  Future<String?> _resolveEmail(String input) async {
    final v = PhoneUtils.latinDigits(input.trim());
    if (v.contains('@')) return v;

    if (!PhoneUtils.isValidMobile(v)) {
      _snack('أدخل بريداً إلكترونياً أو رقم جوال صحيح (05xxxxxxxx)');
      return null;
    }
    try {
      final email = await PhoneIndex.emailFor(v);
      if (email == null) {
        _snack('لا يوجد حساب مرتبط برقم الجوال هذا، جرّب البريد الإلكتروني');
      }
      return email;
    } on FirebaseException catch (e) {
      _snack(e.code == 'permission-denied'
          ? 'الدخول برقم الجوال غير متاح حالياً، استخدم البريد الإلكتروني'
          : 'تعذر الاتصال، تحقق من الإنترنت');
      return null;
    }
  }

  Future<void> _signIn() async {
    FocusScope.of(context).unfocus();
    if (_idController.text.trim().isEmpty || _passwordController.text.isEmpty) {
      _snack('يرجى تعبئة جميع الحقول', error: false);
      return;
    }

    setState(() => _isLoading = true);
    try {
      final email = await _resolveEmail(_idController.text);
      if (email == null) return;
      final password = _passwordController.text.trim();

      BiometricLogin.markFreshLogin(email);
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      // حفظ البيانات للدخول بالبصمة لاحقاً (الجوال فقط)
      await BiometricLogin.save(email, password);

      await _afterSignIn();
    } on FirebaseAuthException catch (e) {
      BiometricLogin.clearFreshLogin();
      _snack(switch (e.code) {
        'invalid-credential' ||
        'wrong-password' ||
        'user-not-found' ||
        'invalid-email' =>
          'بيانات الدخول أو كلمة المرور غير صحيحة',
        'user-disabled' => 'هذا الحساب معطّل',
        'too-many-requests' => 'محاولات كثيرة، حاول بعد قليل',
        'network-request-failed' => 'تحقق من اتصالك بالإنترنت',
        _ => 'خطأ في تسجيل الدخول، تحقق من البيانات',
      });
    } catch (e) {
      BiometricLogin.clearFreshLogin();
      debugPrint('❌ signIn error: $e');
      _snack('خطأ في تسجيل الدخول، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _signInWithBiometric() async {
    if (_isLoading || _bioEmail == null) return;
    FocusScope.of(context).unfocus();

    (String, String)? creds;
    try {
      creds = await BiometricLogin.authenticate();
    } catch (e) {
      debugPrint('Biometric login error: $e');
      _snack('تعذر التحقق بالبصمة');
      return;
    }
    if (creds == null || !mounted) return;

    setState(() => _isLoading = true);
    try {
      BiometricLogin.markFreshLogin(creds.$1);
      await FirebaseAuth.instance.signInWithEmailAndPassword(
        email: creds.$1,
        password: creds.$2,
      );
      await _afterSignIn();
    } on FirebaseAuthException catch (e) {
      BiometricLogin.clearFreshLogin();
      if (e.code == 'invalid-credential' ||
          e.code == 'wrong-password' ||
          e.code == 'user-not-found') {
        // تغيّرت كلمة المرور → نلغي الدخول بالبصمة حتى يدخل بكلمة المرور الجديدة
        await BiometricLogin.clear();
        if (mounted) setState(() => _bioEmail = null);
        _snack('تغيّرت كلمة المرور، سجّل الدخول بكلمة المرور الجديدة');
      } else if (e.code == 'network-request-failed') {
        _snack('تحقق من اتصالك بالإنترنت');
      } else {
        _snack('خطأ في تسجيل الدخول، حاول مرة أخرى');
      }
    } catch (e) {
      BiometricLogin.clearFreshLogin();
      debugPrint('❌ biometric signIn error: $e');
      _snack('خطأ في تسجيل الدخول، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _push(Widget page) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));

  @override
  Widget build(BuildContext context) {
    return PortalAuthScaffold(
      title: 'تسجيل دخول المالك',
      subtitle: 'أدخل بياناتك للمتابعة',
      children: [
        AutofillGroup(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PortalField(
                label: 'رقم الجوال أو البريد الإلكتروني',
                controller: _idController,
                hint: 'name@example.com أو 05xxxxxxxx',
                keyboardType: TextInputType.emailAddress,
                action: TextInputAction.next,
                autofillHints: const [
                  AutofillHints.username,
                  AutofillHints.email,
                ],
              ),
              const SizedBox(height: 22),
              PortalField(
                label: 'كلمة المرور',
                controller: _passwordController,
                hint: '••••••••',
                obscure: _obscurePassword,
                action: TextInputAction.done,
                onSubmitted: (_) => _isLoading ? null : _signIn(),
                autofillHints: const [AutofillHints.password],
                suffix: IconButton(
                  tooltip: _obscurePassword ? 'إظهار' : 'إخفاء',
                  icon: Icon(
                    _obscurePassword
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: AppColors.textHint,
                    size: 20,
                  ),
                  onPressed: () =>
                      setState(() => _obscurePassword = !_obscurePassword),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: AlignmentDirectional.centerEnd,
          child: PortalTextLink(
            'نسيت كلمة المرور؟',
            fontSize: 13.5,
            onTap: () => _push(const ForgotPasswordPage()),
          ),
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            Expanded(
              child: PortalButton(
                label: 'تسجيل الدخول',
                loading: _isLoading,
                onPressed: _signIn,
              ),
            ),
            if (_bioEmail != null) ...[
              const SizedBox(width: 10),
              _biometricButton(),
            ],
          ],
        ),
        const SizedBox(height: 40),
        PortalPromptLink(
          prompt: 'ليس لديك حساب؟',
          link: 'إنشاء حساب جديد',
          onTap: () => _push(const SignUpPage()),
        ),
      ],
    );
  }

  Widget _biometricButton() {
    return Tooltip(
      message: 'الدخول بالبصمة',
      child: SizedBox(
        width: 56,
        height: 56,
        child: OutlinedButton(
          onPressed: _isLoading ? null : _signInWithBiometric,
          style: OutlinedButton.styleFrom(
            padding: EdgeInsets.zero,
            foregroundColor: AppColors.navyDark,
            backgroundColor: Colors.white,
            side: const BorderSide(color: AppColors.fieldBorder, width: 1.2),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
          ),
          child: const Icon(Icons.fingerprint_rounded, size: 30),
        ),
      ),
    );
  }
}
