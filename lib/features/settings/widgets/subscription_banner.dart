import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:liver/features/settings/pages/app_support_page.dart';

/// شريط تنبيه بقرب انتهاء الاشتراك يظهر أعلى الصفحة الرئيسية
/// - يظهر قبل 30 يوماً من الانتهاء
/// - اللون يتدرج: ذهبي (30-8 أيام) ← برتقالي (7-4) ← أحمر (3 أيام فأقل)
/// - يمكن إخفاؤه ليوم واحد، وفي آخر 3 أيام لا يمكن إخفاؤه
/// - في آخر 3 أيام تظهر نافذة تنبيه مرة واحدة يومياً
class SubscriptionBanner extends StatefulWidget {
  const SubscriptionBanner({super.key});

  static const int warnDays = 30;
  static const int criticalDays = 3;

  @override
  State<SubscriptionBanner> createState() => _SubscriptionBannerState();
}

class _SubscriptionBannerState extends State<SubscriptionBanner> {
  static const _dismissKey = 'sub_banner_dismissed_day';
  static const _dialogKey = 'sub_dialog_shown_day';

  bool _dismissedToday = false;
  bool _dialogChecked = false;

  String get _today {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  @override
  void initState() {
    super.initState();
    _loadDismissed();
  }

  Future<void> _loadDismissed() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _dismissedToday = prefs.getString(_dismissKey) == _today);
  }

  Future<void> _dismiss() async {
    setState(() => _dismissedToday = true);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_dismissKey, _today);
  }

  Future<void> _maybeShowDialog(int daysLeft, DateTime end) async {
    if (_dialogChecked) return;
    _dialogChecked = true;

    final prefs = await SharedPreferences.getInstance();
    if (prefs.getString(_dialogKey) == _today) return;
    await prefs.setString(_dialogKey, _today);

    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          icon: const Icon(Icons.warning_amber_rounded,
              color: Colors.redAccent, size: 48),
          title: const Text('اشتراكك على وشك الانتهاء'),
          content: Text(
            '${_daysText(daysLeft)}\nبتاريخ ${_fmt(end)}.\n\nبعد الانتهاء لن تتمكن من الوصول إلى بيانات عقاراتك حتى التجديد.',
            textAlign: TextAlign.center,
            style: const TextStyle(height: 1.8),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('لاحقاً')),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.redAccent),
              onPressed: () {
                Navigator.pop(ctx);
                _openSupport();
              },
              child: const Text('تجديد الاشتراك'),
            ),
          ],
        ),
      ),
    );
  }

  void _openSupport() {
    Navigator.push(
        context, MaterialPageRoute(builder: (_) => const AppSupportPage()));
  }

  String _fmt(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  String _daysText(int days) {
    if (days <= 0) return 'ينتهي اشتراكك اليوم';
    if (days == 1) return 'ينتهي اشتراكك غداً';
    if (days == 2) return 'ينتهي اشتراكك بعد يومين';
    if (days <= 10) return 'ينتهي اشتراكك بعد $days أيام';
    return 'ينتهي اشتراكك بعد $days يوماً';
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid == null) return const SizedBox.shrink();

    return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
      stream:
          AppDb.instance.collection('users').doc(uid).snapshots(),
      builder: (context, snapshot) {
        final data = snapshot.data?.data();
        final end = data?['subscriptionEnd'];
        if (end is! Timestamp || data?['subscriptionStatus'] != 'active') {
          return const SizedBox.shrink();
        }

        final endDate = end.toDate();
        final now = DateTime.now();
        final daysLeft = DateTime(endDate.year, endDate.month, endDate.day)
            .difference(DateTime(now.year, now.month, now.day))
            .inDays;

        if (daysLeft > SubscriptionBanner.warnDays || daysLeft < 0) {
          return const SizedBox.shrink();
        }

        final critical = daysLeft <= SubscriptionBanner.criticalDays;

        if (critical) {
          WidgetsBinding.instance
              .addPostFrameCallback((_) => _maybeShowDialog(daysLeft, endDate));
        } else if (_dismissedToday) {
          return const SizedBox.shrink();
        }

        final Color color = critical
            ? const Color(0xFFD32F2F)
            : daysLeft <= 7
                ? const Color(0xFFE67E22)
                : const Color(0xFFCB9F2B);

        final progress =
            1 - (daysLeft / SubscriptionBanner.warnDays).clamp(0.0, 1.0);

        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
          child: Container(
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: color.withValues(alpha: 0.45)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 8, 10),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: color.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          critical
                              ? Icons.warning_amber_rounded
                              : Icons.schedule_rounded,
                          color: color,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              _daysText(daysLeft),
                              style: TextStyle(
                                color: color,
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'تاريخ الانتهاء: ${_fmt(endDate)}',
                              style: const TextStyle(
                                  color: Color(0xFF777777), fontSize: 12.5),
                            ),
                          ],
                        ),
                      ),
                      TextButton(
                        onPressed: _openSupport,
                        style: TextButton.styleFrom(
                          foregroundColor: Colors.white,
                          backgroundColor: color,
                          padding: const EdgeInsets.symmetric(horizontal: 14),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10)),
                        ),
                        child: const Text('تجديد'),
                      ),
                      if (!critical)
                        IconButton(
                          tooltip: 'إخفاء لليوم',
                          onPressed: _dismiss,
                          icon: const Icon(Icons.close_rounded,
                              size: 20, color: Color(0xFF999999)),
                        ),
                    ],
                  ),
                ),
                LinearProgressIndicator(
                  value: progress,
                  minHeight: 3,
                  backgroundColor: color.withValues(alpha: 0.12),
                  valueColor: AlwaysStoppedAnimation(color),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
