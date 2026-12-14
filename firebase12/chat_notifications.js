/**
 * Livora — إشعار فوري عند وصول رسالة في محادثات الصيانة
 * يُضاف إلى ملف functions/index.js الحالي:
 *     Object.assign(exports, require("./chat_notifications"));
 *
 * يقرأ توكنات المستلم من users/{uid}/tokens (نفس مكان حفظها في التطبيق)
 * ويرسل conversationId في data → التطبيق يفتح المحادثة مباشرة عند الضغط.
 */
const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const admin = require("firebase-admin");

if (!admin.apps.length) admin.initializeApp();

exports.onChatMessageCreated = onDocumentCreated(
  // غيّر المنطقة لتطابق منطقة دوالك الحالية إن لزم
  { document: "conversations/{conversationId}/messages/{messageId}" },
  async (event) => {
    const msg = event.data && event.data.data();
    if (!msg) return;

    const { conversationId } = event.params;
    const db = admin.firestore();
    const conv = (await db.doc(`conversations/${conversationId}`).get()).data();
    if (!conv) return;

    const recipients = (conv.participants || []).filter((u) => u !== msg.senderId);
    if (recipients.length === 0) return;

    const tokens = [];
    const refs = [];
    for (const uid of recipients) {
      const snap = await db.collection(`users/${uid}/tokens`).get();
      snap.forEach((d) => {
        tokens.push(d.get("token") || d.id);
        refs.push(d.ref);
      });
    }
    if (tokens.length === 0) return;

    const title = msg.senderName || "رسالة جديدة";
    const body = msg.type === "request"
      ? "🛠️ طلب صيانة جديد"
      : String(msg.text || "").slice(0, 140);

    const res = await admin.messaging().sendEachForMulticast({
      tokens,
      notification: { title, body },
      data: { type: "chat", conversationId },
      android: { priority: "high", notification: { channelId: "high_importance_channel" } },
      apns: { payload: { aps: { sound: "default" } } },
    });

    // حذف التوكنات المنتهية
    const dead = [];
    res.responses.forEach((r, i) => {
      const code = r.error && r.error.code;
      if (code === "messaging/registration-token-not-registered" ||
          code === "messaging/invalid-registration-token") {
        dead.push(refs[i].delete());
      }
    });
    await Promise.all(dead);
  }
);
