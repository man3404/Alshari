import 'dart:async';

import 'package:flutter/services.dart';

/// يرصد أي نشاط للمستخدم في كل صفحات التطبيق
/// (لمس، تمرير، كتابة بلوحة مفاتيح خارجية) وليس الصفحة الرئيسية فقط
class ActivityTracker {
  ActivityTracker._();

  static final StreamController<void> _controller =
      StreamController<void>.broadcast();

  static Stream<void> get onActivity => _controller.stream;

  static DateTime _lastPing = DateTime.fromMillisecondsSinceEpoch(0);
  static bool _keyboardHooked = false;

  /// يُستدعى مع كل لمسة (مع تقليل التكرار لمرة كل ثانية)
  static void ping() {
    final now = DateTime.now();
    if (now.difference(_lastPing) < const Duration(seconds: 1)) return;
    _lastPing = now;
    _controller.add(null);
  }

  /// رصد لوحة المفاتيح (الويب / الكمبيوتر / لوحة مفاتيح خارجية)
  static void init() {
    if (_keyboardHooked) return;
    _keyboardHooked = true;
    HardwareKeyboard.instance.addHandler((event) {
      ping();
      return false; // لا نمنع وصول الضغطة للحقول
    });
  }
}
