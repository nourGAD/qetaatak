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
  static const appStoreLink = 'https://apps.apple.com/app/id6852179241';
  /// One link for everyone: iPhone → App Store, Android → Google Play, computer → both.
  static const getLink = 'https://qetaatak.com/get';
  /// Same, straight to writing a review.
  static const rateLink = 'https://qetaatak.com/rate';
  // Social links go through qetaatak.com so they can be changed anytime without an app update (firebase.json redirects).
  static const facebook = 'https://qetaatak.com/facebook';
  static const website = 'https://qetaatak.com';
  static const youtube = 'https://qetaatak.com/youtube';
  static const tiktok = 'https://qetaatak.com/tiktok';
  static const instagram = 'https://qetaatak.com/instagram';
  // Daily deals channels.
  static const whatsappChannel = 'https://qetaatak.com/whatsapp-channel';
  static const telegram = 'https://qetaatak.com/telegram';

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
      color: const Color(0xFF0F8F5F), icon: Icons.support_agent,
      title: context.tr('commercialTitle'),
      titleEn: context.isAr ? 'Commercial Director' : null,
      name: context.tr('supportName'),
      subtitle: context.tr('commercialSub'), number: Contacts.pretty(Contacts.support),
      main: _Btn(context.tr('contactManagementBtn'), () => Contacts.whatsapp(Contacts.support, context.tr('waManagement'))),
      chips: [
        _Btn(context.tr('ctAdvertising'), () => Contacts.whatsapp(Contacts.support, context.tr('waAds'))),
        _Btn(context.tr('ctMarketing'), () => Contacts.whatsapp(Contacts.support, context.tr('waMarketing'))),
        _Btn(context.tr('ctPartnerships'), () => Contacts.whatsapp(Contacts.support, context.tr('waPartnerships'))),
      ],
    );
    final developer = _Card(
      color: const Color(0xFF2D5BD0), icon: Icons.code,
      title: context.tr('founderTitle'), name: context.tr('developerName'),
      subtitle: context.tr('founderSub'), number: Contacts.pretty(Contacts.developer),
      main: _Btn(context.tr('contactFounder'), () => Contacts.whatsapp(Contacts.developer, context.tr('waDev'))),
      chips: [
        _Btn(context.tr('ctManagement'), () => Contacts.whatsapp(Contacts.developer, context.tr('waManagement'))),
        _Btn(context.tr('ctDevelopment'), () => Contacts.whatsapp(Contacts.developer, context.tr('waDevelopment'))),
        _Btn(context.tr('ctSuggestions'), () => Contacts.whatsapp(Contacts.developer, context.tr('waSuggestions'))),
      ],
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
            Expanded(child: developer.filled()), const SizedBox(width: 14), Expanded(child: support.filled()),
          ])) else ...[developer, const SizedBox(height: 12), support],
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
              onTap: () => shareLink(context, Contacts.getLink, context.tr('inviteText')),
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
  final String? titleEn, subtitle;
  final _Btn main;
  final List<_Btn> chips;
  final bool fill;
  const _Card({
    this.fill = false,
    required this.color,
    required this.icon,
    required this.title,
    this.titleEn,
    required this.name,
    this.subtitle,
    required this.number,
    required this.main,
    required this.chips,
  });

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final tint = Color.alphaBlend(color.withValues(alpha: dark ? 0.14 : 0.06), Theme.of(context).colorScheme.surface);
    return Container(
      decoration: BoxDecoration(
        color: tint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color.withValues(alpha: 0.30), width: 1.2),
        boxShadow: [BoxShadow(color: color.withValues(alpha: 0.10), blurRadius: 14, offset: const Offset(0, 4))],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min, children: [
        Container(
          height: 5,
          decoration: BoxDecoration(gradient: LinearGradient(colors: [color, color.withValues(alpha: 0.45)])),
        ),
        _expand(Padding(
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: fill ? MainAxisSize.max : MainAxisSize.min, children: [
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              CircleAvatar(radius: 26, backgroundColor: color, child: Icon(icon, color: Colors.white, size: 26)),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(titleEn == null ? title : '$title |',
                      style: TextStyle(fontWeight: FontWeight.w900, fontSize: 19, color: dark ? Colors.white : color.darken())),
                  if (titleEn != null)
                    Text(titleEn!, textDirection: TextDirection.ltr,
                        style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: dark ? Colors.white : color.darken())),
                  const SizedBox(height: 4),
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                  if (subtitle != null)
                    Text(subtitle!,
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13, height: 1.5)),
                ]),
              ),
            ]),
            if (fill) const Spacer() else const SizedBox(height: 16),
            if (fill) const SizedBox(height: 16),
            Directionality(
              textDirection: TextDirection.ltr,
              child: Align(
                alignment: Directionality.of(context) == TextDirection.rtl ? Alignment.centerRight : Alignment.centerLeft,
                child: Text(number, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900, letterSpacing: 0.5)),
              ),
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: color,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(48),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
              ),
              onPressed: main.onTap,
              icon: const Icon(Icons.chat, size: 20),
              label: Text(main.label),
            ),
            const SizedBox(height: 12),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final c in chips)
                ActionChip(
                  label: Text(c.label),
                  onPressed: c.onTap,
                  backgroundColor: color.withValues(alpha: dark ? 0.25 : 0.10),
                  side: BorderSide.none,
                  shape: const StadiumBorder(),
                  labelStyle: TextStyle(color: dark ? Colors.white : color.darken(), fontWeight: FontWeight.w600),
                ),
            ]),
          ]),
        )),
      ]),
    );
  }

  _Card filled() => _Card(
        fill: true, color: color, icon: icon, title: title, titleEn: titleEn, name: name,
        subtitle: subtitle, number: number, main: main, chips: chips,
      );

  Widget _expand(Widget w) => fill ? Expanded(child: w) : w;
}

extension on Color {
  Color darken() => Color.alphaBlend(Colors.black.withValues(alpha: 0.30), this);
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
