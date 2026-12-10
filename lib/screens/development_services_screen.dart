import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../widgets.dart';
import 'contact_screen.dart';

const _portfolio = 'https://nourgad.github.io/';
const _navy = Color(0xFF172638);

class DevelopmentServicesBanner extends StatefulWidget {
  final bool animated;
  const DevelopmentServicesBanner({super.key, this.animated = false});

  @override
  State<DevelopmentServicesBanner> createState() => _DevelopmentServicesBannerState();
}

class _DevelopmentServicesBannerState extends State<DevelopmentServicesBanner> {
  static const _slides = [
    ('devServicesTitle', 'devServicesBody', Icons.devices, null),
    ('devServicesPdf', 'devServicesPdfSub', Icons.picture_as_pdf, 'pdf-icon.webp'),
    ('devServicesCv', 'devServicesCvSub', Icons.description, 'cv-modern.webp'),
    ('devServicesSahtein', 'devServicesSahteinSub', Icons.restaurant, 'sahtein-icon.webp'),
    ('devServicesSamar', 'devServicesSamarSub', Icons.local_pharmacy, 'samar-home.webp'),
    ('appName', 'tagline', Icons.storefront, 'qetaatak-1.webp'),
    ('devServicesMop', 'devServicesMopSub', Icons.engineering, 'mop-ran.webp'),
    ('devServicesRbs', 'devServicesRbsSub', Icons.settings, 'rbs-quick.webp'),
  ];
  Timer? _timer;
  int _index = 0, _direction = 1;
  bool _paused = false, _touching = false;

  @override
  void initState() {
    super.initState();
    if (widget.animated) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!mounted || _paused || _touching || MediaQuery.disableAnimationsOf(context) ||
            ModalRoute.of(context)?.isCurrent == false || !TickerMode.of(context)) return;
        _advance();
      });
    }
  }

  void _advance() {
    if (_index == _slides.length - 1) _direction = -1;
    if (_index == 0) _direction = 1;
    setState(() => _index += _direction);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final (title, body, icon, picture) = _slides[_index];
    return Card(
      color: _navy,
      clipBehavior: Clip.antiAlias,
      // Only as tall as its content (else the empty part below the banner isn't tappable).
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        MouseRegion(
          onEnter: (_) => _touching = true,
          onExit: (_) => _touching = false,
          child: InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DevelopmentServicesScreen())),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: AnimatedSwitcher(
                duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 450),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SlideTransition(position: Tween<Offset>(begin: Offset(0.12 * _direction, 0), end: Offset.zero).animate(animation), child: child),
                ),
                child: Row(key: ValueKey(_index), children: [
                  if (picture == null)
                    Icon(icon, color: const Color(0xFFFFB477), size: 42)
                  else
                    ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/brand/portfolio/$picture', width: 62, height: 70, fit: BoxFit.contain)),
                  const SizedBox(width: 14),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr(title), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(context.tr(body), style: const TextStyle(color: Colors.white70, fontSize: 13)),
                    const SizedBox(height: 8),
                    Text(context.tr('devServicesCta'), style: const TextStyle(color: Color(0xFFFFB477), fontWeight: FontWeight.w700)),
                  ])),
                  const Icon(Icons.chevron_right, color: Colors.white),
                ]),
              ),
            ),
          ),
        ),
        if (widget.animated)
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(tooltip: context.tr('devServicesPrev'), color: Colors.white, onPressed: () => setState(() { _direction = -1; _index = (_index - 1 + _slides.length) % _slides.length; }), icon: const Icon(Icons.chevron_left)),
            Text('${_index + 1} / ${_slides.length}', style: const TextStyle(color: Colors.white70)),
            IconButton(tooltip: context.tr('devServicesNext'), color: Colors.white, onPressed: () => setState(() { _direction = 1; _index = (_index + 1) % _slides.length; }), icon: const Icon(Icons.chevron_right)),
            IconButton(tooltip: context.tr(_paused ? 'devServicesPlay' : 'devServicesPause'), color: Colors.white, onPressed: () => setState(() => _paused = !_paused), icon: Icon(_paused ? Icons.play_arrow : Icons.pause)),
          ]),
      ]),
    );
  }
}

class DevelopmentServicesScreen extends StatelessWidget {
  const DevelopmentServicesScreen({super.key});

  Future<void> _open(BuildContext context, Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (context.mounted) showSnack(context, context.tr('externalLinkFailed'));
  }

  @override
  Widget build(BuildContext context) {
    final work = [
      ('qetaatak-1.webp', 'appName'),
      ('qetaatak-2.webp', 'appName'),
      ('qetaatak-3.webp', 'appName'),
      ('cv-template.webp', 'devServicesCv'),
      ('cv-modern.webp', 'devServicesCvPreview'),
      ('cv-ar.webp', 'devServicesCvPreview'),
      ('pdf-icon.webp', 'devServicesPdfLogo'),
      ('sahtein-icon.webp', 'devServicesSahteinLogo'),
      ('samar-home.webp', 'devServicesSamar'),
      ('samar-products.webp', 'devServicesSamar'),
      ('mop-ran.webp', 'devServicesMop'),
      ('rbs-quick.webp', 'devServicesRbs'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('devServicesCta'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(context.tr('devServicesTitle'), style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
        Text(context.tr('devServicesBody')),
        const SizedBox(height: 18),
        for (final (name, number) in [('devServicesDeveloper', Contacts.developer), ('devServicesCoord', Contacts.support)])
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr(name), style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(Contacts.pretty(number), textDirection: TextDirection.ltr),
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: () => _open(context, Uri.https('wa.me', '/$number', {'text': context.tr('devServicesMessage')})),
                  icon: const Icon(Icons.chat_outlined),
                  label: Text(context.tr('devServicesWhatsApp')),
                ),
              ]),
            )),
          ),
        Text(context.tr('devServicesWork'), style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        for (final (image, label) in work)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Card(child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Image.asset('assets/brand/portfolio/$image', height: 220, fit: BoxFit.contain, semanticLabel: context.tr(label)),
              ),
              Padding(padding: const EdgeInsets.all(8), child: Text(context.tr(label))),
            ])),
          ),
        OutlinedButton.icon(
          onPressed: () => _open(context, Uri.parse(_portfolio)),
          icon: const Icon(Icons.language),
          label: Text(context.tr('devServicesPortfolio')),
        ),
      ]),
    );
  }
}
