import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'listing_screen.dart';
import 'seller_screen.dart';

class ChatScreen extends StatefulWidget {
  final int conversationId;

  /// Optional pre-filled first message (e.g. "is it still available?").
  final String? draft;
  const ChatScreen({super.key, required this.conversationId, this.draft});
  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> {
  late final Stream<List<Message>> _stream = Repo.messages(widget.conversationId);
  final _text = TextEditingController();
  Conversation? _conv;
  bool _sending = false;
  bool _draftApplied = false;
  bool _blocked = false; // I blocked the other person

  @override
  void initState() {
    super.initState();
    Repo.conversation(widget.conversationId).then((c) async {
      if (!mounted) return;
      setState(() => _conv = c);
      final other = c.other(myId!);
      if (other != null) {
        final b = await Repo.isBlocked(other.id);
        if (mounted) setState(() => _blocked = b);
      }
    }).catchError((_) {});
  }

  String? get _otherId => _conv == null ? null : (myId == _conv!.buyerId ? _conv!.sellerId : _conv!.buyerId);

  Future<void> _toggleBlock() async {
    final id = _otherId;
    if (id == null) return;
    if (!_blocked) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(context.tr('blockUser')),
          content: Text(context.tr('blockConfirm')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size(80, 40)),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(context.tr('block')),
            ),
          ],
        ),
      );
      if (ok != true) return;
    }
    try {
      await Repo.setBlocked(id, !_blocked);
      if (!mounted) return;
      setState(() => _blocked = !_blocked);
      showSnack(context, context.tr(_blocked ? 'userBlocked' : 'userUnblocked'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  Future<void> _reportUser() async {
    final id = _otherId;
    if (id == null) return;
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('reportUser')),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(hintText: context.tr('reportUserReason')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(context.tr('send'))),
        ],
      ),
    );
    ctrl.dispose();
    if (reason == null) return;
    try {
      await Repo.reportUser(id, reason);
      if (mounted) showSnack(context, context.tr('reportSent'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final body = _text.text.trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await Repo.sendMessage(widget.conversationId, body);
      _text.clear();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final other = _conv?.other(myId!);
    final timeFmt = DateFormat.jm(context.isAr ? 'ar' : 'en');

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(children: [
          if (_conv != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 10),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: SizedBox(width: 38, height: 38, child: NetImage(_conv!.listingImage)),
              ),
            ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(other?.displayName ?? '', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
              if (_conv?.listingTitle != null)
                Text(_conv!.listingTitle!,
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            ]),
          ),
        ]),
        actions: [
          if (_conv != null)
            IconButton(
              icon: const Icon(Icons.open_in_new),
              onPressed: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: _conv!.listingId))),
            ),
          if (_conv != null)
            PopupMenuButton<String>(
              onSelected: (v) {
                switch (v) {
                  case 'profile':
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: _otherId!)));
                  case 'block':
                    _toggleBlock();
                  case 'report':
                    _reportUser();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'profile', child: Text(context.tr('viewProfile'))),
                PopupMenuItem(value: 'block', child: Text(context.tr(_blocked ? 'unblockUser' : 'blockUser'))),
                PopupMenuItem(value: 'report', child: Text(context.tr('reportUser'))),
              ],
            ),
        ],
      ),
      body: Column(children: [
        Expanded(
          child: StreamBuilder<List<Message>>(
            stream: _stream,
            builder: (context, snap) {
              if (!snap.hasData) return const Center(child: CircularProgressIndicator());
              final msgs = snap.data!;
              // Pre-fill the draft only for a brand-new conversation.
              if (!_draftApplied) {
                _draftApplied = true;
                if (msgs.isEmpty && widget.draft != null) _text.text = widget.draft!;
              }
              return ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: msgs.length,
                itemBuilder: (_, i) {
                  final m = msgs[msgs.length - 1 - i];
                  final mine = m.senderId == myId;
                  return Align(
                    alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                    child: Container(
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                      decoration: BoxDecoration(
                        color: mine ? AppColors.primary : Colors.white,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        Text(m.body, style: TextStyle(color: mine ? Colors.white : AppColors.ink, height: 1.4)),
                        Text(timeFmt.format(m.createdAt.toLocal()),
                            style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : Colors.grey.shade500)),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
        if (_blocked)
          Container(
            width: double.infinity,
            color: Colors.red.shade50,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(children: [
              const Icon(Icons.block, size: 18, color: Colors.red),
              const SizedBox(width: 8),
              Expanded(child: Text(context.tr('youBlockedUser'), style: const TextStyle(fontSize: 13))),
              TextButton(onPressed: _toggleBlock, child: Text(context.tr('unblock'))),
            ]),
          ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _text,
                  minLines: 1,
                  maxLines: 4,
                  textInputAction: TextInputAction.send,
                  decoration: InputDecoration(
                    hintText: context.tr('typeMessage'),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(24)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(24), borderSide: BorderSide(color: Colors.grey.shade300)),
                  ),
                  onSubmitted: (_) => _send(),
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: _sending ? null : _send,
                icon: const Icon(Icons.send), // auto-mirrors in Arabic (RTL)
              ),
            ]),
          ),
        ),
      ]),
    );
  }
}
