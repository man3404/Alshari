import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:liver/core/utils/phone_utils.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';

/// ═════════════════════════════════════════════════════════════
///  دليل أصحاب المهن (professionals)
/// ═════════════════════════════════════════════════════════════
class ProfessionalsRepository {
  ProfessionalsRepository._();

  static CollectionReference<Map<String, dynamic>> get _col =>
      AppDb.instance.collection('professionals');

  static String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  /// المعتمدون فقط — المتاحون ثم الموثّقون ثم الأعلى تقييماً
  static Stream<List<Professional>> watchApproved() => _col
      .where('isApproved', isEqualTo: true)
      .snapshots()
      .map((s) => s.docs.map(Professional.fromDoc).toList()
        ..sort((a, b) {
          if (a.isAvailable != b.isAvailable) return a.isAvailable ? -1 : 1;
          if (a.isVerified != b.isVerified) return a.isVerified ? -1 : 1;
          final r = b.rating.compareTo(a.rating);
          if (r != 0) return r;
          return b.ratingCount.compareTo(a.ratingCount);
        }));

  /// ملف صاحب المهنة الخاص بالمستخدم الحالي (إن سجّل كمقدم خدمة)
  static Future<Professional?> fetchMine() async {
    final s = await _col.where('uid', isEqualTo: uid).limit(1).get();
    return s.docs.isEmpty ? null : Professional.fromDoc(s.docs.first);
  }

  /// ملف صاحب مهنة بمعرّفه (null إن حُذف أو أوقفت الإدارة ظهوره)
  static Future<Professional?> fetchById(String id) async {
    try {
      final d = await _col.doc(id).get();
      if (!d.exists) return null;
      final p = Professional.fromDoc(d);
      return p.isApproved ? p : null;
    } catch (_) {
      return null;
    }
  }

  /// ملف صاحب المهنة المسجّل بهذا الجوال (حقل phone أو whatsapp بأي صيغة)
  /// استعلام مستقل لكل صيغة حتى يتوافق مع قواعد الحماية — المعتمد أولاً
  static Future<Professional?> findByPhone(String phone) async {
    final errors = <Object>[];
    Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> query(
            String field, Object v) =>
        _col
            .where(field, isEqualTo: v)
            .limit(5)
            .get()
            .then((r) => r.docs)
            .catchError((Object e) {
          errors.add(e);
          return <QueryDocumentSnapshot<Map<String, dynamic>>>[];
        });

    final variants = PhoneUtils.lookupVariants(phone);
    final results = await Future.wait([
      for (final field in const ['phone', 'whatsapp'])
        for (final v in variants) query(field, v),
    ]);
    if (errors.isNotEmpty && errors.length == results.length) {
      throw errors.first;
    }

    final seen = <String>{};
    final found = <Professional>[
      for (final docs in results)
        for (final d in docs)
          if (seen.add(d.id)) Professional.fromDoc(d),
    ];
    if (found.isEmpty) return null;
    found.sort((a, b) => (a.isApproved == b.isApproved)
        ? 0
        : a.isApproved
            ? -1
            : 1);
    return found.first;
  }

  /// متابعة ملف صاحب مهنة (للبوابة: الحالة والاعتماد يتحدثان مباشرة)
  static Stream<Professional?> watchById(String id) => _col
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? Professional.fromDoc(d) : null);

  /// حالة الاستعداد لاستقبال الطلبات
  static Future<void> setAvailable(String id, bool available) =>
      _col.doc(id).update({
        'isAvailable': available,
        'updatedAt': FieldValue.serverTimestamp(),
      });

  /// ربط الملف بحساب الجوال الموثّق (OTP) حتى تصله محادثات العملاء
  static Future<void> linkToCurrentUser(Professional p) async {
    final me = uid;
    if (me.isEmpty || p.uid == me) return;
    await _col.doc(p.id).update({
      'uid': me,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  /// إنشاء أو تحديث ملف صاحب المهنة — الاعتماد والتوثيق من الإدارة فقط
  static Future<void> saveMine(Professional p) async {
    if (p.id.isEmpty) {
      await _col.add({
        ...p.toEditableMap(),
        'uid': uid,
        'isApproved': false,
        'isVerified': false,
        'rating': 0,
        'ratingCount': 0,
        'jobsCount': 0,
        'isFeatured': false,
        'imageUrl': '',
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    } else {
      await _col.doc(p.id).update({
        ...p.toEditableMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }
}

/// ═════════════════════════════════════════════════════════════
///  جهات اتصالي (خاصة بكل مستخدم) — users/{uid}/my_professionals
/// ═════════════════════════════════════════════════════════════
class MyContactsRepository {
  MyContactsRepository._();

  static CollectionReference<Map<String, dynamic>> get _col =>
      AppDb.instance
          .collection('users')
          .doc(FirebaseAuth.instance.currentUser?.uid ?? '_')
          .collection('my_professionals');

  /// المفضلة أولاً ثم الأحدث
  static Stream<List<MyContact>> watch() =>
      _col.snapshots().map((s) => s.docs.map(MyContact.fromDoc).toList()
        ..sort((a, b) {
          if (a.isFavorite != b.isFavorite) return a.isFavorite ? -1 : 1;
          return (b.createdAt ?? DateTime.now())
              .compareTo(a.createdAt ?? DateTime.now());
        }));

  /// معرّفات أصحاب المهن المحفوظين من الدليل (لإظهار القلب ممتلئاً)
  static Stream<Set<String>> watchSavedIds() => watch().map((l) => {
        for (final c in l)
          if (c.professionalId != null) c.professionalId!,
      });

  /// إضافة/تعديل جهة خاصة
  static Future<void> save(MyContact c) async {
    if (c.id.isEmpty) {
      await _col.add({
        ...c.toMap(),
        'source': 'private',
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else {
      await _col.doc(c.id).update({
        ...c.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  /// حفظ صاحب مهنة من الدليل في المفضلة
  static Future<void> saveFromDirectory(Professional p) =>
      _col.doc(MyContact.directoryId(p.id)).set({
        ...MyContact.fromProfessional(p).toMap(),
        'createdAt': FieldValue.serverTimestamp(),
      });

  static Future<void> removeFromDirectory(String professionalId) =>
      _col.doc(MyContact.directoryId(professionalId)).delete();

  /// حفظ / إزالة (للقلب في الدليل) — يرجع الحالة الجديدة
  static Future<bool> toggleDirectory(Professional p, bool saved) async {
    if (saved) {
      await removeFromDirectory(p.id);
      return false;
    }
    await saveFromDirectory(p);
    return true;
  }

  static Future<void> setFavorite(String id, bool fav) =>
      _col.doc(id).update({'isFavorite': fav});

  static Future<void> setNotes(String id, String notes) =>
      _col.doc(id).update({'notes': notes});

  static Future<void> delete(String id) => _col.doc(id).delete();
}

/// ═════════════════════════════════════════════════════════════
///  المراسلة داخل التطبيق (conversations + messages)
/// ═════════════════════════════════════════════════════════════
class ChatRepository {
  ChatRepository._();

  static FirebaseFirestore get _db => AppDb.instance;

  static CollectionReference<Map<String, dynamic>> get _conv =>
      _db.collection('conversations');

  static String get uid => FirebaseAuth.instance.currentUser?.uid ?? '';

  static String? _cachedName;
  static String? _cachedNameUid;

  /// اسم المستخدم من users/{uid}.name (يُخزَّن مؤقتاً)
  static Future<String> myName() async {
    if (_cachedName != null && _cachedNameUid == uid) return _cachedName!;
    var name = FirebaseAuth.instance.currentUser?.displayName ?? '';
    try {
      final doc = await _db.collection('users').doc(uid).get();
      final n = (doc.data()?['name'] ?? '').toString().trim();
      if (n.isNotEmpty) name = n;
    } catch (_) {}
    _cachedName = name.isEmpty ? 'عميل' : name;
    _cachedNameUid = uid;
    return _cachedName!;
  }

  /// يفتح (أو ينشئ) محادثة بين المستخدم الحالي وصاحب المهنة ويرجع معرّفها
  static Future<String> openWith(Professional p) async {
    final me = uid;
    final id = Conversation.idFor(me, p.id);
    final ref = _conv.doc(id);
    final snap = await ref.get();

    if (!snap.exists) {
      await ref.set({
        'participants': [me, if (p.hasAppAccount) p.uid!],
        'clientId': me,
        'clientName': await myName(),
        'professionalId': p.id,
        'professionalUid': p.uid,
        'professionalName': p.name,
        'professionalPhone': p.whatsappNumber,
        'profession': p.profession,
        'lastMessage': '',
        'lastSenderId': '',
        'lastMessageAt': FieldValue.serverTimestamp(),
        'unread': <String, int>{},
        'createdAt': FieldValue.serverTimestamp(),
      });
    } else if (p.hasAppAccount) {
      // صاحب المهنة ربط حسابه بعد بدء المحادثة → نضيفه للمشاركين
      final c = Conversation.fromDoc(snap);
      if (!c.participants.contains(p.uid)) {
        await ref.update({
          'participants': FieldValue.arrayUnion([p.uid]),
          'professionalUid': p.uid,
        });
      }
    }
    return id;
  }

  static Stream<Conversation?> watchConversation(String id) => _conv
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? Conversation.fromDoc(d) : null);

  static Stream<List<ChatMessage>> watchMessages(String id) => _conv
      .doc(id)
      .collection('messages')
      .orderBy('createdAt', descending: true)
      .limit(300)
      .snapshots()
      .map((s) => s.docs.map(ChatMessage.fromDoc).toList());

  /// محادثاتي (كعميل أو كصاحب مهنة) — الأحدث أولاً
  static Stream<List<Conversation>> watchMine() => _conv
      .where('participants', arrayContains: uid)
      .snapshots()
      .map((s) => s.docs.map(Conversation.fromDoc).toList()
        ..sort((a, b) => (b.lastMessageAt ?? DateTime(2000))
            .compareTo(a.lastMessageAt ?? DateTime(2000))));

  /// مجموع الرسائل غير المقروءة (لشارة الإشعار)
  static Stream<int> watchUnreadTotal() => watchMine().map(
      (list) => list.fold<int>(0, (sum, c) => sum + c.unreadFor(uid)));

  static Future<void> sendText(Conversation c, String text) =>
      _send(c, text: text.trim(), type: 'text');

  static Future<void> sendRequest(Conversation c, MaintenanceRequest r) =>
      _send(c, text: r.summary, type: 'request', request: r);

  static Future<void> _send(
    Conversation c, {
    required String text,
    required String type,
    MaintenanceRequest? request,
  }) async {
    if (text.isEmpty) return;
    final me = uid;
    final other = c.otherUid(me);
    final convRef = _conv.doc(c.id);
    final msgRef = convRef.collection('messages').doc();
    final preview = type == 'request' ? '🛠️ طلب صيانة: ${request!.description}' : text;

    final batch = _db.batch();
    batch.set(msgRef, {
      'senderId': me,
      'senderName': await myName(),
      'text': text,
      'type': type,
      if (request != null) 'request': request.toMap(),
      'createdAt': FieldValue.serverTimestamp(),
    });
    batch.update(convRef, {
      'lastMessage': preview.length > 120 ? preview.substring(0, 120) : preview,
      'lastSenderId': me,
      'lastMessageAt': FieldValue.serverTimestamp(),
      if (other != null && other.isNotEmpty) 'unread.$other': FieldValue.increment(1),
    });
    await batch.commit();
  }

  /// تصفير غير المقروء للمستخدم الحالي
  static Future<void> markRead(Conversation c) async {
    if (c.unreadFor(uid) == 0) return;
    try {
      await _conv.doc(c.id).update({'unread.$uid': 0});
    } catch (_) {}
  }
}
