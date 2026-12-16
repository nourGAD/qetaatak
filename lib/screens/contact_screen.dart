import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../rate.dart';
import '../repo.dart';
import '../share.dart';
import '../widgets.dart';

/// Contact numbers (WhatsApp). The first one is for ads, admin and support.
class Contacts {
  Contacts._();
  static const support = '201099967350'; // +20 109 996 7350 — ads / admin / support
  static const developer = '201040056434'; // +20 104 005 6434 — the developer
  static const playLink = 'https://play.google.com/store/apps/details?id=com.Qetaatak';
  static const facebook = 'https://www.facebook.com/Qetaatak/';
  static const website = 'https://qetaatak.com';
  static const youtube = 'https://youtube.com/@qatatak';
  static const tiktok = 'https://www.tiktok.com/@qetaatak';
  static const instagram = 'https://www.instagram.com/qetaatak/';
  // Daily deals channels.
  static const whatsappChannel = 'https://whatsapp.com/channel/0029VbES0mr2P59rgX8GKE1o';
  static const telegram = 'https://t.me/qetaatak';

  static Future<void> whatsapp(String number, [String text = '']) => launchUrl(
        Uri.parse('https://wa.me/$number${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}'),
        mode: LaunchMode.externalApplication,
      );

  static String pretty(String n) => '+${n.substring(0, 2)} ${n.substring(2, 5)} ${n.substring(5, 8)} ${n.substring(8)}';
}

class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final support = _Card(
      color: const Color(0xFF147D52), icon: Icons.support_agent,
      title: context.tr('contactSupport'), name: context.tr('supportName'),
      subtitle: context.tr('contactSupportSub'), number: Contacts.pretty(Contacts.support),
      buttons: [
        _Btn(context.tr('ctAds'), () => Contacts.whatsapp(Contacts.support, context.tr('waAds'))),
        _Btn(context.tr('ctAdmin'), () => Contacts.whatsapp(Contacts.support, context.tr('waAdmin'))),
        _Btn(context.tr('ctHelp'), () => Contacts.whatsapp(Contacts.support, context.tr('waHelp'))),
      ],
    );
    final developer = _Card(
      color: const Color(0xFF315BA3), icon: Icons.code,
      title: context.tr('contactDeveloper'), name: context.tr('developerName'),
      number: Contacts.pretty(Contacts.developer),
      buttons: [_Btn(context.tr('devServicesWhatsApp'), () => Contacts.whatsapp(Contacts.developer, context.tr('waDev')))],
    );
    Widget panel(Widget child) => Material(
      color: scheme.surfaceContainer,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: scheme.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: const EdgeInsets.all(16), child: child),
    );
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('contactUs'))),
      body: LayoutBuilder(builder: (context, constraints) {
        final wide = constraints.maxWidth >= 720;
        return ListView(padding: EdgeInsets.all(wide ? 24 : 16), children: [
          Container(
            padding: EdgeInsets.all(wide ? 26 : 20),
            decoration: BoxDecoration(color: const Color(0xFF172638), borderRadius: BorderRadius.circular(20)),
            child: Row(children: [
              ClipRRect(borderRadius: BorderRadius.circular(16),
                child: Image.asset('assets/brand/logo.png', width: wide ? 86 : 64, height: wide ? 86 : 64)),
              const SizedBox(width: 16),
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('contactUs'), style: TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: wide ? 27 : 21)),
                const SizedBox(height: 4),
                Text(context.tr('contactIntro'), style: const TextStyle(color: Colors.white70, height: 1.5)),
              ])),
            ]),
          ),
          const SizedBox(height: 16),
          if (wide) IntrinsicHeight(child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: support), const SizedBox(width: 14), Expanded(child: developer),
          ])) else ...[support, const SizedBox(height: 12), developer],
          const SizedBox(height: 16),
          panel(Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(context.tr('followUs'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17)),
            const SizedBox(height: 12),
            const SocialRow(),
          ])),
          const SizedBox(height: 16),
          panel(Column(children: [
            ListTile(
              leading: const Icon(Icons.star_rate_rounded, color: Color(0xFFF59F00)),
              title: Text(context.tr('rateApp')), trailing: const Icon(Icons.chevron_right),
              onTap: () => RateApp.ask(context, force: true),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(Icons.share_outlined, color: scheme.primary),
              title: Text(context.tr('inviteFriends')), trailing: const Icon(Icons.chevron_right),
              onTap: () => shareLink(context, Contacts.playLink, context.tr('inviteText')),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(Icons.shield_outlined, color: scheme.primary),
              title: Text(context.tr('safetyTips')), trailing: const Icon(Icons.chevron_right),
              onTap: () => showSafetyTips(context),
            ),
            const Divider(height: 1),
            ListTile(
              leading: Icon(Icons.privacy_tip_outlined, color: scheme.primary),
              title: Text(context.tr('privacy')), trailing: const Icon(Icons.chevron_right),
              onTap: () => launchUrl(Uri.parse('https://qetaatak.com/privacy.html'), mode: LaunchMode.externalApplication),
            ),
          ])),
        ]);
      }),
    ).webFrame(maxWidth: 1040);
  }
}

void showSafetyTips(BuildContext context) => showModalBottomSheet(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('🛡 ${context.tr('safetyTips')}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 12),
            for (final k in const ['safe1', 'safe2', 'safe3', 'safe4', 'safe5'])
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.check_circle, size: 18, color: Color(0xFF2B8A3E)),
                  const SizedBox(width: 8),
                  Expanded(child: Text(context.tr(k), style: const TextStyle(height: 1.5))),
                ]),
              ),
          ]),
        ),
      ),
    );

class _Btn {
  final String label;
  final VoidCallback onTap;
  const _Btn(this.label, this.onTap);
}

class _Card extends StatelessWidget {
  final Color color;
  final IconData icon;
  final String title, name, number;
  final String? subtitle;
  final List<_Btn> buttons;
  const _Card({
    required this.color,
    required this.icon,
    required this.title,
    required this.name,
    this.subtitle,
    required this.number,
    required this.buttons,
  });

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: color.withValues(alpha: 0.35), width: 1.5),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(backgroundColor: color, child: Icon(icon, color: Colors.white)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                // Name on its own line, the description on the next line.
                Text(name, style: TextStyle(color: Theme.of(context).colorScheme.onSurface, fontWeight: FontWeight.w800, fontSize: 14)),
                if (subtitle != null)
                  Text(subtitle!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12, height: 1.4)),
              ]),
            ),
          ]),
          const SizedBox(height: 10),
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(number, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800, letterSpacing: 0.5)),
          ),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final b in buttons)
              FilledButton.icon(
                style: FilledButton.styleFrom(backgroundColor: color, foregroundColor: Colors.white, minimumSize: const Size(0, 40)),
                onPressed: b.onTap,
                icon: const Icon(Icons.chat, size: 18),
                label: Text(b.label),
              ),
          ]),
        ]),
      );
}

/// Facebook, website and YouTube buttons.
/// Our social accounts. Tapping one (logged in) also earns 10 points once per platform.
class SocialRow extends StatelessWidget {
  const SocialRow({super.key});

  static Future<void> open(BuildContext context, String platform, String url) async {
    await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    if (myId == null || platform == 'website') return;
    try {
      final first = await Repo.claimFollow(platform);
      if (first && context.mounted) showSnack(context, context.tr('followThanks'));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    Widget btn(String platform, String label, IconData icon, Color color, String url) => Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Material(
              color: color,
              borderRadius: BorderRadius.circular(14),
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () => open(context, platform, url),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Column(children: [
                    Icon(icon, color: Colors.white, size: 24),
                    const SizedBox(height: 4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(label,
                          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11)),
                    ),
                  ]),
                ),
              ),
            ),
          ),
        );
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(children: [
      btn('facebook', 'Facebook', Icons.facebook, const Color(0xFF1877F2), Contacts.facebook),
      btn('instagram', 'Instagram', Icons.camera_alt_outlined, const Color(0xFFE1306C), Contacts.instagram),
      btn('youtube', 'YouTube', Icons.smart_display, const Color(0xFFFF0000), Contacts.youtube),
      btn('tiktok', 'TikTok', Icons.music_note, const Color(0xFF111111), Contacts.tiktok),
      btn('website', context.tr('website'), Icons.language, const Color(0xFF001C52), Contacts.website),
      ]),
      // Daily deals channels.
      Padding(padding: const EdgeInsets.only(top: 8), child: Row(children: [
        btn('whatsapp', context.tr('dealsWhatsapp'), Icons.campaign_outlined, const Color(0xFF25D366), Contacts.whatsappChannel),
        btn('telegram', context.tr('dealsTelegram'), Icons.send_rounded, const Color(0xFF229ED9), Contacts.telegram),
      ])),
    ]);
  }
}
