import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import 'package:liver/core/services/device_service.dart';

class DeviceRequestsPage extends StatelessWidget {
  const DeviceRequestsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

    return FutureBuilder<String>(
      future: DeviceService.getDeviceId(),
      builder: (context, deviceSnapshot) {
        if (!deviceSnapshot.hasData) {
          return const Scaffold(
            body: Center(
              child: CircularProgressIndicator(),
            ),
          );
        }

        final currentDeviceId = deviceSnapshot.data!;

        return FutureBuilder<DocumentSnapshot>(
          future: AppDb.instance
              .collection('users')
              .doc(uid)
              .collection('trusted_devices')
              .doc(currentDeviceId)
              .get(),
          builder: (context, permissionSnapshot) {
            if (!permissionSnapshot.hasData) {
              return const Scaffold(
                body: Center(
                  child: CircularProgressIndicator(),
                ),
              );
            }

            final data =
                permissionSnapshot.data!.data() as Map<String, dynamic>?;

            final canApprove = data?['canApproveDevices'] == true;

            // لا يملك صلاحية
            if (!canApprove) {
              return const Scaffold(
                body: Center(
                  child: Text(
                    "ليس لديك صلاحية إدارة الأجهزة",
                  ),
                ),
              );
            }

            return Scaffold(
              backgroundColor: const Color(0xff0f172a),
              appBar: AppBar(
                backgroundColor: const Color(0xff111827),
                elevation: 0,
                centerTitle: true,

                // ✅ سهم الرجوع
                leading: IconButton(
                  onPressed: () => Navigator.pop(context),

                  icon: const Icon(
                    Icons.arrow_back_ios_new_rounded,
                    color: Colors.white,
                  ),
                ),

                title: const Text(
                  "إدارة الأجهزة",
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              body: StreamBuilder<QuerySnapshot>(
                stream: AppDb.instance
                    .collection('users')
                    .doc(uid)
                    .collection('device_requests')
                    .where(
                      'status',
                      isEqualTo: 'pending',
                    )
                    .snapshots(),
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return Center(
                      child: Text(
                        snapshot.error.toString(),
                        style: const TextStyle(
                          color: Colors.white,
                        ),
                      ),
                    );
                  }

                  if (snapshot.connectionState == ConnectionState.waiting) {
                    return const Center(
                      child: CircularProgressIndicator(),
                    );
                  }

                  final requestDocs = snapshot.data?.docs ?? [];

                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ===================== الطلبات =====================

                        const Text(
                          "طلبات الأجهزة",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 18),

                        if (requestDocs.isEmpty)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(
                              18,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(
                                0xff111827,
                              ),
                              borderRadius: BorderRadius.circular(
                                18,
                              ),
                            ),
                            child: const Text(
                              "لا توجد طلبات حالياً",
                              style: TextStyle(
                                color: Colors.white70,
                              ),
                            ),
                          ),

                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: requestDocs.length,
                          itemBuilder: (context, index) {
                            final doc = requestDocs[index];

                            final data = doc.data() as Map<String, dynamic>;

                            final deviceId = data['deviceId'] ?? '';

                            final deviceName = data['deviceName'] ?? '';

                            final email = data['email'] ?? '';

                            final platform = data['platform'] ?? '';

                            return Container(
                              margin: const EdgeInsets.only(
                                bottom: 16,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(
                                  0xff111827,
                                ),
                                borderRadius: BorderRadius.circular(
                                  18,
                                ),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 
                                    0.06,
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(
                                            12,
                                          ),
                                          decoration: BoxDecoration(
                                            color: Colors.blue.withValues(alpha: 
                                              0.12,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: const Icon(
                                            Icons.devices_rounded,
                                            color: Colors.blue,
                                          ),
                                        ),
                                        const SizedBox(width: 14),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                deviceName,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 18,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                              ),
                                              const SizedBox(height: 4),
                                              Text(
                                                platform,
                                                style: TextStyle(
                                                  color:
                                                      Colors.white.withValues(alpha: 
                                                    0.6,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 18),
                                    Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(alpha: 
                                          0.03,
                                        ),
                                        borderRadius: BorderRadius.circular(
                                          14,
                                        ),
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            "البريد الإلكتروني",
                                            style: TextStyle(
                                              color: Colors.white54,
                                              fontSize: 13,
                                            ),
                                          ),
                                          const SizedBox(height: 6),
                                          Text(
                                            email,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 20),
                                    Row(
                                      children: [
                                        // موافقة

                                        Expanded(
                                          child: ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.green,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 14,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  14,
                                                ),
                                              ),
                                            ),
                                            onPressed: () async {
                                              // اعتماد الجهاز

                                              await AppDb.instance
                                                  .collection('users')
                                                  .doc(uid)
                                                  .collection('trusted_devices')
                                                  .doc(deviceId)
                                                  .update({
                                                'approved': true,
                                                'blocked': false,
                                                'failedAttempts': 0,
                                                'approvedAt': FieldValue
                                                    .serverTimestamp(),
                                              });

                                              // تحديث الطلب

                                              await doc.reference.update({
                                                'status': 'approved',
                                              });

                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      "تمت الموافقة على الجهاز",
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                            icon: const Icon(
                                              Icons.check,
                                              color: Colors.white,
                                            ),
                                            label: const Text(
                                              "موافقة",
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),

                                        const SizedBox(width: 12),

                                        // رفض

                                        Expanded(
                                          child: ElevatedButton.icon(
                                            style: ElevatedButton.styleFrom(
                                              backgroundColor: Colors.red,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                vertical: 14,
                                              ),
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  14,
                                                ),
                                              ),
                                            ),
                                            onPressed: () async {
                                              // حظر الجهاز

                                              await AppDb.instance
                                                  .collection('users')
                                                  .doc(uid)
                                                  .collection('trusted_devices')
                                                  .doc(deviceId)
                                                  .update({
                                                'blocked': true,
                                              });

                                              // تحديث الطلب

                                              await doc.reference.update({
                                                'status': 'rejected',
                                              });

                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context)
                                                    .showSnackBar(
                                                  const SnackBar(
                                                    content: Text(
                                                      "تم رفض الجهاز",
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                            icon: const Icon(
                                              Icons.close,
                                              color: Colors.white,
                                            ),
                                            label: const Text(
                                              "رفض",
                                              style: TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.bold,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),

                        const SizedBox(height: 30),

                        // ===================== الأجهزة الحالية =====================

                        const Text(
                          "الأجهزة الموثوقة",
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.bold,
                          ),
                        ),

                        const SizedBox(height: 18),

                        StreamBuilder<QuerySnapshot>(
                          stream: AppDb.instance
                              .collection('users')
                              .doc(uid)
                              .collection('trusted_devices')
                              .snapshots(),
                          builder: (context, trustedSnapshot) {
                            if (!trustedSnapshot.hasData) {
                              return const Center(
                                child: CircularProgressIndicator(),
                              );
                            }

                            final trustedDocs =
                                trustedSnapshot.data?.docs ?? [];

                            return ListView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: trustedDocs.length,
                              itemBuilder: (context, index) {
                                final doc = trustedDocs[index];

                                final data = doc.data() as Map<String, dynamic>;

                                final deviceId = data['deviceId'] ?? '';

                                final deviceName = data['deviceName'] ?? '';

                                final platform = data['platform'] ?? '';

                                final isPrimary = data['isPrimary'] == true;

                                final blocked = data['blocked'] == true;

                                Color statusColor = Colors.blue;

                                String statusText = 'موثوق';

                                if (blocked) {
                                  statusColor = Colors.red;

                                  statusText = 'محظور';
                                } else if (isPrimary) {
                                  statusColor = Colors.green;

                                  statusText = 'الجهاز الأساسي';
                                }

                                return Container(
                                  margin: const EdgeInsets.only(
                                    bottom: 16,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(
                                      0xff111827,
                                    ),
                                    borderRadius: BorderRadius.circular(
                                      18,
                                    ),
                                    border: Border.all(
                                      color: Colors.white.withValues(alpha: 
                                        0.06,
                                      ),
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.all(
                                                12,
                                              ),
                                              decoration: BoxDecoration(
                                                color: statusColor.withValues(alpha: 
                                                  0.12,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(
                                                  14,
                                                ),
                                              ),
                                              child: Icon(
                                                Icons.devices_rounded,
                                                color: statusColor,
                                              ),
                                            ),
                                            const SizedBox(width: 14),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    deviceName,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 18,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 4),
                                                  Text(
                                                    platform,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withValues(alpha: 
                                                        0.6,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 18),
                                        Container(
                                          width: double.infinity,
                                          padding: const EdgeInsets.all(
                                            14,
                                          ),
                                          decoration: BoxDecoration(
                                            color: statusColor.withValues(alpha: 
                                              0.08,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          child: Text(
                                            statusText,
                                            style: TextStyle(
                                              color: statusColor,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ),
                                        const SizedBox(height: 18),
                                        Row(
                                          children: [
                                            if (!isPrimary)
                                              Expanded(
                                                child: ElevatedButton.icon(
                                                  style:
                                                      ElevatedButton.styleFrom(
                                                    backgroundColor:
                                                        Colors.green,
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                      vertical: 14,
                                                    ),
                                                  ),
                                                  onPressed: () async {
                                                    await DeviceService
                                                        .setPrimaryDevice(
                                                      deviceId,
                                                    );

                                                    if (context.mounted) {
                                                      ScaffoldMessenger.of(
                                                              context)
                                                          .showSnackBar(
                                                        const SnackBar(
                                                          content: Text(
                                                            "تم تعيين الجهاز كأساسي",
                                                          ),
                                                        ),
                                                      );
                                                    }
                                                  },
                                                  icon: const Icon(
                                                    Icons.star,
                                                    color: Colors.white,
                                                  ),
                                                  label: const Text(
                                                    "أساسي",
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            if (!isPrimary)
                                              const SizedBox(width: 12),
                                            Expanded(
                                              child: ElevatedButton.icon(
                                                style: ElevatedButton.styleFrom(
                                                  backgroundColor: Colors.red,
                                                  padding: const EdgeInsets
                                                      .symmetric(
                                                    vertical: 14,
                                                  ),
                                                ),
                                                onPressed: () async {
                                                  if (isPrimary) {
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                          "لا يمكن حذف الجهاز الأساسي",
                                                        ),
                                                      ),
                                                    );

                                                    return;
                                                  }

                                                  await DeviceService
                                                      .removeDevice(
                                                    deviceId,
                                                  );

                                                  if (context.mounted) {
                                                    ScaffoldMessenger.of(
                                                            context)
                                                        .showSnackBar(
                                                      const SnackBar(
                                                        content: Text(
                                                          "تم حذف الجهاز",
                                                        ),
                                                      ),
                                                    );
                                                  }
                                                },
                                                icon: const Icon(
                                                  Icons.delete,
                                                  color: Colors.white,
                                                ),
                                                label: const Text(
                                                  "حذف",
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ],
                    ),
                  );
                },
              ),
            );
          },
        );
      },
    );
  }
}
