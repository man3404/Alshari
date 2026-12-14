import 'package:flutter/material.dart';

/// مساعد التصميم المتجاوب (كان داخل home_page.dart سابقاً)
/// جوال < 600 ≤ تابلت < 1100 ≤ حاسوب
class Responsive {
  Responsive._();

  static double width(BuildContext context, {double factor = 1.0}) =>
      MediaQuery.sizeOf(context).width * factor;

  static double height(BuildContext context, {double factor = 1.0}) =>
      MediaQuery.sizeOf(context).height * factor;

  static double fontSize(BuildContext context, double size) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(0.8, 1.3);
    return size * scale;
  }

  static double padding(BuildContext context,
      {double small = 12, double medium = 18, double large = 24}) {
    final w = MediaQuery.sizeOf(context).width;
    return w < 600
        ? small
        : w < 900
            ? medium
            : large;
  }

  static double iconSize(BuildContext context,
      {double small = 24, double medium = 32, double large = 40}) {
    final w = MediaQuery.sizeOf(context).width;
    return w < 600
        ? small
        : w < 900
            ? medium
            : large;
  }

  static bool isMobile(BuildContext context) =>
      MediaQuery.sizeOf(context).width < 600;

  static bool isTablet(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 600;

  static bool isDesktop(BuildContext context) =>
      MediaQuery.sizeOf(context).width >= 1100;
}
