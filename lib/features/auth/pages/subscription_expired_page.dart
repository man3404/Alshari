import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/services/access_service.dart';

class SubscriptionExpiredPage extends StatefulWidget {
  final AccessStatus status;
  final DateTime? subscriptionEnd;
  final Future<void> Function() onRetry;

  const SubscriptionExpiredPage({
    super.key,
    required this.status,
    required this.onRetry,
    this.subscriptionEnd,
  });

  @override
  State<SubscriptionExpiredPage> createState() =>
      _SubscriptionExpiredPageState();
}

class _SubscriptionExpiredPageState extends State<SubscriptionExpiredPage> {
  bool _loading = false;

  static const _bg = Color(0xff0f172a);
  static const _card = Color(0xff1e293b);

  String _fmt(DateTime d) =>
      '${d.year}/${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';

  ({IconData icon, Color color, String title, String message}) get _info {
    switch (widget.status) {
      case AccessStatus.blocked:
        return (
          icon: Icons.block_rounded,
          color: Colors.redAccent,
          title: 'تم إيقاف الحساب',
          message:
              'تم إيقاف حسابك من قبل الإدارة. يرجى التواصل مع الدعم الفني لمعرفة السبب.',
        );
      case AccessStatus.expired:
        return (
          icon: Icons.event_busy_rounded,
          color: Colors.orangeAccent,
          title: 'انتهى الاشتراك',
          message: widget.subscriptionEnd != null
              ? 'انتهى اشتراكك بتاريخ ${_fmt(widget.subscriptionEnd!)}. جدّد الاشتراك لمتابعة إدارة عقاراتك.'
              : 'انتهى اشتراكك. جدّد الاشتراك لمتابعة إدارة عقاراتك.',
        );
      case AccessStatus.inactive:
        return (
          icon: Icons.pause_circle_rounded,
          color: Colors.amber,
          title: 'الاشتراك موقوف',
          message:
              'اشتراكك غير مفعّل حالياً. يرجى التواصل مع الدعم الفني لتفعيله.',
        );
      default:
        return (
          icon: Icons.workspace_premium_rounded,
          color: Colors.lightBlueAccent,
          title: 'لا يوجد اشتراك',
          message:
              'حسابك لا يملك اشتراكاً فعالاً بعد. تواصل مع الدعم الفني لتفعيل الاشتراك.',
        );
    }
  }

  Future<void> _retry() async {
    setState(() => _loading = true);
    try {
      await widget.onRetry();
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _logout() async {
    await FirebaseAuth.instance.signOut();
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    final email = FirebaseAuth.instance.currentUser?.email;

    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Container(
                padding: const EdgeInsets.all(28),
                decoration: BoxDecoration(
                  color: _card,
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(color: info.color.withValues(alpha: 0.3)),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: info.color.withValues(alpha: 0.12),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(info.icon, size: 56, color: info.color),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      info.title,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      info.message,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                          color: Colors.white70, fontSize: 15, height: 1.7),
                    ),
                    if (email != null) ...[
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 14, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          email,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                              color: Colors.white54, fontSize: 13),
                        ),
                      ),
                    ],
                    const SizedBox(height: 28),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: FilledButton.icon(
                        onPressed: _loading ? null : _retry,
                        icon: _loading
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.refresh_rounded),
                        label: const Text('تحقق مرة أخرى',
                            style: TextStyle(fontSize: 16)),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xff2563eb),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: OutlinedButton.icon(
                        onPressed: _loading ? null : _logout,
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('تسجيل الخروج',
                            style: TextStyle(fontSize: 16)),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: Colors.white70,
                          side: const BorderSide(color: Colors.white24),
                          shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14)),
                        ),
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
