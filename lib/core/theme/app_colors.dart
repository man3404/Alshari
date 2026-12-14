import 'package:flutter/material.dart';

/// ألوان التطبيق الموحّدة (أبيض + كحلي + لمسة ذهبية)
class AppColors {
  AppColors._();

  // ذهبي
  static const goldPrimary = Color(0xFFCB9F2B);
  static const goldDark = Color(0xFF8A6A10);
  static const goldText = Color(0xFF7A5500);
  static const goldAccent = Color(0xFFD4AF37);

  // كحلي داكن (اللون الأساسي للهوية)
  static const navyDark = Color(0xFF0D233A);

  // خلفيات
  static const whiteBg = Color(0xFFF4F6F9);
  static const whiteCard = Color(0xFFFFFFFF);
  static const surfaceGray = Color(0xFFF0F0F0);
  static const fieldBg = Color(0xFFF0F0F0);

  // حدود
  static const borderGray = Color(0xFFE0E0E0);
  static const borderLight = Color(0xFFDDDDDD);

  // نصوص
  static const textDark = Color(0xFF111111);
  static const textBody = Color(0xFF444444);
  static const textSub = Color(0xFF777777);
  static const textSubDark = Color(0xFF666666);
  static const textHint = Color(0xFF999999);

  // التنقل
  static const navBg = Color(0xFF0D233A);

  // ─── واجهات البوابات (الترحيب، الدخول، لوحات التحكم) ───
  /// كحلي أفتح قليلاً (تمرير الماوس على الأزرار)
  static const navyHover = Color(0xFF19416A);

  /// نهاية تدرّج رأس صفحة الترحيب
  static const navyGradientEnd = Color(0xFF1E3C72);

  /// الروابط النصية (إنشاء حساب جديد...)
  static const link = Color(0xFF2A69AC);

  /// حدود حقول الإدخال
  static const fieldBorder = Color(0xFFCCCCCC);

  /// حدود بطاقات الأقسام
  static const tileBorder = Color(0xFFEEF2F5);

  /// حدود البطاقة عند التمرير/الضغط
  static const tileHoverBorder = Color(0xFF87ABD0);
  static const tileHoverBg = Color(0xFFF7FAFD);

  /// خلفية مربعات الأيقونات ولوحة الحالة
  static const softBlue = Color(0xFFF0F4F8);

  static const textStrong = Color(0xFF333333);
  static const textMuted = Color(0xFF777777);

  /// أخضر الحالة "متاح"
  static const success = Color(0xFF2ECC71);
  static const danger = Color(0xFFB42318);
}
