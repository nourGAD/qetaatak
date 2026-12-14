import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../rate.dart';
import '../repo.dart';
import '../share.dart';
import '../widgets.dart';
import '../theme.dart';

/// Contact numbers (WhatsApp). The first one is for ads, admin and support.
class Contacts {
  Contacts._();
  static const support = '201099967350'; // +20 109 996 7350 — ads / admin / support
  static const developer = '201040056434'; // +20 104 005 6434 — the developer
  static const playLink = 'https://play.google.com/store/apps/details?id=com.Qetaatak';
  static const facebook = 'https://www.facebook.com/qatatak';
  static const website = 'https://qetaatak.com';
  static const youtube = 'https://youtube.com/@qatatak';
  static const tiktok = 'https://www.tiktok.com/@qetaatak';
  static const instagram = 'https://www.instagram.com/qetaatak/';

  static Future<void> whatsapp(String number, [String text = '']) => launchUrl(
        Uri.parse('https://wa.me/$number${text.isEmpty ? '' : '?text=${Uri.encodeComponent(text)}'}'),
        mode: LaunchMode.externalApplication,
      );

  static String pretty(String n) => '+${n.substring(0, 2)} ${n.substring(2, 5)} ${n.substring(5, 8)} ${n.substring(8)}';
}

class ContactScreen extends StatelessWidget {
  const ContactScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('contactUs'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(22),
              child: Image.asset('assets/brand/logo.png', width: 96, height: 96),
            ),
          ),
          const SizedBox(height: 10),
          Text(context.tr('contactIntro'), textAlign: TextAlign.center, style: const TextStyle(height: 1.6)),
          const SizedBox(height: 16),

          // 1) Ads / admin / support
          _Card(
            color: const Color(0xFF25D366),
            icon: Icons.support_agent,
            title: context.tr('contactSupport'),
            name: context.tr('supportName'),
            subtitle: context.tr('contactSupportSub'),
            number: Contacts.pretty(Contacts.support),
            buttons: [
              _Btn(context.tr('ctAds'), () => Contacts.whatsapp(Contacts.support, context.tr('waAds'))),
              _Btn(context.tr('ctAdmin'), () => Contacts.whatsapp(Contacts.support, context.tr('waAdmin'))),
              _Btn(context.tr('ctHelp'), () => Contacts.whatsapp(Contacts.support, context.tr('waHelp'))),
            ],
          ),
          const SizedBox(height: 12),

          // 2) Developer
          _Card(
            color: const Color(0xFF13286B),
            icon: Icons.code,
            title: context.tr('contactDeveloper'),
            name: context.tr('developerName'),
            number: Contacts.pretty(Contacts.developer),
            buttons: [
              _Btn('WhatsApp', () => Contacts.whatsapp(Contacts.developer, context.tr('waDev'))),
            ],
          ),
          const SizedBox(height: 16),
          Text(context.tr('followUs'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          const SocialRow(),
          const SizedBox(height: 12),

          ListTile(
            leading: const Icon(Icons.star_rate_rounded, color: Color(0xFFF59F00)),
            title: Text(context.tr('rateApp')),
            onTap: () => RateApp.ask(context, force: true),
          ),
          ListTile(
            leading: const Icon(Icons.share_outlined, color: AppColors.primary),
            title: Text(context.tr('inviteFriends')),
            onTap: () => shareLink(context, Contacts.playLink, context.tr('inviteText')),
          ),
          ListTile(
            leading: const Icon(Icons.shield_outlined, color: AppColors.primary),
            title: Text(context.tr('safetyTips')),
            onTap: () => showSafetyTips(context),
          ),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined, color: AppColors.primary),
            title: Text(context.tr('privacy')),
            onTap: () => launchUrl(Uri.parse('https://qetaatak.com/privacy.html'),
                mode: LaunchMode.externalApplication),
          ),
        ]),
      ).webFrame(maxWidth: 760);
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
                Text(name, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 14)),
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
                style: FilledButton.styleFrom(backgroundColor: color, minimumSize: const Size(0, 40)),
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
    return Row(children: [
      btn('facebook', 'Facebook', Icons.facebook, const Color(0xFF1877F2), Contacts.facebook),
      btn('instagram', 'Instagram', Icons.camera_alt_outlined, const Color(0xFFE1306C), Contacts.instagram),
      btn('youtube', 'YouTube', Icons.smart_display, const Color(0xFFFF0000), Contacts.youtube),
      btn('tiktok', 'TikTok', Icons.music_note, const Color(0xFF111111), Contacts.tiktok),
      btn('website', context.tr('website'), Icons.language, const Color(0xFF001C52), Contacts.website),
    ]);
  }
}
