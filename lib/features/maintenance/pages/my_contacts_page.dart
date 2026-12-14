import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contact_launcher.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/core/widgets/form_kit.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/pages/professional_detail_page.dart';
import 'package:liver/features/maintenance/widgets/professional_widgets.dart';

/// ═════════════════════════════════════════════════════════════
///  تبويب "جهاتي" — أصحاب المهن الخاصين بالمستخدم
///  (المضافين يدوياً + المحفوظين من دليل الإدارة)
/// ═════════════════════════════════════════════════════════════
class MyContactsTab extends StatefulWidget {
  const MyContactsTab({super.key, this.onBrowseDirectory});

  /// للانتقال لتبويب الدليل من الحالة الفارغة
  final VoidCallback? onBrowseDirectory;

  @override
  State<MyContactsTab> createState() => _MyContactsTabState();
}

class _MyContactsTabState extends State<MyContactsTab> {
  late final Stream<List<MyContact>> _stream = MyContactsRepository.watch();
  final TextEditingController _search = TextEditingController();
  String _filter = 'all'; // all | fav | private | directory

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _openForm([MyContact? c]) => Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => MyContactFormPage(contact: c)));

  List<MyContact> _apply(List<MyContact> all) {
    final q = _search.text.trim();
    return all.where((c) {
      if (_filter == 'fav' && !c.isFavorite) return false;
      if (_filter == 'private' && !c.isPrivate) return false;
      if (_filter == 'directory' && c.isPrivate) return false;
      if (q.isEmpty) return true;
      return c.name.contains(q) ||
          c.phone.contains(q) ||
          c.city.contains(q) ||
          c.notes.contains(q) ||
          c.professionInfo.label.contains(q);
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.whiteBg,
      floatingActionButton: FloatingActionButton.extended(
        heroTag: 'add_my_contact',
        backgroundColor: AppColors.goldPrimary,
        foregroundColor: AppColors.navyDark,
        onPressed: () => _openForm(),
        icon: const Icon(Icons.person_add_alt_1_rounded),
        label: const Text('إضافة صاحب مهنة خاص',
            style: TextStyle(fontWeight: FontWeight.w800)),
      ),
      body: StreamBuilder<List<MyContact>>(
        stream: _stream,
        builder: (context, snap) {
          if (snap.hasError) {
            return Center(child: Text('تعذر التحميل\n${snap.error}'));
          }
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final all = snap.data!;
          final shown = _apply(all);

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
            children: [
              PageWidth(
                maxWidth: 900,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const InfoBanner(
                      text:
                          'جهاتك خاصة بك ولا يراها أحد غيرك: أضف فنيّك الخاص، أو احفظ من الدليل بالضغط على ♥',
                      color: Color(0xFF0284C7),
                      icon: Icons.lock_outline_rounded,
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        hintText: 'ابحث بالاسم أو الرقم أو المهنة',
                        prefixIcon: Icon(Icons.search_rounded),
                        contentPadding: EdgeInsets.symmetric(vertical: 12),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final f in const [
                          ('all', 'الكل', Icons.apps_rounded),
                          ('fav', 'المفضلة', Icons.star_rounded),
                          ('private', 'خاصة بي', Icons.lock_rounded),
                          ('directory', 'من الدليل', Icons.storefront_rounded),
                        ])
                          FilterPill(
                            label: f.$2,
                            icon: f.$3,
                            selected: _filter == f.$1,
                            onTap: () => setState(() => _filter = f.$1),
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (all.isEmpty)
                      EmptyView(
                        icon: Icons.contact_phone_rounded,
                        title: 'لا توجد جهات بعد',
                        subtitle:
                            'أضف سبّاكك أو كهربائيك المعتاد ليكون في متناولك دائماً، أو تصفّح الدليل واحفظ من يعجبك.',
                        actionLabel: widget.onBrowseDirectory == null
                            ? null
                            : 'تصفّح الدليل',
                        onAction: widget.onBrowseDirectory,
                      )
                    else if (shown.isEmpty)
                      const EmptyView(
                          icon: Icons.search_off_rounded,
                          title: 'لا توجد نتائج')
                    else
                      for (final c in shown)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: _ContactCard(
                            contact: c,
                            onEdit: () => _openForm(c),
                          ),
                        ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  بطاقة جهة اتصال
// ─────────────────────────────────────────────
class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.contact, required this.onEdit});

  final MyContact contact;
  final VoidCallback onEdit;

  Future<void> _message(BuildContext context) async {
    final c = contact;
    // المحفوظ من الدليل: نفس سلوك الدليل (محادثة داخلية أو واتساب)
    if (!c.isPrivate && c.professionalId != null) {
      final p = await ProfessionalsRepository.fetchById(c.professionalId!);
      if (p != null && context.mounted) {
        await messageProfessional(context, p);
        return;
      }
    }
    final ok = await ContactLauncher.whatsApp(
      c.whatsappNumber,
      message: 'السلام عليكم ${c.name}',
    );
    if (!ok && context.mounted) {
      showAppSnack(context, 'تعذر فتح واتساب', color: Colors.red.shade700);
    }
  }

  Future<void> _openProfile(BuildContext context) async {
    final p = await ProfessionalsRepository.fetchById(contact.professionalId!);
    if (!context.mounted) return;
    if (p == null) {
      showAppSnack(context, 'الملف لم يعد متاحاً في الدليل');
      return;
    }
    Navigator.of(context).push(
        MaterialPageRoute(builder: (_) => ProfessionalDetailPage(pro: p)));
  }

  Future<void> _remove(BuildContext context) async {
    final ok = await showConfirmDialog(
      context,
      title: 'إزالة من جهاتي',
      message: 'هل تريد إزالة "${contact.name}" من جهاتك؟',
      confirmLabel: 'إزالة',
    );
    if (ok) await MyContactsRepository.delete(contact.id);
  }

  @override
  Widget build(BuildContext context) {
    final c = contact;
    final prof = c.professionInfo;

    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      onTap: c.isPrivate ? onEdit : () => _openProfile(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ProAvatar(name: c.name, profession: prof, size: 50),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(c.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.textDark,
                            fontSize: 15,
                            fontWeight: FontWeight.w900)),
                    Text(
                      [prof.label, if (c.city.isNotEmpty) c.city].join(' • '),
                      style: TextStyle(
                          color: prof.color,
                          fontSize: 12,
                          fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        _sourceTag(c.isPrivate),
                        if (c.phone.isNotEmpty)
                          Text(c.phone,
                              textDirection: TextDirection.ltr,
                              style: const TextStyle(
                                  color: AppColors.textSub, fontSize: 12)),
                      ],
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: c.isFavorite ? 'إزالة من المفضلة' : 'مفضلة',
                onPressed: () =>
                    MyContactsRepository.setFavorite(c.id, !c.isFavorite),
                icon: Icon(
                  c.isFavorite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: c.isFavorite
                      ? const Color(0xFFF59E0B)
                      : AppColors.textHint,
                ),
              ),
              PopupMenuButton<String>(
                icon: const Icon(Icons.more_vert, color: AppColors.textSub),
                onSelected: (v) {
                  if (v == 'edit') {
                    onEdit();
                  } else if (v == 'profile') {
                    _openProfile(context);
                  } else {
                    _remove(context);
                  }
                },
                itemBuilder: (_) => [
                  PopupMenuItem(
                      value: 'edit',
                      child: Text(c.isPrivate ? 'تعديل' : 'تعديل الملاحظات')),
                  if (!c.isPrivate)
                    const PopupMenuItem(
                        value: 'profile', child: Text('الملف في الدليل')),
                  const PopupMenuItem(value: 'delete', child: Text('إزالة')),
                ],
              ),
            ],
          ),
          if (c.notes.isNotEmpty)
            Container(
              margin: const EdgeInsets.only(top: 8, left: 8),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFFFFFBEB),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(c.notes,
                  style: const TextStyle(
                      color: AppColors.textBody, fontSize: 12.5, height: 1.5)),
            ),
          const SizedBox(height: 10),
          Padding(
            padding: const EdgeInsets.only(left: 8),
            child: Row(
              children: [
                Expanded(
                  child: _action(
                    icon: Icons.call_rounded,
                    label: 'اتصال',
                    color: const Color(0xFF16A34A),
                    onTap: c.phone.isEmpty
                        ? null
                        : () => ContactLauncher.call(c.phone),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _action(
                    icon: Icons.chat_rounded,
                    label: 'مراسلة',
                    color: AppColors.navyDark,
                    onTap: c.whatsappNumber.isEmpty && c.isPrivate
                        ? null
                        : () => _message(context),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sourceTag(bool private) {
    final color = private ? AppColors.navyDark : AppColors.goldDark;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(private ? Icons.lock_rounded : Icons.storefront_rounded,
              size: 11, color: color),
          const SizedBox(width: 3),
          Text(private ? 'خاص بي' : 'من الدليل',
              style: TextStyle(
                  color: color, fontSize: 10.5, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _action({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback? onTap,
  }) {
    return SizedBox(
      height: 40,
      child: OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          side: BorderSide(color: color.withValues(alpha: 0.35)),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
        onPressed: onTap,
        icon: Icon(icon, size: 18),
        label: Text(label, style: const TextStyle(fontWeight: FontWeight.w800)),
      ),
    );
  }
}

// ═════════════════════════════════════════════════════════════
//  إضافة / تعديل جهة خاصة (أو ملاحظات جهة من الدليل)
// ═════════════════════════════════════════════════════════════
class MyContactFormPage extends StatefulWidget {
  const MyContactFormPage({super.key, this.contact});

  final MyContact? contact;

  @override
  State<MyContactFormPage> createState() => _MyContactFormPageState();
}

class _MyContactFormPageState extends State<MyContactFormPage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name =
      TextEditingController(text: widget.contact?.name ?? '');
  late final TextEditingController _phone =
      TextEditingController(text: widget.contact?.phone ?? '');
  late final TextEditingController _whatsapp =
      TextEditingController(text: widget.contact?.whatsapp ?? '');
  late final TextEditingController _city =
      TextEditingController(text: widget.contact?.city ?? '');
  late final TextEditingController _notes =
      TextEditingController(text: widget.contact?.notes ?? '');
  late String _profession =
      widget.contact?.profession ?? Profession.all.first.key;
  late bool _favorite = widget.contact?.isFavorite ?? true;
  bool _saving = false;

  /// المحفوظ من الدليل: الملاحظات والمفضلة فقط قابلة للتعديل
  bool get _fromDirectory =>
      widget.contact != null && !widget.contact!.isPrivate;

  @override
  void dispose() {
    for (final c in [_name, _phone, _whatsapp, _city, _notes]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final old = widget.contact;
      if (_fromDirectory) {
        await MyContactsRepository.setNotes(old!.id, _notes.text.trim());
        await MyContactsRepository.setFavorite(old.id, _favorite);
      } else {
        await MyContactsRepository.save(MyContact(
          id: old?.id ?? '',
          name: _name.text.trim(),
          profession: _profession,
          phone: _phone.text.trim(),
          whatsapp: _whatsapp.text.trim(),
          city: _city.text.trim(),
          notes: _notes.text.trim(),
          isFavorite: _favorite,
        ));
      }
      if (!mounted) return;
      showAppSnack(context, 'تم الحفظ في جهاتي', color: FormColors.green);
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      showAppSnack(context, 'تعذر الحفظ: $e', color: FormColors.red);
    }
  }

  Future<void> _delete() async {
    final ok = await showConfirmDialog(context,
        title: 'إزالة من جهاتي',
        message: 'هل تريد إزالة هذه الجهة؟',
        confirmLabel: 'إزالة');
    if (!ok) return;
    await MyContactsRepository.delete(widget.contact!.id);
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.contact != null;
    return FormPageScaffold(
      title: _fromDirectory
          ? widget.contact!.name
          : isEdit
              ? 'تعديل جهة خاصة'
              : 'صاحب مهنة خاص',
      subtitle: 'جهاتي • قسم الصيانة',
      icon: Icons.contact_phone_rounded,
      bottomBar: FormActionBar(
        label: 'حفظ',
        icon: Icons.check_rounded,
        loading: _saving,
        onPressed: _save,
        onCancel: () => Navigator.of(context).maybePop(),
      ),
      body: Form(
        key: _formKey,
        child: ResponsiveFormBody(
          start: [
            if (!_fromDirectory) ...[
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
                title: 'بيانات التواصل',
                child: Column(
                  children: [
                    AppTextField(
                      controller: _name,
                      label: 'الاسم',
                      hint: 'مثال: أبو خالد السبّاك',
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
                        validator: (v) =>
                            (v == null || !ContactLauncher.isValid(v))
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
                    AppTextField(
                      controller: _city,
                      label: 'المدينة / الحي (اختياري)',
                      icon: Icons.location_city_rounded,
                    ),
                  ],
                ),
              ),
            ] else
              const InfoBanner(
                text:
                    'هذه الجهة محفوظة من دليل الإدارة؛ بياناتها تُحدَّث من الدليل، ويمكنك إضافة ملاحظاتك الخاصة.',
                color: Color(0xFF0284C7),
                icon: Icons.storefront_rounded,
              ),
          ],
          end: [
            FormSection(
              icon: Icons.sticky_note_2_rounded,
              title: 'ملاحظاتي',
              subtitle: 'لا يراها غيرك',
              child: Column(
                children: [
                  AppTextField(
                    controller: _notes,
                    label: 'ملاحظات',
                    hint: 'مثال: سعره مناسب، يشتغل بعد العصر، اشتغل في عمارة النرجس',
                    icon: Icons.notes_rounded,
                    maxLines: 4,
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: AppColors.goldPrimary,
                    value: _favorite,
                    onChanged: (v) => setState(() => _favorite = v),
                    secondary: const Icon(Icons.star_rounded,
                        color: Color(0xFFF59E0B)),
                    title: const Text('في المفضلة',
                        style: TextStyle(fontWeight: FontWeight.w700)),
                  ),
                ],
              ),
            ),
            if (isEdit)
              TextButton.icon(
                style: TextButton.styleFrom(foregroundColor: FormColors.red),
                onPressed: _saving ? null : _delete,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('إزالة من جهاتي',
                    style: TextStyle(fontWeight: FontWeight.w800)),
              ),
          ],
        ),
      ),
    );
  }
}
