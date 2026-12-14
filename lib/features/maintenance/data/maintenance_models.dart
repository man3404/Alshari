import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

/// ═════════════════════════════════════════════════════════════
///  المهن
/// ═════════════════════════════════════════════════════════════
class Profession {
  const Profession(this.key, this.label, this.icon, this.color);

  final String key;
  final String label;
  final IconData icon;
  final Color color;

  static const List<Profession> all = [
    Profession('plumber', 'سبّاك', Icons.plumbing_rounded, Color(0xFF0284C7)),
    Profession('electrician', 'كهربائي', Icons.electrical_services_rounded,
        Color(0xFFF59E0B)),
    Profession('ac', 'فني تكييف', Icons.ac_unit_rounded, Color(0xFF06B6D4)),
    Profession(
        'carpenter', 'نجّار', Icons.carpenter_rounded, Color(0xFF92400E)),
    Profession(
        'painter', 'دهّان', Icons.format_paint_rounded, Color(0xFFDB2777)),
    Profession(
        'tiles', 'بلاط وسيراميك', Icons.grid_on_rounded, Color(0xFF7C3AED)),
    Profession(
        'blacksmith', 'حدّاد', Icons.hardware_rounded, Color(0xFF475569)),
    Profession('cleaning', 'تنظيف', Icons.cleaning_services_rounded,
        Color(0xFF0D9488)),
    Profession('pest', 'مكافحة حشرات', Icons.pest_control_rounded,
        Color(0xFF16A34A)),
    Profession('appliances', 'صيانة أجهزة', Icons.kitchen_rounded,
        Color(0xFFEA580C)),
    Profession('satellite', 'دش وشبكات', Icons.satellite_alt_rounded,
        Color(0xFF2563EB)),
    Profession('movers', 'نقل عفش', Icons.local_shipping_rounded,
        Color(0xFF9333EA)),
  ];

  static Profession of(String key) => all.firstWhere((p) => p.key == key,
      orElse: () => const Profession(
          'other', 'مهنة أخرى', Icons.handyman_rounded, Color(0xFF64748B)));
}

List<String> _strings(dynamic v) {
  if (v is List) {
    return v
        .map((e) => e.toString().trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  if (v is String && v.trim().isNotEmpty) {
    return v
        .split(RegExp(r'[,،]'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
  }
  return const [];
}

/// ═════════════════════════════════════════════════════════════
///  صاحب مهنة — مجموعة Firestore: professionals
///  isApproved يضبطه المدير فقط (قواعد الحماية تمنع غيره)
/// ═════════════════════════════════════════════════════════════
class Professional {
  const Professional({
    this.id = '',
    this.uid,
    required this.name,
    required this.profession,
    this.city = '',
    this.areas = const [],
    this.phone = '',
    this.whatsapp = '',
    this.bio = '',
    this.services = const [],
    this.yearsExperience = 0,
    this.rating = 0,
    this.ratingCount = 0,
    this.jobsCount = 0,
    this.imageUrl = '',
    this.workingHours = '',
    this.isVerified = false,
    this.isApproved = false,
    this.isAvailable = true,
    this.isFeatured = false,
  });

  final String id;

  /// حساب صاحب المهنة في التطبيق (null = يُراسَل عبر واتساب فقط)
  final String? uid;
  final String name;
  final String profession;
  final String city;
  final List<String> areas;
  final String phone;
  final String whatsapp;
  final String bio;
  final List<String> services;
  final int yearsExperience;
  final double rating;
  final int ratingCount;
  final int jobsCount;
  final String imageUrl;
  final String workingHours;
  final bool isVerified;
  final bool isApproved;
  final bool isAvailable;

  /// مقترح من الإدارة (يظهر في أعلى الدليل) — يضبطه المدير فقط
  final bool isFeatured;

  Profession get professionInfo => Profession.of(profession);

  /// يمكن مراسلته داخل التطبيق؟
  bool get hasAppAccount => (uid ?? '').isNotEmpty;

  String get whatsappNumber => whatsapp.isNotEmpty ? whatsapp : phone;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '؟';
    return parts.first.characters.first;
  }

  factory Professional.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    num n(String k) => d[k] is num ? d[k] as num : num.tryParse('${d[k]}') ?? 0;
    final uid = (d['uid'] ?? '').toString();
    return Professional(
      id: doc.id,
      uid: uid.isEmpty ? null : uid,
      name: (d['name'] ?? '').toString(),
      profession: (d['profession'] ?? 'other').toString(),
      city: (d['city'] ?? '').toString(),
      areas: _strings(d['areas']),
      phone: (d['phone'] ?? '').toString(),
      whatsapp: (d['whatsapp'] ?? '').toString(),
      bio: (d['bio'] ?? '').toString(),
      services: _strings(d['services']),
      yearsExperience: n('yearsExperience').toInt(),
      rating: n('rating').toDouble(),
      ratingCount: n('ratingCount').toInt(),
      jobsCount: n('jobsCount').toInt(),
      imageUrl: (d['imageUrl'] ?? '').toString(),
      workingHours: (d['workingHours'] ?? '').toString(),
      isVerified: d['isVerified'] == true,
      isApproved: d['isApproved'] == true,
      isAvailable: d['isAvailable'] != false,
      isFeatured: d['isFeatured'] == true,
    );
  }

  /// الحقول التي يملك صاحب المهنة تعديلها بنفسه
  Map<String, dynamic> toEditableMap() => {
        'name': name,
        'profession': profession,
        'city': city,
        'areas': areas,
        'phone': phone,
        'whatsapp': whatsapp,
        'bio': bio,
        'services': services,
        'yearsExperience': yearsExperience,
        'workingHours': workingHours,
        'isAvailable': isAvailable,
      };
}

/// ═════════════════════════════════════════════════════════════
///  المحادثات — conversations/{clientUid_professionalId}
/// ═════════════════════════════════════════════════════════════
class Conversation {
  const Conversation({
    required this.id,
    required this.participants,
    required this.clientId,
    required this.clientName,
    required this.professionalId,
    required this.professionalName,
    this.professionalUid,
    this.professionalPhone = '',
    this.profession = '',
    this.lastMessage = '',
    this.lastSenderId = '',
    this.lastMessageAt,
    this.unread = const {},
  });

  final String id;
  final List<String> participants;
  final String clientId;
  final String clientName;
  final String professionalId;
  final String professionalName;
  final String? professionalUid;
  final String professionalPhone;
  final String profession;
  final String lastMessage;
  final String lastSenderId;
  final DateTime? lastMessageAt;
  final Map<String, int> unread;

  static String idFor(String clientUid, String professionalId) =>
      '${clientUid}_$professionalId';

  bool isClient(String uid) => uid == clientId;

  /// اسم الطرف الآخر حسب من يفتح المحادثة
  String otherName(String myUid) =>
      isClient(myUid) ? professionalName : clientName;

  /// معرّف الطرف الآخر (قد يكون null إن لم يكن لصاحب المهنة حساب)
  String? otherUid(String myUid) =>
      isClient(myUid) ? professionalUid : clientId;

  int unreadFor(String uid) => unread[uid] ?? 0;

  factory Conversation.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final rawUnread = d['unread'];
    final unread = <String, int>{};
    if (rawUnread is Map) {
      rawUnread.forEach((k, v) {
        if (v is num) unread[k.toString()] = v.toInt();
      });
    }
    final at = d['lastMessageAt'];
    final pUid = (d['professionalUid'] ?? '').toString();
    return Conversation(
      id: doc.id,
      participants: _strings(d['participants']),
      clientId: (d['clientId'] ?? '').toString(),
      clientName: (d['clientName'] ?? 'عميل').toString(),
      professionalId: (d['professionalId'] ?? '').toString(),
      professionalName: (d['professionalName'] ?? '').toString(),
      professionalUid: pUid.isEmpty ? null : pUid,
      professionalPhone: (d['professionalPhone'] ?? '').toString(),
      profession: (d['profession'] ?? '').toString(),
      lastMessage: (d['lastMessage'] ?? '').toString(),
      lastSenderId: (d['lastSenderId'] ?? '').toString(),
      lastMessageAt: at is Timestamp ? at.toDate() : null,
      unread: unread,
    );
  }
}

/// درجة الاستعجال في طلب الصيانة
const Map<String, String> requestUrgencies = {
  'normal': 'عادي',
  'urgent': 'عاجل',
  'emergency': 'طارئ',
};

/// طلب صيانة مرفق برسالة
class MaintenanceRequest {
  const MaintenanceRequest({
    required this.description,
    this.propertyId,
    this.propertyName = '',
    this.unit = '',
    this.urgency = 'normal',
    this.preferredTime = '',
  });

  final String description;
  final String? propertyId;
  final String propertyName;
  final String unit;
  final String urgency;
  final String preferredTime;

  String get urgencyLabel => requestUrgencies[urgency] ?? 'عادي';

  Color get urgencyColor => switch (urgency) {
        'emergency' => const Color(0xFFDC2626),
        'urgent' => const Color(0xFFD97706),
        _ => const Color(0xFF16A34A),
      };

  factory MaintenanceRequest.fromMap(Map<String, dynamic> m) =>
      MaintenanceRequest(
        description: (m['description'] ?? '').toString(),
        propertyId: m['propertyId'] as String?,
        propertyName: (m['propertyName'] ?? '').toString(),
        unit: (m['unit'] ?? '').toString(),
        urgency: (m['urgency'] ?? 'normal').toString(),
        preferredTime: (m['preferredTime'] ?? '').toString(),
      );

  Map<String, dynamic> toMap() => {
        'description': description,
        'propertyId': propertyId,
        'propertyName': propertyName,
        'unit': unit,
        'urgency': urgency,
        'preferredTime': preferredTime,
      };

  /// نص مختصر (لآخر رسالة في القائمة وللواتساب)
  String get summary {
    final parts = <String>[
      'طلب صيانة ($urgencyLabel)',
      if (propertyName.isNotEmpty) 'العقار: $propertyName',
      if (unit.isNotEmpty) 'الموقع: $unit',
      description,
      if (preferredTime.isNotEmpty) 'الوقت المناسب: $preferredTime',
    ];
    return parts.join('\n');
  }
}

/// رسالة — conversations/{id}/messages
class ChatMessage {
  const ChatMessage({
    required this.id,
    required this.senderId,
    required this.senderName,
    required this.text,
    this.type = 'text',
    this.request,
    this.createdAt,
  });

  final String id;
  final String senderId;
  final String senderName;
  final String text;

  /// text | request
  final String type;
  final MaintenanceRequest? request;
  final DateTime? createdAt;

  bool get isRequest => type == 'request' && request != null;

  factory ChatMessage.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final at = d['createdAt'];
    final req = d['request'];
    return ChatMessage(
      id: doc.id,
      senderId: (d['senderId'] ?? '').toString(),
      senderName: (d['senderName'] ?? '').toString(),
      text: (d['text'] ?? '').toString(),
      type: (d['type'] ?? 'text').toString(),
      request: req is Map
          ? MaintenanceRequest.fromMap(Map<String, dynamic>.from(req))
          : null,
      // الرسالة المرسلة للتو تصل بدون وقت السيرفر → نستخدم الوقت الحالي
      createdAt: at is Timestamp ? at.toDate() : DateTime.now(),
    );
  }
}

/// ═════════════════════════════════════════════════════════════
///  جهات اتصالي — users/{uid}/my_professionals
///  خاصة بالمستخدم فقط ولا يراها أحد غيره:
///   - private   : صاحب مهنة أضافه المستخدم بنفسه (سبّاكه الخاص مثلاً)
///   - directory : صاحب مهنة حفظه من دليل الإدارة (نسخة + رابط للملف)
/// ═════════════════════════════════════════════════════════════
class MyContact {
  const MyContact({
    this.id = '',
    required this.name,
    required this.profession,
    this.phone = '',
    this.whatsapp = '',
    this.city = '',
    this.notes = '',
    this.isFavorite = false,
    this.source = 'private',
    this.professionalId,
    this.createdAt,
  });

  final String id;
  final String name;
  final String profession;
  final String phone;
  final String whatsapp;
  final String city;
  final String notes;
  final bool isFavorite;

  /// private | directory
  final String source;

  /// معرّف صاحب المهنة في الدليل (للمحفوظ من الدليل فقط)
  final String? professionalId;
  final DateTime? createdAt;

  bool get isPrivate => source != 'directory';

  Profession get professionInfo => Profession.of(profession);

  String get whatsappNumber => whatsapp.isNotEmpty ? whatsapp : phone;

  /// معرّف ثابت للمحفوظ من الدليل حتى لا يتكرر
  static String directoryId(String professionalId) => 'dir_$professionalId';

  factory MyContact.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = doc.data() ?? const <String, dynamic>{};
    final at = d['createdAt'];
    final pid = (d['professionalId'] ?? '').toString();
    return MyContact(
      id: doc.id,
      name: (d['name'] ?? '').toString(),
      profession: (d['profession'] ?? 'other').toString(),
      phone: (d['phone'] ?? '').toString(),
      whatsapp: (d['whatsapp'] ?? '').toString(),
      city: (d['city'] ?? '').toString(),
      notes: (d['notes'] ?? '').toString(),
      isFavorite: d['isFavorite'] == true,
      source: (d['source'] ?? 'private').toString(),
      professionalId: pid.isEmpty ? null : pid,
      createdAt: at is Timestamp ? at.toDate() : null,
    );
  }

  /// من بطاقة في الدليل
  factory MyContact.fromProfessional(Professional p) => MyContact(
        id: directoryId(p.id),
        name: p.name,
        profession: p.profession,
        phone: p.phone,
        whatsapp: p.whatsapp,
        city: p.city,
        isFavorite: true,
        source: 'directory',
        professionalId: p.id,
      );

  Map<String, dynamic> toMap() => {
        'name': name,
        'profession': profession,
        'phone': phone,
        'whatsapp': whatsapp,
        'city': city,
        'notes': notes,
        'isFavorite': isFavorite,
        'source': source,
        'professionalId': professionalId,
      };
}
