import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';

import '../chat_media.dart';
import '../calls.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'community_screen.dart' show VideoBox;
import 'contact_screen.dart';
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) CallReady.check(context);
    });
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

  int _lastSeenCount = -1;

  Future<void> _send([String? quick]) async {
    final body = (quick ?? _text.text).trim();
    if (body.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await Repo.sendMessage(widget.conversationId, body);
      if (quick == null) _text.clear();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendPhoto() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 70);
    if (f == null) return;
    setState(() => _sending = true);
    try {
      final url = await Repo.uploadChatPhoto(widget.conversationId, await f.readAsBytes());
      await Repo.sendMessage(widget.conversationId, '📷', imageUrl: url);
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// Photo or video from the gallery.
  Future<void> _attach() async {
    final pick = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          ListTile(
            leading: const Icon(Icons.photo_outlined),
            title: Text(ctx.tr('sendPhoto')),
            onTap: () => Navigator.pop(ctx, 'photo'),
          ),
          ListTile(
            leading: const Icon(Icons.videocam_outlined),
            title: Text(ctx.tr('sendVideo')),
            onTap: () => Navigator.pop(ctx, 'video'),
          ),
        ]),
      ),
    );
    if (pick == 'photo') await _sendPhoto();
    if (pick == 'video') await _sendVideo();
  }

  Future<void> _sendVideo() async {
    final f = await ImagePicker().pickVideo(source: ImageSource.gallery, maxDuration: const Duration(seconds: 90));
    if (f == null) return;
    setState(() => _sending = true);
    try {
      final bytes = await f.readAsBytes();
      if (bytes.length > 25 * 1024 * 1024) {
        if (mounted) showSnack(context, context.tr('videoTooBig'));
        return;
      }
      final name = f.name.toLowerCase();
      final (type, ext) = name.endsWith('.mov')
          ? ('video/quicktime', 'mov')
          : name.endsWith('.webm')
              ? ('video/webm', 'webm')
              : name.endsWith('.3gp')
                  ? ('video/3gpp', '3gp')
                  : ('video/mp4', 'mp4');
      final path = await Repo.uploadChatMedia('chat/${widget.conversationId}', bytes, type, ext);
      await Repo.sendMessage(widget.conversationId, '🎥', videoUrl: path);
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sendVoice(VoiceNote v) async {
    setState(() => _sending = true);
    try {
      final url = await Repo.uploadChatMedia('chat/${widget.conversationId}', v.bytes, v.contentType, v.ext);
      await Repo.sendMessage(widget.conversationId, '🎤', audioUrl: url, audioMs: v.ms);
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// "Make an offer": sends a price as a message.
  Future<void> _offer() async {
    final ctrl = TextEditingController();
    final price = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('makeOffer')),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
          decoration: InputDecoration(suffixText: context.tr('currency'), hintText: context.tr('yourPrice')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(context.tr('send'))),
        ],
      ),
    );
    ctrl.dispose();
    if (price == null || price.isEmpty || !mounted) return;
    final p = num.parse(price);
    if (p <= 0) return;
    setState(() => _sending = true);
    try {
      await Repo.makeOffer(widget.conversationId, p, context.tr('offerMsg', args: {'p': formatPrice(context, p)}));
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  /// The seller accepts or declines a price offer.
  Future<void> _respond(Message m, bool accept) async {
    final price = formatPrice(context, m.offerPrice ?? 0);
    try {
      await Repo.respondOffer(m.id, accept,
          context.tr(accept ? 'offerAcceptedMsg' : 'offerDeclinedMsg', args: {'p': price}));
      if (!mounted || !accept) return;
      // Keep it for this buyer?
      final reserve = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          content: Text(ctx.tr('offerReserveAsk')),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('notNow'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('st_reserved'))),
          ],
        ),
      );
      if (reserve == true && _conv != null) {
        await Repo.setStatus(_conv!.listingId, 'reserved');
        if (mounted) showSnack(context, context.tr('saved'));
      }
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    }
  }

  /// Price, status and (for the seller) accept / decline buttons under an offer.
  Future<void> _deleteChat() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('deleteChat')),
        content: Text(ctx.tr('deleteChatSub')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Repo.deleteConversation(widget.conversationId);
      if (!mounted) return;
      showSnack(context, context.tr('chatDeleted'));
      Navigator.of(context).pop();
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  /// Long-press on my message: delete it for both sides (its photo / video / voice file is removed too).
  Future<void> _deleteMessage(Message m) async {
    final ok = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListTile(
          leading: const Icon(Icons.delete_outline, color: Colors.red),
          title: Text(ctx.tr('deleteMessage'), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
          subtitle: Text(ctx.tr('deleteMessageSub')),
          onTap: () => Navigator.pop(ctx, true),
        ),
      ),
    );
    if (ok != true) return;
    try {
      await Repo.deleteMessage(m.id);
      if (mounted) showSnack(context, context.tr('messageDeleted'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  Widget _offerBox(Message m, bool mine) {
    final status = m.offerStatus ?? 'pending';
    final (icon, color, label) = switch (status) {
      'accepted' => (Icons.check_circle, const Color(0xFF2B8A3E), 'offerAccepted'),
      'declined' => (Icons.cancel, Colors.red, 'offerDeclined'),
      _ => (Icons.hourglass_top, const Color(0xFFE67700), 'offerPending'),
    };
    final canAnswer = !mine && status == 'pending' && _conv?.sellerId == myId;
    final fg = mine ? Colors.white : Theme.of(context).colorScheme.onSurface;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
      Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.local_offer, size: 18, color: fg),
        const SizedBox(width: 6),
        Text(formatPrice(context, m.offerPrice ?? 0), style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 17)),
      ]),
      const SizedBox(height: 4),
      Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Text(context.tr(label), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: color)),
        ]),
      ),
      if (canAnswer) ...[
        const SizedBox(height: 8),
        Row(mainAxisSize: MainAxisSize.min, children: [
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF2B8A3E), minimumSize: const Size(70, 34)),
            onPressed: () => _respond(m, true),
            child: Text(context.tr('accept')),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(70, 34)),
            onPressed: () => _respond(m, false),
            child: Text(context.tr('decline')),
          ),
        ]),
      ],
    ]);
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
                    style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ]),
        actions: [
          if (_conv != null && !_blocked)
            IconButton(
              tooltip: context.tr('appCall'),
              icon: const Icon(Icons.call_outlined),
              onPressed: () => Calls.start(context,
                  userId: _otherId!, name: other?.displayName ?? '', avatar: other?.avatarUrl, listingId: _conv!.listingId),
            ),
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
                  case 'rate':
                    Navigator.of(context).push(
                        MaterialPageRoute(builder: (_) => SellerScreen(sellerId: _conv!.sellerId, openReview: true)));
                  case 'block':
                    _toggleBlock();
                  case 'report':
                    _reportUser();
                  case 'delete':
                    _deleteChat();
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'profile', child: Text(context.tr('viewProfile'))),
                if (_conv!.buyerId == myId) PopupMenuItem(value: 'rate', child: Text('⭐ ${context.tr('rateSeller')}')),
                PopupMenuItem(value: 'block', child: Text(context.tr(_blocked ? 'unblockUser' : 'blockUser'))),
                PopupMenuItem(value: 'report', child: Text(context.tr('reportUser'))),
                PopupMenuItem(value: 'delete', child: Text(context.tr('deleteChat'), style: const TextStyle(color: Colors.red))),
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
              // Seen ticks: mark the other person's messages as read when new ones arrive.
              if (msgs.length != _lastSeenCount) {
                _lastSeenCount = msgs.length;
                if (msgs.any((m) => m.senderId != myId && m.readAt == null)) Repo.markRead(widget.conversationId);
              }
              if (msgs.isEmpty) {
                return ListView(padding: const EdgeInsets.all(16), children: [
                  _SafetyNote(),
                ]);
              }
              // Pre-fill the draft only for a brand-new conversation.
              if (!_draftApplied) {
                _draftApplied = true;
                if (msgs.isEmpty && widget.draft != null) _text.text = widget.draft!;
              }
              // Asking for money transfers or sending outside links before meeting = common scam.
              final risky = msgs.any((m) => _riskyText.hasMatch(m.body));
              return Column(children: [
                if (risky)
                  Container(
                    width: double.infinity,
                    color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFFFF3BF)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    child: Row(children: [
                      const Icon(Icons.gpp_maybe_outlined, color: Color(0xFFE67700)),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(context.tr('scamWarning'),
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, height: 1.4)),
                      ),
                    ]),
                  ),
                Expanded(child: ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(12),
                itemCount: msgs.length,
                itemBuilder: (_, i) {
                  final m = msgs[msgs.length - 1 - i];
                  final mine = m.senderId == myId;
                  return Align(
                    alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                    child: GestureDetector(
                    onLongPress: mine ? () => _deleteMessage(m) : null,
                    child: Container(
                      constraints: BoxConstraints(maxWidth: MediaQuery.of(context).size.width * 0.75),
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
                      decoration: BoxDecoration(
                        color: mine ? AppColors.primary : Theme.of(context).colorScheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                        if (m.videoUrl != null)
                          _ChatVideo(m.videoUrl!)
                        else if (m.audioUrl != null)
                          VoiceBubble(url: m.audioUrl!, ms: m.audioMs, color: mine ? Colors.white : AppColors.primary)
                        else if (m.imageUrl != null)
                          GestureDetector(
                            onTap: () => showDialog(
                              context: context,
                              builder: (_) => Dialog(
                                insetPadding: const EdgeInsets.all(8),
                                child: InteractiveViewer(child: ChatImage(m.imageUrl!, fit: BoxFit.contain)),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(10),
                              child: SizedBox(width: 200, height: 200, child: ChatImage(m.imageUrl!)),
                            ),
                          )
                        else if (m.offerPrice != null)
                          _offerBox(m, mine)
                        else
                          LinkText(m.body,
                              style: TextStyle(color: mine ? Colors.white : Theme.of(context).colorScheme.onSurface, height: 1.4),
                              linkColor: mine ? Colors.white : null,
                              selectable: false),
                        Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(westernDigits(timeFmt.format(m.createdAt.toLocal())),
                              style: TextStyle(fontSize: 10, color: mine ? Colors.white70 : Theme.of(context).colorScheme.onSurfaceVariant)),
                          if (mine) ...[
                            const SizedBox(width: 4),
                            Icon(m.readAt != null ? Icons.done_all : Icons.done,
                                size: 14, color: m.readAt != null ? const Color(0xFF74C0FC) : Colors.white70),
                          ],
                        ]),
                      ]),
                    ),
                    ),
                  );
                },
              )),
              ]);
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
        // Quick replies + make an offer
        SizedBox(
          height: 44,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            children: [
              if (_conv == null || _conv!.buyerId == myId)
                ActionChip(
                  avatar: const Icon(Icons.local_offer_outlined, size: 18),
                  label: Text(context.tr('makeOffer')),
                  onPressed: _sending ? null : _offer,
                ),
              for (final k in const ['qr_available', 'qr_last_price', 'qr_where', 'qr_photos', 'qr_deal'])
                Padding(
                  padding: const EdgeInsetsDirectional.only(start: 6),
                  child: ActionChip(label: Text(context.tr(k)), onPressed: _sending ? null : () => _send(context.tr(k))),
                ),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(6, 2, 10, 10),
            // While typing, photo / voice step aside so the text gets the whole width.
            child: ValueListenableBuilder<TextEditingValue>(
              valueListenable: _text,
              builder: (context, v, _) {
                final typing = v.text.trim().isNotEmpty;
                return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    child: typing
                        ? const SizedBox.shrink()
                        : Row(mainAxisSize: MainAxisSize.min, children: [
                            IconButton(
                              onPressed: _sending ? null : _attach,
                              icon: const Icon(Icons.perm_media_outlined),
                              tooltip: context.tr('sendPhoto'),
                            ),
                            VoiceRecorderButton(left: Repo.voiceLeft, onDone: _sendVoice, enabled: !_sending),
                          ]),
                  ),
                  Expanded(child: ChatInput(controller: _text, onSubmitted: (_) => _send())),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    onPressed: _sending ? null : _send,
                    icon: const Icon(Icons.send), // auto-mirrors in Arabic (RTL)
                  ),
                ]);
              },
            ),
          ),
        ),
      ]),
    ).webFrame(maxWidth: 960);
  }
}

/// A video message: the private file opens through a short-lived signed link.
class _ChatVideo extends StatelessWidget {
  final String path;
  const _ChatVideo(this.path);
  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: SizedBox(
          width: 220,
          height: 220,
          child: FutureBuilder<String?>(
            future: Repo.chatMediaUrl(path),
            builder: (context, snap) => snap.data == null
                ? Container(color: Colors.black12, child: const Center(child: CircularProgressIndicator(strokeWidth: 2)))
                : VideoBox(url: snap.data!),
          ),
        ),
      );
}

class _SafetyNote extends StatelessWidget {
  @override
  Widget build(BuildContext context) => InkWell(
        onTap: () => showSafetyTips(context),
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFE7F5FF)), borderRadius: BorderRadius.circular(14)),
          child: Row(children: [
            const Icon(Icons.shield_outlined, color: Color(0xFF1C7ED6)),
            const SizedBox(width: 8),
            Expanded(child: Text('${context.tr('chatSafety')}\n${context.tr('chatExpiry')}', style: const TextStyle(fontSize: 13, height: 1.5))),
          ]),
        ),
      );
}

/// Money transfer before seeing the item, or links that leave the app.
final _riskyText = RegExp(
    r'فودافون ?كاش|vodafone ?cash|[اإ]نستا ?باي|insta ?pay|اتصالات ?كاش|اورانج ?كاش|محفظ[هة]|حوّ?للي|حوّ?لي |تحويل|عربون|'
    r'western ?union|ويسترن|https?://|www\.|bit\.ly|wa\.me|t\.me/',
    caseSensitive: false);

