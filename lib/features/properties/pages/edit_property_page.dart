import 'package:liver/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// ألوان الصفحة — مربوطة بـ AppColors حتى يبقى التطبيق موحّداً
class _C {
  static const Color goldPrimary = AppColors.goldPrimary;
  // ignore: unused_field
  static const Color goldDark = AppColors.goldDark;
  static const Color goldText = AppColors.goldText;

  static const Color whiteBg = AppColors.whiteBg;
  static const Color whiteCard = AppColors.whiteCard;
  static const Color fieldBg = AppColors.fieldBg;

  static const Color borderGray = AppColors.borderLight;

  static const Color textDark = AppColors.textDark;
  // ignore: unused_field
  static const Color textBody = AppColors.textBody;
  static const Color textHint = AppColors.textHint;
  static const Color textSub = AppColors.textSubDark;
}

class EditPropertyPage extends StatefulWidget {
  final String propertyId;
  final Map<String, dynamic> data;

  const EditPropertyPage({
    super.key,
    required this.propertyId,
    required this.data,
  });

  @override
  State<EditPropertyPage> createState() => _EditPropertyPageState();
}

class _EditPropertyPageState extends State<EditPropertyPage>
    with SingleTickerProviderStateMixin {
  late TextEditingController cityController;
  late TextEditingController districtController;
  late TextEditingController ownerNameController;
  late TextEditingController phoneController;

  /// أنواع العقار
  static const List<String> _propertyTypes = ['سكني', 'تجاري', 'صناعي'];
  String? _propertyType;

  bool isLoading = false;

  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  @override
  void initState() {
    super.initState();

    cityController = TextEditingController(
      text: widget.data['city'],
    );

    districtController = TextEditingController(
      text: widget.data['district'],
    );

    ownerNameController = TextEditingController(
      text: widget.data['ownerName'],
    );

    phoneController = TextEditingController(
      text: widget.data['phone'],
    );

    // العقارات القديمة قد لا تحتوي على نوع
    final savedType = widget.data['propertyType'];
    _propertyType = _propertyTypes.contains(savedType) ? savedType : null;

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(
        milliseconds: 900,
      ),
    );

    _fadeAnimation = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOut,
    );

    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
    );

    _controller.forward();
  }

  @override
  void dispose() {
    cityController.dispose();
    districtController.dispose();
    ownerNameController.dispose();
    phoneController.dispose();

    _controller.dispose();

    super.dispose();
  }

  Future<void> updateProperty() async {
    setState(() => isLoading = true);

    try {
      // تحديث العقار
      await AppDb.instance
          .collection('properties')
          .doc(widget.propertyId)
          .update({
        'city': cityController.text.trim(),
        'district': districtController.text.trim(),
        'propertyType': _propertyType,
        'ownerName': ownerNameController.text.trim(),
        'phone': phoneController.text.trim(),
      });

      // تحديث العقود
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final contractsSnapshot = await AppDb.instance
          .collection('contracts')
          .where('propertyId', isEqualTo: widget.propertyId)
          .where('userId', isEqualTo: uid)
          .get();

      for (var doc in contractsSnapshot.docs) {
        await doc.reference.update({
          'ownerName': ownerNameController.text.trim(),
          'ownerPhone': phoneController.text.trim(),
          'city': cityController.text.trim(),
          'district': districtController.text.trim(),
          'propertyName': cityController.text.trim(),
        });
      }

      // تحديث المستأجرين
      // ⚠️ سابقاً: كان يعدّل كل مستأجري المدينة لكل الملاك. الآن: هذا المستخدم فقط
      final tenantsSnapshot = await AppDb.instance
          .collection('tenants')
          .where('userId', isEqualTo: uid)
          .where('propertyName', isEqualTo: widget.data['city'])
          .get();

      for (var doc in tenantsSnapshot.docs) {
        final pid = doc.data()['propertyId'];
        if (pid != null && pid != widget.propertyId) continue;
        await doc.reference.update({
          'ownerName': ownerNameController.text.trim(),
          'ownerPhone': phoneController.text.trim(),
          'city': cityController.text.trim(),
          'district': districtController.text.trim(),
          'propertyName': cityController.text.trim(),
        });
      }

      if (mounted) {
        _showSnack(
          "تم تحديث العقار بنجاح ✓",
          Colors.green.shade700,
        );

        Navigator.pop(context);
      }
    } catch (e) {
      _showSnack(
        "حدث خطأ: $e",
        Colors.red.shade700,
      );
    }

    if (mounted) {
      setState(() => isLoading = false);
    }
  }

  void _showSnack(
    String msg,
    Color color,
  ) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          msg,
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
          ),
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
        ),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  Widget buildField({
    required String hint,
    required IconData icon,
    required TextEditingController controller,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextField(
        controller: controller,
        textAlign: TextAlign.right,
        textDirection: TextDirection.rtl,
        style: const TextStyle(
          color: _C.textDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: const TextStyle(
            color: _C.textHint,
            fontSize: 14,
            fontWeight: FontWeight.w400,
          ),
          prefixIcon: Icon(
            icon,
            color: _C.goldPrimary,
            size: 21,
          ),
          filled: true,
          fillColor: _C.fieldBg,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 17,
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: _C.borderGray,
              width: 1,
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: _C.goldPrimary,
              width: 1.8,
            ),
          ),
        ),
      ),
    );
  }

  // قائمة نوع العقار
  Widget buildPropertyTypeDropdown() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: DropdownButtonFormField<String>(
          value: _propertyType,
          isExpanded: true,
          dropdownColor: _C.whiteCard,
          borderRadius: BorderRadius.circular(14),
          icon: const Icon(
            Icons.keyboard_arrow_down_rounded,
            color: _C.goldPrimary,
          ),
          style: const TextStyle(
            color: _C.textDark,
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
          hint: const Text(
            "نوع العقار",
            style: TextStyle(
              color: _C.textHint,
              fontSize: 14,
              fontWeight: FontWeight.w400,
            ),
          ),
          items: _propertyTypes
              .map(
                (t) => DropdownMenuItem<String>(
                  value: t,
                  child: Text(t),
                ),
              )
              .toList(),
          onChanged: (v) => setState(() => _propertyType = v),
          decoration: InputDecoration(
            prefixIcon: const Icon(
              Icons.category,
              color: _C.goldPrimary,
              size: 21,
            ),
            filled: true,
            fillColor: _C.fieldBg,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 17,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: _C.borderGray,
                width: 1,
              ),
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: const BorderSide(
                color: _C.goldPrimary,
                width: 1.8,
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _C.whiteBg,
      body: FadeTransition(
        opacity: _fadeAnimation,
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: 24,
              vertical: 20,
            ),
            child: SlideTransition(
              position: _slideAnimation,
              child: Column(
                children: [
                  // زر الرجوع
                  Align(
                    alignment: Alignment.centerRight,
                    child: GestureDetector(
                      onTap: () => Navigator.pop(context),
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: _C.whiteCard,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: _C.borderGray,
                          ),
                        ),
                        child: const Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: _C.textDark,
                          size: 18,
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // الشعار
                  Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      color: _C.goldPrimary,
                      borderRadius: BorderRadius.circular(22),
                      boxShadow: [
                        BoxShadow(
                          color: _C.goldPrimary.withValues(alpha: 0.40),
                          blurRadius: 22,
                          offset: const Offset(0, 8),
                        ),
                      ],
                    ),
                    child: const Icon(
                      Icons.add_business_rounded,
                      size: 42,
                      color: Color(0xFF4A3000),
                    ),
                  ),

                  const SizedBox(height: 18),

                  // العنوان
                  const Text(
                    "تعديل العقار",
                    style: TextStyle(
                      fontSize: 30,
                      fontWeight: FontWeight.w900,
                      color: _C.textDark,
                    ),
                  ),

                  const SizedBox(height: 6),

                  const Text(
                    "قم بتعديل بيانات العقار وحفظها",
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _C.textSub,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w500,
                    ),
                  ),

                  const SizedBox(height: 32),

                  // البطاقة
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      22,
                      26,
                      22,
                      22,
                    ),
                    decoration: BoxDecoration(
                      color: _C.whiteCard,
                      borderRadius: BorderRadius.circular(26),
                      border: Border.all(
                        color: _C.borderGray,
                        width: 1,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.07),
                          blurRadius: 28,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // عنوان البطاقة
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 6,
                              ),
                              decoration: BoxDecoration(
                                color: _C.goldPrimary,
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: const Text(
                                "تعديل",
                                style: TextStyle(
                                  color: _C.goldText,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            const Text(
                              "بيانات العقار",
                              style: TextStyle(
                                color: _C.textDark,
                                fontSize: 22,
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 6),

                        const Align(
                          alignment: Alignment.centerRight,
                          child: Text(
                            "قم بتعديل تفاصيل العقار",
                            style: TextStyle(
                              color: _C.textSub,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),

                        const SizedBox(height: 22),

                        buildField(
                          hint: "المدينة",
                          icon: Icons.location_city,
                          controller: cityController,
                        ),

                        buildPropertyTypeDropdown(),

                        buildField(
                          hint: "الحي",
                          icon: Icons.map,
                          controller: districtController,
                        ),

                        buildField(
                          hint: "اسم المالك",
                          icon: Icons.person,
                          controller: ownerNameController,
                        ),

                        buildField(
                          hint: "رقم الجوال",
                          icon: Icons.phone,
                          controller: phoneController,
                        ),

                        const SizedBox(height: 24),

                        // زر الحفظ
                        isLoading
                            ? const Center(
                                child: SizedBox(
                                  width: 28,
                                  height: 28,
                                  child: CircularProgressIndicator(
                                    color: _C.goldPrimary,
                                    strokeWidth: 2.5,
                                  ),
                                ),
                              )
                            : GestureDetector(
                                onTap: updateProperty,
                                child: Container(
                                  width: double.infinity,
                                  height: 54,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    color: _C.goldPrimary,
                                    boxShadow: [
                                      BoxShadow(
                                        color: _C.goldPrimary
                                            .withValues(alpha: 0.40),
                                        blurRadius: 18,
                                        offset: const Offset(0, 7),
                                      ),
                                    ],
                                  ),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: const [
                                      Icon(
                                        Icons.save_rounded,
                                        color: _C.goldText,
                                        size: 20,
                                      ),
                                      SizedBox(width: 10),
                                      Text(
                                        "حفظ التعديلات",
                                        style: TextStyle(
                                          fontSize: 17,
                                          fontWeight: FontWeight.w900,
                                          color: _C.goldText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 30),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
