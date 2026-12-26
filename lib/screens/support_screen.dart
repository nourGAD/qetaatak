import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../chat_media.dart';
import '../external_links.dart';
import '../invites.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../widgets.dart';

/// The app's own avatar: logo in a circle.
class AppAvatar extends StatelessWidget {
  final double size;
  const AppAvatar({super.key, this.size = 40});
  @override
  Widget build(BuildContext context) => ClipOval(
        child: Container(
          width: size,
          height: size,
          color: Colors.white,
          child: Image.asset('assets/brand/logo.png', fit: BoxFit.cover),
        ),
      );
}

/// "قطعتك" with the official check mark.
class _OfficialTitle extends StatelessWidget {
  const _OfficialTitle();
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        const AppAvatar(size: 34),
        const SizedBox(width: 10),
        Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisSize: MainAxisSize.min, children: [
            Text(context.tr('appOfficialName'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
            const SizedBox(width: 4),
            const Icon(Icons.verified, size: 17, color: Color(0xFF1C7ED6)),
          ]),
          Text(context.tr('officialAccount'), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      ]);
}

/// One thread of messages between "قطعتك" and a user. [appSide]: bubbles from the app are on my side (admin view).
class _Thread extends StatelessWidget {
  final List<Map<String, dynamic>> messages;
  final bool appSide;
  final ScrollController controller;
  const _Thread({required this.messages, required this.appSide, required this.controller});

  @override
  Widget build(BuildContext context) {
    if (messages.isEmpty) {
      return EmptyState(icon: Icons.support_agent, text: context.tr(appSide ? 'supportEmptyAdmin' : 'supportEmpty'));
    }
    return ListView.builder(
      controller: controller,
      reverse: true,
      padding: const EdgeInsets.all(12),
      itemCount: messages.length,
      itemBuilder: (_, i) {
        final m = messages[messages.length - 1 - i];
        final fromApp = m['from_app'] == true;
        final mine = fromApp == appSide;
        return Align(
          alignment: mine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
          child: Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width * 0.78),
            decoration: BoxDecoration(
              color: mine ? Theme.of(context).colorScheme.primaryContainer : Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.black12),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (m['audio_url'] != null)
                VoiceBubble(url: '${m['audio_url']}', ms: (m['audio_ms'] as num?)?.toInt(), color: Theme.of(context).colorScheme.primary)
              else if (m['image_url'] != null)
                GestureDetector(
                  onTap: () => showDialog(
                    context: context,
                    builder: (_) => Dialog(
                      insetPadding: const EdgeInsets.all(8),
                      child: InteractiveViewer(child: ChatImage('${m['image_url']}', fit: BoxFit.contain)),
                    ),
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(width: 200, height: 200, child: ChatImage('${m['image_url']}')),
                  ),
                )
              else
                SelectableText('${m['body']}', style: const TextStyle(height: 1.5)),
              const SizedBox(height: 2),
              Text(context.timeAgo(DateTime.parse('${m['created_at']}')),
                  style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        );
      },
    );
  }
}

class _Composer extends StatelessWidget {
  final TextEditingController controller;
  final bool sending;
  final VoidCallback onSend;
  final Widget? leading;
  const _Composer({required this.controller, required this.sending, required this.onSend, this.leading});
  @override
  Widget build(BuildContext context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 4, 8, 8),
          // While typing, the extra buttons step aside so the text gets the whole width (phones, iPhone web).
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, v, _) {
              final typing = v.text.trim().isNotEmpty;
              return Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                if (leading != null)
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    child: typing ? const SizedBox.shrink() : IconTheme.merge(data: const IconThemeData(size: 22), child: leading!),
                  ),
                Expanded(child: ChatInput(controller: controller, maxLines: 6, maxLength: 3000)),
                const SizedBox(width: 6),
                IconButton.filled(
                  onPressed: sending ? null : onSend,
                  icon: sending
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.send),
                ),
              ]);
            },
          ),
        ),
      );
}

/// Photo / voice for the chat with قطعتك. [userId] is the user whose thread it is.
Future<void> _supportPhoto(BuildContext context, String userId, bool admin, Future<void> Function() reload,
    void Function(bool) busy) async {
  final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1280, maxHeight: 1280, imageQuality: 70);
  if (f == null) return;
  busy(true);
  try {
    final url = await Repo.uploadChatMedia('support/$userId', await f.readAsBytes(), 'image/jpeg', 'jpg');
    admin ? await Repo.adminSupportSend(userId, '', imageUrl: url) : await Repo.supportSend('', imageUrl: url);
    await reload();
  } catch (e) {
    if (context.mounted) showSnack(context, context.tr(Repo.errorKey(e)));
  } finally {
    busy(false);
  }
}

Future<void> _supportVoice(BuildContext context, String userId, bool admin, VoiceNote v, Future<void> Function() reload,
    void Function(bool) busy) async {
  busy(true);
  try {
    final url = await Repo.uploadChatMedia('support/$userId', v.bytes, v.contentType, v.ext);
    admin
        ? await Repo.adminSupportSend(userId, '', audioUrl: url, audioMs: v.ms)
        : await Repo.supportSend('', audioUrl: url, audioMs: v.ms);
    await reload();
  } catch (e) {
    if (context.mounted) showSnack(context, context.tr(Repo.errorKey(e)));
  } finally {
    busy(false);
  }
}

/// User side: chat with "قطعتك".
class SupportChatScreen extends StatefulWidget {
  const SupportChatScreen({super.key});
  @override
  State<SupportChatScreen> createState() => _SupportChatScreenState();
}

class _SupportChatScreenState extends State<SupportChatScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>>? _messages;
  bool _sending = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _busy(bool v) {
    if (mounted) setState(() => _sending = v);
  }

  Future<void> _load() async {
    try {
      final m = await Repo.supportThread();
      if (mounted) setState(() => _messages = m);
      Repo.supportMarkRead().catchError((_) {});
    } catch (_) {
      if (mounted) setState(() => _messages = const []);
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    setState(() => _sending = true);
    try {
      await Repo.supportSend(t);
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const _OfficialTitle()),
        body: Column(children: [
          Expanded(
            child: _messages == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _Thread(messages: _messages!, appSide: false, controller: _scroll),
                  ),
          ),
          _Composer(
            controller: _text,
            sending: _sending,
            onSend: _send,
            leading: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: context.tr('sendPhoto'),
                onPressed: _sending ? null : () => _supportPhoto(context, myId!, false, _load, _busy),
                icon: const Icon(Icons.photo_camera_outlined),
              ),
              VoiceRecorderButton(
                left: Repo.voiceLeft,
                enabled: !_sending,
                onDone: (v) => _supportVoice(context, myId!, false, v, _load, _busy),
              ),
            ]),
          ),
        ]),
      ).webFrame(maxWidth: 900);
}

const String askPhoneTemplate =
    'أهلاً {name} 👋\nعشان نقدر نوثّق حسابك ونفعّلك المتجر، محتاجين رقم الواتساب بتاعك.\nادخل: حسابي ← تعديل البيانات ← رقم الموبايل (واتساب) واكتبه، وابعتلنا هنا أول ما تخلص ✅\nالرقم مش بيظهر لحد غير لما إنت تختار.';

const String askPhoneTemplateEn =
    'Hi {name} 👋\nTo verify your account and open your store we need your WhatsApp number.\nGo to: Account → Edit profile → Mobile (WhatsApp), add it, and message us here when done ✅\nYour number is only shown if you choose to.';

/// Admin is verifying someone or opening their store, but they have no phone: offer to ask for their WhatsApp first.
/// Returns true to go ahead anyway.
Future<bool> askForPhoneFirst(BuildContext context, String userId, String? name) async {
  final choice = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.tr('noPhoneTitle')),
      content: Text(ctx.tr('noPhoneBody')),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
        TextButton(onPressed: () => Navigator.pop(ctx, 'anyway'), child: Text(ctx.tr('activateAnyway'))),
        FilledButton(onPressed: () => Navigator.pop(ctx, 'ask'), child: Text(ctx.tr('askForPhone'))),
      ],
    ),
  );
  if (choice == 'anyway') return true;
  if (choice == 'ask') {
    final first = (name ?? '').trim().split(RegExp(r'\s+')).first;
    try {
      final brief = await Repo.adminUserBrief(userId).catchError((_) => <String, dynamic>{});
      final t = brief['locale'] == 'en' ? askPhoneTemplateEn : askPhoneTemplate;
      await Repo.adminSupportSend(userId, t.replaceAll('{name}', first));
      if (context.mounted) showSnack(context, context.tr('phoneAsked'));
    } catch (e) {
      if (context.mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    }
  }
  return false;
}

/// Ready-made messages for the admin. {name} and {code} are filled in; the admin can edit before sending.
const List<(String, String)> supportTemplatesEn = [
  ('Ask for WhatsApp number', askPhoneTemplateEn),
  (
    'Thanks for downloading',
    'Hi {name} 👋\nThanks for downloading Qetaatak! We are the Qetaatak team. If you need anything or have a question, message us here any time and we will reply.',
  ),
  (
    'Free store offer',
    'Hi {name} 🎁\nWe have an offer for you: send your invite link to 3 friends ({link}) or have them enter your code ({code}), and post your first ad in any section (selling or asking). Then we open a free verified store for you and you become a "Qetaatak Partner" for good 🤝\nFollow the mission in "Account → My points & rank".',
  ),
  (
    'App features',
    'Hi {name} ✨\nDid you know Qetaatak has:\n• Free ads in every section (vehicles, real estate, phones, jobs, lessons, services...)\n• Store search to compare prices in one place\n• Rides, trips, tickets & coupons, pet care and help nearby\n• Alerts as soon as what you want is posted\n• Chat with sellers without sharing your number\nTry it and tell us what you think!',
  ),
  (
    'Your feedback',
    'Hi {name} 🙏\nWe would love your opinion: what do you like most about Qetaatak, and what is missing that you would like us to add? Your reply here really helps.',
  ),
  (
    'Store request',
    'Hi {name} 🏪\nWe received your store request, thank you! We will contact you about activation. By the way: invite 3 friends with your code ({code}) and post your first ad, and we can open it for free.',
  ),
  (
    'Post your first ad',
    'Hi {name} 📸\nYou have not posted any ads yet! Got something you do not need? Snap it and post it in a minute from "Post ad", it is free.',
  ),
];

const List<(String, String)> supportTemplates = [
  ('اطلب رقم الواتساب', askPhoneTemplate),
  (
    'شكر على التنزيل',
    'أهلاً {name} 👋\nشكراً إنك نزّلت قطعتك! إحنا فريق قطعتك، ولو احتجت أي حاجة أو عندك أي سؤال، ابعتلنا هنا في أي وقت وهنرد عليك.',
  ),
  (
    'عرض المتجر المجاني',
    'أهلاً {name} 🎁\nعندنا عرض ليك: ابعت لينك الدعوة بتاعك لـ 3 من أصحابك ({link}) أو خلّيهم يكتبوا كودك ({code})، وانزل أول بوست في أي قسم (بيع أو طلب)، ونفعّلك متجر موثّق مجاناً وتبقى "شريك قطعتك" دايماً 🤝\nتابع المهمة من "حسابي ← نقاطي ورتبتي".',
  ),
  (
    'مزايا الأبلكيشن',
    'أهلاً {name} ✨\nتعرف إن قطعتك فيه:\n• إعلانات مجانية في كل الأقسام (عربيات، عقارات، موبايلات، شغل، دروس، خدمات...)\n• بحث في المتاجر وقارن الأسعار في مكان واحد\n• مشاوير وتوصيل، ورعاية حيوانات، وساعدني في منطقتي\n• تنبيه أول ما حاجة بتدور عليها تنزل\n• شات مباشر مع البايع من غير ما تدي رقمك\nجرّب وقولنا رأيك!',
  ),
  (
    'رأيك يهمنا',
    'أهلاً {name} 🙏\nعايزين نعرف رأيك: إيه أكتر حاجة عجبتك في قطعتك؟ وإيه الحاجة الناقصة اللي تحب نضيفها؟ ردّك هنا بيفرق معانا جداً.',
  ),
  (
    'طلب المتجر',
    'أهلاً {name} 🏪\nوصلنا طلب اشتراك المتجر بتاعك، شكراً ليك! هنتواصل معاك بخصوص التفعيل. وعلى فكرة: لو دعيت أصحابك بكود الدعوة بتاعك ({code}) ممكن نفعّلهولك مجاناً: 3 أصحاب + أول بوست = متجر موثّق مجاناً.',
  ),
  (
    'نزّل أول إعلان',
    'أهلاً {name} 📸\nلسه ما نزّلتش إعلانات! عندك حاجة مش محتاجها؟ صوّرها ونزّلها في دقيقة من زرار "أضف إعلان"، والإعلان مجاني.',
  ),
];

/// Admin side: talk to one user as "قطعتك".
class AdminSupportScreen extends StatefulWidget {
  final String userId;
  final String? name;
  final String? phone;
  final String? inviteCode;
  const AdminSupportScreen({super.key, required this.userId, this.name, this.phone, this.inviteCode});
  @override
  State<AdminSupportScreen> createState() => _AdminSupportScreenState();
}

class _AdminSupportScreenState extends State<AdminSupportScreen> {
  final _text = TextEditingController();
  final _scroll = ScrollController();
  List<Map<String, dynamic>>? _messages;
  bool _sending = false;
  Map<String, dynamic> _brief = const {};

  @override
  void initState() {
    super.initState();
    _load();
    Repo.adminUserBrief(widget.userId).then((b) {
      if (mounted) setState(() => _brief = b);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _text.dispose();
    _scroll.dispose();
    super.dispose();
  }

  bool get _en => _brief['locale'] == 'en';
  String? get _code => widget.inviteCode ?? _brief['invite_code'] as String?;
  String? get _name => (widget.name?.isNotEmpty ?? false) ? widget.name : _brief['name'] as String?;

  void _busy(bool v) {
    if (mounted) setState(() => _sending = v);
  }

  Future<void> _load() async {
    try {
      final m = await Repo.adminSupportThread(widget.userId);
      if (mounted) setState(() => _messages = m);
    } catch (e) {
      if (mounted) {
        setState(() => _messages = const []);
        showSnack(context, context.tr(Repo.errorKey(e)));
      }
    }
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    if (t.isEmpty) return;
    setState(() => _sending = true);
    try {
      await Repo.adminSupportSend(widget.userId, t);
      _text.clear();
      await _load();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  String _fill(String t) {
    final first = (_name ?? '').trim().split(RegExp(r'\s+')).first;
    return t
        .replaceAll('{name}', first)
        .replaceAll('{code}', _code ?? '—')
        .replaceAll('{link}', _code == null ? '—' : Invites.link(_code!))
        .replaceAll('أهلاً  ', 'أهلاً ')
        .replaceAll('Hi  ', 'Hi ');
  }

  Future<void> _pickTemplate() async {
    final t = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          for (final (title, body) in (_en ? supportTemplatesEn : supportTemplates))
            ListTile(
              leading: const Icon(Icons.description_outlined),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(_fill(body), maxLines: 2, overflow: TextOverflow.ellipsis),
              onTap: () => Navigator.pop(ctx, _fill(body)),
            ),
        ]),
      ),
    );
    if (t != null) setState(() => _text.text = t);
  }

  String? get _waNumber {
    final d = (widget.phone ?? '').replaceAll(RegExp(r'[^0-9]'), '');
    if (d.isEmpty) return null;
    if (d.startsWith('0')) return '2$d';
    return d;
  }

  /// After the seller pays for a bump pack: +5 bumps.
  Future<void> _grantBumps() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(ctx.tr('grantBumpsAsk')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('confirm'))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final total = await Repo.adminGrantBumps(widget.userId, 5);
      if (mounted) showSnack(context, context.tr('bumpCredits', args: {'n': '$total'}));
      _load();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.name ?? '—', style: const TextStyle(fontWeight: FontWeight.w800)),
            Text(
                [
                  context.tr('sendingAsApp'),
                  if (_brief['locale'] != null) '${_brief['locale']}'.toUpperCase(),
                  if (_brief['country'] != null) '${_brief['country']}',
                ].join(' · '),
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
          actions: [
            if (_waNumber != null)
              IconButton(
                tooltip: context.tr('whatsapp'),
                onPressed: () => openExternalLink(context, 'https://wa.me/$_waNumber'),
                icon: const Icon(Icons.chat_outlined, color: Color(0xFF2B8A3E)),
              ),
            IconButton(
              tooltip: context.tr('grantBumps'),
              onPressed: _grantBumps,
              icon: const Icon(Icons.keyboard_double_arrow_up, color: Color(0xFF1971C2)),
            ),
            if (widget.phone != null)
              IconButton(
                tooltip: context.tr('call'),
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: widget.phone)),
                icon: const Icon(Icons.call_outlined),
              ),
          ],
        ),
        body: Column(children: [
          Expanded(
            child: _messages == null
                ? const Center(child: CircularProgressIndicator())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: _Thread(messages: _messages!, appSide: true, controller: _scroll),
                  ),
          ),
          _Composer(
            controller: _text,
            sending: _sending,
            onSend: _send,
            leading: Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                tooltip: context.tr('templates'),
                onPressed: _pickTemplate,
                icon: const Icon(Icons.post_add),
              ),
              IconButton(
                tooltip: context.tr('sendPhoto'),
                onPressed: _sending ? null : () => _supportPhoto(context, widget.userId, true, _load, _busy),
                icon: const Icon(Icons.photo_camera_outlined),
              ),
              VoiceRecorderButton(
                left: Repo.voiceLeft,
                enabled: !_sending,
                onDone: (v) => _supportVoice(context, widget.userId, true, v, _load, _busy),
              ),
            ]),
          ),
        ]),
      ).webFrame(maxWidth: 900);
}

String _initial(String? name) {
  final n = (name ?? '').trim();
  return n.isEmpty ? '?' : n.substring(0, 1);
}

/// Admin: every conversation with "قطعتك", newest first, unread on top.
class AdminSupportInbox extends StatefulWidget {
  const AdminSupportInbox({super.key});
  @override
  State<AdminSupportInbox> createState() => _AdminSupportInboxState();
}

class _AdminSupportInboxState extends State<AdminSupportInbox> {
  late Future<List<Map<String, dynamic>>> _f = Repo.adminSupportInbox();

  Future<void> _reload() async {
    final f = Repo.adminSupportInbox();
    setState(() => _f = f);
    await f;
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Map<String, dynamic>>>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          final rows = snap.data ?? const [];
          final welcomeAll = Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: OutlinedButton.icon(
              onPressed: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (ctx) => AlertDialog(
                    content: Text(ctx.tr('welcomeAllConfirm')),
                    actions: [
                      TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
                      FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(ctx.tr('confirm'))),
                    ],
                  ),
                );
                if (ok != true || !context.mounted) return;
                try {
                  final n = await Repo.adminSendWelcomeAll();
                  if (context.mounted) showSnack(context, context.tr('welcomeAllDone', args: {'n': '$n'}));
                  _reload();
                } catch (e) {
                  if (context.mounted) showSnack(context, context.tr(Repo.errorKey(e)));
                }
              },
              icon: const Icon(Icons.waving_hand_outlined),
              label: Text(context.tr('welcomeAll')),
            ),
          );
          final report = Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
            child: OutlinedButton.icon(
              onPressed: () async {
                try {
                  await Repo.adminSendWeeklyReport();
                  if (context.mounted) showSnack(context, context.tr('weeklyReportSent'));
                } catch (e) {
                  if (context.mounted) showSnack(context, context.tr(Repo.errorKey(e)));
                }
              },
              icon: const Icon(Icons.summarize_outlined),
              label: Text(context.tr('sendReportNow')),
            ),
          );
          final top = Column(children: [welcomeAll, report]);
          return RefreshIndicator(
            onRefresh: _reload,
            child: rows.isEmpty
                ? ListView(children: [top, EmptyState(icon: Icons.support_agent, text: context.tr('supportInboxEmpty'))])
                : ListView.separated(
                    itemCount: rows.length + 1,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (_, j) {
                      if (j == 0) return top;
                      final r = rows[j - 1];
                      final unread = (r['unread'] as num?)?.toInt() ?? 0;
                      return ListTile(
                        leading: CircleAvatar(child: Text(_initial(r['name'] as String?))),
                        title: Text('${r['name'] ?? '—'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text('${r['last_from_app'] == true ? '${context.tr('you')}: ' : ''}${r['last_body']}',
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                        trailing: unread > 0
                            ? CircleAvatar(radius: 11, backgroundColor: Colors.red,
                                child: Text('$unread', style: const TextStyle(color: Colors.white, fontSize: 11)))
                            : Text(context.timeAgo(DateTime.parse('${r['last_at']}')),
                                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        onTap: () async {
                          await Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => AdminSupportScreen(
                                  userId: '${r['user_id']}', name: r['name'] as String?, phone: r['phone'] as String?)));
                          _reload();
                        },
                      );
                    },
                  ),
          );
        },
      );
}

/// Account page: my invite code (share it), how many joined with it, and entering a friend's code.
class InviteCard extends StatefulWidget {
  const InviteCard({super.key});
  @override
  State<InviteCard> createState() => _InviteCardState();
}

class _InviteCardState extends State<InviteCard> {
  Map<String, dynamic>? _info;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final i = await Repo.myInvites();
      if (mounted) setState(() => _info = i);
    } catch (_) {}
  }

  Future<void> _enterCode() async {
    final c = TextEditingController();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('haveInviteCode')),
        content: TextField(
          controller: c,
          textCapitalization: TextCapitalization.characters,
          decoration: InputDecoration(hintText: ctx.tr('inviteCodeHint')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(ctx.tr('confirm'))),
        ],
      ),
    );
    c.dispose();
    if (code == null || code.trim().isEmpty || !mounted) return;
    try {
      final name = await Repo.applyInviteCode(code);
      if (mounted) showSnack(context, context.tr('inviteApplied', args: {'n': name ?? ''}));
      _load();
    } catch (e) {
      if (!mounted) return;
      final m = '$e';
      final key = m.contains('bad_code')
          ? 'inviteBadCode'
          : m.contains('own_code')
              ? 'inviteOwnCode'
              : m.contains('already')
                  ? 'inviteAlready'
                  : m.contains('too_late')
                      ? 'inviteTooLate'
                      : Repo.errorKey(e);
      showSnack(context, context.tr(key));
    }
  }

  @override
  Widget build(BuildContext context) {
    final i = _info;
    if (i == null || i['code'] == null) return const SizedBox.shrink();
    final code = '${i['code']}';
    final count = (i['count'] as num?)?.toInt() ?? 0;
    return Column(children: [
      ListTile(
        leading: const Icon(Icons.card_giftcard, color: Color(0xFFE8590C)),
        title: Text(context.tr('inviteFriends')),
        subtitle: Text(context.tr('inviteFriendsSub', args: {'c': code, 'n': '$count'})),
        trailing: const Icon(Icons.share_outlined),
        onTap: () {
          Share.share(context.tr('inviteShareText', args: {'c': code, 'l': Invites.link(code)}),
              subject: context.tr('appOfficialName'));
          NativeBridge.fbEvent('fb_mobile_invite');
        },
      ),
      if (i['used'] != true && i['can_use'] == true)
        ListTile(
          leading: const Icon(Icons.redeem_outlined),
          title: Text(context.tr('haveInviteCode')),
          trailing: const Icon(Icons.chevron_right),
          onTap: _enterCode,
        ),
    ]);
  }
}
