import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:liver/core/utils/contract_dates.dart';

/// عدد الدفعات غير المسددة المتأخرة أو المستحقة خلال 10 أيام
/// (نفس منطق جرس الإشعارات في قسم العقارات)
class DueAlertsCounter {
  DueAlertsCounter._();

  static Stream<int> watch() => AppDb.instance
          .collection('contracts')
          .where('userId',
              isEqualTo: FirebaseAuth.instance.currentUser?.uid ?? '')
          .snapshots()
          .map((snapshot) {
        var count = 0;
        for (final doc in snapshot.docs) {
          final installments = doc.data()['installments'];
          if (installments is! List) continue;
          for (final inst in installments) {
            if (inst is! Map || inst['isPaid'] == true) continue;
            final due = ContractDates.parse(inst['dueDate']);
            if (due == null) continue;
            if (ContractDates.daysUntil(due) <= 10) count++;
          }
        }
        return count;
      });
}
