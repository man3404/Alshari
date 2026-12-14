import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:local_auth/local_auth.dart';

import 'package:liver/core/services/biometric_login.dart';
import 'package:liver/core/theme/app_colors.dart';

/// قفل التطبيق بالبصمة.
/// تُعرض داخل AuthChecker ولا تستبدله؛ عند النجاح تستدعي [onUnlocked]
/// فيبقى AuthChecker مراقباً لحالة الدخول (الحظر / تسجيل الخروج).
class BiometricPage extends StatefulWidget {
  const BiometricPage({super.key, required this.onUnlocked});

  final VoidCallback onUnlocked;

  @override
  State<BiometricPage> createState() => _BiometricPageState();
}

class _BiometricPageState extends State<BiometricPage> {
  final LocalAuthentication _auth = LocalAuthentication();

  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    // طلب البصمة تلقائياً عند فتح الصفحة
    WidgetsBinding.instance.addPostFrameCallback((_) => _authenticate());
  }

  Future<void> _authenticate() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });

    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) {
        // الجهاز لا يدعم أي قفل (لا بصمة ولا رمز) → لا يمكن التحقق
        widget.onUnlocked();
        return;
      }

      final ok = await _auth.authenticate(
        localizedReason: 'تحقق من هويتك لفتح Livora',
        options: const AuthenticationOptions(
          // يسمح برمز الجهاز إذا تعذرت البصمة بدل أن يُحبس المستخدم
          biometricOnly: false,
          stickyAuth: true,
        ),
      );

      if (!mounted) return;
      if (ok) {
        widget.onUnlocked();
      } else {
        setState(() => _error = 'لم يتم التحقق، حاول مرة أخرى');
      }
    } catch (e) {
      debugPrint('Biometric error: $e');
      if (mounted) setState(() => _error = 'تعذر التحقق بالبصمة');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _useAnotherAccount() async {
    // حساب آخر → نلغي الدخول بالبصمة للحساب الحالي
    await BiometricLogin.clear();
    // AuthChecker ينتقل لصفحة الدخول تلقائياً بعد تسجيل الخروج
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navyDark,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(26),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.goldPrimary.withValues(alpha: 0.10),
                      border: Border.all(
                        color: AppColors.goldPrimary.withValues(alpha: 0.6),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(Icons.fingerprint_rounded,
                        color: AppColors.goldPrimary, size: 84),
                  ),
                  const SizedBox(height: 28),
                  const Text(
                    'التطبيق مقفل',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    FirebaseAuth.instance.currentUser?.email ??
                        'قم بتأكيد هويتك للمتابعة',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 15),
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 16),
                    Text(_error!,
                        style: const TextStyle(
                            color: Color(0xFFFCA5A5),
                            fontWeight: FontWeight.w700)),
                  ],
                  const SizedBox(height: 36),
                  SizedBox(
                    width: double.infinity,
                    height: 54,
                    child: FilledButton.icon(
                      onPressed: _busy ? null : _authenticate,
                      style: FilledButton.styleFrom(
                        backgroundColor: AppColors.goldPrimary,
                        foregroundColor: AppColors.navyDark,
                        disabledBackgroundColor:
                            AppColors.goldPrimary.withValues(alpha: 0.4),
                        shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16)),
                      ),
                      icon: _busy
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                  strokeWidth: 2, color: AppColors.navyDark),
                            )
                          : const Icon(Icons.fingerprint_rounded),
                      label: const Text('فتح بالبصمة',
                          style: TextStyle(
                              fontSize: 16, fontWeight: FontWeight.w800)),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextButton(
                    onPressed: _busy ? null : _useAnotherAccount,
                    child: const Text(
                      'استخدام حساب آخر',
                      style: TextStyle(
                          color: Colors.white70, fontWeight: FontWeight.w700),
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
