import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'package:liver/core/services/phone_otp_service.dart';
import 'package:liver/core/services/portal_session.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/phone_utils.dart';
import 'package:liver/core/widgets/portal_ui.dart';

/// ═════════════════════════════════════════════════════════════
///  دخول المستأجر / مزود الخدمة برقم الجوال + رمز تحقق (OTP)
///  الخطوة 1: رقم الجوال ← إرسال الرمز
///  الخطوة 2: إدخال الرمز ← تسجيل الدخول
///  بعد الدخول يفتح AuthChecker البوابة المناسبة تلقائياً
/// ═════════════════════════════════════════════════════════════
class PhoneOtpLoginPage extends StatefulWidget {
  const PhoneOtpLoginPage({super.key, required this.role});

  final PortalRole role;

  @override
  State<PhoneOtpLoginPage> createState() => _PhoneOtpLoginPageState();
}

class _PhoneOtpLoginPageState extends State<PhoneOtpLoginPage> {
  static const int _resendSeconds = 60;

  final _phoneForm = GlobalKey<FormState>();
  final _phoneCtrl = TextEditingController();
  final _codeCtrl = TextEditingController();
  final _otp = PhoneOtpService();

  bool _sending = false;
  bool _verifying = false;
  bool _codeStep = false;
  bool _finished = false;
  String _phone = '';

  Timer? _timer;
  int _secondsLeft = 0;

  bool get _isTenant => widget.role == PortalRole.tenant;

  static final _digitsFormatter =
      FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹+ ]'));

  @override
  void dispose() {
    _timer?.cancel();
    _phoneCtrl.dispose();
    _codeCtrl.dispose();
    super.dispose();
  }

  void _snack(String msg) => showPortalSnack(context, msg, error: true);

  void _startTimer() {
    _timer?.cancel();
    setState(() => _secondsLeft = _resendSeconds);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted || _secondsLeft <= 1) t.cancel();
      if (mounted) setState(() => _secondsLeft--);
    });
  }

  /// تم الدخول → AuthChecker (الجذر) تحوّل للبوابة، نغلق صفحات الدخول فوقه
  void _done() {
    if (!mounted || _finished) return;
    _finished = true;
    Navigator.of(context).popUntil((route) => route.isFirst);
  }

  Future<void> _send({bool resend = false}) async {
    FocusScope.of(context).unfocus();
    if (!resend && !_phoneForm.currentState!.validate()) return;
    final phone = resend ? _phone : PhoneUtils.normalize(_phoneCtrl.text);

    setState(() => _sending = true);
    try {
      // تُحفظ قبل الدخول حتى يعرف AuthChecker أي بوابة يفتح
      await PortalSession.setRole(widget.role);
      final signedIn = await _otp.sendCode(phone, onAutoSignedIn: _done);
      if (!mounted) return;
      if (signedIn) {
        _done();
        return;
      }
      setState(() {
        _phone = phone;
        _codeStep = true;
      });
      _codeCtrl.clear();
      _startTimer();
      if (resend) {
        showPortalSnack(context, 'تم إرسال رمز جديد');
      }
    } catch (e) {
      if (mounted) {
        _snack(PhoneOtpService.errorMessage(e,
            fallback: 'تعذر إرسال رمز التحقق، حاول مرة أخرى'));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _verify() async {
    if (_verifying) return;
    final code = PhoneUtils.latinDigits(_codeCtrl.text.trim());
    if (!RegExp(r'^\d{6}$').hasMatch(code)) {
      _snack('أدخل رمز التحقق المكوّن من 6 أرقام');
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _verifying = true);
    try {
      await PortalSession.setRole(widget.role);
      await _otp.verify(code);
      _done();
    } catch (e) {
      if (mounted) {
        _snack(PhoneOtpService.errorMessage(e,
            fallback: 'تعذر التحقق من الرمز، حاول مرة أخرى'));
      }
    } finally {
      if (mounted) setState(() => _verifying = false);
    }
  }

  void _changeNumber() {
    _timer?.cancel();
    setState(() {
      _codeStep = false;
      _secondsLeft = 0;
    });
  }

  String get _countdown {
    final m = _secondsLeft ~/ 60, s = _secondsLeft % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return PortalAuthScaffold(
      title: _isTenant ? 'دخول المستأجر' : 'دخول مزود الخدمة',
      subtitle: _codeStep
          ? 'أدخل رمز التحقق المرسل إلى جوالك'
          : _isTenant
              ? 'التحقق عبر رقم الجوال المسجل في النظام'
              : 'التحقق عبر رقم الجوال المسجل للفنيين',
      children: _codeStep ? _codeStepChildren() : _phoneStepChildren(),
    );
  }

  // ─── الخطوة 1: رقم الجوال ───
  List<Widget> _phoneStepChildren() => [
        Form(
          key: _phoneForm,
          child: PortalField(
            label: _isTenant ? 'رقم الجوال المسجل بالنظام' : 'رقم الجوال المسجل',
            controller: _phoneCtrl,
            hint: '05xxxxxxxx',
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            maxLength: 16,
            inputFormatters: [_digitsFormatter],
            action: TextInputAction.done,
            autofillHints: const [AutofillHints.telephoneNumber],
            onSubmitted: (_) => _sending ? null : _send(),
            validator: (v) => PhoneUtils.isValidMobile(v ?? '')
                ? null
                : 'أدخل رقم جوال صحيح (05xxxxxxxx)',
          ),
        ),
        const SizedBox(height: 30),
        PortalButton(
          label: _isTenant ? 'إرسال رمز التحقق (OTP)' : 'إرسال رمز التحقق',
          loading: _sending,
          onPressed: _send,
        ),
        const SizedBox(height: 22),
        Text(
          _isTenant
              ? 'استخدم رقم الجوال المسجّل في عقد الإيجار'
              : 'غير مسجّل بعد؟ تحقّق من رقمك ثم أكمل ملفك التعريفي',
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textMuted, fontSize: 13),
        ),
      ];

  // ─── الخطوة 2: رمز التحقق ───
  List<Widget> _codeStepChildren() => [
        PortalField(
          label: 'رمز التحقق',
          helper: 'أرسلنا رمزاً من 6 أرقام إلى الرقم $_phone',
          controller: _codeCtrl,
          hint: '------',
          keyboardType: TextInputType.number,
          textDirection: TextDirection.ltr,
          textAlign: TextAlign.center,
          maxLength: 6,
          letterSpacing: 10,
          autofocus: true,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp(r'[0-9٠-٩۰-۹]')),
          ],
          autofillHints: const [AutofillHints.oneTimeCode],
          action: TextInputAction.done,
          onChanged: (v) {
            if (PhoneUtils.latinDigits(v).length == 6) _verify();
          },
          onSubmitted: (_) => _verify(),
        ),
        const SizedBox(height: 30),
        PortalButton(
          label: 'تأكيد الرمز والدخول',
          loading: _verifying,
          onPressed: _verify,
        ),
        const SizedBox(height: 18),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            PortalTextLink('تغيير رقم الجوال',
                onTap: _verifying ? null : _changeNumber),
            PortalTextLink(
              _secondsLeft > 0
                  ? 'إعادة الإرسال بعد $_countdown'
                  : 'إعادة إرسال الرمز',
              onTap: (_secondsLeft > 0 || _sending || _verifying)
                  ? null
                  : () => _send(resend: true),
            ),
          ],
        ),
      ];
}
