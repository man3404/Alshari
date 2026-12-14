/**
 * بيانات تجريبية لأصحاب المهن (أسماء وأرقام وهمية) لتجربة قسم الصيانة.
 * التشغيل (مرة واحدة) من مجلد functions بعد تسجيل الدخول بـ firebase CLI:
 *     node seed_professionals.js
 * احذفها لاحقاً من Firestore قبل الإطلاق الفعلي.
 */
const admin = require("firebase-admin");
admin.initializeApp();
const db = admin.firestore();

const demo = [
  { name: "أبو فهد", profession: "plumber", city: "الرياض", areas: ["النرجس", "الياسمين", "الملقا"],
    phone: "0500000001", bio: "سباك بخبرة طويلة في كشف التسربات وتمديدات المياه.", services: ["كشف تسربات", "تسليك مجاري", "تركيب سخانات"],
    yearsExperience: 12, rating: 4.8, ratingCount: 64, jobsCount: 210, isVerified: true, workingHours: "يومياً 8 ص - 10 م" },
  { name: "سالم الكهربائي", profession: "electrician", city: "الرياض", areas: ["العليا", "الورود"],
    phone: "0500000002", bio: "تمديدات وصيانة كهربائية للشقق والفلل.", services: ["تمديد", "لوحات كهرباء", "إنارة"],
    yearsExperience: 8, rating: 4.6, ratingCount: 31, jobsCount: 95, isVerified: true, workingHours: "9 ص - 9 م" },
  { name: "مؤسسة البرودة", profession: "ac", city: "جدة", areas: ["الروضة", "الصفا"],
    phone: "0500000003", bio: "تركيب وصيانة وتنظيف المكيفات السبليت والمركزي.", services: ["تنظيف مكيفات", "تعبئة فريون", "تركيب سبليت"],
    yearsExperience: 10, rating: 4.9, ratingCount: 120, jobsCount: 400, isVerified: true, workingHours: "على مدار الأسبوع" },
  { name: "ورشة النجار", profession: "carpenter", city: "الدمام", areas: ["الفيصلية"],
    phone: "0500000004", bio: "أبواب وخزائن ومطابخ حسب الطلب.", services: ["أبواب", "خزائن", "مطابخ"],
    yearsExperience: 15, rating: 0, ratingCount: 0, jobsCount: 0, isVerified: false, workingHours: "السبت - الخميس" },
  { name: "لمسة دهان", profession: "painter", city: "الرياض", areas: ["الربوة", "السليمانية"],
    phone: "0500000005", bio: "دهانات داخلية وخارجية وورق جدران.", services: ["دهان داخلي", "ورق جدران", "معالجة رطوبة"],
    yearsExperience: 6, rating: 4.4, ratingCount: 18, jobsCount: 52, isVerified: false, workingHours: "8 ص - 6 م" },
  { name: "نظافة برو", profession: "cleaning", city: "الرياض", areas: ["كل الأحياء"],
    phone: "0500000006", bio: "تنظيف شقق قبل التسليم وبعد خروج المستأجر.", services: ["تنظيف عميق", "تنظيف واجهات", "تعقيم"],
    yearsExperience: 5, rating: 4.7, ratingCount: 44, jobsCount: 160, isVerified: true, workingHours: "يومياً" },
];

(async () => {
  const batch = db.batch();
  for (const p of demo) {
    batch.set(db.collection("professionals").doc(), {
      ...p, whatsapp: "", imageUrl: "", uid: null,
      isApproved: true, isAvailable: true,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    });
  }
  await batch.commit();
  console.log(`✅ تمت إضافة ${demo.length} أصحاب مهن تجريبيين`);
})();
