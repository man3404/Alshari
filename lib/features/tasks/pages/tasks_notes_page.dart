import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/tasks/data/task_models.dart';
import 'package:liver/features/tasks/data/tasks_repository.dart';
import 'package:liver/features/tasks/pages/note_editor_page.dart';
import 'package:liver/features/tasks/widgets/task_editor_sheet.dart';

enum _TaskFilter {
  open('المفتوحة'),
  today('اليوم'),
  upcoming('القادمة'),
  overdue('المتأخرة'),
  done('المنجزة');

  const _TaskFilter(this.label);
  final String label;
}

/// ═════════════════════════════════════════════════════════════
///  قسم المهام والملاحظات — تبويبان
/// ═════════════════════════════════════════════════════════════
class TasksNotesPage extends StatefulWidget {
  const TasksNotesPage({super.key, this.initialTab = 0});

  /// 0 = المهام، 1 = الملاحظات
  final int initialTab;

  @override
  State<TasksNotesPage> createState() => _TasksNotesPageState();
}

class _TasksNotesPageState extends State<TasksNotesPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
      length: 2, vsync: this, initialIndex: widget.initialTab.clamp(0, 1));

  late final Stream<List<TaskItem>> _tasksStream = TasksRepository.watchTasks();
  late final Stream<List<NoteItem>> _notesStream = TasksRepository.watchNotes();

  _TaskFilter _filter = _TaskFilter.open;
  final TextEditingController _noteSearch = TextEditingController();

  @override
  void initState() {
    super.initState();
    _tabs.addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _noteSearch.dispose();
    super.dispose();
  }

  void _openNote([NoteItem? note]) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => NoteEditorPage(note: note)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final onTasks = _tabs.index == 0;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(
          title: const Text('المهام والملاحظات'),
          bottom: TabBar(
            controller: _tabs,
            indicatorColor: AppColors.goldPrimary,
            indicatorWeight: 3,
            labelColor: AppColors.goldAccent,
            unselectedLabelColor: Colors.white70,
            labelStyle: const TextStyle(
                fontFamily: 'Cairo', fontWeight: FontWeight.w800, fontSize: 14),
            tabs: const [
              Tab(icon: Icon(Icons.task_alt_rounded), text: 'المهام'),
              Tab(icon: Icon(Icons.sticky_note_2_rounded), text: 'الملاحظات'),
            ],
          ),
        ),
        floatingActionButton: FloatingActionButton.extended(
          heroTag: 'tasks_fab',
          backgroundColor: AppColors.goldPrimary,
          foregroundColor: AppColors.navyDark,
          onPressed: () => onTasks ? showTaskEditor(context) : _openNote(),
          icon: Icon(onTasks ? Icons.add_task_rounded : Icons.note_add_rounded),
          label: Text(onTasks ? 'مهمة جديدة' : 'ملاحظة جديدة',
              style: const TextStyle(fontWeight: FontWeight.w800)),
        ),
        body: TabBarView(
          controller: _tabs,
          children: [
            KeepAliveTab(child: _tasksTab()),
            KeepAliveTab(child: _notesTab()),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════
  //  تبويب المهام
  // ═════════════════════════════════════════════
  Widget _tasksTab() {
    return StreamBuilder<List<TaskItem>>(
      stream: _tasksStream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('تعذر تحميل المهام\n${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final all = snap.data!;
        final open = all.where((t) => !t.isDone).toList()
          ..sort(TaskItem.compareOpen);
        final done = all.where((t) => t.isDone).toList()
          ..sort((a, b) => (b.doneAt ?? DateTime(2000))
              .compareTo(a.doneAt ?? DateTime(2000)));

        final shown = switch (_filter) {
          _TaskFilter.open => open,
          _TaskFilter.today => open.where((t) => t.isToday).toList(),
          _TaskFilter.upcoming => open.where((t) => t.isUpcoming).toList(),
          _TaskFilter.overdue => open.where((t) => t.isOverdue).toList(),
          _TaskFilter.done => done,
        };

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
          children: [
            PageWidth(
              maxWidth: 900,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      _counter('مفتوحة', open.length, const Color(0xFF0284C7),
                          Icons.radio_button_unchecked_rounded),
                      const SizedBox(width: 10),
                      _counter(
                          'متأخرة',
                          open.where((t) => t.isOverdue).length,
                          const Color(0xFFDC2626),
                          Icons.error_outline_rounded),
                      const SizedBox(width: 10),
                      _counter('منجزة', done.length, const Color(0xFF16A34A),
                          Icons.check_circle_outline_rounded),
                    ],
                  ),
                  const SizedBox(height: 14),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final f in _TaskFilter.values) ...[
                          FilterPill(
                            label: f.label,
                            selected: _filter == f,
                            onTap: () => setState(() => _filter = f),
                          ),
                          const SizedBox(width: 8),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (all.isEmpty)
                    EmptyView(
                      icon: Icons.task_alt_rounded,
                      title: 'لا توجد مهام',
                      subtitle:
                          'أضف مهامك اليومية: متابعة عقد، تحصيل دفعة، زيارة عقار...',
                      actionLabel: 'إضافة مهمة',
                      onAction: () => showTaskEditor(context),
                    )
                  else if (shown.isEmpty)
                    EmptyView(
                      icon: Icons.inbox_rounded,
                      title: _filter == _TaskFilter.overdue
                          ? 'لا توجد مهام متأخرة'
                          : 'لا توجد مهام في "${_filter.label}"',
                    )
                  else
                    for (final t in shown)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: _TaskTile(task: t),
                      ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _counter(String label, int value, Color color, IconData icon) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: AppColors.whiteCard,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppColors.borderGray),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('$value',
                      style: TextStyle(
                          color: color,
                          fontSize: 18,
                          fontWeight: FontWeight.w900)),
                  Text(label,
                      style: const TextStyle(
                          color: AppColors.textSub, fontSize: 11.5)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ═════════════════════════════════════════════
  //  تبويب الملاحظات
  // ═════════════════════════════════════════════
  Widget _notesTab() {
    return StreamBuilder<List<NoteItem>>(
      stream: _notesStream,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(child: Text('تعذر تحميل الملاحظات\n${snap.error}'));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final q = _noteSearch.text.trim();
        final notes = snap.data!
            .where((n) => q.isEmpty || n.title.contains(q) || n.body.contains(q))
            .toList();
        final pinned = notes.where((n) => n.isPinned).toList();
        final others = notes.where((n) => !n.isPinned).toList();

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 96),
          children: [
            PageWidth(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: _noteSearch,
                    onChanged: (_) => setState(() {}),
                    decoration: const InputDecoration(
                      hintText: 'ابحث في الملاحظات',
                      prefixIcon: Icon(Icons.search_rounded),
                      contentPadding: EdgeInsets.symmetric(vertical: 12),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (snap.data!.isEmpty)
                    EmptyView(
                      icon: Icons.sticky_note_2_rounded,
                      title: 'لا توجد ملاحظات',
                      subtitle: 'دوّن أي شيء: أرقام فنيين، أفكار، تذكيرات...',
                      actionLabel: 'ملاحظة جديدة',
                      onAction: () => _openNote(),
                    )
                  else if (notes.isEmpty)
                    const EmptyView(
                        icon: Icons.search_off_rounded, title: 'لا توجد نتائج')
                  else ...[
                    if (pinned.isNotEmpty) ...[
                      const SectionTitle('مثبتة', icon: Icons.push_pin_rounded),
                      _NotesGrid(notes: pinned, onOpen: _openNote),
                      const SizedBox(height: 14),
                      if (others.isNotEmpty)
                        const SectionTitle('أخرى',
                            icon: Icons.sticky_note_2_outlined),
                    ],
                    _NotesGrid(notes: others, onOpen: _openNote),
                  ],
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}

// ─────────────────────────────────────────────
//  بطاقة مهمة
// ─────────────────────────────────────────────
class _TaskTile extends StatelessWidget {
  const _TaskTile({required this.task});
  final TaskItem task;

  static const _green = Color(0xFF16A34A);
  static const _repeatColor = Color(0xFF0D9488);

  void _complete(BuildContext context) {
    final next = TasksRepository.complete(task);
    showAppSnack(
      context,
      task.isRecurring
          ? 'تم ✓ — الموعد القادم: ${Fmt.date(next.dueDate!)}'
          : 'تم ✓ — نُقلت إلى «المنجزة»',
      color: _green,
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = task;
    final dueColor = t.isOverdue
        ? const Color(0xFFDC2626)
        : t.isToday
            ? const Color(0xFFD97706)
            : AppColors.textSub;

    return Dismissible(
      key: ValueKey('task_${t.id}'),
      direction: DismissDirection.endToStart,
      background: Container(
        alignment: AlignmentDirectional.centerEnd,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.red.shade600,
          borderRadius: BorderRadius.circular(18),
        ),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      confirmDismiss: (_) => showConfirmDialog(context,
          title: 'حذف المهمة', message: 'هل تريد حذف "${t.title}"؟'),
      onDismissed: (_) => TasksRepository.deleteTask(t.id),
      child: AppCard(
        padding: const EdgeInsets.fromLTRB(8, 10, 10, 10),
        onTap: () => showTaskEditor(context, task: t),
        child: Row(
          children: [
            // شريط الأولوية
            Container(
              width: 4,
              height: 52,
              decoration: BoxDecoration(
                color: t.isDone
                    ? AppColors.borderGray
                    : t.priority.color.withValues(alpha: 0.8),
                borderRadius: BorderRadius.circular(4),
              ),
            ),
            const SizedBox(width: 8),
            // عدّاد الأيام
            if (t.isDone)
              const _DoneBadge()
            else if (t.daysLeft != null)
              _DaysCounter(days: t.daysLeft!),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    t.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: t.isDone ? AppColors.textHint : AppColors.textDark,
                      fontSize: 14.5,
                      fontWeight: FontWeight.w800,
                      decoration: t.isDone ? TextDecoration.lineThrough : null,
                    ),
                  ),
                  if (t.details.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(t.details,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                            color: AppColors.textSub, fontSize: 12.5)),
                  ],
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      if (t.dueDate != null && !t.isDone)
                        _tag(Icons.event_rounded, Fmt.date(t.dueDate!),
                            dueColor),
                      if (t.isRecurring)
                        _tag(
                            Icons.repeat_rounded,
                            t.completedCount > 0
                                ? '${t.repeat.label} • أُنجزت ${t.completedCount}'
                                : t.repeat.label,
                            _repeatColor),
                      if (t.hasAlarm && !t.isDone)
                        _tag(Icons.alarm_rounded, Fmt.time(t.alarmAt!),
                            const Color(0xFF7C3AED)),
                      if (t.isDone && t.doneAt != null)
                        _tag(Icons.done_all_rounded,
                            'أُنجزت ${Fmt.date(t.doneAt!)}', _green),
                      if (t.isOccurrence && t.dueDate != null)
                        _tag(Icons.repeat_rounded,
                            'مكررة • موعدها ${Fmt.date(t.dueDate!)}',
                            _repeatColor),
                      if (!t.isDone && t.priority == TaskPriority.high)
                        _tag(Icons.flag_rounded, 'أولوية عالية',
                            t.priority.color),
                      if ((t.propertyName ?? '').isNotEmpty)
                        _tag(Icons.apartment_rounded, t.propertyName!,
                            AppColors.goldDark),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            // زر الإنجاز السريع
            t.isOccurrence
                ? const SizedBox.shrink() // سجل إنجاز — لا يُعاد فتحه
                : t.isDone
                ? IconButton(
                    tooltip: 'إعادة فتح',
                    visualDensity: VisualDensity.compact,
                    onPressed: () =>
                        TasksRepository.setDone(t.id, false, task: t),
                    icon: const Icon(Icons.undo_rounded,
                        color: AppColors.textHint, size: 22),
                  )
                : _DoneButton(onTap: () => _complete(context)),
          ],
        ),
      ),
    );
  }

  Widget _tag(IconData icon, String text, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.09),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 3),
          Text(text,
              style: TextStyle(
                  color: color, fontSize: 11, fontWeight: FontWeight.w700)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  عدّاد الأيام وزر الإنجاز
// ─────────────────────────────────────────────
class _DaysCounter extends StatelessWidget {
  const _DaysCounter({required this.days});

  /// المتبقي (سالب = متأخرة)
  final int days;

  static String _unit(int n) {
    if (n == 1) return 'يوم';
    if (n == 2) return 'يومان';
    if (n >= 3 && n <= 10) return 'أيام';
    return 'يوم';
  }

  @override
  Widget build(BuildContext context) {
    final overdue = days < 0;
    final today = days == 0;
    final color = overdue
        ? const Color(0xFFDC2626)
        : today
            ? const Color(0xFFD97706)
            : days <= 3
                ? const Color(0xFFEA580C)
                : const Color(0xFF0284C7);
    final n = days.abs();

    return Container(
      width: 54,
      height: 54,
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: today
          ? Center(
              child: Text('اليوم',
                  style: TextStyle(
                      color: color, fontSize: 13, fontWeight: FontWeight.w800)),
            )
          : Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '$n',
                  style: TextStyle(
                      color: color,
                      fontSize: 19,
                      fontWeight: FontWeight.w900,
                      height: 1.05),
                ),
                Text(
                  overdue ? 'متأخرة' : _unit(n),
                  style: TextStyle(
                      color: color, fontSize: 10, fontWeight: FontWeight.w700),
                ),
              ],
            ),
    );
  }
}

class _DoneBadge extends StatelessWidget {
  const _DoneBadge();

  @override
  Widget build(BuildContext context) => Container(
        width: 54,
        height: 54,
        decoration: BoxDecoration(
          color: const Color(0xFF16A34A).withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(14),
        ),
        child: const Icon(Icons.check_circle_rounded,
            color: Color(0xFF16A34A), size: 28),
      );
}

class _DoneButton extends StatelessWidget {
  const _DoneButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const green = Color(0xFF16A34A);
    return Tooltip(
      message: 'تم الإنجاز',
      child: Material(
        color: green.withValues(alpha: 0.10),
        shape: const StadiumBorder(
            side: BorderSide(color: Color(0x5916A34A))),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onTap,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.check_rounded, color: green, size: 18),
                SizedBox(width: 3),
                Text('إنجاز',
                    style: TextStyle(
                        color: green,
                        fontSize: 12,
                        fontWeight: FontWeight.w800)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  شبكة الملاحظات (أعمدة متداخلة بدون مكتبات)
// ─────────────────────────────────────────────
class _NotesGrid extends StatelessWidget {
  const _NotesGrid({required this.notes, required this.onOpen});

  final List<NoteItem> notes;
  final ValueChanged<NoteItem> onOpen;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, c) {
      final cols = c.maxWidth >= 900
          ? 4
          : c.maxWidth >= 600
              ? 3
              : 2;
      final columns = List.generate(cols, (_) => <NoteItem>[]);
      for (var i = 0; i < notes.length; i++) {
        columns[i % cols].add(notes[i]);
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (var ci = 0; ci < cols; ci++) ...[
            if (ci > 0) const SizedBox(width: 10),
            Expanded(
              child: Column(
                children: [
                  for (final n in columns[ci])
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: _NoteCard(note: n, onTap: () => onOpen(n)),
                    ),
                ],
              ),
            ),
          ],
        ],
      );
    });
  }
}

class _NoteCard extends StatelessWidget {
  const _NoteCard({required this.note, required this.onTap});

  final NoteItem note;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: note.color,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
                color: AppColors.navyDark.withValues(alpha: 0.08)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text(
                      note.title.isEmpty ? 'بدون عنوان' : note.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          color: note.title.isEmpty
                              ? AppColors.textHint
                              : AppColors.textDark,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800),
                    ),
                  ),
                  if (note.isPinned)
                    const Icon(Icons.push_pin_rounded,
                        size: 16, color: AppColors.goldDark),
                ],
              ),
              if (note.body.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(note.body,
                    maxLines: 8,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                        color: AppColors.textBody, fontSize: 13, height: 1.6)),
              ],
              if (note.updatedAt != null) ...[
                const SizedBox(height: 8),
                Text(Fmt.date(note.updatedAt!),
                    style: const TextStyle(
                        color: AppColors.textSub, fontSize: 10.5)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
