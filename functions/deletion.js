/**
 * حذف حساب Livora وجميع بياناته تلقائياً
 *
 * يعمل عند تسجيل طلب في deletion_requests/{uid} بحالة "pending"
 * من أي مصدر: صفحة الحذف في التطبيق، صفحة الويب، أو إنشاء الطلب يدوياً من Firebase Console
 * (لطلبات البريد: أنشئ مستنداً بمعرّف = uid المستخدم وفيه status: "pending").
 *
 * لإعادة التنفيذ بعد خطأ: غيّر status إلى "pending" من Console.
 */
const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const logger = require("firebase-functions/logger");
const { initializeApp, getApps } = require("firebase-admin/app");
const { getFirestore, FieldValue } = require("firebase-admin/firestore");
const { getAuth } = require("firebase-admin/auth");
const { getStorage } = require("firebase-admin/storage");

// ═══════════════ الإعدادات ═══════════════
const REQUESTS = "deletion_requests";

// الحقول التي تحمل uid صاحب المستند — أي مستند في أي مجموعة رئيسية
// قيمة أحد هذه الحقول فيه = uid المستخدم يُحذف مع مجموعاته الفرعية
const OWNER_FIELDS = ["uid", "userId", "ownerUid", "ownerId", "createdBy"];

// مجموعات لا يُحذف منها شيء
// (سجل طلبات الحذف يبقى للتوثيق — أضف هنا أي سجلات يلزمك نظاماً الاحتفاظ بها)
const SKIP_COLLECTIONS = [REQUESTS];

// مجلدات Firebase Storage الخاصة بالمستخدم (إن وُجدت)
const storagePrefixes = (uid) => [`users/${uid}/`];
// ═════════════════════════════════════════

exports.processDeletionRequest = onDocumentWritten(
  {
    document: `${REQUESTS}/{uid}`,
    region: "us-central1",
    timeoutSeconds: 540,
    memory: "512MiB",
  },
  async (event) => {
    const change = event.data;
    if (!change) return;
    const before = change.before.exists ? change.before.data() : null;
    const after = change.after.exists ? change.after.data() : null;

    // ننفّذ فقط عند دخول الطلب حالة pending
    if (!after || after.status !== "pending") return;
    if (before && before.status === "pending") return;

    if (!getApps().length) initializeApp();
    const uid = event.params.uid;
    const reqRef = change.after.ref;
    const db = getFirestore();
    const log = logger;

    await reqRef.update({ status: "processing", startedAt: FieldValue.serverTimestamp() });

    try {
      // 1) حذف حساب الدخول أولاً لمنع أي كتابة جديدة
      try {
        await getAuth().deleteUser(uid);
      } catch (e) {
        if (e.code !== "auth/user-not-found") throw e;
      }

      // 2) جمع كل المستندات المرتبطة بالمستخدم
      const targets = new Map(); // path -> { ref, col, byId }
      const collections = await db.listCollections();

      await Promise.all(
        collections
          .filter((col) => !SKIP_COLLECTIONS.includes(col.id))
          .map(async (col) => {
            // مستند معرّفه = uid (مثل users/{uid})
            const own = col.doc(uid);
            if (!targets.has(own.path)) targets.set(own.path, { ref: own, col: col.id, byId: true });

            // مستندات تحمل uid في أحد حقول الملكية
            const snaps = await Promise.all(
              OWNER_FIELDS.map((f) => col.where(f, "==", uid).select().get())
            );
            for (const snap of snaps) {
              for (const d of snap.docs) {
                targets.set(d.ref.path, { ref: d.ref, col: col.id, byId: false });
              }
            }
          })
      );

      // عدّ المستندات الموجودة فعلاً (للتقرير)
      const list = [...targets.values()];
      const idOnly = list.filter((t) => t.byId);
      const idSnaps = idOnly.length ? await db.getAll(...idOnly.map((t) => t.ref)) : [];
      const existing = new Set(idSnaps.filter((s) => s.exists).map((s) => s.ref.path));

      const summary = {};
      let total = 0;
      for (const t of list) {
        if (t.byId && !existing.has(t.ref.path)) continue;
        summary[t.col] = (summary[t.col] || 0) + 1;
        total++;
      }

      // 3) الحذف مع المجموعات الفرعية (يشمل مستندات بلا بيانات لها مجموعات فرعية)
      for (let i = 0; i < list.length; i += 20) {
        await Promise.all(list.slice(i, i + 20).map((t) => db.recursiveDelete(t.ref)));
      }

      // 4) ملفات Storage
      try {
        const bucket = getStorage().bucket();
        for (const prefix of storagePrefixes(uid)) {
          await bucket.deleteFiles({ prefix });
        }
      } catch (e) {
        log.warn(`Storage cleanup skipped for ${uid}: ${e.message}`);
      }

      // 5) إغلاق الطلب — نزيل البريد والسبب ونُبقي uid والإحصائية فقط
      await reqRef.update({
        status: "done",
        completedAt: FieldValue.serverTimestamp(),
        deletedDocs: total,
        deletedByCollection: summary,
        email: FieldValue.delete(),
        reason: FieldValue.delete(),
      });
      log.info(`Account ${uid} deleted`, { total, summary });
    } catch (e) {
      log.error(`Deletion failed for ${uid}`, e);
      await reqRef.update({
        status: "error",
        error: String((e && e.message) || e),
        failedAt: FieldValue.serverTimestamp(),
      });
    }
  },
);