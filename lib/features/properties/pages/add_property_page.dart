import 'package:liver/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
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

class AddPropertyPage extends StatefulWidget {
  const AddPropertyPage({super.key});

  @override
  State<AddPropertyPage> createState() => _AddPropertyPageState();
}

class _AddPropertyPageState extends State<AddPropertyPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  final _cityController = TextEditingController();
  final _districtController = TextEditingController();
  final _ownerNameController = TextEditingController();
  final _phoneController = TextEditingController();

  /// أنواع العقار
  static const List<String> _propertyTypes = ['سكني', 'تجاري', 'صناعي'];
  String? _propertyType;

  bool _isLoading = false;

  late AnimationController _controller;
  late Animation<double> _fadeAnimation;
  late Animation<Offset> _slideAnimation;

  String get _userId => FirebaseAuth.instance.currentUser?.uid ?? '';

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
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
    _cityController.dispose();
    _districtController.dispose();
    _ownerNameController.dispose();
    _phoneController.dispose();

    _controller.dispose();

    super.dispose();
  }

  Future<void> _saveProperty() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      await AppDb.instance.collection('properties').add({
        'userId': _userId,
        'city': _cityController.text.trim(),
        'district': _districtController.text.trim(),
        'propertyType': _propertyType,
        'ownerName': _ownerNameController.text.trim(),
        'phone': _phoneController.text.trim(),
        'createdAt': FieldValue.serverTimestamp(),
      });

      if (mounted) {
        _showSnack(
          "تم إضافة العقار بنجاح ✓",
          Colors.green.shade700,
        );

        Navigator.pop(context, true);
      }
    } catch (e) {
      _showSnack(
        "حدث خطأ: $e",
        Colors.red.shade700,
      );
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  void _showSnack(String msg, Color color) {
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

  // الحقول
  Widget _buildField({
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    TextInputType keyboardType = TextInputType.text,
  }) {
    return Padding(
      padding: const EdgeInsets.only(
        bottom: 16,
      ),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        textAlign: TextAlign.right,
        textDirection: TextDirection.rtl,
        style: const TextStyle(
          color: _C.textDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        validator: (v) {
          if (v == null || v.trim().isEmpty) {
            return "هذا الحقل مطلوب";
          }
          return null;
        },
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
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(
              color: Colors.red.shade700,
              width: 1,
            ),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: BorderSide(
              color: Colors.red.shade700,
              width: 1.5,
            ),
          ),
          errorStyle: TextStyle(
            color: Colors.red.shade700,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  // قائمة نوع العقار
  Widget _buildPropertyTypeDropdown() {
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
          validator: (v) => v == null ? "اختر نوع العقار" : null,
          decoration: InputDecoration(
            prefixIcon: const Icon(
              Icons.category_outlined,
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
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: Colors.red.shade700,
                width: 1,
              ),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(14),
              borderSide: BorderSide(
                color: Colors.red.shade700,
                width: 1.5,
              ),
            ),
            errorStyle: TextStyle(
              color: Colors.red.shade700,
              fontSize: 12,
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
              child: Form(
                key: _formKey,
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
                      "إضافة عقار جديد",
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: _C.textDark,
                      ),
                    ),

                    const SizedBox(height: 6),

                    const Text(
                      "أدخل بيانات العقار لحفظه في النظام",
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
                                  "عقار جديد",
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
                              "أدخل تفاصيل العقار كاملة",
                              style: TextStyle(
                                color: _C.textSub,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),

                          const SizedBox(height: 22),

                          _buildField(
                            hint: "تفاصيل العقار",
                            icon: Icons.home_work_outlined,
                            controller: _cityController,
                          ),

                          _buildPropertyTypeDropdown(),

                          _buildField(
                            hint: "المدينة والحي",
                            icon: Icons.location_on_outlined,
                            controller: _districtController,
                          ),

                          _buildField(
                            hint: "اسم المالك",
                            icon: Icons.person_outline_rounded,
                            controller: _ownerNameController,
                          ),

                          _buildField(
                            hint: "رقم الجوال",
                            icon: Icons.phone_outlined,
                            controller: _phoneController,
                            keyboardType: TextInputType.phone,
                          ),

                          const SizedBox(height: 10),

                          // زر الحفظ
                          _isLoading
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
                                  onTap: _saveProperty,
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
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: const [
                                        Icon(
                                          Icons.save_rounded,
                                          color: _C.goldText,
                                          size: 20,
                                        ),
                                        SizedBox(width: 10),
                                        Text(
                                          "حفظ العقار",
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
      ),
    );
  }
}
