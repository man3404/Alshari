import 'dart:async';

import 'package:flutter/material.dart';

import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/contact_launcher.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/widgets/maintenance_request_sheet.dart';

/// ═════════════════════════════════════════════════════════════
///  محادثة بين العميل وصاحب المهنة
/// ═════════════════════════════════════════════════════════════
class ChatPage extends StatefulWidget {
  const ChatPage({super.key, required this.conversationId});

  final String conversationId;

  @override
  State<ChatPage> createState() => _ChatPageState();
}

class _ChatPageState extends State<ChatPage> {
  late final Stream<Conversation?> _conv =
      ChatRepository.watchConversation(widget.conversationId);
  late final Stream<List<ChatMessage>> _messages =
      ChatRepository.watchMessages(widget.conversationId);

  final TextEditingController _input = TextEditingController();
  final FocusNode _focus = FocusNode();
  bool _sending = false;
  StreamSubscription<Conversation?>? _readSub;

  String get _me => ChatRepository.uid;

  @override
  void initState() {
    super.initState();
    // تصفير غير المقروء كلما وصلت رسائل والصفحة مفتوحة
    // مستمع مستقل (لا نشارك نفس الـ Stream مع StreamBuilder)
    _readSub =
        ChatRepository.watchConversation(widget.conversationId).listen((c) {
      if (c != null) ChatRepository.markRead(c);
    });
  }

  @override
  void dispose() {
    _readSub?.cancel();
    _input.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _sendText(Conversation c) async {
    final text = _input.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await ChatRepository.sendText(c, text);
      _input.clear();
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر الإرسال: $e', color: Colors.red.shade700);
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendRequest(Conversation c) async {
    final req = await showMaintenanceRequestSheet(
      context,
      professionLabel: Profession.of(c.profession).label,
    );
    if (req == null) return;
    try {
      await ChatRepository.sendRequest(c, req);
    } catch (e) {
      if (mounted) {
        showAppSnack(context, 'تعذر إرسال الطلب: $e',
            color: Colors.red.shade700);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: StreamBuilder<Conversation?>(
        stream: _conv,
        builder: (context, convSnap) {
          final c = convSnap.data;
          final prof = Profession.of(c?.profession ?? '');
          final amClient = c?.isClient(_me) ?? true;
          final title = c == null ? 'محادثة' : c.otherName(_me);
          final phone = amClient ? (c?.professionalPhone ?? '') : '';

          return Scaffold(
            backgroundColor: const Color(0xFFF4F1EA),
            appBar: AppBar(
              titleSpacing: 0,
              title: Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: prof.color,
                    child: Icon(amClient ? prof.icon : Icons.person_rounded,
                        color: Colors.white, size: 20),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                                fontSize: 16, fontWeight: FontWeight.w800)),
                        Text(amClient ? prof.label : 'عميل',
                            style: const TextStyle(
                                color: AppColors.goldAccent,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ],
              ),
              actions: [
                if (phone.isNotEmpty) ...[
                  IconButton(
                    tooltip: 'اتصال',
                    icon: const Icon(Icons.call_rounded),
                    onPressed: () => ContactLauncher.call(phone),
                  ),
                  IconButton(
                    tooltip: 'واتساب',
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    onPressed: () => ContactLauncher.whatsApp(phone),
                  ),
                ],
              ],
            ),
            body: Column(
              children: [
                if (c != null && c.otherUid(_me) == null)
                  Container(
                    width: double.infinity,
                    color: const Color(0xFFFEF3C7),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: const Text(
                      'صاحب المهنة لم يفعّل حسابه في التطبيق بعد — للتواصل الفوري استخدم الاتصال أو واتساب.',
                      style: TextStyle(
                          color: Color(0xFF92400E),
                          fontSize: 12,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                Expanded(child: _messagesList(c)),
                if (c != null) _composer(c),
              ],
            ),
          );
        },
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  الرسائل
  // ─────────────────────────────────────────────
  Widget _messagesList(Conversation? c) {
    return StreamBuilder<List<ChatMessage>>(
      stream: _messages,
      builder: (context, snap) {
        if (snap.hasError) {
          return Center(
              child: Text('تعذر تحميل الرسائل\n${snap.error}',
                  textAlign: TextAlign.center));
        }
        if (!snap.hasData) {
          return const Center(child: CircularProgressIndicator());
        }
        final msgs = snap.data!; // الأحدث أولاً (القائمة معكوسة)
        if (msgs.isEmpty) {
          return SingleChildScrollView(
            child: EmptyView(
              icon: Icons.waving_hand_rounded,
              title: 'ابدأ المحادثة',
              subtitle:
                  'اكتب رسالتك أو أرسل "طلب صيانة" بتفاصيل العطل والعقار ليصل لصاحب المهنة كاملاً.',
              actionLabel: c == null ? null : 'طلب صيانة',
              onAction: c == null ? null : () => _sendRequest(c),
            ),
          );
        }

        return ListView.builder(
          reverse: true,
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
          itemCount: msgs.length,
          itemBuilder: (context, i) {
            final m = msgs[i];
            final older = i + 1 < msgs.length ? msgs[i + 1] : null;
            final showDay = older == null ||
                !_sameDay(older.createdAt, m.createdAt);
            return Column(
              children: [
                if (showDay && m.createdAt != null) _dayChip(m.createdAt!),
                PageWidth(
                  maxWidth: 820,
                  child: _Bubble(message: m, mine: m.senderId == _me),
                ),
              ],
            );
          },
        );
      },
    );
  }

  bool _sameDay(DateTime? a, DateTime? b) =>
      a != null &&
      b != null &&
      a.year == b.year &&
      a.month == b.month &&
      a.day == b.day;

  Widget _dayChip(DateTime d) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: AppColors.navyDark.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(Fmt.dayLabel(d),
            style: const TextStyle(
                color: AppColors.textSub,
                fontSize: 11.5,
                fontWeight: FontWeight.w700)),
      ),
    );
  }

  // ─────────────────────────────────────────────
  //  شريط الكتابة
  // ─────────────────────────────────────────────
  Widget _composer(Conversation c) {
    return Container(
      color: AppColors.whiteCard,
      child: SafeArea(
        top: false,
        child: PageWidth(
          maxWidth: 820,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                IconButton(
                  tooltip: 'طلب صيانة',
                  onPressed: () => _sendRequest(c),
                  icon: const Icon(Icons.home_repair_service_rounded,
                      color: AppColors.goldPrimary),
                ),
                Expanded(
                  child: TextField(
                    controller: _input,
                    focusNode: _focus,
                    minLines: 1,
                    maxLines: 5,
                    textInputAction: TextInputAction.newline,
                    decoration: InputDecoration(
                      hintText: 'اكتب رسالة...',
                      fillColor: AppColors.surfaceGray,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 10),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: BorderSide.none,
                      ),
                      focusedBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24),
                        borderSide: const BorderSide(
                            color: AppColors.goldPrimary, width: 1.2),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                SizedBox(
                  width: 46,
                  height: 46,
                  child: IconButton.filled(
                    style: IconButton.styleFrom(
                        backgroundColor: AppColors.navyDark),
                    tooltip: 'إرسال',
                    onPressed: _sending ? null : () => _sendText(c),
                    icon: _sending
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                                strokeWidth: 2, color: Colors.white))
                        : const Icon(Icons.send_rounded,
                            color: Colors.white, size: 20),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────
//  فقاعة رسالة (رسائلي يميناً بلون نيلي)
// ─────────────────────────────────────────────
class _Bubble extends StatelessWidget {
  const _Bubble({required this.message, required this.mine});

  final ChatMessage message;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final maxW = MediaQuery.sizeOf(context).width * 0.78;
    final time = message.createdAt == null ? '' : Fmt.time(message.createdAt!);

    return Align(
      alignment: mine
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxW.clamp(200.0, 520.0)),
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 3),
          padding: const EdgeInsets.fromLTRB(12, 9, 12, 6),
          decoration: BoxDecoration(
            color: mine ? AppColors.navyDark : AppColors.whiteCard,
            borderRadius: BorderRadiusDirectional.only(
              topStart: const Radius.circular(16),
              topEnd: const Radius.circular(16),
              bottomStart: Radius.circular(mine ? 4 : 16),
              bottomEnd: Radius.circular(mine ? 16 : 4),
            ),
            border: mine ? null : Border.all(color: AppColors.borderGray),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (message.isRequest)
                _RequestCard(request: message.request!, mine: mine)
              else
                Text(message.text,
                    style: TextStyle(
                        color: mine ? Colors.white : AppColors.textDark,
                        fontSize: 14.5,
                        height: 1.5)),
              const SizedBox(height: 3),
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Text(time,
                    style: TextStyle(
                        color: mine ? Colors.white54 : AppColors.textHint,
                        fontSize: 10.5)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RequestCard extends StatelessWidget {
  const _RequestCard({required this.request, required this.mine});

  final MaintenanceRequest request;
  final bool mine;

  @override
  Widget build(BuildContext context) {
    final fg = mine ? Colors.white : AppColors.textDark;
    final sub = mine ? Colors.white70 : AppColors.textSub;

    Widget line(IconData icon, String label, String value) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 15, color: sub),
              const SizedBox(width: 5),
              Text('$label: ', style: TextStyle(color: sub, fontSize: 12.5)),
              Expanded(
                child: Text(value,
                    style: TextStyle(
                        color: fg, fontSize: 12.5, fontWeight: FontWeight.w700)),
              ),
            ],
          ),
        );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.home_repair_service_rounded,
                size: 18, color: AppColors.goldAccent),
            const SizedBox(width: 6),
            Text('طلب صيانة',
                style: TextStyle(
                    color: fg, fontSize: 14.5, fontWeight: FontWeight.w900)),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: request.urgencyColor,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(request.urgencyLabel,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        Text(request.description,
            style: TextStyle(color: fg, fontSize: 14, height: 1.5)),
        if (request.propertyName.isNotEmpty)
          line(Icons.apartment_rounded, 'العقار', request.propertyName),
        if (request.unit.isNotEmpty)
          line(Icons.door_front_door_rounded, 'الموقع', request.unit),
        if (request.preferredTime.isNotEmpty)
          line(Icons.schedule_rounded, 'الوقت المناسب', request.preferredTime),
      ],
    );
  }
}
