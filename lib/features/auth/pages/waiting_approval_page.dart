import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/services/device_service.dart';
import 'package:liver/core/theme/app_colors.dart';

/// صفحة انتظار موافقة الجهاز الأساسي.
/// عند الموافقة تستدعي [onApproved] ليعيد AuthChecker الفحص (ثم البصمة)
/// بدل الانتقال المباشر للرئيسية وتجاوز القفل.
class WaitingApprovalPage extends StatefulWidget {
  const WaitingApprovalPage({super.key, required this.onApproved});

  final Future<void> Function() onApproved;

  @override
  State<WaitingApprovalPage> createState() => _WaitingApprovalPageState();
}

class _WaitingApprovalPageState extends State<WaitingApprovalPage> {
  late final Future<String> _deviceId = DeviceService.getDeviceId();
  bool _handled = false;

  void _handle(Map<String, dynamic>? data, bool exists) {
    if (_handled) return;

    if (!exists || data?['blocked'] == true) {
      _handled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        FirebaseAuth.instance.signOut();
      });
    } else if (data?['approved'] == true) {
      _handled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.onApproved());
    }
  }

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return Scaffold(
      backgroundColor: AppColors.navyDark,
      body: SafeArea(
        child: FutureBuilder<String>(
          future: _deviceId,
          builder: (context, idSnap) {
            if (!idSnap.hasData) return _body(message: null);

            return StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
              stream: AppDb.instance
                  .collection('users')
                  .doc(uid)
                  .collection('trusted_devices')
                  .doc(idSnap.data!)
                  .snapshots(),
              builder: (context, snap) {
                if (snap.hasData) {
                  final doc = snap.data!;
                  _handle(doc.data(), doc.exists);
                  if (!doc.exists) {
                    return _body(message: 'تم حذف هذا الجهاز');
                  }
                  if (doc.data()?['blocked'] == true) {
                    return _body(message: 'تم رفض هذا الجهاز');
                  }
                }
                return _body(message: null);
              },
            );
          },
        ),
      ),
    );
  }

  Widget _body({String? message}) {
    final email = FirebaseAuth.instance.currentUser?.email ?? '';

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.goldPrimary.withValues(alpha: 0.10),
                  border: Border.all(
                      color: AppColors.goldPrimary.withValues(alpha: 0.5)),
                ),
                child: Icon(
                  message == null
                      ? Icons.phonelink_lock_rounded
                      : Icons.block_rounded,
                  color: AppColors.goldPrimary,
                  size: 64,
                ),
              ),
              const SizedBox(height: 28),
              Text(
                message ?? 'بانتظار موافقة الجهاز الأساسي',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message == null
                    ? 'افتح التطبيق على جهازك الأساسي ووافق على هذا الجهاز من "طلبات الأجهزة"، وسيتم التفعيل تلقائياً.'
                    : 'سيتم تسجيل الخروج من هذا الجهاز.',
                textAlign: TextAlign.center,
                style: const TextStyle(
                    color: Colors.white70, fontSize: 15, height: 1.8),
              ),
              if (email.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(email,
                    style: const TextStyle(
                        color: AppColors.goldAccent,
                        fontWeight: FontWeight.w700)),
              ],
              const SizedBox(height: 28),
              if (message == null)
                const SizedBox(
                  width: 28,
                  height: 28,
                  child: CircularProgressIndicator(
                      strokeWidth: 2.5, color: AppColors.goldPrimary),
                ),
              const SizedBox(height: 28),
              TextButton.icon(
                onPressed: () => FirebaseAuth.instance.signOut(),
                icon: const Icon(Icons.logout_rounded, color: Colors.white70),
                label: const Text('تسجيل الخروج',
                    style: TextStyle(
                        color: Colors.white70, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
