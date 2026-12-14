import 'package:liver/core/theme/app_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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

class EditApartmentPage extends StatefulWidget {
  final String apartmentId;
  final Map<String, dynamic> data;

  const EditApartmentPage({
    super.key,
    required this.apartmentId,
    required this.data,
  });

  @override
  State<EditApartmentPage> createState() => _EditApartmentPageState();
}

class _EditApartmentPageState extends State<EditApartmentPage>
    with SingleTickerProviderStateMixin {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _apartmentNumberController;

  late TextEditingController _floorController;

  late TextEditingController _bathroomsController;

  late TextEditingController _electricityMeterController;

  String? _selectedType;

  bool _hasKitchen = false;
  bool _isLoading = false;

  late AnimationController _controller;

  late Animation<double> _fadeAnimation;

  late Animation<Offset> _slideAnimation;

  final List<String> _apartmentTypes = [
    "غرفة",
    "غرفة استديو",
    "غرفتين وصالة",
    "محل تجاري",
    "ثلاث غرف وصالة",
    "أربع غرف وصالة",
    "خمس غرف وصالة",
  ];

  @override
  void initState() {
    super.initState();

    _apartmentNumberController = TextEditingController(
      text: (widget.data['apartmentNumber'] ?? '').toString(),
    );

    _floorController = TextEditingController(
      text: widget.data['floor'],
    );

    _bathroomsController = TextEditingController(
      text: widget.data['bathrooms'],
    );

    _electricityMeterController = TextEditingController(
      text: (widget.data['electricityMeterNumber'] ?? '').toString(),
    );

    _selectedType = widget.data['type'];

    _hasKitchen = widget.data['hasKitchen'] ?? false;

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
    _apartmentNumberController.dispose();

    _floorController.dispose();

    _bathroomsController.dispose();

    _electricityMeterController.dispose();

    _controller.dispose();

    super.dispose();
  }

  Future<void> _updateApartment() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isLoading = true);

    try {
      final newApartmentNumber =
          int.tryParse(_apartmentNumberController.text.trim()) ?? 0;

      final newFloor = _floorController.text.trim();

      // تحديث الشقة
      await AppDb.instance
          .collection('apartments')
          .doc(widget.apartmentId)
          .update({
        'apartmentNumber': newApartmentNumber,
        'floor': newFloor,
        'type': _selectedType,
        'bathrooms': _bathroomsController.text.trim(),
        'hasKitchen': _hasKitchen,
        'electricityMeterNumber':
            _electricityMeterController.text.trim().toUpperCase(),
      });

      // تحديث العقود المرتبطة بالشقة
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
      final contracts = await AppDb.instance
          .collection('contracts')
          .where('apartmentId', isEqualTo: widget.apartmentId)
          .where('userId', isEqualTo: uid)
          .get();

      for (final doc in contracts.docs) {
        await doc.reference.update({
          'apartmentNumber': newApartmentNumber,
          'floor': newFloor,
        });
      }

      // تحديث المستأجرين المرتبطين بالشقة
      final oldApartmentNumber =
          (widget.data['apartmentNumber'] ?? '').toString();

      // ⚠️ سابقاً: كان يقرأ كل المستأجرين في التطبيق ويعدّل أي مستأجر
      // لديه نفس رقم الشقة حتى لو كان عند مالك آخر. الآن: مستأجرو هذا المستخدم فقط
      final tenants = await AppDb.instance
          .collection('tenants')
          .where('userId', isEqualTo: uid)
          .get();

      for (final doc in tenants.docs) {
        final data = doc.data();
        final sameApartment = data['apartmentId'] != null
            ? data['apartmentId'] == widget.apartmentId
            : (data['apartmentNumber'] ?? '').toString() ==
                    oldApartmentNumber &&
                (data['propertyId'] == null ||
                    data['propertyId'] == widget.data['propertyId']);

        if (sameApartment) {
          await doc.reference.update({
            'apartmentNumber': newApartmentNumber,
            'floor': newFloor,
          });
        }
      }

      if (mounted) {
        _showSnack(
          "تم تحديث الشقة بنجاح ✓",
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
      setState(() => _isLoading = false);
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
    TextInputType keyboardType = TextInputType.text,
    bool isRequired = true,
    List<TextInputFormatter>? inputFormatters,
    TextCapitalization textCapitalization = TextCapitalization.none,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        keyboardType: keyboardType,
        inputFormatters: inputFormatters,
        textCapitalization: textCapitalization,
        autocorrect: false,
        textAlign: TextAlign.right,
        textDirection: TextDirection.rtl,
        style: const TextStyle(
          color: _C.textDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        validator: (value) {
          if (isRequired && (value == null || value.trim().isEmpty)) {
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
                    // رجوع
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

                    // الأيقونة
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
                        Icons.meeting_room_rounded,
                        size: 42,
                        color: Color(0xFF4A3000),
                      ),
                    ),

                    const SizedBox(height: 18),

                    // العنوان
                    const Text(
                      "تعديل الشقة",
                      style: TextStyle(
                        fontSize: 30,
                        fontWeight: FontWeight.w900,
                        color: _C.textDark,
                      ),
                    ),

                    const SizedBox(height: 6),

                    const Text(
                      "قم بتعديل بيانات الشقة وحفظها",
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
                          // رأس البطاقة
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
                                "بيانات الشقة",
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
                              "قم بتعديل تفاصيل الشقة",
                              style: TextStyle(
                                color: _C.textSub,
                                fontSize: 13.5,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),

                          const SizedBox(height: 22),

                          buildField(
                            hint: "رقم الشقة",
                            icon: Icons.numbers,
                            controller: _apartmentNumberController,
                            keyboardType: TextInputType.number,
                          ),

                          buildField(
                            hint: "الدور",
                            icon: Icons.layers_outlined,
                            controller: _floorController,
                          ),

                          // النوع
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: DropdownButtonFormField<String>(
                              value: _selectedType,
                              dropdownColor: Colors.white,
                              style: const TextStyle(
                                color: _C.textDark,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                              icon: const Icon(
                                Icons.keyboard_arrow_down_rounded,
                                color: _C.goldPrimary,
                              ),
                              decoration: InputDecoration(
                                hintText: "نوع الشقة",
                                hintStyle: const TextStyle(
                                  color: _C.textHint,
                                  fontSize: 14,
                                ),
                                prefixIcon: const Icon(
                                  Icons.apartment,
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
                              items: _apartmentTypes.map(
                                (
                                  type,
                                ) {
                                  return DropdownMenuItem(
                                    value: type,
                                    child: Text(
                                      type,
                                    ),
                                  );
                                },
                              ).toList(),
                              onChanged: (value) {
                                setState(() {
                                  _selectedType = value;
                                });
                              },
                              validator: (value) {
                                if (value == null) {
                                  return "اختر نوع الشقة";
                                }

                                return null;
                              },
                            ),
                          ),

                          buildField(
                            hint: "عدد دورات المياه",
                            icon: Icons.bathroom_outlined,
                            controller: _bathroomsController,
                            keyboardType: TextInputType.number,
                          ),

                          // رقم عداد الكهرباء (حروف وأرقام)
                          buildField(
                            hint: "رقم عداد الكهرباء",
                            icon: Icons.electric_meter_outlined,
                            controller: _electricityMeterController,
                            keyboardType: TextInputType.text,
                            isRequired: false,
                            textCapitalization: TextCapitalization.characters,
                            inputFormatters: [
                              FilteringTextInputFormatter.allow(
                                RegExp(r'[a-zA-Z0-9ء-ي٠-٩\-]'),
                              ),
                              LengthLimitingTextInputFormatter(30),
                            ],
                          ),

                          // المطبخ
                          Container(
                            height: 68,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                            ),
                            decoration: BoxDecoration(
                              color: _C.fieldBg,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(
                                color: _C.borderGray,
                              ),
                            ),
                            child: Row(
                              children: [
                                Switch(
                                  value: _hasKitchen,
                                  activeColor: _C.goldPrimary,
                                  onChanged: (v) {
                                    setState(() {
                                      _hasKitchen = v;
                                    });
                                  },
                                ),
                                const Spacer(),
                                const Text(
                                  "مطبخ",
                                  style: TextStyle(
                                    color: _C.textDark,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Icon(
                                  Icons.kitchen,
                                  color: _hasKitchen
                                      ? _C.goldPrimary
                                      : Colors.grey,
                                  size: 22,
                                ),
                              ],
                            ),
                          ),

                          const SizedBox(height: 24),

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
                                  onTap: _updateApartment,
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
                                          Icons.save,
                                          color: _C.goldText,
                                          size: 20,
                                        ),
                                        SizedBox(width: 10),
                                        Text(
                                          "حفظ الشقة",
                                          style: TextStyle(
                                            color: _C.goldText,
                                            fontWeight: FontWeight.w900,
                                            fontSize: 17,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                        ],
                      ),
                    ),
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
