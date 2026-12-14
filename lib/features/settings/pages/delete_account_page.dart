import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';

/// صفحة حذف الحساب (إلزامية لنشر التطبيق على Google Play)
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  static const _red = Color(0xFFDC2626);

  final _passwordCtrl = TextEditingController();
  bool _confirmed = false;
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null || user.email == null) return;

    if (_passwordCtrl.text.isEmpty) {
      setState(() => _error = 'أدخل كلمة المرور للتأكيد');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      // 1) إعادة التحقق (Firebase يشترط دخولاً حديثاً لحذف الحساب)
      final credential = EmailAuthProvider.credential(
        email: user.email!,
        password: _passwordCtrl.text,
      );
      await user.reauthenticateWithCredential(credential);

      // 2) تسجيل طلب حذف البيانات لتنفيذه من الإدارة / Cloud Function
      await AppDb.instance
          .collection('deletion_requests')
          .doc(user.uid)
          .set({
        'uid': user.uid,
        'email': user.email,
        'requestedAt': FieldValue.serverTimestamp(),
        'source': 'app',
        'status': 'pending',
      });

      // 3) حذف حساب الدخول
      await user.delete();

      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      // الصفحة داخل تبويب → نرجع على مستوى الجذر (AuthChecker يعرض صفحة الدخول)
      Navigator.of(context, rootNavigator: true)
          .popUntil((route) => route.isFirst);
      messenger.showSnackBar(
        const SnackBar(content: Text('تم حذف حسابك بنجاح')),
      );
    } on FirebaseAuthException catch (e) {
      setState(() {
        _error = switch (e.code) {
          'wrong-password' || 'invalid-credential' => 'كلمة المرور غير صحيحة',
          'too-many-requests' => 'محاولات كثيرة، حاول لاحقاً',
          'network-request-failed' => 'تحقق من اتصالك بالإنترنت',
          _ => 'حدث خطأ: ${e.message}',
        };
      });
    } catch (e) {
      setState(() => _error = 'حدث خطأ غير متوقع، حاول مرة أخرى');
      debugPrint('❌ Delete account error: $e');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.whiteBg,
      appBar: AppBar(
        backgroundColor: AppColors.navyDark,
        foregroundColor: Colors.white,
        centerTitle: true,
        title: const Text('حذف الحساب',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AppColors.whiteCard,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: _red.withValues(alpha: 0.25)),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.navyDark.withValues(alpha: 0.06),
                      blurRadius: 24,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        size: 56, color: _red),
                    const SizedBox(height: 16),
                    const Text(
                      'هل أنت متأكد من حذف حسابك؟',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                          color: AppColors.textDark,
                          fontSize: 20,
                          fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'عند حذف الحساب:\n'
                      '• لن تتمكن من تسجيل الدخول مرة أخرى بهذا الحساب.\n'
                      '• سيتم حذف بياناتك (العقارات، المستأجرين، العقود، الدفعات) نهائياً خلال 30 يوماً.\n'
                      '• لا يمكن استرجاع البيانات بعد الحذف.\n'
                      '• لا يتم استرداد مبلغ الاشتراك المتبقي.',
                      style: TextStyle(color: AppColors.textBody, height: 1.9),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      '💡 ننصحك بتصدير بياناتك إلى Excel قبل الحذف.',
                      style: TextStyle(
                          color: AppColors.goldText,
                          fontSize: 13,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 20),
                    TextField(
                      controller: _passwordCtrl,
                      obscureText: _obscure,
                      enabled: !_loading,
                      style: const TextStyle(color: AppColors.textDark),
                      decoration: InputDecoration(
                        labelText: 'كلمة المرور',
                        labelStyle: const TextStyle(color: AppColors.textSub),
                        prefixIcon: const Icon(Icons.lock_outline,
                            color: AppColors.textSub),
                        suffixIcon: IconButton(
                          icon: Icon(
                              _obscure
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: AppColors.textSub),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                        filled: true,
                        fillColor: AppColors.surfaceGray,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                    const SizedBox(height: 12),
                    CheckboxListTile(
                      value: _confirmed,
                      onChanged: _loading
                          ? null
                          : (v) => setState(() => _confirmed = v ?? false),
                      activeColor: _red,
                      contentPadding: EdgeInsets.zero,
                      controlAffinity: ListTileControlAffinity.leading,
                      title: const Text(
                          'أفهم أن الحذف نهائي ولا يمكن التراجع عنه',
                          style:
                              TextStyle(color: AppColors.textBody, fontSize: 14)),
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 8),
                      Text(_error!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: _red, fontWeight: FontWeight.w700)),
                    ],
                    const SizedBox(height: 20),
                    SizedBox(
                      height: 50,
                      child: FilledButton(
                        onPressed: (_confirmed && !_loading) ? _delete : null,
                        style: FilledButton.styleFrom(
                          backgroundColor: _red,
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                        child: _loading
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white))
                            : const Text('حذف الحساب نهائياً',
                                style: TextStyle(fontSize: 16)),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
