import 'package:flutter/material.dart';

import 'package:liver/core/services/portal_session.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contact_launcher.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';

/// تسجيل / تعديل الملف التعريفي لصاحب المهنة
/// يُحفظ بحالة "قيد المراجعة" (isApproved = false) حتى تعتمده الإدارة
class JoinProfessionalPage extends StatefulWidget {
  const JoinProfessionalPage({super.key});

  @override
  State<JoinProfessionalPage> createState() => _JoinProfessionalPageState();
}

class _JoinProfessionalPageState extends State<JoinProfessionalPage> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _whatsapp = TextEditingController();
  final _city = TextEditingController();
  final _areas = TextEditingController();
  final _services = TextEditingController();
  final _years = TextEditingController();
  final _hours = TextEditingController();
  final _bio = TextEditingController();

  String _profession = Profession.all.first.key;
  bool _available = true;
  Professional? _existing;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await ProfessionalsRepository.fetchMine();
      if (p != null) {
        _existing = p;
        _name.text = p.name;
        _phone.text = p.phone;
        _whatsapp.text = p.whatsapp;
        _city.text = p.city;
        _areas.text = p.areas.join('، ');
        _services.text = p.services.join('، ');
        _years.text = p.yearsExperience > 0 ? '${p.yearsExperience}' : '';
        _hours.text = p.workingHours;
        _bio.text = p.bio;
        _profession = p.profession;
        _available = p.isAvailable;
      } else {
        // دخل من بوابة مزود الخدمة → رقمه الموثّق جاهز
        _phone.text = PortalSession.verifiedPhone;
      }
    } catch (_) {}
    if (mounted) setState(() => _loading = false);
  }

  @override
  void dispose() {
    for (final c in [
      _name,
      _phone,
      _whatsapp,
      _city,
      _areas,
      _services,
      _years,
      _hours,
      _bio,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  List<String> _split(String v) => v
      .split(RegExp(r'[,،\n]'))
      .map((e) => e.trim())
      .where((e) => e.isNotEmpty)
      .toList();

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    final p = Professional(
      id: _existing?.id ?? '',
      name: _name.text.trim(),
      profession: _profession,
      city: _city.text.trim(),
      areas: _split(_areas.text),
      phone: _phone.text.trim(),
      whatsapp: _whatsapp.text.trim(),
      bio: _bio.text.trim(),
      services: _split(_services.text),
      yearsExperience: int.tryParse(_years.text.trim()) ?? 0,
      workingHours: _hours.text.trim(),
      isAvailable: _available,
    );
    try {
      await ProfessionalsRepository.saveMine(p);
      if (!mounted) return;
      showAppSnack(
        context,
        _existing == null
            ? 'تم إرسال ملفك للمراجعة، سيظهر للعملاء بعد اعتماده'
            : 'تم تحديث ملفك',
        color: FormColors.green,
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnack(context, 'تعذر الحفظ: $e', color: FormColors.red);
    }
  }

  @override
  Widget build(BuildContext context) {
    final status = _existing == null
        ? null
        : _existing!.isApproved
            ? ('ملفك معتمد وظاهر للعملاء', FormColors.green,
                Icons.verified_rounded)
            : ('ملفك قيد المراجعة من الإدارة', FormColors.amber,
                Icons.hourglass_top_rounded);

    return FormPageScaffold(
      title: _existing == null ? 'انضم كصاحب مهنة' : 'ملفي كصاحب مهنة',
      subtitle: 'قسم الصيانة',
      icon: Icons.engineering_rounded,
      bottomBar: FormActionBar(
        label: _existing == null ? 'إرسال للمراجعة' : 'حفظ التعديلات',
        icon: Icons.send_rounded,
        loading: _saving || _loading,
        onPressed: _save,
        onCancel: () => Navigator.of(context).maybePop(),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Form(
              key: _formKey,
              child: ResponsiveFormBody(
                start: [
                  if (status != null)
                    InfoBanner(text: status.$1, color: status.$2, icon: status.$3)
                  else
                    const InfoBanner(
                      text:
                          'بعد الإرسال تراجع الإدارة بياناتك، ثم يظهر كرتك التعريفي للعملاء في قسم الصيانة ويستطيعون مراسلتك.',
                      color: Color(0xFF0284C7),
                      icon: Icons.info_outline_rounded,
                    ),
                  FormSection(
                    icon: Icons.handyman_rounded,
                    title: 'المهنة',
                    child: ChoiceChipGroup(
                      options: [for (final p in Profession.all) p.key],
                      selected: _profession,
                      labelOf: (k) => Profession.of(k).label,
                      onSelected: (k) => setState(() => _profession = k),
                    ),
                  ),
                  FormSection(
                    icon: Icons.person_rounded,
                    title: 'البيانات الأساسية',
                    child: Column(
                      children: [
                        AppTextField(
                          controller: _name,
                          label: 'الاسم الكامل',
                          icon: Icons.badge_rounded,
                          validator: requiredValidator,
                        ),
                        const SizedBox(height: 12),
                        FieldPair(
                          first: AppTextField(
                            controller: _phone,
                            label: 'رقم الجوال',
                            hint: '05xxxxxxxx',
                            icon: Icons.phone_rounded,
                            keyboardType: TextInputType.phone,
                            textDirection: TextDirection.ltr,
                            validator: (v) => (v == null ||
                                    !ContactLauncher.isValid(v))
                                ? 'أدخل رقم جوال صحيح'
                                : null,
                          ),
                          second: AppTextField(
                            controller: _whatsapp,
                            label: 'واتساب (إن اختلف)',
                            icon: Icons.chat_rounded,
                            keyboardType: TextInputType.phone,
                            textDirection: TextDirection.ltr,
                          ),
                        ),
                        const SizedBox(height: 12),
                        FieldPair(
                          first: AppTextField(
                            controller: _city,
                            label: 'المدينة',
                            icon: Icons.location_city_rounded,
                            validator: requiredValidator,
                          ),
                          second: AppTextField(
                            controller: _years,
                            label: 'سنوات الخبرة',
                            icon: Icons.workspace_premium_rounded,
                            keyboardType: TextInputType.number,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                end: [
                  FormSection(
                    icon: Icons.list_alt_rounded,
                    title: 'الخدمات والتغطية',
                    subtitle: 'افصل بين العناصر بفاصلة',
                    child: Column(
                      children: [
                        AppTextField(
                          controller: _services,
                          label: 'الخدمات',
                          hint: 'تسليك مجاري، تركيب سخانات، كشف تسربات',
                          icon: Icons.build_circle_rounded,
                          maxLines: 2,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _areas,
                          label: 'الأحياء / المناطق',
                          hint: 'النرجس، الياسمين، الملقا',
                          icon: Icons.map_rounded,
                          maxLines: 2,
                        ),
                        const SizedBox(height: 12),
                        AppTextField(
                          controller: _hours,
                          label: 'أوقات العمل',
                          hint: 'يومياً من 8 صباحاً إلى 10 مساءً',
                          icon: Icons.schedule_rounded,
                        ),
                      ],
                    ),
                  ),
                  FormSection(
                    icon: Icons.description_rounded,
                    title: 'نبذة تعريفية',
                    child: Column(
                      children: [
                        AppTextField(
                          controller: _bio,
                          label: 'عرّف بنفسك وخبرتك',
                          icon: Icons.notes_rounded,
                          maxLines: 4,
                        ),
                        const SizedBox(height: 8),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          activeTrackColor: AppColors.goldPrimary,
                          value: _available,
                          onChanged: (v) => setState(() => _available = v),
                          title: const Text('متاح لاستقبال الطلبات',
                              style: TextStyle(fontWeight: FontWeight.w700)),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
    );
  }
}
