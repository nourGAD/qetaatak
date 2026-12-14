import '../web_page_frame.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import 'chat_screen.dart';
import 'notifications_screen.dart';
import 'shell.dart';
import 'support_screen.dart';

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({super.key});
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  Future<List<Conversation>>? _future;

  @override
  void initState() {
    super.initState();
    if (myId != null) _future = Repo.conversations();
  }

  Future<void> _refresh() async {
    final f = Repo.conversations();
    setState(() => _future = f);
    await f;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('chats'))),
      body: myId == null
          ? EmptyState(
              icon: Icons.lock_outline,
              text: context.tr('loginToContinue'),
              action: FilledButton(onPressed: () => requireAuth(context), child: Text(context.tr('login'))),
            )
          : Column(children: [
              const OfficialChatTile(),
              const Divider(height: 1),
              Expanded(child: FutureBuilder<List<Conversation>>(
              future: _future,
              builder: (context, snap) {
                if (snap.connectionState != ConnectionState.done) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return EmptyState(
                    icon: Icons.error_outline,
                    text: context.tr('error'),
                    action: OutlinedButton(onPressed: _refresh, child: Text(context.tr('retry'))),
                  );
                }
                final items = snap.data!;
                return RefreshIndicator(
                  onRefresh: _refresh,
                  child: items.isEmpty
                      ? ListView(children: [
                          SizedBox(height: 400, child: EmptyState(icon: Icons.forum_outlined, text: context.tr('noChats'))),
                        ])
                      : ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, indent: 80),
                          itemBuilder: (_, i) {
                            final c = items[i];
                            final other = c.other(myId!);
                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                              leading: ClipRRect(
                                borderRadius: BorderRadius.circular(10),
                                child: SizedBox(width: 52, height: 52, child: NetImage(c.listingImage)),
                              ),
                              title: Text(other?.name ?? '—', style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(c.listingTitle ?? '', maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: Text(context.timeAgo(c.lastMessageAt),
                                  style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                              onTap: () async {
                                await Navigator.of(context)
                                    .push(MaterialPageRoute(builder: (_) => ChatScreen(conversationId: c.id)));
                                _refresh();
                              },
                            );
                          },
                        ),
                );
              },
            )),
            ]),
    ).webFrame(maxWidth: 900);
  }
}

/// Pinned at the top of the chats: the official "قطعتك" chat, with an unread count.
class OfficialChatTile extends StatefulWidget {
  const OfficialChatTile({super.key});
  @override
  State<OfficialChatTile> createState() => _OfficialChatTileState();
}

class _OfficialChatTileState extends State<OfficialChatTile> {
  int _unread = 0;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    try {
      final n = await Repo.supportUnread();
      if (mounted) setState(() => _unread = n);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        leading: const AppAvatar(size: 52),
        title: Row(children: [
          Text(context.tr('appOfficialName'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(width: 4),
          const Icon(Icons.verified, size: 16, color: Color(0xFF1C7ED6)),
        ]),
        subtitle: Text(context.tr(_unread > 0 ? 'officialNewMessage' : 'officialChatSub'),
            maxLines: 1, overflow: TextOverflow.ellipsis,
            style: _unread > 0 ? const TextStyle(fontWeight: FontWeight.w700) : null),
        trailing: _unread > 0
            ? CircleAvatar(radius: 11, backgroundColor: Colors.red,
                child: Text('$_unread', style: const TextStyle(color: Colors.white, fontSize: 11)))
            : null,
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const SupportChatScreen()));
          _check();
          NotificationsCenter.refresh();
        },
      );
}
