import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

class TenantsArchivePage extends StatelessWidget {
  const TenantsArchivePage({super.key});

  // ─── استرجاع العقد ─────────────────────
  Future<void> restoreContract(
    BuildContext context,
    String docId,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid == null) return;

      final db = AppDb.instance;
      final archiveRef = db.collection('contracts_archive').doc(docId);
      final archivedDoc = await archiveRef.get();

      if (!archivedDoc.exists) return;

      final data = Map<String, dynamic>.from(archivedDoc.data() ?? {});

      // لا يسترجع إلا عقوده
      if (data['userId'] != uid) {
        messenger.showSnackBar(
          const SnackBar(content: Text('لا تملك صلاحية على هذا العقد')),
        );
        return;
      }

      data.remove('archivedAt');
      final originalId = (data.remove('originalId') as String?) ?? docId;

      // نقل + حذف في عملية واحدة
      final batch = db.batch();
      batch.set(db.collection('contracts').doc(originalId), data);
      batch.delete(archiveRef);
      await batch.commit();

      messenger.showSnackBar(
        const SnackBar(content: Text('تم استرجاع العقد')),
      );
    } catch (e) {
      messenger.showSnackBar(
        SnackBar(content: Text('خطأ: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0A0A0F),

      // ─── AppBar ─────────────────────
      appBar: AppBar(
        backgroundColor: const Color(0xFF12121A),
        elevation: 0,
        centerTitle: true,

        // ✅ سهم الرجوع
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            color: Colors.white,
          ),
          onPressed: () => Navigator.pop(context),
        ),

        title: const Text(
          'أرشيف العقود',
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.white,
          ),
        ),
      ),

      // ─── قراءة العقود المؤرشفة ─────────────────────
      body: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
        // عقود المستخدم الحالي فقط
        stream: AppDb.instance
            .collection('contracts_archive')
            .where('userId', isEqualTo: FirebaseAuth.instance.currentUser?.uid ?? '-')
            .snapshots(),

        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Text(
                'خطأ: ${snapshot.error}',
                style: const TextStyle(
                  color: Colors.white,
                ),
              ),
            );
          }

          if (!snapshot.hasData) {
            return const Center(
              child: CircularProgressIndicator(),
            );
          }

          // الترتيب محلياً (الأحدث أولاً) لتجنب إنشاء فهرس مركّب
          final docs = snapshot.data!.docs.toList()
            ..sort((a, b) {
              final ta = a.data()['archivedAt'];
              final tb = b.data()['archivedAt'];
              if (ta is! Timestamp) return -1;
              if (tb is! Timestamp) return 1;
              return tb.compareTo(ta);
            });

          if (docs.isEmpty) {
            return const Center(
              child: Text(
                'لا توجد عقود مؤرشفة',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                ),
              ),
            );
          }

          return ListView.builder(
            padding: const EdgeInsets.all(14),
            itemCount: docs.length,
            itemBuilder: (context, index) {
              final doc = docs[index];

              final data = doc.data();

              return Container(
                margin: const EdgeInsets.only(
                  bottom: 14,
                ),

                decoration: BoxDecoration(
                  color: const Color(0xFF12121A),

                  borderRadius:
                      BorderRadius.circular(20),

                  border: Border.all(
                    color: Colors.white10,
                  ),
                ),

                child: Padding(
                  padding: const EdgeInsets.all(16),

                  child: Column(
                    crossAxisAlignment:
                        CrossAxisAlignment.end,

                    children: [
                      // ─── الأعلى ─────────────────────
                      Row(
                        mainAxisAlignment:
                            MainAxisAlignment.spaceBetween,

                        children: [
                          ElevatedButton.icon(
                            onPressed: () =>
                                restoreContract(
                              context,
                              doc.id,
                            ),

                            icon: const Icon(
                              Icons.restore,
                              size: 18,
                            ),

                            label: const Text(
                              'استرجاع',
                            ),

                            style:
                                ElevatedButton.styleFrom(
                              backgroundColor:
                                  Colors.green,
                            ),
                          ),

                          Container(
                            padding:
                                const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 6,
                            ),

                            decoration: BoxDecoration(
                              color:
                                  Colors.red.withValues(alpha: 
                                0.12,
                              ),

                              borderRadius:
                                  BorderRadius.circular(
                                12,
                              ),
                            ),

                            child: const Text(
                              'مؤرشف',

                              style: TextStyle(
                                color: Colors.red,
                                fontWeight:
                                    FontWeight.bold,
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 18),

                      // ─── اسم المستأجر ─────────────────────
                      Text(
                        data['name'] ??
                            data['tenantName'] ??
                            '',

                        textDirection:
                            TextDirection.rtl,

                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 22,
                          fontWeight:
                              FontWeight.bold,
                        ),
                      ),

                      const SizedBox(height: 14),

                      buildItem(
                        'رقم العقد',
                        '${data['contractNumber'] ?? ''}',
                      ),

                      buildItem(
                        'رقم الشقة',
                        '${data['apartmentNumber'] ?? ''}',
                      ),

                      buildItem(
                        'الجوال',
                        '${data['phone'] ?? ''}',
                      ),

                      buildItem(
                        'المدينة',
                        '${data['city'] ?? ''}',
                      ),

                      buildItem(
                        'الحي',
                        '${data['district'] ?? ''}',
                      ),

                      buildItem(
                        'اسم المالك',
                        '${data['ownerName'] ?? ''}',
                      ),

                      buildItem(
                        'جوال المالك',
                        '${data['ownerPhone'] ?? ''}',
                      ),

                      buildItem(
                        'الإيجار',
                        '${data['rentAmount'] ?? ''} ر.س',
                      ),

                      buildItem(
                        'نوع الإيجار',
                        '${data['rentType'] ?? ''}',
                      ),

                      buildItem(
                        'مدة العقد',
                        '${data['contractDuration'] ?? ''}',
                      ),

                      buildItem(
                        'تاريخ العقد',
                        '${data['contractDate'] ?? ''}',
                      ),

                      buildItem(
                        'تاريخ الانتهاء',
                        '${data['endDate'] ?? ''}',
                      ),

                      if ((data['notes'] ?? '')
                          .toString()
                          .isNotEmpty)
                        buildItem(
                          'ملاحظات',
                          '${data['notes']}',
                        ),
                    ],
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  // ─── عنصر البيانات ───────────────────────
  Widget buildItem(
    String title,
    String value,
  ) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 10,
      ),

      child: Container(
        width: double.infinity,

        padding: const EdgeInsets.all(12),

        decoration: BoxDecoration(
          color: const Color(0xFF1A1A28),

          borderRadius:
              BorderRadius.circular(14),
        ),

        child: Row(
          textDirection: TextDirection.rtl,

          children: [
            Text(
              '$title : ',

              style: const TextStyle(
                color: Colors.grey,
                fontWeight: FontWeight.bold,
              ),
            ),

            Expanded(
              child: Text(
                value,

                textDirection:
                    TextDirection.rtl,

                style: const TextStyle(
                  color: Colors.white,
                  fontWeight:
                      FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
