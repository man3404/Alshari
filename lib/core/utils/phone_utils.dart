/// أدوات أرقام الجوال السعودية (توحيد الصيغة + صيغ البحث في Firestore)
class PhoneUtils {
  PhoneUtils._();

  /// تحويل الأرقام العربية/الفارسية إلى إنجليزية
  static String latinDigits(String s) {
    const ar = '٠١٢٣٤٥٦٧٨٩', fa = '۰۱۲۳۴۵۶۷۸۹';
    final b = StringBuffer();
    for (final ch in s.split('')) {
      final i = ar.indexOf(ch), j = fa.indexOf(ch);
      b.write(i >= 0 ? '$i' : (j >= 0 ? '$j' : ch));
    }
    return b.toString();
  }

  /// 05xxxxxxxx لكل الصيغ (+9665.. / 009665.. / 9665.. / 5..)
  static String normalize(String phone) {
    var p = latinDigits(phone).replaceAll(RegExp(r'[\s\-()]'), '');
    if (p.startsWith('+966')) p = '0${p.substring(4)}';
    if (p.startsWith('00966')) p = '0${p.substring(5)}';
    if (p.startsWith('966')) p = '0${p.substring(3)}';
    if (p.startsWith('5') && p.length == 9) p = '0$p';
    return p;
  }

  /// رقم جوال سعودي صحيح بصيغة 05xxxxxxxx
  static bool isValidMobile(String phone) =>
      RegExp(r'^05\d{8}$').hasMatch(normalize(phone));

  /// الصيغة الدولية المطلوبة للتحقق: +9665xxxxxxxx
  static String toE164(String phone) => '+966${normalize(phone).substring(1)}';

  /// من +9665xxxxxxxx (رقم حساب Firebase) إلى 05xxxxxxxx
  static String fromE164(String? e164) =>
      (e164 == null || e164.isEmpty) ? '' : normalize(e164);

  /// كل الصيغ المحتملة لنفس الرقم كما قد تكون محفوظة في Firestore
  /// (نصوص بمسافات أو شرطات، أو أرقام int)
  static List<Object> lookupVariants(String phone) {
    final p = normalize(phone);
    if (!RegExp(r'^05\d{8}$').hasMatch(p)) return [p];
    final local = p.substring(1); // 5xxxxxxxx
    final a = local.substring(0, 2),
        b = local.substring(2, 5),
        c = local.substring(5);
    return <Object>{
      p,
      local,
      '+966$local',
      '966$local',
      '00966$local',
      '0$a $b $c',
      '+966 $a $b $c',
      '0$a-$b-$c',
      int.parse(local),
      int.parse('966$local'),
    }.toList();
  }

  /// عرض مقروء: 05x xxx xxxx
  static String pretty(String phone) {
    final p = normalize(phone);
    if (!RegExp(r'^05\d{8}$').hasMatch(p)) return phone;
    return '${p.substring(0, 3)} ${p.substring(3, 6)} ${p.substring(6)}';
  }
}
