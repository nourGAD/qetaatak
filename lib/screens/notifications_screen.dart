import '../web_page_frame.dart';
import 'package:flutter/material.dart';

import '../l10n/strings.dart';
import '../push.dart';
import '../repo.dart';
import '../widgets.dart';
import 'auth_screen.dart';

/// Unread count for the bell in the bottom bar.
class NotificationsCenter {
  static final unread = ValueNotifier<int>(0);

  /// Unread messages from "قطعتك" (badge on the Messages tab).
  static final chatUnread = ValueNotifier<int>(0);

  static Future<void> refresh() async {
    if (myId == null) {
      unread.value = 0;
      chatUnread.value = 0;
      return;
    }
    try {
      unread.value = await Repo.notificationsUnread();
    } catch (_) {}
    try {
      chatUnread.value = await Repo.supportUnread();
    } catch (_) {}
  }
}

IconData _iconFor(Map<String, dynamic> data) {
  switch (data['type']) {
    case 'chat':
      return Icons.chat_bubble_outline;
    case 'support':
    case 'admin_support':
      return Icons.support_agent;
    case 'listing':
      return Icons.sell_outlined;
    case 'search':
      return Icons.notifications_active_outlined;
    case 'points':
      return Icons.emoji_events_outlined;
    case 'open':
      return Icons.new_releases_outlined;
    case 'admin_review':
      return Icons.fact_check_outlined;
    default:
      return Icons.campaign_outlined;
  }
}

/// The bell tab: everything we told this person, newest first.
class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});
  @override
  State<NotificationsScreen> createState() => NotificationsScreenState();
}

class NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>>? _items;

  @override
  void initState() {
    super.initState();
    reload();
  }

  Future<void> reload() async {
    if (myId == null) {
      if (mounted) setState(() => _items = const []);
      return;
    }
    try {
      final items = await Repo.notifications();
      if (mounted) setState(() => _items = items);
    } catch (_) {
      if (mounted) setState(() => _items ??= const []);
    }
    NotificationsCenter.refresh();
  }

  Future<void> _open(Map<String, dynamic> n) async {
    if (n['read_at'] == null) {
      Repo.notificationsMarkRead((n['id'] as num).toInt()).then((_) => reload()).catchError((_) {});
      setState(() => n['read_at'] = DateTime.now().toIso8601String());
    }
    final data = Map<String, dynamic>.from((n['data'] as Map?) ?? const {});
    await Push.openData(data);
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final hasUnread = items?.any((n) => n['read_at'] == null) ?? false;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('notifications')),
        actions: [
          if (hasUnread)
            TextButton(
              onPressed: () async {
                await Repo.notificationsMarkRead().catchError((_) {});
                reload();
              },
              child: Text(context.tr('markAllRead')),
            ),
        ],
      ),
      body: myId == null
          ? EmptyState(
              icon: Icons.notifications_none,
              text: context.tr('notificationsLogin'),
              action: FilledButton(
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AuthScreen())),
                child: Text(context.tr('login')),
              ),
            )
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : RefreshIndicator(
                  onRefresh: reload,
                  child: items.isEmpty
                      ? ListView(children: [
                          EmptyState(icon: Icons.notifications_none, text: context.tr('notificationsEmpty')),
                        ])
                      : ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (_, i) {
                            final n = items[i];
                            final unread = n['read_at'] == null;
                            final data = Map<String, dynamic>.from((n['data'] as Map?) ?? const {});
                            return Material(
                              color: unread ? const Color(0xFFFFF4E6) : Colors.transparent,
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: const Color(0xFFFFE8D6),
                                  child: Icon(_iconFor(data), color: const Color(0xFFE8590C)),
                                ),
                                title: Text('${n['title']}',
                                    style: TextStyle(fontWeight: unread ? FontWeight.w800 : FontWeight.w600)),
                                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  if ('${n['body']}'.isNotEmpty)
                                    Text('${n['body']}', maxLines: 3, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Text(context.timeAgo(DateTime.parse('${n['created_at']}')),
                                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                ]),
                                trailing: unread
                                    ? const CircleAvatar(radius: 5, backgroundColor: Color(0xFFE8590C))
                                    : null,
                                onTap: () => _open(n),
                              ),
                            );
                          },
                        ),
                ),
    ).webFrame(maxWidth: 900);
  }
}
