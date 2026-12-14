import 'dart:async';
import 'package:flutter/material.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:liver/core/services/notification_service.dart';
import 'package:liver/core/utils/contract_dates.dart';

class NotificationsPage extends StatefulWidget {
  const NotificationsPage({super.key});

  @override
  State<NotificationsPage> createState() => _NotificationsPageState();
}

class _NotificationsPageState extends State<NotificationsPage> {
  String get _userId => FirebaseAuth.instance.currentUser?.uid ?? '';

  final NotificationService _notificationService = NotificationService();
  final Set<String> _sentNotifications = {};
  // ✅ NotificationService يتحكم بذلك داخلياً

  Timer? _recurringNotificationTimer;
  bool _isRecurringRunning = false;
  List<Map<String, dynamic>> _currentNotifications = [];

  // ✅ flag لمنع إرسال الإشعارات مع كل rebuild
  bool _initialAlertSent = false;

  // يُنشأ مرة واحدة، ويُعاد إنشاؤه فقط عند التحديث اليدوي
  late Stream<List<Map<String, dynamic>>> _stream;

  static const int _window = NotificationService.reminderWindowDays;

  void _reload() {
    setState(() {
      _sentNotifications.clear();
      _initialAlertSent = false;
      _stream = _getAllContractsWithDueDates();
    });
  }

  @override
  void initState() {
    super.initState();
    _stream = _getAllContractsWithDueDates();
    _notificationService.initialize();
    _startRecurringReminders();
  }

  @override
  void dispose() {
    _stopRecurringReminders();
    super.dispose();
  }

  void _startRecurringReminders() {
    if (_isRecurringRunning) return;
    _isRecurringRunning = true;

    _recurringNotificationTimer = Timer.periodic(
      const Duration(minutes: 2),
      (timer) async {
        if (_currentNotifications.isNotEmpty) {
          await _checkAndSendAlerts(_currentNotifications, isRecurring: true);
        }
      },
    );

    Future.delayed(const Duration(seconds: 2), () async {
      if (!mounted) return;
      if (_currentNotifications.isNotEmpty) {
        await _checkAndSendAlerts(_currentNotifications, isRecurring: true);
      }
    });
  }

  void _stopRecurringReminders() {
    _recurringNotificationTimer?.cancel();
    _isRecurringRunning = false;
  }

  int _getDaysRemaining(DateTime dueDate) => ContractDates.daysUntil(dueDate);

  Future<void> _checkAndSendAlerts(
    List<Map<String, dynamic>> contracts, {
    bool isRecurring = false,
  }) async {
    List<Map<String, dynamic>> toNotify = [];

    for (var contract in contracts) {
      final dueDate = contract['dueDate'] as DateTime;
      final daysRemaining = _getDaysRemaining(dueDate);
      final isPaid = contract['isPaid'] ?? false;

      final notificationKey =
          '${contract['contractId']}_${contract['type']}_${contract['dueDate']}';

      bool shouldSend;

      if (isRecurring) {
        shouldSend = daysRemaining <= _window && !isPaid;
      } else {
        shouldSend = daysRemaining <= _window &&
            !_sentNotifications.contains(notificationKey) &&
            !isPaid;
      }

      if (shouldSend) {
        contract['daysRemaining'] = daysRemaining;
        toNotify.add(contract);
        if (!isRecurring) {
          _sentNotifications.add(notificationKey);
        }
      }
    }

    if (toNotify.isNotEmpty) {
      await _notificationService.sendDueDateNotifications(toNotify);
      if (mounted && !isRecurring) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('🛎️ تم إرسال ${toNotify.length} تنبيه صوتي'),
            backgroundColor: Colors.deepOrange,
            duration: const Duration(seconds: 2),
          ),
        );
      }
    }
  }

  // ✅ جلب كل البيانات مع الحقول الجديدة (phone, contractNumber, ownerName)
  Stream<List<Map<String, dynamic>>> _getAllContractsWithDueDates() {
    if (_userId.isEmpty) return Stream.value([]);

    return AppDb.instance
        .collection('contracts')
        .where('userId', isEqualTo: _userId)
        .snapshots()
        .asyncMap((snapshot) async {
      if (snapshot.docs.isEmpty) return [];

      List<Map<String, dynamic>> allContracts = [];

      // جمع apartment IDs
      final apartmentIds = snapshot.docs
          .map((d) => d.data()['apartmentId']?.toString() ?? '')
          .where((id) => id.isNotEmpty)
          .toSet()
          .toList();

      Map<String, Map<String, dynamic>> apartmentsMap = {};
      Map<String, Map<String, dynamic>> propertiesMap = {};

      if (apartmentIds.isNotEmpty) {
        // الشقق والعقارات معاً في رحلة واحدة للسيرفر
        // (سابقاً: الشقق على دفعات ثم العقارات على دفعات، كل دفعة تنتظر التي قبلها)
        final db = AppDb.instance;
        final results = await Future.wait([
          db.collection('apartments').where('userId', isEqualTo: _userId).get(),
          db.collection('properties').where('userId', isEqualTo: _userId).get(),
        ]);

        for (var doc in results[0].docs) {
          apartmentsMap[doc.id] = doc.data();
        }
        for (var doc in results[1].docs) {
          propertiesMap[doc.id] = doc.data();
        }
      }

      for (var doc in snapshot.docs) {
        final data = doc.data();
        final contractId = doc.id;
        final apartmentId = data['apartmentId']?.toString() ?? '';
        final contractDateStr = data['contractDate'];
        final rentType = data['rentType'] ?? 'سنوي';
        final installments = data['installments'] as List? ?? [];
        final calendarType = data['calendarType'] ?? 'gregorian';

        String apartmentNumber = '';
        String propertyName = '';
        String ownerName = ''; // ✅ الحقل الجديد

        if (apartmentId.isNotEmpty && apartmentsMap.containsKey(apartmentId)) {
          final aptData = apartmentsMap[apartmentId]!;
          apartmentNumber = aptData['apartmentNumber']?.toString() ?? '';
          final propertyId = aptData['propertyId']?.toString() ?? '';

          if (propertyId.isNotEmpty && propertiesMap.containsKey(propertyId)) {
            final propData = propertiesMap[propertyId]!;
            propertyName = propData['name']?.toString() ??
                propData['title']?.toString() ??
                propData['city']?.toString() ??
                '';
            // ✅ جلب اسم المالك من وثيقة العقار (يمكن أن يكون ownerName أو owner)
            ownerName = propData['ownerName']?.toString() ??
                propData['owner']?.toString() ??
                '';
          }
        }

        // ✅ الحصول على رقم الهاتف من العقد مباشرة
        String phone =
            data['phone']?.toString() ?? data['tenantPhone']?.toString() ?? '';

        // ✅ رقم العقد (يمكن استخدام contractId أو حقل مخصص)
        String contractNumber =
            data['contractNumber']?.toString() ?? contractId;

        List<Map<String, dynamic>> dueDates = [];

        void addDue(dynamic raw, DateTime dueDate, String amount, String type,
            {int window = _window}) {
          if (_getDaysRemaining(dueDate) > window) return;
          dueDates.add({
            'dueDate': dueDate,
            'dueDateRaw': raw,
            'amount': amount,
            'isPaid': false,
            'type': type,
          });
        }

        if (installments.isNotEmpty) {
          // ✅ الأقساط: كل قسط يُقرأ بصيغته (هجري أو ميلادي)
          for (var i = 0; i < installments.length; i++) {
            final inst = installments[i];
            if (inst is! Map || inst['isPaid'] == true) continue;
            final raw = inst['dueDate'];
            final dueDate = ContractDates.parse(raw);
            if (dueDate == null) {
              debugPrint('تاريخ قسط غير صالح: $raw (عقد $contractId)');
              continue;
            }
            addDue(
              raw,
              dueDate,
              inst['amount']?.toString() ??
                  data['rentAmount']?.toString() ??
                  '0',
              'قسط رقم ${i + 1}',
            );
          }
        } else {
          // ✅ عقود قديمة بدون أقساط
          final rawDue = data['dueDate'];
          final legacyDue = ContractDates.parse(rawDue);
          if (legacyDue != null && data['isPaid'] != true) {
            addDue(rawDue, legacyDue, data['rentAmount']?.toString() ?? '0',
                'الاستحقاق الرئيسي');
          } else if (contractDateStr != null) {
            // الدفعة القادمة محسوبة من بداية العقد بنفس تقويمه
            final next =
                ContractDates.nextDueFromStart(contractDateStr, rentType);
            if (next != null) {
              addDue(
                ContractDates.isHijri(contractDateStr)
                    ? ContractDates.hijriString(next)
                    : ContractDates.gregorianString(next),
                next,
                data['rentAmount']?.toString() ?? '0',
                'الدفعة القادمة ($rentType)',
                window: 20,
              );
            }
          }
        }

        // حذف جميع الدفعات المسددة
        dueDates.removeWhere((d) => d['isPaid'] == true);

// إزالة التكرار
        final Set<String> uniqueDatesSet = {};
        final List<Map<String, dynamic>> uniqueDueDates = [];

        for (var d in dueDates) {
          if (d['dueDate'] != null) {
            final dateKey =
                (d['dueDate'] as DateTime).toIso8601String().substring(0, 10);

            if (!uniqueDatesSet.contains(dateKey)) {
              uniqueDatesSet.add(dateKey);
              uniqueDueDates.add(d);
            }
          }
        }
        uniqueDueDates
            .sort((a, b) => (a['dueDate'] as DateTime).compareTo(b['dueDate']));

        for (var due in uniqueDueDates) {
          final dates = ContractDates.bothCalendars(
              due['dueDateRaw'], due['dueDate'] as DateTime);
          allContracts.add({
            'contractId': contractId,
            'contractNumber': contractNumber, // ✅
            'apartmentId': apartmentId,
            'apartmentNumber': apartmentNumber,
            'propertyName': propertyName,
            'tenantName': data['tenantName']?.toString() ?? '',
            'phone': phone, // ✅
            'ownerName': ownerName, // ✅
            'rentAmount': data['rentAmount']?.toString() ?? '0',
            'rentType': rentType,
            'dueDate': due['dueDate'],
            'dueDateStr': dates.primary,
            'dueDateAlt': dates.secondary,
            'amount': due['amount'],
            'isPaid': due['isPaid'],
            'type': due['type'],
            'calendarType': calendarType,
            'notes': data['notes']?.toString() ?? '',
          });
        }
      }

      allContracts
          .sort((a, b) => (a['dueDate'] as DateTime).compareTo(b['dueDate']));
      return allContracts;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("الإشعارات"),
        centerTitle: true,
        elevation: 0,
        backgroundColor: Colors.deepOrange.shade700,
        foregroundColor: Colors.white,
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () {
              _reload();
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text("تم تحديث الإشعارات")),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.volume_up),
            onPressed: () async {
              await _notificationService.showNotificationWithSound(
                id: 9999,
                title: '🔊 اختبار الصوت',
                body: 'هذا اختبار للتنبيه الصوتي',
              );
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('🔊 تم تشغيل اختبار الصوت')),
                );
              }
            },
          ),
        ],
      ),
      body: StreamBuilder<List<Map<String, dynamic>>>(
        stream: _stream,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.error_outline, size: 64, color: Colors.red),
                  const SizedBox(height: 16),
                  Text("خطأ: ${snapshot.error}"),
                  ElevatedButton(
                    onPressed: _reload,
                    child: const Text("إعادة المحاولة"),
                  ),
                ],
              ),
            );
          }

          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }

          final notifications = snapshot.data ?? [];

          _currentNotifications = notifications;

          if (!_initialAlertSent && notifications.isNotEmpty) {
            _initialAlertSent = true;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) {
                _checkAndSendAlerts(notifications, isRecurring: false);
              }
            });
          }

          if (notifications.isEmpty) {
            return const Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.notifications_none, size: 64, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    "لا توجد إشعارات حالياً",
                    style: TextStyle(fontSize: 18, color: Colors.grey),
                  ),
                  SizedBox(height: 8),
                  Text(
                    "سيتم عرض الإشعارات عند اقتراب مواعيد الإيجار ($_window أيام أو أقل)",
                    style: TextStyle(fontSize: 14, color: Colors.grey),
                  ),
                ],
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: notifications.length,
              itemBuilder: (context, index) {
                final notification = notifications[index];
                final dueDate = notification['dueDate'] as DateTime;
                final daysRemaining = _getDaysRemaining(dueDate);

                final isOverdue = daysRemaining < 0;
                final isToday = daysRemaining == 0;
                final isSoon = daysRemaining <= _window && daysRemaining > 0;
                final d = NotificationService.daysText;

                Color cardColor;
                Color iconColor;
                IconData iconData;
                String statusText;
                String warningMessage;

                if (isOverdue) {
                  cardColor = Colors.red.shade50;
                  iconColor = Colors.red.shade700;
                  iconData = Icons.warning_amber_rounded;
                  statusText = "متأخر ${d(-daysRemaining)}";
                  warningMessage =
                      "⚠️ تم تجاوز موعد السداد بـ ${d(-daysRemaining)}، يرجى متابعة المستأجر فوراً!";
                } else if (isToday) {
                  cardColor = Colors.orange.shade50;
                  iconColor = Colors.orange.shade700;
                  iconData = Icons.today;
                  statusText = "اليوم";
                  warningMessage = "📅 موعد السداد اليوم، يرجى متابعة المستأجر";
                } else if (isSoon) {
                  cardColor = Colors.orange.shade50;
                  iconColor = Colors.orange.shade700;
                  iconData = Icons.schedule;
                  statusText = "متبقي ${d(daysRemaining)}";
                  warningMessage =
                      "⏰ يتبقى ${d(daysRemaining)} على موعد السداد";
                } else {
                  cardColor = Colors.green.shade50;
                  iconColor = Colors.green.shade700;
                  iconData = Icons.event_available;
                  statusText = "متبقي ${d(daysRemaining)}";
                  warningMessage =
                      "📆 باقي ${d(daysRemaining)} على موعد السداد";
                }

                // ✅ الكارد الجديد حسب الطلب مع جميع الحقول
                return Card(
                  margin: const EdgeInsets.only(bottom: 14),
                  elevation: isOverdue ? 8 : 4,
                  color: cardColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(24),
                    side: isOverdue
                        ? BorderSide(color: Colors.red.shade300, width: 1.5)
                        : BorderSide.none,
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // الهيدر
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: iconColor.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(18),
                              ),
                              child: Icon(iconData, color: iconColor, size: 30),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    notification['propertyName']?.isNotEmpty ==
                                            true
                                        ? notification['propertyName']
                                        : 'عقار غير معروف',
                                    style: TextStyle(
                                      fontSize: 18,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.blue.shade800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    notification['tenantName'] ?? '',
                                    style: const TextStyle(
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    "🚪 شقة ${notification['apartmentNumber']}",
                                    style: TextStyle(
                                      color: Colors.grey.shade700,
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: iconColor),
                              ),
                              child: Text(
                                statusText,
                                style: TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: iconColor,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        const Divider(),
                        const SizedBox(height: 14),
                        // الصف الأول: المبلغ والتاريخ
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoChip(
                                Icons.money,
                                "${notification['amount']} ر.س",
                                Colors.blue,
                              ),
                            ),
                            Expanded(
                              child: _buildDateChip(
                                notification['dueDateStr'] ?? '',
                                notification['dueDateAlt'] ?? '',
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // الصف الثاني: رقم الجوال ورقم العقد
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoChip(
                                Icons.phone,
                                notification['phone'] ?? '',
                                Colors.green,
                              ),
                            ),
                            Expanded(
                              child: _buildInfoChip(
                                Icons.description,
                                "عقد ${notification['contractNumber']}",
                                Colors.orange,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        // الصف الثالث: اسم المالك ونوع الإيجار
                        Row(
                          children: [
                            Expanded(
                              child: _buildInfoChip(
                                Icons.person,
                                notification['ownerName'] ?? '',
                                Colors.teal,
                              ),
                            ),
                            Expanded(
                              child: _buildInfoChip(
                                Icons.home_work,
                                notification['rentType'] ?? '',
                                Colors.red,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        // رسالة الحالة
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isOverdue
                                ? Colors.red.shade100
                                : (isSoon || isToday)
                                    ? Colors.orange.shade100
                                    : Colors.green.shade100,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                isOverdue
                                    ? Icons.warning
                                    : (isSoon || isToday)
                                        ? Icons.access_time
                                        : Icons.info,
                                color: isOverdue
                                    ? Colors.red.shade700
                                    : (isSoon || isToday)
                                        ? Colors.orange.shade700
                                        : Colors.green.shade700,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  warningMessage,
                                  style: TextStyle(
                                    fontWeight: FontWeight.w600,
                                    color: isOverdue
                                        ? Colors.red.shade700
                                        : (isSoon || isToday)
                                            ? Colors.orange.shade700
                                            : Colors.green.shade700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (notification['isPaid'] == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 12),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.check_circle,
                                  color: Colors.green.shade700,
                                  size: 18,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  "تم دفع هذا القسط",
                                  style: TextStyle(
                                    color: Colors.green.shade700,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }

  Widget _buildInfoChip(IconData icon, String label, Color color) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontSize: 12, color: color),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  /// التاريخ بتقويمه الأصلي + ما يقابله في التقويم الآخر
  Widget _buildDateChip(String primary, String secondary) {
    const color = Colors.purple;
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          const Icon(Icons.calendar_today, size: 14, color: color),
          const SizedBox(width: 6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(primary,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        fontSize: 12,
                        color: color,
                        fontWeight: FontWeight.w700)),
                if (secondary.isNotEmpty)
                  Text(secondary,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 10.5, color: color.withValues(alpha: 0.7))),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
