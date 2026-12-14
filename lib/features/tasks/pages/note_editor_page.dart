import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/features/tasks/data/tasks_repository.dart';

/// محرر الملاحظة — يحفظ تلقائياً عند الرجوع
class NoteEditorPage extends StatefulWidget {
  const NoteEditorPage({super.key, this.note});

  /// null = ملاحظة جديدة
  final NoteItem? note;

  @override
  State<NoteEditorPage> createState() => _NoteEditorPageState();
}

class _NoteEditorPageState extends State<NoteEditorPage> {
  late final TextEditingController _title =
      TextEditingController(text: widget.note?.title ?? '');
  late final TextEditingController _body =
      TextEditingController(text: widget.note?.body ?? '');
  late int _color = widget.note?.colorIndex ?? 1;
  late bool _pinned = widget.note?.isPinned ?? false;
  late String _id = widget.note?.id ?? '';
  bool _closing = false;

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    super.dispose();
  }

  NoteItem get _current => NoteItem(
        id: _id,
        title: _title.text.trim(),
        body: _body.text.trim(),
        colorIndex: _color,
        isPinned: _pinned,
      );

  bool get _changed {
    final n = widget.note;
    if (n == null) return !_current.isEmpty;
    return n.title != _title.text.trim() ||
        n.body != _body.text.trim() ||
        n.colorIndex != _color ||
        n.isPinned != _pinned;
  }

  /// يحفظ إن وُجد تغيير ثم يغلق الصفحة
  Future<void> _saveAndClose() async {
    if (_closing) return;
    _closing = true;
    try {
      if (_changed && !_current.isEmpty) {
        _id = await TasksRepository.saveNote(_current);
      }
    } catch (e) {
      _closing = false;
      if (mounted) {
        showAppSnack(context, 'تعذر حفظ الملاحظة: $e',
            color: Colors.red.shade700);
      }
      return;
    }
    if (mounted) Navigator.of(context).pop();
  }

  Future<void> _delete() async {
    if (_id.isEmpty) {
      _closing = true;
      Navigator.of(context).pop();
      return;
    }
    final ok = await showConfirmDialog(context,
        title: 'حذف الملاحظة', message: 'هل تريد حذف هذه الملاحظة نهائياً؟');
    if (!ok) return;
    await TasksRepository.deleteNote(_id);
    _closing = true;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final bg = noteColors[_color];
    final updated = widget.note?.updatedAt;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: PopScope(
        canPop: _closing,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _saveAndClose();
        },
        child: Scaffold(
          backgroundColor: bg,
          appBar: AppBar(
            backgroundColor: bg,
            foregroundColor: AppColors.navyDark,
            elevation: 0,
            leading: IconButton(
              tooltip: 'حفظ ورجوع',
              icon: const BackButtonIcon(),
              onPressed: _saveAndClose,
            ),
            title: Text(widget.note == null ? 'ملاحظة جديدة' : 'تعديل ملاحظة',
                style: const TextStyle(
                    color: AppColors.navyDark, fontWeight: FontWeight.w800)),
            actions: [
              IconButton(
                tooltip: _pinned ? 'إلغاء التثبيت' : 'تثبيت',
                onPressed: () => setState(() => _pinned = !_pinned),
                icon: Icon(
                    _pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
                    color: _pinned ? AppColors.goldDark : AppColors.navyDark),
              ),
              IconButton(
                tooltip: 'حذف',
                onPressed: _delete,
                icon: const Icon(Icons.delete_outline_rounded),
              ),
              IconButton(
                tooltip: 'حفظ',
                onPressed: _saveAndClose,
                icon: const Icon(Icons.check_rounded),
              ),
            ],
          ),
          body: SafeArea(
            child: PageWidth(
              maxWidth: 820,
              child: Column(
                children: [
                  // ─── ألوان الملاحظة ───
                  SizedBox(
                    height: 48,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: noteColors.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 10),
                      itemBuilder: (_, i) => GestureDetector(
                        onTap: () => setState(() => _color = i),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 150),
                          width: 34,
                          height: 34,
                          margin: const EdgeInsets.symmetric(vertical: 7),
                          decoration: BoxDecoration(
                            color: noteColors[i],
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: _color == i
                                  ? AppColors.navyDark
                                  : AppColors.borderGray,
                              width: _color == i ? 2.4 : 1,
                            ),
                          ),
                          child: _color == i
                              ? const Icon(Icons.check_rounded,
                                  size: 18, color: AppColors.navyDark)
                              : null,
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                      children: [
                        TextField(
                          controller: _title,
                          textInputAction: TextInputAction.next,
                          style: const TextStyle(
                              color: AppColors.textDark,
                              fontSize: 22,
                              fontWeight: FontWeight.w900),
                          decoration: const InputDecoration(
                            hintText: 'العنوان',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                        TextField(
                          controller: _body,
                          autofocus: widget.note == null,
                          maxLines: null,
                          minLines: 12,
                          keyboardType: TextInputType.multiline,
                          style: const TextStyle(
                              color: AppColors.textBody,
                              fontSize: 16,
                              height: 1.8),
                          decoration: const InputDecoration(
                            hintText: 'اكتب ملاحظتك هنا...',
                            filled: false,
                            border: InputBorder.none,
                            enabledBorder: InputBorder.none,
                            focusedBorder: InputBorder.none,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (updated != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: Text(
                          'آخر تعديل: ${Fmt.date(updated)} • ${Fmt.time(updated)}',
                          style: const TextStyle(
                              color: AppColors.textSub, fontSize: 12)),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
