import 'package:flutter/material.dart';

import 'package:liver/core/services/portal_session.dart';
import 'package:liver/core/theme/app_colors.dart';
import 'package:liver/core/utils/formatters.dart';
import 'package:liver/core/widgets/app_widgets.dart';
import 'package:liver/features/maintenance/data/maintenance_models.dart';
import 'package:liver/features/maintenance/data/maintenance_repository.dart';
import 'package:liver/features/maintenance/pages/chat_page.dart';

/// رسائلي — كل محادثات المستخدم (كعميل أو كصاحب مهنة)
class ConversationsPage extends StatefulWidget {
  const ConversationsPage({super.key, this.title = 'رسائلي'});

  final String title;

  @override
  State<ConversationsPage> createState() => _ConversationsPageState();
}

class _ConversationsPageState extends State<ConversationsPage> {
  late final Stream<List<Conversation>> _stream = ChatRepository.watchMine();

  @override
  Widget build(BuildContext context) {
    final me = ChatRepository.uid;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.whiteBg,
        appBar: AppBar(title: Text(widget.title)),
        body: StreamBuilder<List<Conversation>>(
          stream: _stream,
          builder: (context, snap) {
            if (snap.hasError) {
              return Center(
                  child: Text('تعذر تحميل المحادثات\n${snap.error}',
                      textAlign: TextAlign.center));
            }
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final list =
                snap.data!.where((c) => c.lastMessage.isNotEmpty).toList();
            if (list.isEmpty) {
              final isPro = PortalSession.role == PortalRole.professional &&
                  PortalSession.verifiedPhone.isNotEmpty;
              return Center(
                child: EmptyView(
                  icon: Icons.forum_rounded,
                  title: isPro ? 'لا توجد طلبات بعد' : 'لا توجد محادثات',
                  subtitle: isPro
                      ? 'ستظهر هنا طلبات الصيانة ومراسلات العملاء فور وصولها'
                      : 'اختر صاحب مهنة من قسم الصيانة واضغط "مراسلة"',
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
              itemCount: list.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (context, i) {
                final c = list[i];
                final prof = Profession.of(c.profession);
                final unread = c.unreadFor(me);
                final amClient = c.isClient(me);
                return PageWidth(
                  maxWidth: 820,
                  child: AppCard(
                    padding: const EdgeInsets.all(12),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => ChatPage(conversationId: c.id))),
                    child: Row(
                      children: [
                        CircleAvatar(
                          radius: 24,
                          backgroundColor: prof.color.withValues(alpha: 0.14),
                          child: Icon(
                              amClient ? prof.icon : Icons.person_rounded,
                              color: prof.color),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(c.otherName(me),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                            color: AppColors.textDark,
                                            fontSize: 15,
                                            fontWeight: unread > 0
                                                ? FontWeight.w900
                                                : FontWeight.w700)),
                                  ),
                                  if (c.lastMessageAt != null)
                                    Text(Fmt.chatStamp(c.lastMessageAt!),
                                        style: TextStyle(
                                            color: unread > 0
                                                ? AppColors.goldDark
                                                : AppColors.textHint,
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700)),
                                ],
                              ),
                              const SizedBox(height: 3),
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${c.lastSenderId == me ? 'أنت: ' : ''}${c.lastMessage.replaceAll('\n', ' ')}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          color: unread > 0
                                              ? AppColors.textDark
                                              : AppColors.textSub,
                                          fontSize: 12.5),
                                    ),
                                  ),
                                  CountBadge(unread,
                                      color: AppColors.goldPrimary),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(amClient ? prof.label : 'عميل يطلب خدمة',
                                  style: TextStyle(
                                      color: prof.color,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700)),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }
}
