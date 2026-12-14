import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:liver/core/data/app_db.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:intl/intl.dart' show DateFormat;
import 'package:hijri/hijri_calendar.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/widgets/form_kit.dart';

class EditContractPage extends StatefulWidget {
  final String contractId;
  final Map<String, dynamic> data;

  const EditContractPage({
    super.key,
    required this.contractId,
    required this.data,
  });

  @override
  State<EditContractPage> createState() => _EditContractPageState();
}

class _EditContractPageState extends State<EditContractPage> {
  final _formKey = GlobalKey<FormState>();

  final _contractNumberController = TextEditingController();
  final _tenantNameController = TextEditingController();
  final _rentAmountController = TextEditingController();
  final _contractDateController = TextEditingController();
  final _endDateController = TextEditingController();
  final _phoneController = TextEditingController();
  final List<String> _noteItems = [];

  String? _rentType;
  String? _contractType; // نوع العقد: سكني / تجاري
  String? _contractDuration;
  int? _customDurationValue;
  String? _customDurationUnit;
  bool _useHijri = false;
  bool _isLoading = false;

  List<Map<String, dynamic>> _installments = [];

  String formatSaudiPhone(String phone) {
    phone = phone.trim().replaceAll(' ', '');
    if (phone.startsWith('05')) return '+966${phone.substring(1)}';
    if (phone.startsWith('966')) return '+$phone';
    if (phone.startsWith('5')) return '+966$phone';
    return phone;
  }

  @override
  void initState() {
    super.initState();
    String s(String k) => widget.data[k]?.toString() ?? '';
    _contractNumberController.text = s('contractNumber');
    _tenantNameController.text = s('tenantName');
    _rentAmountController.text = s('rentAmount');
    _contractDateController.text = s('contractDate');
    _endDateController.text = s('endDate');
    _phoneController.text = s('phone');
    _noteItems
        .addAll(_parseNotes(widget.data['noteItems'], widget.data['notes']));
    _rentType = widget.data['rentType'] ?? 'سنوي';
    // العقود القديمة قد لا تحتوي على نوع
    final savedType = widget.data['contractType'];
    _contractType = _contractTypes.contains(savedType) ? savedType : null;
    _contractDuration = widget.data['contractDuration'];
    _customDurationValue =
        (widget.data['customDurationValue'] as num?)?.toInt();
    _customDurationUnit = widget.data['customDurationUnit'];
    _useHijri = widget.data['calendarType'] == 'hijri';

    if (widget.data['installments'] != null) {
      // نسخة مستقلة حتى لا نعدّل بيانات الصفحة السابقة قبل الحفظ
      _installments = (widget.data['installments'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
    } else {
      _convertOldContractToInstallments();
    }
    _rentAmountController.addListener(_onRentAmountChanged);
  }

  @override
  void dispose() {
    _contractNumberController.dispose();
    _tenantNameController.dispose();
    _rentAmountController.removeListener(_onRentAmountChanged);
    _rentAmountController.dispose();
    _contractDateController.dispose();
    _endDateController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String _hijriToString(HijriCalendar h) {
    final d = h.hDay.toString().padLeft(2, '0');
    final m = h.hMonth.toString().padLeft(2, '0');
    return '$d/$m/${h.hYear}';
  }

  HijriCalendar? _parseHijri(String text) {
    final parts = text.split('/');
    if (parts.length != 3) return null;
    try {
      return HijriCalendar()
        ..hDay = int.parse(parts[0])
        ..hMonth = int.parse(parts[1])
        ..hYear = int.parse(parts[2]);
    } catch (_) {
      return null;
    }
  }

  /// أيام الشهر الهجري حسب تقويم أم القرى (نفس المكتبة المستخدمة في التحويل)
  int _hijriDaysInMonth(int year, int month) => hijriDaysInMonth(year, month);

  void _convertOldContractToInstallments() {
    int count = _getInstallmentsCount();
    _installments = List.generate(count, (index) {
      String dueDate = '';
      if (count == 1 && widget.data['dueDate'] != null)
        dueDate = widget.data['dueDate'];
      return {
        'dueDate': dueDate,
        'amount': _rentAmountController.text.trim(),
        'isPaid': widget.data['isPaid'] ?? false
      };
    });
    _distributeRentAmount();
    setState(() {});
  }

  /// عدد الأقساط = مدة العقد بالأشهر ÷ أشهر كل دفعة
  /// (سابقاً كان يتجاهل المدة: عقد سنتين شهري = 12 قسطاً فقط)
  int _getInstallmentsCount() {
    final custom = _customDurationValue;

    if (_rentType == "يومي") {
      if (_contractDuration == "بالأيام" && custom != null && custom > 0) {
        return custom;
      }
      return 1;
    }

    final int totalMonths;
    switch (_contractDuration) {
      case "بالأيام":
        return 1;
      case "بالأشهر":
        totalMonths = (custom != null && custom > 0) ? custom : 12;
        break;
      case "سنتين":
        totalMonths = 24;
        break;
      case "3 سنوات":
        totalMonths = 36;
        break;
      case "4 سنوات":
        totalMonths = 48;
        break;
      case "5 سنوات":
        totalMonths = 60;
        break;
      default:
        totalMonths = 12;
    }

    final int interval;
    switch (_rentType) {
      case "شهري":
        interval = 1;
        break;
      case "ربع سنوي":
        interval = 3;
        break;
      case "ثلث سنوي":
        interval = 4;
        break;
      case "نصف سنوي":
        interval = 6;
        break;
      default:
        interval = 12;
    }

    final count = (totalMonths / interval).ceil();
    return count < 1 ? 1 : count;
  }

  void _distributeRentAmount() {
    if (_installments.isEmpty) return;
    final text = _rentAmountController.text.trim();
    if (text.isEmpty) return;
    final total = int.tryParse(text) ?? 0;
    final count = _installments.length;
    if (count == 0) return;
    final base = total ~/ count;
    final rem = total % count;
    for (int i = 0; i < count; i++) {
      _installments[i]['amount'] = (base + (i < rem ? 1 : 0)).toString();
    }
    setState(() {});
  }

  void _onRentAmountChanged() {
    _distributeRentAmount();
    _updateEndDate();
  }

  void _autoFillInstallmentDates() {
    if (_contractDateController.text.isEmpty) {
      if (_useHijri) {
        _contractDateController.text = _hijriToString(HijriCalendar.now());
      } else {
        _contractDateController.text =
            DateFormat('yyyy-MM-dd').format(DateTime.now());
      }
    }
    final count = _installments.length;
    if (count == 0) return;

    if (_rentType == "يومي") {
      if (_contractDuration != "بالأيام" || _customDurationValue == null) {
        return;
      }

      if (_useHijri) {
        final base = _parseHijri(_contractDateController.text);
        if (base == null) return;
        int day = base.hDay;
        int month = base.hMonth;
        int year = base.hYear;

        for (int i = 0; i < count; i++) {
          final h = HijriCalendar()
            ..hDay = day
            ..hMonth = month
            ..hYear = year;
          _installments[i]['dueDate'] = _hijriToString(h);

          day++;
          final daysInMonth = _hijriDaysInMonth(year, month);
          if (day > daysInMonth) {
            day = 1;
            month++;
            if (month > 12) {
              month = 1;
              year++;
            }
          }
        }
      } else {
        final parts = _contractDateController.text.split('-');
        if (parts.length != 3) return;
        try {
          final base = DateTime(
              int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
          for (int i = 0; i < count; i++) {
            final date = base.add(Duration(days: i));
            _installments[i]['dueDate'] = DateFormat('yyyy-MM-dd').format(date);
          }
        } catch (_) {}
      }
      setState(() {});
      return;
    }

    int monthsInterval;
    switch (_rentType) {
      case "شهري":
        monthsInterval = 1;
        break;
      case "ربع سنوي":
        monthsInterval = 3;
        break;
      case "ثلث سنوي":
        monthsInterval = 4;
        break;
      case "نصف سنوي":
        monthsInterval = 6;
        break;
      default:
        monthsInterval = 12;
        break;
    }
    if (_useHijri) {
      final base = _parseHijri(_contractDateController.text);
      if (base == null) return;
      for (int i = 0; i < count; i++) {
        int totalMonths = base.hMonth - 1 + (i * monthsInterval);
        int year = base.hYear + (totalMonths ~/ 12);
        int month = (totalMonths % 12) + 1;
        int day = base.hDay;
        final maxDay = _hijriDaysInMonth(year, month);
        if (day > maxDay) day = maxDay;
        final h = HijriCalendar()
          ..hDay = day
          ..hMonth = month
          ..hYear = year;
        _installments[i]['dueDate'] = _hijriToString(h);
      }
    } else {
      final parts = _contractDateController.text.split('-');
      if (parts.length != 3) return;
      try {
        final base = DateTime(
            int.parse(parts[0]), int.parse(parts[1]), int.parse(parts[2]));
        for (int i = 0; i < count; i++) {
          int totalMonths = (base.month - 1) + (i * monthsInterval);
          int year = base.year + (totalMonths ~/ 12);
          int month = (totalMonths % 12) + 1;
          int day = base.day;
          final daysInMonth = DateUtils.getDaysInMonth(year, month);
          if (day > daysInMonth) day = daysInMonth;
          _installments[i]['dueDate'] =
              DateFormat('yyyy-MM-dd').format(DateTime(year, month, day));
        }
      } catch (_) {}
    }
    setState(() {});
  }

  void _updateInstallmentsByRentType() {
    int newCount = _getInstallmentsCount();
    if (_installments.length != newCount) {
      List<Map<String, dynamic>> newInstallments = [];
      for (int i = 0; i < newCount; i++) {
        if (i < _installments.length) {
          newInstallments.add(_installments[i]);
        } else {
          newInstallments.add({
            'dueDate': '',
            'amount': _rentAmountController.text.trim(),
            'isPaid': false
          });
        }
      }
      _installments = newInstallments;
    }
    _distributeRentAmount();
    _autoFillInstallmentDates();
    setState(() {});
  }

  void _addInstallment() {
    _installments.add({
      'dueDate': '',
      'amount': _rentAmountController.text.trim(),
      'isPaid': false
    });
    _distributeRentAmount();
    setState(() {});
  }

  void _removeInstallment(int index) {
    if (_installments.length > 1) {
      _installments.removeAt(index);
      _distributeRentAmount();
      setState(() {});
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("لا يمكن حذف القسط الوحيد المتبقي"),
            backgroundColor: Colors.orange),
      );
    }
  }

  void _updateEndDate() {
    if (_contractDateController.text.isEmpty || _contractDuration == null) {
      _endDateController.clear();
      return;
    }

    if (_contractDuration == "بالأيام" || _contractDuration == "بالأشهر") {
      if (_customDurationValue == null || _customDurationValue! <= 0) {
        _endDateController.clear();
        return;
      }

      if (_useHijri) {
        final h = _parseHijri(_contractDateController.text);
        if (h == null) {
          _endDateController.clear();
          return;
        }

        if (_contractDuration == "بالأيام") {
          int day = h.hDay;
          int month = h.hMonth;
          int year = h.hYear;
          int remainingDays = _customDurationValue!;

          while (remainingDays > 0) {
            final daysInMonth = _hijriDaysInMonth(year, month);
            final leftInMonth = daysInMonth - day;
            if (remainingDays <= leftInMonth) {
              day += remainingDays;
              remainingDays = 0;
            } else {
              remainingDays -= (leftInMonth + 1);
              day = 1;
              month++;
              if (month > 12) {
                month = 1;
                year++;
              }
            }
          }

          final end = HijriCalendar()
            ..hDay = day
            ..hMonth = month
            ..hYear = year;
          _endDateController.text = _hijriToString(end);
          return;
        }

        int totalMonths = (h.hMonth - 1) + _customDurationValue!;
        int year = h.hYear + (totalMonths ~/ 12);
        int month = (totalMonths % 12) + 1;
        int day = h.hDay;
        final maxDay = _hijriDaysInMonth(year, month);
        if (day > maxDay) day = maxDay;

        final end = HijriCalendar()
          ..hDay = day
          ..hMonth = month
          ..hYear = year;
        _endDateController.text = _hijriToString(end);
        return;
      } else {
        final parts = _contractDateController.text.split('-');
        if (parts.length != 3) {
          _endDateController.clear();
          return;
        }

        try {
          final base = DateTime(
            int.parse(parts[0]),
            int.parse(parts[1]),
            int.parse(parts[2]),
          );

          DateTime newDate;
          if (_contractDuration == "بالأيام") {
            newDate = base.add(Duration(days: _customDurationValue!));
          } else {
            // بدون تجاوز نهاية الشهر (31 يناير + شهر = 28/29 فبراير وليس 3 مارس)
            final total = base.month - 1 + _customDurationValue!;
            final y = base.year + total ~/ 12;
            final m = total % 12 + 1;
            final last = DateUtils.getDaysInMonth(y, m);
            newDate = DateTime(y, m, base.day > last ? last : base.day);
          }

          _endDateController.text = DateFormat('yyyy-MM-dd').format(newDate);
          return;
        } catch (_) {
          _endDateController.clear();
          return;
        }
      }
    }

    int yearsToAdd;
    switch (_contractDuration) {
      case "سنتين":
        yearsToAdd = 2;
        break;
      case "3 سنوات":
        yearsToAdd = 3;
        break;
      case "4 سنوات":
        yearsToAdd = 4;
        break;
      case "5 سنوات":
        yearsToAdd = 5;
        break;
      default:
        yearsToAdd = 1;
        break;
    }

    if (_useHijri) {
      final h = _parseHijri(_contractDateController.text);
      if (h != null) {
        final endYear = h.hYear + yearsToAdd;
        final maxDay = _hijriDaysInMonth(endYear, h.hMonth);
        final end = HijriCalendar()
          ..hDay = h.hDay > maxDay ? maxDay : h.hDay
          ..hMonth = h.hMonth
          ..hYear = endYear;
        _endDateController.text = _hijriToString(end);
      } else {
        _endDateController.clear();
      }
    } else {
      final parts = _contractDateController.text.split('-');
      if (parts.length == 3) {
        try {
          final y = int.parse(parts[0]) + yearsToAdd;
          final m = int.parse(parts[1]);
          final d = int.parse(parts[2]);
          final last = DateUtils.getDaysInMonth(y, m);
          // 29 فبراير + سنة = 28 فبراير (وليس 1 مارس)
          final newDate = DateTime(y, m, d > last ? last : d);
          _endDateController.text = DateFormat('yyyy-MM-dd').format(newDate);
        } catch (_) {
          _endDateController.clear();
        }
      }
    }
    setState(() {});
  }

  Future<int?> _showDurationInputDialog(String type) {
    final days = type == "بالأيام";
    return showNumberInputDialog(
      context,
      title: days ? 'كم يوماً مدة العقد؟' : 'كم شهراً مدة العقد؟',
      hint: days ? '30' : '6',
      unit: days ? 'يوم' : 'شهر',
      initial: _contractDuration == type ? _customDurationValue : null,
    );
  }

  // ── منتقي التاريخ الهجري ──────────────────
  Future<HijriCalendar?> _showHijriDatePicker({HijriCalendar? initialDate}) =>
      showHijriPicker(context, initial: initialDate);

  Future<void> _selectContractDate() async {
    if (_useHijri) {
      final picked = await _showHijriDatePicker(
          initialDate: _parseHijri(_contractDateController.text));
      if (picked != null)
        setState(() {
          _contractDateController.text = _hijriToString(picked);
          _updateEndDate();
        });
    } else {
      final picked = await showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        locale: const Locale('ar', 'SA'),
      );
      if (picked != null) {
        _contractDateController.text = DateFormat('yyyy-MM-dd').format(picked);
        _updateEndDate();
      }
    }
  }

  Future<void> _selectInstallmentDate(int index) async {
    if (_useHijri) {
      final picked = await _showHijriDatePicker(
          initialDate: _parseHijri(_installments[index]['dueDate'] ?? ''));
      if (picked != null)
        setState(() {
          _installments[index]['dueDate'] = _hijriToString(picked);
        });
    } else {
      final picked = await showDatePicker(
        context: context,
        initialDate: DateTime.now(),
        firstDate: DateTime(2000),
        lastDate: DateTime(2100),
        locale: const Locale('ar', 'SA'),
      );
      if (picked != null)
        setState(() {
          _installments[index]['dueDate'] =
              DateFormat('yyyy-MM-dd').format(picked);
        });
    }
  }

  Future<void> _updateContract() async {
    if (!_formKey.currentState!.validate()) return;
    if (_contractDateController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("يرجى تعبئة تاريخ العقد"),
          backgroundColor: Colors.red));
      return;
    }
    if (_contractDuration == null || _contractDuration!.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("يرجى اختيار مدة العقد"), backgroundColor: Colors.red));
      return;
    }
    if (!_installments.every((inst) => inst['dueDate'].isNotEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text("يرجى تعبئة جميع تواريخ الاستحقاق"),
          backgroundColor: Colors.red));
      return;
    }

    setState(() => _isLoading = true);
    try {
      await AppDb.instance
          .collection('contracts')
          .doc(widget.contractId)
          .update({
        'contractNumber': _contractNumberController.text.trim(),
        'contractType': _contractType,
        'tenantName': _tenantNameController.text.trim(),
        'rentAmount': _rentAmountController.text.trim(),
        'rentType': _rentType ?? 'سنوي',
        'contractDuration': _contractDuration,
        'customDurationValue': _customDurationValue,
        'customDurationUnit': _customDurationUnit,
        'endDate': _endDateController.text.trim(),
        'contractDate': _contractDateController.text.trim(),
        'phone': formatSaudiPhone(_phoneController.text),
        'notes': _joinNotes(),
        'noteItems': List<String>.from(_noteItems),
        'calendarType': _useHijri ? 'hijri' : 'gregorian',
        'installments': _installments,
        'updatedAt': FieldValue.serverTimestamp(),
      });

      // مقيّد بالمستخدم الحالي (رقم العقد قد يتكرر عند ملاك آخرين)
      final tenantQuery = await AppDb.instance
          .collection('tenants')
          .where('userId',
              isEqualTo: FirebaseAuth.instance.currentUser?.uid ?? '')
          .where('contractNumber',
              isEqualTo: _contractNumberController.text.trim())
          .get();

      if (tenantQuery.docs.isNotEmpty) {
        await AppDb.instance
            .collection('tenants')
            .doc(tenantQuery.docs.first.id)
            .update({
          'name': _tenantNameController.text.trim(),
          'phone': formatSaudiPhone(_phoneController.text),
          'rentAmount': _rentAmountController.text.trim(),
          'rentType': _rentType,
          'contractDate': _contractDateController.text.trim(),
          'contractDuration': _contractDuration,
          'customDurationValue': _customDurationValue,
          'customDurationUnit': _customDurationUnit,
          'endDate': _endDateController.text.trim(),
          'installments': _installments,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text("تم تعديل العقد بنجاح"),
            backgroundColor: Colors.green));
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text("خطأ: $e"), backgroundColor: Colors.red));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ══════════════════════════════════════════
  //  واجهة المستخدم
  // ══════════════════════════════════════════
  static const _durations = [
    "سنة",
    "سنتين",
    "3 سنوات",
    "4 سنوات",
    "5 سنوات",
    "بالأشهر",
    "بالأيام",
  ];

  static const _rentTypes = [
    "سنوي",
    "نصف سنوي",
    "ثلث سنوي",
    "ربع سنوي",
    "شهري",
    "يومي",
  ];

  Future<void> _onDurationSelected(String v) async {
    if (v == "بالأيام" || v == "بالأشهر") {
      final value = await _showDurationInputDialog(v);
      if (value == null || value <= 0) {
        setState(() => _durationKey++); // رجوع للاختيار السابق
        return;
      }
      setState(() {
        _contractDuration = v;
        _customDurationValue = value;
        _customDurationUnit = v == "بالأيام" ? "days" : "months";
        _updateEndDate();
        _updateInstallmentsByRentType();
      });
    } else {
      setState(() {
        _contractDuration = v;
        _customDurationValue = null;
        _customDurationUnit = null;
        _updateEndDate();
        _updateInstallmentsByRentType();
      });
    }
  }

  void _onRentTypeSelected(String v) => setState(() {
        _rentType = v;
        _updateInstallmentsByRentType();
      });

  int get _installmentsTotal => _installments.fold<int>(
      0, (sum, e) => sum + (int.tryParse('${e['amount']}'.trim()) ?? 0));

  @override
  Widget build(BuildContext context) {
    return FormPageScaffold(
      title: 'تعديل العقد',
      subtitle: _tenantNameController.text.trim().isEmpty
          ? 'عقد إيجار'
          : _tenantNameController.text.trim(),
      icon: Icons.edit_document,
      bottomBar: FormActionBar(
        label: 'حفظ التعديلات',
        icon: Icons.save_rounded,
        loading: _isLoading,
        onPressed: _updateContract,
        onCancel: () => Navigator.maybePop(context),
      ),
      body: Form(
        key: _formKey,
        child: ResponsiveFormBody(
          start: [
            _buildTenantSection(),
            _buildContractSection(),
            _buildRentSection(),
          ],
          end: [
            _buildInstallmentsSection(),
            _buildNotesSection(),
          ],
        ),
      ),
    );
  }

  // ── المستأجر ──────────────────────────────
  Widget _buildTenantSection() {
    return FormSection(
      icon: Icons.person_rounded,
      title: 'بيانات المستأجر',
      child: Column(
        children: [
          AppTextField(
            controller: _tenantNameController,
            label: 'اسم المستأجر',
            icon: Icons.badge_outlined,
            validator: requiredValidator,
          ),
          const SizedBox(height: 12),
          AppTextField(
            controller: _phoneController,
            label: 'رقم الجوال',
            hint: '05xxxxxxxx',
            icon: Icons.phone_iphone_rounded,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            validator: requiredValidator,
          ),
        ],
      ),
    );
  }

  // ── العقد ─────────────────────────────────
  Widget _buildContractSection() {
    return FormSection(
      icon: Icons.description_outlined,
      title: 'بيانات العقد',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _contractNumberController,
            label: 'رقم العقد',
            icon: Icons.tag_rounded,
            validator: requiredValidator,
          ),
          const SizedBox(height: 12),
          _buildContractTypeDropdown(),
          const SizedBox(height: 12),
          _buildDurationDropdown(),
          const SizedBox(height: 16),
          const FieldLabel('نوع التقويم'),
          CalendarToggle(
            useHijri: _useHijri,
            onChanged: (v) => setState(() {
              _useHijri = v;
              _updateEndDate();
            }),
          ),
          const SizedBox(height: 16),
          FieldPair(
            first: AppTextField(
              controller: _contractDateController,
              label: _useHijri ? 'بداية العقد (هجري)' : 'بداية العقد',
              icon: Icons.event_available_rounded,
              readOnly: true,
              onTap: _selectContractDate,
              textDirection: TextDirection.ltr,
              validator: requiredValidator,
            ),
            second: AppTextField(
              controller: _endDateController,
              label: _useHijri ? 'نهاية العقد (هجري)' : 'نهاية العقد',
              icon: Icons.event_busy_rounded,
              readOnly: true,
              muted: true,
              textDirection: TextDirection.ltr,
            ),
          ),
        ],
      ),
    );
  }

  // ── قوائم منسدلة ──────────────────────────
  static const _contractTypes = ["سكني", "تجاري"];

  /// يتغير عند إلغاء نافذة إدخال المدة حتى ترجع القائمة لاختيارها السابق
  int _durationKey = 0;

  Widget _dropdown({
    Key? key,
    required String label,
    required IconData icon,
    required String? value,
    required List<String> options,
    required ValueChanged<String> onChanged,
    String Function(String)? labelOf,
    String? requiredMessage,
  }) {
    OutlineInputBorder border(Color c, [double w = 1]) => OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c, width: w),
        );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: DropdownButtonFormField<String>(
        key: key,
        // قيمة قديمة غير موجودة في القائمة تُعرض فارغة بدل أن تسبب خطأ
        value: options.contains(value) ? value : null,
        isExpanded: true,
        dropdownColor: AppColors.whiteCard,
        borderRadius: BorderRadius.circular(12),
        menuMaxHeight: 360,
        icon: const Icon(Icons.keyboard_arrow_down_rounded,
            color: AppColors.goldPrimary),
        style: const TextStyle(
          color: AppColors.textDark,
          fontSize: 15,
          fontWeight: FontWeight.w600,
        ),
        items: options
            .map((o) => DropdownMenuItem<String>(
                  value: o,
                  child: Text(labelOf?.call(o) ?? o),
                ))
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
        validator: requiredMessage == null
            ? null
            : (v) => v == null ? requiredMessage : null,
        decoration: InputDecoration(
          labelText: label,
          labelStyle: const TextStyle(color: AppColors.textSub),
          prefixIcon: Icon(icon, color: AppColors.goldPrimary, size: 21),
          filled: true,
          fillColor: FormColors.field,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          border: border(AppColors.borderGray),
          enabledBorder: border(AppColors.borderGray),
          focusedBorder: border(AppColors.goldPrimary, 1.6),
          errorBorder: border(FormColors.red),
          focusedErrorBorder: border(FormColors.red, 1.6),
        ),
      ),
    );
  }

  Widget _buildContractTypeDropdown() => _dropdown(
        label: 'نوع العقد',
        icon: Icons.category_outlined,
        value: _contractType,
        options: _contractTypes,
        onChanged: (v) => setState(() => _contractType = v),
        requiredMessage: 'اختر نوع العقد',
      );

  Widget _buildDurationDropdown() {
    final isCustom =
        _contractDuration == "بالأيام" || _contractDuration == "بالأشهر";
    return _dropdown(
      key: ValueKey('duration_$_durationKey'),
      label: 'مدة العقد',
      icon: Icons.timelapse_rounded,
      value: _contractDuration,
      options: _durations,
      onChanged: _onDurationSelected,
      requiredMessage: 'اختر مدة العقد',
      labelOf: (o) {
        if (o == _contractDuration &&
            isCustom &&
            _customDurationValue != null) {
          return o == "بالأيام"
              ? '$_customDurationValue يوم'
              : '$_customDurationValue شهر';
        }
        return o;
      },
    );
  }

  Widget _buildRentTypeDropdown() => _dropdown(
        label: 'طريقة الدفع',
        icon: Icons.payments_outlined,
        value: _rentType,
        options: _rentTypes,
        onChanged: _onRentTypeSelected,
        requiredMessage: 'اختر طريقة الدفع',
      );

  // ── الإيجار ───────────────────────────────
  Widget _buildRentSection() {
    return FormSection(
      icon: Icons.payments_outlined,
      title: 'الإيجار',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AppTextField(
            controller: _rentAmountController,
            label: 'قيمة الإيجار الإجمالية',
            icon: Icons.account_balance_wallet_outlined,
            keyboardType: TextInputType.number,
            suffixText: 'ريال',
            validator: requiredValidator,
          ),
          const SizedBox(height: 12),
          _buildRentTypeDropdown(),
        ],
      ),
    );
  }

  // ── الأقساط ───────────────────────────────
  Widget _buildInstallmentsSection() {
    final rent = int.tryParse(_rentAmountController.text.trim());
    final total = _installmentsTotal;
    final paidCount = _installments.where((e) => e['isPaid'] == true).length;

    return FormSection(
      icon: Icons.calendar_month_rounded,
      title: 'الأقساط وتواريخ الاستحقاق',
      subtitle: '${_installments.length} قسط • المسدد $paidCount',
      trailing: TextButton.icon(
        style: TextButton.styleFrom(
          foregroundColor: AppColors.navyDark,
          backgroundColor: AppColors.goldPrimary.withValues(alpha: 0.14),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        onPressed: _addInstallment,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('قسط', style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (rent != null && rent > 0) ...[
            total == rent
                ? InfoBanner(
                    text: 'مجموع الأقساط مطابق للإيجار ($total ريال)',
                    color: FormColors.green,
                    icon: Icons.check_circle_rounded,
                  )
                : InfoBanner(
                    text:
                        'مجموع الأقساط $total ريال لا يطابق الإيجار $rent ريال',
                    color: FormColors.amber,
                    icon: Icons.warning_amber_rounded,
                  ),
            const SizedBox(height: 12),
          ],
          for (int i = 0; i < _installments.length; i++) ...[
            if (i > 0) const SizedBox(height: 8),
            InstallmentTile(
              key: ValueKey('installment_$i'),
              index: i,
              dueDate: (_installments[i]['dueDate'] ?? '').toString(),
              amount: (_installments[i]['amount'] ?? '').toString(),
              onPickDate: () => _selectInstallmentDate(i),
              onAmountChanged: (v) =>
                  setState(() => _installments[i]['amount'] = v),
              onRemove: () => _removeInstallment(i),
              isPaid: _installments[i]['isPaid'] == true,
              onTogglePaid: () => setState(() => _installments[i]['isPaid'] =
                  !(_installments[i]['isPaid'] == true)),
            ),
          ],
        ],
      ),
    );
  }

  // ── ملاحظات (بنود) ────────────────────────
  static const _suggestedNotes = [
    'رقم عداد الكهرباء: ',
    'رقم عداد الماء: ',
    'يلتزم المستأجر بسداد فواتير الكهرباء والمياه',
    'يُمنع التأجير من الباطن',
    'يلتزم المستأجر بالمحافظة على العين المؤجرة',
    'يُمنع إجراء أي تعديلات دون موافقة المالك',
    'يتم تسليم العين بنفس الحالة عند انتهاء العقد',
    'الإشعار بعدم التجديد قبل شهر من انتهاء العقد',
  ];

  static List<String> _parseNotes(dynamic items, dynamic notes) {
    if (items is List) {
      return items
          .map((e) => e.toString().trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    final text = (notes ?? '').toString().trim();
    if (text.isEmpty) return [];
    return text
        .split('\n')
        .map((l) => l.replaceFirst(RegExp(r'^\s*\d+\s*[-.)]\s*'), '').trim())
        .where((l) => l.isNotEmpty)
        .toList();
  }

  String _joinNotes() {
    final items = _noteItems.where((e) => e.trim().isNotEmpty).toList();
    return List.generate(items.length, (i) => '${i + 1}- ${items[i]}')
        .join('\n');
  }

  Future<void> _showNoteDialog({int? index}) async {
    final ctrl =
        TextEditingController(text: index != null ? _noteItems[index] : '');
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: StatefulBuilder(
          builder: (ctx, setD) => AlertDialog(
            backgroundColor: AppColors.whiteCard,
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: Row(
              children: [
                const Icon(Icons.playlist_add, color: AppColors.goldPrimary),
                const SizedBox(width: 8),
                Text(index == null ? 'إضافة بند' : 'تعديل البند',
                    style: const TextStyle(
                        color: AppColors.textDark,
                        fontSize: 17,
                        fontWeight: FontWeight.bold)),
              ],
            ),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: ctrl,
                      autofocus: true,
                      minLines: 2,
                      maxLines: 5,
                      style: const TextStyle(color: AppColors.textDark),
                      decoration: InputDecoration(
                        hintText: 'اكتب نص البند...',
                        hintStyle: const TextStyle(color: AppColors.textSub),
                        filled: true,
                        fillColor: FormColors.field,
                        border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppColors.borderGray)),
                        enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppColors.borderGray)),
                        focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide:
                                const BorderSide(color: AppColors.goldPrimary)),
                      ),
                    ),
                    if (index == null) ...[
                      const SizedBox(height: 14),
                      const Text('بنود مقترحة:',
                          style: TextStyle(
                              color: AppColors.textSub,
                              fontSize: 12,
                              fontWeight: FontWeight.w600)),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: _suggestedNotes
                            .where((s) =>
                                !_noteItems.any((n) => n.startsWith(s.trim())))
                            .map((s) => ActionChip(
                                  label: Text(s,
                                      style: const TextStyle(
                                          fontSize: 11.5,
                                          color: AppColors.goldDark)),
                                  backgroundColor: AppColors.goldPrimary
                                      .withValues(alpha: 0.08),
                                  side: BorderSide(
                                      color: AppColors.goldPrimary
                                          .withValues(alpha: 0.3)),
                                  onPressed: () => setD(() {
                                    ctrl.text = s;
                                    ctrl.selection = TextSelection.collapsed(
                                        offset: s.length);
                                  }),
                                ))
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('إلغاء',
                    style: TextStyle(color: AppColors.textSub)),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.goldPrimary,
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10)),
                ),
                onPressed: () {
                  final t = ctrl.text.trim();
                  if (t.isEmpty) return;
                  Navigator.pop(ctx, t);
                },
                child: const Text('حفظ'),
              ),
            ],
          ),
        ),
      ),
    );
    ctrl.dispose();
    if (result == null) return;
    setState(() {
      if (index == null) {
        _noteItems.add(result);
      } else {
        _noteItems[index] = result;
      }
    });
  }

  void _deleteNote(int index) {
    final removed = _noteItems[index];
    setState(() => _noteItems.removeAt(index));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: const Text('تم حذف البند'),
        behavior: SnackBarBehavior.floating,
        action: SnackBarAction(
          label: 'تراجع',
          textColor: AppColors.goldAccent,
          onPressed: () => setState(() =>
              _noteItems.insert(index.clamp(0, _noteItems.length), removed)),
        ),
      ));
  }

  Widget _buildNotesSection() {
    return FormSection(
      icon: Icons.sticky_note_2_outlined,
      title: 'ملاحظات وبنود العقد',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (_noteItems.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Text('لا توجد بنود مضافة',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.textSub, fontSize: 12.5)),
            )
          else
            ...List.generate(_noteItems.length, (i) {
              return Container(
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: FormColors.field,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.borderGray),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _showNoteDialog(index: i),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(4, 8, 10, 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 11,
                          backgroundColor: AppColors.goldPrimary,
                          child: Text('${i + 1}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(_noteItems[i],
                                style: const TextStyle(
                                    color: AppColors.textBody,
                                    fontSize: 13.5,
                                    height: 1.4)),
                          ),
                        ),
                        IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: 'حذف',
                          icon: const Icon(Icons.delete_outline,
                              color: FormColors.red, size: 20),
                          onPressed: () => _deleteNote(i),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }),
          const SizedBox(height: 4),
          OutlinedButton.icon(
            onPressed: () => _showNoteDialog(),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('إضافة بند ملاحظة'),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.goldDark,
              side: const BorderSide(color: AppColors.goldPrimary),
              padding: const EdgeInsets.symmetric(vertical: 10),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }
}
