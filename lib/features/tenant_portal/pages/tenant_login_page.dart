import 'package:flutter/material.dart';

import 'package:liver/core/services/portal_session.dart';
import 'package:liver/features/auth/pages/phone_otp_login_page.dart';

/// دخول المستأجر: رقم الجوال المسجّل في العقد + رمز تحقق (OTP)
/// بعد التحقق تُفتح "بوابة المستأجر" وتُجلب عقوده برقمه الموثّق فقط
class TenantLoginPage extends StatelessWidget {
  const TenantLoginPage({super.key});

  @override
  Widget build(BuildContext context) =>
      const PhoneOtpLoginPage(role: PortalRole.tenant);
}
