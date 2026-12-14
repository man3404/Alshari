const functions = require("firebase-functions");
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

admin.initializeApp();

const db = admin.firestore();
const messaging = admin.messaging();

/* =========================================
   تحويل هجري → ميلادي
========================================= */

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

/* =========================================
   تحليل التاريخ
========================================= */

function parseAnyDate(dateString) {

  if (!dateString) return null;

  // dd/mm/yyyy
  if (dateString.includes("/")) {

    const parts =
        dateString.split("/");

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



/* =========================================
   إشعار عند طلب دخول جهاز جديد
   يرسل إلى الجهاز الأساسي فقط
========================================= */

exports.notifyPrimaryDeviceOnNewDevice = onDocumentCreated(
  {
    document: "users/{userId}/device_requests/{requestId}",
    region: "us-central1",
  },
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;

    const requestData = snapshot.data();
    const userId = event.params.userId;
    const requestId = event.params.requestId;

    try {
      if ((requestData.status || "pending") !== "pending") return;

      const newDeviceId = requestData.deviceId || "";
      const deviceName = requestData.deviceName || "جهاز غير معروف";
      const platform = requestData.platform || "غير معروف";

      if (!newDeviceId) {
        console.log("⚠️ طلب الجهاز لا يحتوي على deviceId");
        return;
      }

      const userRef = db.collection("users").doc(userId);

      // جلب الجهاز الأساسي من trusted_devices
      const primarySnapshot = await userRef
        .collection("trusted_devices")
        .where("isPrimary", "==", true)
        .get();

      if (primarySnapshot.empty) {
        console.log("⚠️ لا يوجد جهاز أساسي لهذا المستخدم");
        return;
      }

      const primaryDeviceIds = primarySnapshot.docs
        .filter((doc) => {
          const data = doc.data();
          return data.approved === true && data.blocked !== true;
        })
        .map((doc) => doc.data().deviceId || doc.id)
        .filter((deviceId) => deviceId !== newDeviceId);

      if (primaryDeviceIds.length === 0) {
        console.log("⚠️ لا يوجد جهاز أساسي معتمد متاح للإشعار");
        return;
      }

      // جلب FCM tokens
      const tokenSnapshot = await userRef.collection("tokens").get();

      if (tokenSnapshot.empty) {
        console.log("⚠️ لا توجد FCM Tokens للمستخدم");
        return;
      }

      const title = "🔐 طلب دخول من جهاز جديد";
      const body =
        `📱 الجهاز: ${deviceName}\n` +
        `💻 النظام: ${platform}\n\n` +
        "يوجد جهاز جديد يحاول الدخول إلى حسابك. افتح إدارة الأجهزة للموافقة أو الرفض.";

      let sentCount = 0;

      for (const tokenDoc of tokenSnapshot.docs) {
        const tokenData = tokenDoc.data();
        const token = tokenData?.token;
        const tokenDeviceId = tokenData?.deviceId;

        if (!token || !tokenDeviceId) continue;

        // الإرسال للجهاز الأساسي فقط، وليس الجهاز الجديد
        if (!primaryDeviceIds.includes(tokenDeviceId)) continue;
        if (tokenDeviceId === newDeviceId) continue;

        try {
          await messaging.send({
            token,
            notification: {
              title,
              body,
            },
            data: {
              type: "new_device_login",
              deviceId: String(newDeviceId),
              deviceName: String(deviceName),
              platform: String(platform),
              requestId: String(requestId),
              notificationId: `device_${requestId}`,
            },
            android: {
              priority: "high",
              notification: {
                channelId: "high_importance_channel",
                sound: "default",
                tag: `device_request_${requestId}`,
              },
            },
            apns: {
              payload: {
                aps: {
                  sound: "default",
                },
              },
            },
          });

          sentCount++;
          console.log(
            `✅ تم إرسال إشعار دخول الجهاز الجديد إلى الجهاز الأساسي: ${tokenDeviceId}`,
          );
        } catch (error) {
          console.log(`❌ فشل إرسال إشعار الجهاز الجديد: ${error.message}`);

          if (
            error.code === "messaging/registration-token-not-registered" ||
            error.code === "messaging/invalid-registration-token"
          ) {
            await tokenDoc.ref.delete();
            console.log("🗑️ تم حذف توكن تالف");
          }
        }
      }

      console.log(`🎉 إشعارات دخول الجهاز الجديد المرسلة: ${sentCount}`);
    } catch (error) {
      console.log("❌ NEW DEVICE NOTIFICATION ERROR:", error);
    }
  },
);



/* =========================================
   إشعار عند دخول أي جهاز معتمد إلى التطبيق
   ملاحظة: يجب إنشاء login_event عند نجاح الدخول
   (بصمة / كلمة مرور / جلسة محفوظة)
========================================= */

exports.notifyTrustedDevicesOnLogin = onDocumentCreated(
  {
    document: "users/{userId}/login_events/{eventId}",
    region: "us-central1",
  },
  async (event) => {
    const snapshot = event.data;
    if (!snapshot) return;

    const loginData = snapshot.data();
    const userId = event.params.userId;
    const eventId = event.params.eventId;

    try {
      const loginDeviceId = loginData.deviceId || "";
      const deviceName = loginData.deviceName || "جهاز غير معروف";
      const platform = loginData.platform || "غير معروف";
      const loginMethod = loginData.loginMethod || "app";

      if (!loginDeviceId) return;

      const userRef = db.collection("users").doc(userId);

      const loginDeviceDoc = await userRef
        .collection("trusted_devices")
        .doc(loginDeviceId)
        .get();

      if (!loginDeviceDoc.exists) return;

      const loginDevice = loginDeviceDoc.data();

      if (loginDevice.approved !== true || loginDevice.blocked === true) {
        return;
      }

      const trustedSnapshot = await userRef
        .collection("trusted_devices")
        .get();

      const targetDeviceIds = trustedSnapshot.docs
        .filter((doc) => {
          const data = doc.data();
          const id = data.deviceId || doc.id;
          return (
            data.approved === true &&
            data.blocked !== true &&
            id !== loginDeviceId
          );
        })
        .map((doc) => doc.data().deviceId || doc.id);

      if (targetDeviceIds.length === 0) return;

      const tokenSnapshot = await userRef.collection("tokens").get();
      if (tokenSnapshot.empty) return;

      const methodText =
        loginMethod === "biometric" ? "البصمة" :
        loginMethod === "password" ? "كلمة المرور" :
        "التطبيق";

      const title = "🔐 تم الدخول إلى حسابك";
      const body =
        `📱 الجهاز: ${deviceName}\n` +
        `💻 النظام: ${platform}\n` +
        `🔑 طريقة الدخول: ${methodText}`;

      for (const tokenDoc of tokenSnapshot.docs) {
        const tokenData = tokenDoc.data();
        const token = tokenData?.token;
        const tokenDeviceId = tokenData?.deviceId;

        if (!token || !tokenDeviceId) continue;
        if (tokenDeviceId === loginDeviceId) continue;
        if (!targetDeviceIds.includes(tokenDeviceId)) continue;

        try {
          await messaging.send({
            token,
            notification: { title, body },
            data: {
              type: "device_login",
              deviceId: String(loginDeviceId),
              deviceName: String(deviceName),
              platform: String(platform),
              loginMethod: String(loginMethod),
              eventId: String(eventId),
            },
            android: {
              priority: "high",
              notification: {
                channelId: "high_importance_channel",
                sound: "default",
                tag: `login_${eventId}`,
              },
            },
            apns: {
              payload: { aps: { sound: "default" } },
            },
          });
        } catch (error) {
          console.log("❌ LOGIN NOTIFICATION SEND ERROR:", error.message);

          if (
            error.code === "messaging/registration-token-not-registered" ||
            error.code === "messaging/invalid-registration-token"
          ) {
            await tokenDoc.ref.delete();
          }
        }
      }
    } catch (error) {
      console.log("❌ LOGIN NOTIFICATION ERROR:", error);
    }
  },
);

/* =========================================
   مراقبة العقود والإشعارات
========================================= */

exports.checkRentNotifications =
functions.scheduler.onSchedule(

  "every 12 hours",

  async () => {

    const now = new Date();

    const today = new Date(
      now.getFullYear(),
      now.getMonth(),
      now.getDate(),
    );

    console.log(
        "🔍 بدء فحص العقود...",
    );

    try {

      const snapshot =
          await db
              .collection("contracts")
              .where(
                "status",
                "==",
                "active",
              )
              .get();

      console.log(
        `📋 العقود النشطة: ${snapshot.docs.length}`,
      );

      let sent = 0;

      const userNotifications = {};

      /* =====================================
         فحص العقود
      ===================================== */

      for (const doc of snapshot.docs) {

        const contract =
            doc.data();

        let dueDate = null;

        let installmentAmount =
            null;

        let hasInstallments = false;
        let hasUnpaidInstallment = false;

        /* =====================================
           installments
        ===================================== */

        if (

            contract.installments &&

            Array.isArray(
                contract.installments,
            )

        ) {

          hasInstallments = true;

          if (contract.installments.length === 0) {
            console.log("✅ No installments - skip notification");
            continue;
          }

          for (

              let i = 0;

              i <
                  contract.installments
                      .length;

              i++

          ) {

            const inst =
                contract.installments[i];

            if (!inst.isPaid) {
              hasUnpaidInstallment = true;
            }

            const instDate =
                parseAnyDate(
                    inst.dueDate,
                );

            if (!instDate) {
              continue;
            }

            const daysRemaining =
                Math.ceil(

                  (instDate - today) /
                      86400000,

                );

            // أول قسط غير مدفوع
            if (

                !inst.isPaid &&

                daysRemaining <= 20

            ) {

              dueDate =
                  instDate;

              installmentAmount =
                  inst.amount;

              break;
            }
          }

          if (!hasUnpaidInstallment) {
            console.log("✅ All installments are paid - skip notification");
            continue;
          }
        }

        /* =====================================
           fallback
        ===================================== */

        if (

            !hasInstallments &&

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
                  contract.rentType || ""
                ).toLowerCase();

            if (

                rentType.includes(
                    "ربع",
                ) ||

                rentType.includes(
                    "quarter",
                )

            ) {

              dueDate.setMonth(
                dueDate.getMonth() + 3,
              );

            } else if (

                rentType.includes(
                    "سنوي",
                ) ||

                rentType.includes(
                    "year",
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

        /* =====================================
           لا يوجد تاريخ
        ===================================== */

        if (!dueDate) {
          continue;
        }

        const daysRemaining =
            Math.ceil(

              (dueDate - today) /
                  86400000,

            );

        /* =====================================
           خلال 20 يوم أو متأخر
        ===================================== */

        if (daysRemaining <= 20) {

          const userId =
              contract.userId;

          if (!userId) continue;

          const amount =

              installmentAmount ||

              contract.rentAmount ||

              "0";

          if (!userNotifications[userId]) {

            userNotifications[userId] =
                [];
          }

          userNotifications[userId]
              .push({

            propertyName:
                contract.propertyName ||
                "غير محدد",

            tenantName:
                contract.tenantName ||
                "مستأجر",

            phone:
                contract.phone ||
                "غير متوفر",

            contractNumber:
                contract.contractNumber ||
                "غير متوفر",

            apartmentNumber:
                contract.apartmentNumber ||
                "غير محدد",

            ownerName:
                contract.ownerName ||
                "غير محدد",

            amount,

            paymentAmount:
                installmentAmount ||
                contract.rentAmount ||
                "0",

            dueDate:
                dueDate.toLocaleDateString(
                    "ar-SA",
                ),

            paymentDate:
                dueDate.toLocaleDateString(
                    "ar-SA",
                ),

            daysRemaining,

          });

        }
      }

      /* =====================================
         إرسال الإشعارات
      ===================================== */

      for (const userId of Object.keys(userNotifications)) {

        const items =
            userNotifications[userId];

        /* =====================================
           جلب الأجهزة الموثوقة
        ===================================== */

        const trustedDevicesSnapshot =
            await db
                .collection("users")
                .doc(userId)
                .collection("tokens")
                .get();

        // ✅ التعديل الصحيح النهائي
        const trustedDevices =
            trustedDevicesSnapshot.docs.map(
                d => d.data().deviceId,
            );

        console.log(
          `✅ الأجهزة الموثوقة: ${trustedDevices.length}`,
        );

        /* =====================================
           جلب التوكنات
        ===================================== */

        const tokenSnapshot =
            await db
                .collection("users")
                .doc(userId)
                .collection("tokens")
                .get();

        if (tokenSnapshot.empty) {
          continue;
        }

        /* =====================================
           إرسال إشعار مستقل لكل دفعة
        ===================================== */

        for (const item of items) {

          const isLate =
              item.daysRemaining < 0;

          const title = isLate
              ? "⚠️ دفعة متأخرة"
              : "⏰ دفعة مستحقة قريباً";

          const body =

              `🏢 ${item.propertyName}\n` +

              `👤 ${item.tenantName}\n` +

              `📱 ${item.phone}\n` +

              `📄 رقم العقد: ${item.contractNumber}\n` +

              `🚪 رقم الشقة: ${item.apartmentNumber}\n` +

              `👨‍💼 المالك: ${item.ownerName}\n\n` +

              (
                isLate
                  ? `⚠️ متأخر ${Math.abs(item.daysRemaining)} أيام\n\n`
                  : `⏰ متبقي ${item.daysRemaining} أيام\n\n`
              ) +

              `📅 تاريخ القسط: ${item.dueDate}\n` +

              `💰 مبلغ القسط: ${item.amount} ريال\n` +

              `💵 مبلغ الدفعة: ${item.paymentAmount} ريال`;

          /* =====================================
             إرسال لكل جهاز
          ===================================== */

          for (
              const tokenDoc of tokenSnapshot.docs
          ) {

            const tokenData =
                tokenDoc.data();

            const token =
                tokenData?.token;

            const deviceId =
                tokenData?.deviceId;

            if (!token) continue;

            /* =====================================
               تجاهل الأجهزة غير الموثوقة
            ===================================== */

            if (
                !trustedDevices.includes(
                    deviceId,
                )
            ) {

              console.log(
                `⛔ جهاز غير موثوق: ${deviceId}`,
              );

              continue;
            }

            try {

              await messaging.send({

                token,

                notification: {
                  title,
                  body,
                },

                data: {
                  type: "rent_due",

                  notificationId:
                      `${Date.now()}_${Math.random()}`,
                },

                android: {

                  priority: "high",

                  notification: {

                    channelId:
                        "high_importance_channel",

                    sound: "default",

                    tag:
                        `${Date.now()}_${Math.random()}`,
                  },
                },

                apns: {
                  payload: {
                    aps: {
                      sound: "default",
                    },
                  },
                },

              });

              sent++;

              console.log(
                `✅ تم إرسال الإشعار للجهاز الموثوق`,
              );

            } catch (error) {

              console.log(
                `❌ فشل: ${error.message}`,
              );

              // حذف التوكن التالف
              if (

                  error.code ===
                      "messaging/registration-token-not-registered"

                  ||

                  error.code ===
                      "messaging/invalid-registration-token"

              ) {

                await tokenDoc.ref.delete();

                console.log(
                    "🗑️ تم حذف توكن تالف",
                );
              }
            }
          }
        }
      }

      console.log(
        `🎉 إجمالي الإشعارات: ${sent}`,
      );

      return null;

    } catch (error) {

      console.log(
        "❌ SERVER ERROR:",
        error,
      );

      return null;
    }

  },
);

/* =========================================
   إشعارات الاشتراك
   تعمل يومياً 9 صباحاً بتوقيت الرياض
   - قبل 7 أيام / 3 أيام / يوم واحد
   - يوم الانتهاء (بعد انتهاء الاشتراك)
   - لا يتكرر نفس الإشعار لنفس تاريخ الانتهاء
   - ملخص للمدير بالمشتركين الذين تم تنبيههم
========================================= */

const { onSchedule } = require("firebase-functions/v2/scheduler");

const DAY_MS = 86400000;

function formatDateAr(date) {
  const y = date.getFullYear();
  const m = String(date.getMonth() + 1).padStart(2, "0");
  const d = String(date.getDate()).padStart(2, "0");
  return `${y}/${m}/${d}`;
}

// تحديد مرحلة التنبيه حسب الأيام المتبقية
function getSubscriptionStage(endDate, now) {
  const diffMs = endDate.getTime() - now.getTime();

  if (diffMs <= 0) {
    // انتهى خلال آخر يومين فقط (حتى لا نزعج المنتهين منذ مدة)
    return diffMs > -2 * DAY_MS ? "expired" : null;
  }

  const daysLeft = Math.ceil(diffMs / DAY_MS);

  if (daysLeft <= 1) return "1";
  if (daysLeft <= 3) return "3";
  if (daysLeft <= 7) return "7";
  return null;
}

function buildSubscriptionMessage(stage, endDate, name) {
  const dateText = formatDateAr(endDate);
  const hello = name ? `مرحباً ${name}،\n` : "";

  switch (stage) {
    case "7":
      return {
        title: "📅 اشتراكك ينتهي خلال أسبوع",
        body: `${hello}ينتهي اشتراكك في Livora بتاريخ ${dateText}.\nجدّد الآن لتستمر في إدارة عقاراتك دون انقطاع.`,
      };
    case "3":
      return {
        title: "⏰ بقي 3 أيام على انتهاء اشتراكك",
        body: `${hello}ينتهي اشتراكك بتاريخ ${dateText}.\nتواصل مع الدعم الفني للتجديد.`,
      };
    case "1":
      return {
        title: "⚠️ اشتراكك ينتهي غداً",
        body: `${hello}ينتهي اشتراكك بتاريخ ${dateText}.\nبعد الانتهاء لن تتمكن من الوصول لبيانات عقاراتك حتى التجديد.`,
      };
    case "expired":
      return {
        title: "🔒 انتهى اشتراكك",
        body: `${hello}انتهى اشتراكك بتاريخ ${dateText}.\nبياناتك محفوظة، جدّد الاشتراك لاستعادة الوصول.`,
      };
    default:
      return null;
  }
}

// إرسال إشعار لكل التوكنات الصالحة لمستخدم وحذف التالف منها
async function sendToUserTokens(userId, title, body, data, tag) {
  const tokenSnapshot = await db
    .collection("users")
    .doc(userId)
    .collection("tokens")
    .get();

  let sent = 0;

  for (const tokenDoc of tokenSnapshot.docs) {
    const token = tokenDoc.data()?.token;
    if (!token) continue;

    try {
      await messaging.send({
        token,
        notification: { title, body },
        data,
        android: {
          priority: "high",
          notification: {
            channelId: "high_importance_channel",
            sound: "default",
            tag,
          },
        },
        apns: { payload: { aps: { sound: "default" } } },
      });
      sent++;
    } catch (error) {
      console.log(`❌ SUBSCRIPTION SEND ERROR (${userId}): ${error.message}`);

      if (
        error.code === "messaging/registration-token-not-registered" ||
        error.code === "messaging/invalid-registration-token"
      ) {
        await tokenDoc.ref.delete();
        console.log("🗑️ تم حذف توكن تالف");
      }
    }
  }

  return sent;
}

exports.checkSubscriptionReminders = onSchedule(
  {
    schedule: "every day 09:00",
    timeZone: "Asia/Riyadh",
    region: "us-central1",
  },
  async () => {
    const now = new Date();

    console.log("🔍 بدء فحص الاشتراكات...");

    try {
      // استعلام بحقل واحد (لا يحتاج Index مركب)
      const snapshot = await db
        .collection("users")
        .where("subscriptionEnd", ">=", new Date(now.getTime() - 2 * DAY_MS))
        .where("subscriptionEnd", "<=", new Date(now.getTime() + 8 * DAY_MS))
        .get();

      console.log(`📋 اشتراكات قريبة من الانتهاء: ${snapshot.size}`);

      let totalSent = 0;
      const adminSummary = [];

      for (const userDoc of snapshot.docs) {
        const user = userDoc.data();
        const userId = userDoc.id;

        if (user.isBlocked === true) continue;
        if (user.role === "admin") continue;

        const end = user.subscriptionEnd;
        if (!end || typeof end.toDate !== "function") continue;

        const endDate = end.toDate();
        const stage = getSubscriptionStage(endDate, now);
        if (!stage) continue;

        // الاشتراك الموقوف يدوياً لا يحتاج تذكير قبل الانتهاء
        if (stage !== "expired" && user.subscriptionStatus !== "active") continue;

        // منع التكرار: نفس المرحلة لنفس تاريخ الانتهاء
        const reminderKey = `${endDate.getTime()}_${stage}`;
        const sentKeys = Array.isArray(user.subscriptionRemindersSent)
          ? user.subscriptionRemindersSent
          : [];

        if (sentKeys.includes(reminderKey)) continue;

        const message = buildSubscriptionMessage(stage, endDate, user.name);
        if (!message) continue;

        const sent = await sendToUserTokens(
          userId,
          message.title,
          message.body,
          {
            type: "subscription_reminder",
            stage: String(stage),
            subscriptionEnd: endDate.toISOString(),
            notificationId: `sub_${userId}_${reminderKey}`,
          },
          `subscription_${userId}`,
        );

        totalSent += sent;

        // نسجل المرحلة حتى لو لم توجد توكنات، ونبقي آخر 10 فقط
        await userDoc.ref.update({
          subscriptionRemindersSent: [...sentKeys, reminderKey].slice(-10),
          lastSubscriptionReminderAt: admin.firestore.FieldValue.serverTimestamp(),
        });

        adminSummary.push({
          name: user.name || user.email || userId,
          stage,
          endDate,
        });

        console.log(`✅ تذكير اشتراك (${stage}) للمستخدم ${userId} - أجهزة: ${sent}`);
      }

      /* =====================================
         ملخص للمدراء
      ===================================== */

      if (adminSummary.length > 0) {
        const adminsSnapshot = await db
          .collection("users")
          .where("role", "==", "admin")
          .get();

        const stageText = {
          "7": "7 أيام",
          "3": "3 أيام",
          "1": "غداً",
          "expired": "انتهى",
        };

        const lines = adminSummary
          .slice(0, 8)
          .map((s) => `• ${s.name}: ${stageText[s.stage]} (${formatDateAr(s.endDate)})`);

        if (adminSummary.length > 8) {
          lines.push(`و ${adminSummary.length - 8} آخرين...`);
        }

        const title = `📊 ${adminSummary.length} اشتراك يحتاج متابعة`;
        const body = lines.join("\n");
        const todayKey = formatDateAr(now).replace(/\//g, "");

        for (const adminDoc of adminsSnapshot.docs) {
          if (adminDoc.data().isBlocked === true) continue;

          await sendToUserTokens(
            adminDoc.id,
            title,
            body,
            {
              type: "subscription_admin_summary",
              count: String(adminSummary.length),
              notificationId: `sub_admin_${todayKey}`,
            },
            `subscription_admin_${todayKey}`,
          );
        }
      }

      console.log(`🎉 إشعارات الاشتراك المرسلة: ${totalSent}`);
      return null;
    } catch (error) {
      console.log("❌ SUBSCRIPTION REMINDER ERROR:", error);
      return null;
    }
  },
);

/* =========================================
   حذف الحساب وجميع بياناته (Google Play)
========================================= */

exports.processDeletionRequest = require("./deletion").processDeletionRequest;