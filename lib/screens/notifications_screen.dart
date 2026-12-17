import 'dart:async';
import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../l10n/strings.dart';
import '../push.dart';
import '../repo.dart';
import '../widgets.dart';
import 'auth_screen.dart';
import 'deals_screen.dart';

/// Unread count for the bell in the bottom bar.
class NotificationsCenter {
  static final unread = ValueNotifier<int>(0);
  static final revision = ValueNotifier<int>(0);

  static void incoming() {
    revision.value++;
    refresh();
  }

  static Timer? _poll;

  /// While the app is open, look for new notifications every 30 seconds (pushes can be late,
  /// blocked or missing on the web), and reload the list when something new arrived.
  static void startPolling() {
    _poll ??= Timer.periodic(const Duration(seconds: 30), (_) async {
      if (myId == null) return;
      final before = unread.value;
      await refresh();
      if (unread.value > before) revision.value++;
    });
  }

  /// Unread support and marketplace messages (badge on the Messages tab).
  static final chatUnread = ValueNotifier<int>(0);

  static Future<void> refresh() async {
    final uid = myId;
    if (uid == null) {
      unread.value = 0;
      chatUnread.value = 0;
      return;
    }
    try {
      final count = await Repo.notificationsUnread();
      if (uid == myId) unread.value = count;
    } catch (_) {}
    try {
      final count = await Repo.supportUnread();
      final chat = await db.from('messages').count(CountOption.exact).neq('sender_id', uid).isFilter('read_at', null);
      if (uid == myId) chatUnread.value = count + chat;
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

class NotificationsScreenState extends State<NotificationsScreen> with WidgetsBindingObserver {
  List<Map<String, dynamic>>? _items;
  bool _unreadOnly = false;
  bool _error = false;
  bool? _pushEnabled;
  int _request = 0;

  Future<void> _checkPush() async {
    final enabled = await Push.notificationsEnabled();
    if (mounted) setState(() => _pushEnabled = enabled);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPush();
      reload();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    NotificationsCenter.revision.removeListener(reload);
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    NotificationsCenter.revision.addListener(reload);
    _checkPush();
    reload();
  }

  Future<void> reload() async {
    final request = ++_request;
    final uid = myId;
    if (uid == null) {
      if (mounted) setState(() { _items = const []; _error = false; });
      return;
    }
    try {
      final items = await Repo.notifications();
      if (mounted && request == _request && uid == myId) setState(() { _items = items; _error = false; });
    } catch (_) {
      if (mounted && request == _request && uid == myId) setState(() { _items ??= const []; _error = true; });
    }
    NotificationsCenter.refresh();
  }

  Future<void> _open(Map<String, dynamic> n) async {
    if (n['read_at'] == null) {
      Repo.notificationsMarkRead((n['id'] as num).toInt()).then((_) => reload()).catchError((_) {});
      setState(() => n['read_at'] = DateTime.now().toIso8601String());
    }
    final data = Map<String, dynamic>.from((n['data'] as Map?) ?? const {});
    if (data['type'] == 'sheet_deals') {
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DealsScreen(initialTab: 1)));
      return;
    }
    await Push.openData(data);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final items = _unreadOnly ? _items?.where((n) => n['read_at'] == null).toList() : _items;
    final hasUnread = _items?.any((n) => n['read_at'] == null) ?? false;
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
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        if (_pushEnabled != null)
          ListTile(
            leading: Icon(_pushEnabled! ? Icons.notifications_active_outlined : Icons.notifications_off_outlined),
            title: Text(context.tr(_pushEnabled! ? 'pushEnabled' : 'pushDisabled')),
            trailing: IconButton(tooltip: context.tr('pushSettings'), icon: const Icon(Icons.settings), onPressed: () async { await Push.openNotificationSettings(); _checkPush(); }),
            onTap: () async { await Push.openNotificationSettings(); _checkPush(); },
          ),
        if (myId != null)
          Padding(padding: const EdgeInsets.all(12), child: Wrap(spacing: 8, runSpacing: 8, children: [
            ChoiceChip(label: Text(context.tr('notifFilterAll')), selected: !_unreadOnly, onSelected: (_) => setState(() => _unreadOnly = false)),
            ChoiceChip(label: Text(context.tr('notifFilterUnread')), selected: _unreadOnly, onSelected: (_) => setState(() => _unreadOnly = true)),
          ])),
        Expanded(child: myId == null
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
              : _error
                ? EmptyState(icon: Icons.error_outline, text: context.tr('error'), action: OutlinedButton(onPressed: reload, child: Text(context.tr('retry'))))
                : RefreshIndicator(
                  onRefresh: reload,
                  child: items.isEmpty
                      ? ListView(physics: const AlwaysScrollableScrollPhysics(), children: [
                          EmptyState(icon: Icons.notifications_none, text: context.tr('notificationsEmpty')),
                        ])
                      : ListView.separated(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: const EdgeInsets.all(12),
                          itemCount: items.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final n = items[i];
                            final unread = n['read_at'] == null;
                            final data = Map<String, dynamic>.from((n['data'] as Map?) ?? const {});
                            return Material(
                              // Not opened yet: grey. Opened: white.
                              color: unread ? scheme.surfaceContainerHighest : scheme.surface,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: scheme.outlineVariant.withValues(alpha: unread ? 0 : .7))),
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor: scheme.primaryContainer,
                                  child: Icon(_iconFor(data), color: scheme.onPrimaryContainer),
                                ),
                                title: Text('${n['title']}',
                                    style: TextStyle(color: scheme.onSurface, fontWeight: unread ? FontWeight.w800 : FontWeight.w500)),
                                subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  if ((n['body'] ?? '').toString().isNotEmpty)
                                    Text('${n['body']}', style: TextStyle(color: unread ? scheme.onSurface : scheme.onSurfaceVariant), maxLines: 3, overflow: TextOverflow.ellipsis),
                                  const SizedBox(height: 2),
                                  Text(context.timeAgo(DateTime.parse('${n['created_at']}')),
                                      style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                                ]),
                                trailing: unread
                                    ? CircleAvatar(radius: 5, backgroundColor: scheme.primary)
                                    : null,
                                onTap: () => _open(n),
                              ),
                            );
                          },
                        ),
                )),
      ]),
    ).webFrame(maxWidth: 900);
  }
}
