const express = require('express');
const admin = require('firebase-admin');
const cron = require('node-cron');

const serviceAccount =
    require('./serviceAccountKey.json');

admin.initializeApp({
  credential:
      admin.credential.cert(
          serviceAccount),
});

const db = admin.firestore();
const messaging = admin.messaging();

const app = express();

app.use(express.json());

/* =====================================================
   ✅ تحويل هجري → ميلادي
===================================================== */

function hijriToGregorian(
  hYear,
  hMonth,
  hDay,
) {

  const hijriEpoch =
      new Date(622, 6, 16);

  const totalHijriDays =

      ((hYear - 1) * 354.36707) +

      ((hMonth - 1) * 29.53059) +

      hDay;

  return new Date(

    hijriEpoch.getTime() +

        (totalHijriDays * 86400000),
  );
}

/* =====================================================
   ✅ تحليل التاريخ
===================================================== */

function parseAnyDate(dateString) {

  if (!dateString) return null;

  // dd/mm/yyyy
  if (dateString.includes('/')) {

    const parts =
        dateString.split('/');

    const day =
        parseInt(parts[0]);

    const month =
        parseInt(parts[1]);

    const year =
        parseInt(parts[2]);

    // ميلادي
    if (year > 1500) {

      return new Date(
        year,
        month - 1,
        day,
      );
    }

    // هجري
    return hijriToGregorian(
      year,
      month,
      day,
    );
  }

  // ISO
  const isoDate =
      new Date(dateString);

  if (
      !isNaN(
        isoDate.getTime(),
      )
  ) {

    return isoDate;
  }

  return null;
}

/* =====================================================
   ✅ الفحص والإرسال
===================================================== */

async function checkAndNotify() {

  const now = new Date();

  const today = new Date(
    now.getFullYear(),
    now.getMonth(),
    now.getDate(),
  );

  console.log(
      '\n========================================',
  );

  console.log(
      '🔍 Check started:',
      now.toLocaleString('ar-SA'),
  );

  console.log(
      '========================================',
  );

  try {

    const snapshot =
        await db
            .collection('contracts')
            .where(
              'status',
              '==',
              'active',
            )
            .get();

    console.log(
      `📋 Active contracts: ${snapshot.docs.length}`,
    );

    let sent = 0;

    const userNotifications = {};

    /* ============================================
       ✅ فحص العقود
    ============================================ */

    for (const doc of snapshot.docs) {

      const contract =
          doc.data();

      console.log(
        `\n🏠 ${contract.tenantName || 'Unknown'}`,
      );

      let dueDate = null;

      let installmentAmount =
          null;

      /* ============================================
         ✅ installments
      ============================================ */

      if (

          contract.installments &&

          Array.isArray(
              contract.installments,
          )

      ) {

        console.log(
          `   💳 Installments: ${contract.installments.length}`,
        );

        for (

            let i = 0;

            i <
                contract.installments
                    .length;

            i++

        ) {

          const inst =
              contract.installments[i];

          const instDate =
              parseAnyDate(
                  inst.dueDate,
              );

          if (!instDate) {

            console.log(
              `      [${i}] Invalid date`,
            );

            continue;
          }

          const daysRemaining =
              Math.ceil(

                (instDate - today) /
                    86400000,

              );

          console.log(

            `      [${i}] dueDate: ${inst.dueDate} → ${daysRemaining} days, isPaid: ${inst.isPaid}`,

          );

          // أول قسط غير مدفوع
          if (

              !inst.isPaid &&

              daysRemaining <= 10

          ) {

            dueDate =
                instDate;

            installmentAmount =
                inst.amount;

            console.log(
              '      ✅ Found upcoming installment!',
            );

            break;
          }
        }
      }

      /* ============================================
         ✅ fallback
      ============================================ */

      if (

          !dueDate &&

          contract.contractDate

      ) {

        const contractDate =
            parseAnyDate(
                contract.contractDate,
            );

        if (contractDate) {

          dueDate =
              new Date(contractDate);

          const rentType =

              (
                contract.rentType || ''
              ).toLowerCase();

          if (

              rentType.includes(
                  'ربع',
              ) ||

              rentType.includes(
                  'quarter',
              )

          ) {

            dueDate.setMonth(
              dueDate.getMonth() + 3,
            );

          } else if (

              rentType.includes(
                  'سنوي',
              ) ||

              rentType.includes(
                  'year',
              )

          ) {

            dueDate.setFullYear(
              dueDate.getFullYear() + 1,
            );

          } else {

            // شهري
            dueDate.setMonth(
              dueDate.getMonth() + 1,
            );
          }
        }
      }

      /* ============================================
         ✅ لا يوجد تاريخ
      ============================================ */

      if (!dueDate) {

        console.log(
            '   ⚠️ No due date found',
        );

        continue;
      }

      const daysRemaining =
          Math.ceil(

            (dueDate - today) /
                86400000,

          );

      console.log(
        `   📅 Final due: ${dueDate.toLocaleDateString('ar-SA')}`,
      );

      console.log(
        `   ⏰ Days remaining: ${daysRemaining}`,
      );

      /* ============================================
         ✅ خلال 10 أيام أو متأخر
      ============================================ */

      if (daysRemaining <= 10) {

        const userId =
            contract.userId;

        if (!userId) continue;

        const amount =

            installmentAmount ||

            contract.rentAmount ||

            '0';

        if (!userNotifications[userId]) {

          userNotifications[userId] =
              [];
        }

        userNotifications[userId]
            .push({

          // 🏢 اسم العقار
          propertyName:
              contract.propertyName ||
              'غير محدد',

          // 👤 المستأجر
          tenantName:
              contract.tenantName ||
              'مستأجر',

          // 📱 الجوال
          phone:
              contract.phone ||
              'غير متوفر',

          // 📄 رقم العقد
          contractNumber:
              contract.contractNumber ||
              'غير متوفر',

          // 🚪 رقم الشقة
          apartmentNumber:
              contract.apartmentNumber ||
              'غير محدد',

          // 👨‍💼 اسم المالك
          ownerName:
              contract.ownerName ||
              'غير محدد',

          // 💰 مبلغ القسط
          amount,

          // 💵 مبلغ الدفعة
          paymentAmount:
              installmentAmount ||
              contract.rentAmount ||
              '0',

          // 📅 تاريخ القسط
          dueDate:
              dueDate.toLocaleDateString(
                  'ar-SA',
              ),

          // 📆 تاريخ الدفعة
          paymentDate:
              dueDate.toLocaleDateString(
                  'ar-SA',
              ),

          // ⏰ الأيام المتبقية
          daysRemaining,

        });

      } else {

        console.log(
          `   ℹ️ Not due yet (${daysRemaining} days)`,
        );
      }
    }

    /* ============================================
       ✅ إرسال الإشعارات
    ============================================ */

    for (

        const userId of Object.keys(
            userNotifications,
        )

    ) {

      const items =
          userNotifications[userId];

      const late =
          items.filter(
              i =>
                  i.daysRemaining < 0,
          );

      const upcoming =
          items.filter(
              i =>
                  i.daysRemaining >= 0,
          );

      let body = '';

      /* ============================================
         ✅ المتأخرة
      ============================================ */

      if (late.length > 0) {

        body +=
            `⚠️ دفعات متأخرة: ${late.length}\n\n`;

        late.forEach(item => {

          body +=

              `🏢 ${item.propertyName}\n` +

              `👤 ${item.tenantName}\n` +

              `📱 ${item.phone}\n` +

              `📄 رقم العقد: ${item.contractNumber}\n` +

              `🚪 رقم الشقة: ${item.apartmentNumber}\n` +

              `👨‍💼 المالك: ${item.ownerName}\n\n` +

              `⚠️ متأخر ${Math.abs(item.daysRemaining)} أيام\n\n` +

              `📅 تاريخ القسط: ${item.dueDate}\n` +

              `💰 مبلغ القسط: ${item.amount} ريال\n` +

              `💵 مبلغ الدفعة: ${item.paymentAmount} ريال\n` +

              `📆 تاريخ الدفعة: ${item.paymentDate}\n\n`;

        });
      }

      /* ============================================
         ✅ القادمة
      ============================================ */

      if (upcoming.length > 0) {

        body +=
            `⏰ دفعات قريبة: ${upcoming.length}\n\n`;

        upcoming.forEach(item => {

          body +=

              `🏢 ${item.propertyName}\n` +

              `👤 ${item.tenantName}\n` +

              `📱 ${item.phone}\n` +

              `📄 رقم العقد: ${item.contractNumber}\n` +

              `🚪 رقم الشقة: ${item.apartmentNumber}\n` +

              `👨‍💼 المالك: ${item.ownerName}\n\n` +

              `⏰ متبقي ${item.daysRemaining} أيام\n\n` +

              `📅 تاريخ القسط: ${item.dueDate}\n` +

              `💰 مبلغ القسط: ${item.amount} ريال\n` +

              `💵 مبلغ الدفعة: ${item.paymentAmount} ريال\n` +

              `📆 تاريخ الدفعة: ${item.paymentDate}\n\n`;

        });
      }

      const title =
          `لديك ${items.length} دفعات مستحقة`;

      console.log(
          '\n==========================',
      );

      console.log(`📨 ${title}`);

      console.log(body);

      /* ============================================
         ✅ جلب التوكنات
      ============================================ */

      const tokenSnapshot =
          await db
              .collection('users')
              .doc(userId)
              .collection('tokens')
              .get();

      if (tokenSnapshot.empty) {

        console.log(
            '⚠️ No FCM token',
        );

        continue;
      }

      /* ============================================
         ✅ إرسال لكل جهاز
      ============================================ */

      for (
          const tokenDoc of tokenSnapshot.docs
      ) {

        const token =
            tokenDoc.data()?.token;

        if (!token) continue;

        try {

          await messaging.send({

            token,

            notification: {
              title,
              body,
            },

            data: {
              type: 'rent_due',
            },

            android: {

              priority: 'high',

              notification: {
                channelId:
                    'rent_channel',

                sound: 'default',
              },
            },

            apns: {
              payload: {
                aps: {
                  sound: 'default',
                },
              },
            },

          });

          sent++;

          console.log(

            `✅ SENT TO: ${token.substring(0, 25)}...`,

          );

        } catch (error) {

          console.log(
            `❌ FAILED: ${error.message}`,
          );

          // حذف التوكن التالف
          if (

              error.code ===
                  'messaging/registration-token-not-registered'

              ||

              error.code ===
                  'messaging/invalid-registration-token'

          ) {

            await tokenDoc.ref.delete();

            console.log(
                '🗑️ Invalid token deleted',
            );
          }
        }
      }
    }

    console.log(
        '\n========================================',
    );

    console.log(
      `🎉 Total sent: ${sent} notifications`,
    );

    console.log(
        '========================================\n',
    );

  } catch (error) {

    console.log(
      '❌ SERVER ERROR:',
      error,
    );
  }
}

/* =====================================================
   ✅ تشغيل السيرفر
===================================================== */

console.log(
    '🚀 Starting Rent Server...',
);

console.log(
    '⏰ Schedule: Every 15 minutes',
);

// تشغيل مباشر
checkAndNotify();

// كل 15 دقيقة
cron.schedule(
  '*/15 * * * *',

  async () => {

    await checkAndNotify();

  },
);

// API يدوي
app.post(
  '/check-now',

  async (req, res) => {

    const result =
        await checkAndNotify();

    res.json(result);

  },
);

// الصفحة الرئيسية
app.get('/', (req, res) => {

  res.json({
    status: 'running',
    schedule: 'Every 15 minutes',
  });

});

// تشغيل السيرفر
const PORT =
    process.env.PORT || 3000;

app.listen(PORT, () => {

  console.log(
    `🌐 http://localhost:${PORT}`,
  );

});