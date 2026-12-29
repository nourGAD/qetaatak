import '../web_page_frame.dart';
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../our_apps.dart';
import '../widgets.dart';
import 'contact_screen.dart';

const _portfolio = 'https://nourgad.github.io/';
const _navy = Color(0xFF172638);

/// A project that is live on the stores opens its app page (App Store on iPhone, Google Play on Android,
/// the smart link on the web); the rest open the portfolio.
OurApp? _liveApp(String titleKey) => switch (titleKey) {
      'appName' => OurApp.qetaatak,
      'devServicesCv' => OurApp.cvMatch,
      'devServicesSahtein' => OurApp.sahtein,
      'devServicesPdf' => OurApp.pdf,
      _ => null,
    };

Future<void> _openProject(String titleKey) async {
  final app = _liveApp(titleKey);
  if (app != null) return app.open();
  await launchUrl(Uri.parse(_portfolio), mode: LaunchMode.externalApplication);
}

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
    ('appName', 'tagline', Icons.storefront, 'q-home.webp'),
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
    final accent = const Color(0xFFFFB477);
    // The intro slide opens the services page; a project slide opens that app (or the portfolio).
    void open() => picture == null
        ? Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DevelopmentServicesScreen()))
        : _openProject(title);
    return LayoutBuilder(builder: (context, constraints) {
      final wide = constraints.maxWidth >= 740;
      final visualWidth = wide ? (constraints.maxWidth * .34).clamp(240.0, 420.0).toDouble() : 80.0;
      return Material(
        color: _navy,
        borderRadius: BorderRadius.circular(22),
        clipBehavior: Clip.antiAlias,
        child: Container(
          decoration: const BoxDecoration(gradient: LinearGradient(
            colors: [Color(0xFF172638), Color(0xFF243D59)],
            begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd)),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            MouseRegion(
              onEnter: (_) => _touching = true,
              onExit: (_) => _touching = false,
              child: InkWell(
                onTap: open,
                child: Padding(
                  padding: EdgeInsets.all(wide ? 24 : 14),
                  child: AnimatedSwitcher(
                    duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 400),
                    transitionBuilder: (child, animation) => FadeTransition(opacity: animation, child:
                      SlideTransition(position: Tween<Offset>(begin: Offset(.06 * _direction, 0), end: Offset.zero).animate(animation), child: child)),
                    child: Row(key: ValueKey(_index), children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                        Text(context.tr(title), style: TextStyle(color: Colors.white, fontSize: wide ? 25 : 17, fontWeight: FontWeight.w900)),
                        const SizedBox(height: 6),
                        Text(context.tr(body), style: TextStyle(color: Colors.white70, fontSize: wide ? 15 : 12, height: 1.4)),
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                          decoration: BoxDecoration(color: accent, borderRadius: BorderRadius.circular(10)),
                          child: Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(child: Text(context.tr('devServicesCta'), style: const TextStyle(color: _navy, fontWeight: FontWeight.w800, fontSize: 12))),
                            const SizedBox(width: 5),
                            const Icon(Icons.arrow_forward, color: _navy, size: 16),
                          ]),
                        ),
                      ])),
                      SizedBox(width: wide ? 30 : 12),
                      Container(
                        width: visualWidth, height: wide ? 154 : 94,
                        padding: EdgeInsets.all(wide ? 10 : 6),
                        decoration: BoxDecoration(color: Colors.white.withValues(alpha: .08),
                          borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.white24)),
                        child: picture == null
                          ? Icon(icon, size: wide ? 86 : 42, color: accent)
                          : Image.asset('assets/brand/portfolio/$picture', fit: BoxFit.contain,
                            errorBuilder: (_, __, ___) => Icon(icon, size: 42, color: accent)),
                      ),
                    ]),
                  ),
                ),
              ),
            ),
            if (widget.animated) Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: const BoxDecoration(border: Border(top: BorderSide(color: Colors.white24))),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(tooltip: context.tr('devServicesPrev'), color: Colors.white, onPressed: () => setState(() { _direction = -1; _index = (_index - 1 + _slides.length) % _slides.length; }), icon: const Icon(Icons.chevron_left)),
                Text('${_index + 1} / ${_slides.length}', textDirection: TextDirection.ltr, style: const TextStyle(color: Colors.white70)),
                IconButton(tooltip: context.tr('devServicesNext'), color: Colors.white, onPressed: () => setState(() { _direction = 1; _index = (_index + 1) % _slides.length; }), icon: const Icon(Icons.chevron_right)),
                const SizedBox(width: 8),
                IconButton(tooltip: context.tr(_paused ? 'devServicesPlay' : 'devServicesPause'), color: Colors.white, onPressed: () => setState(() => _paused = !_paused), icon: Icon(_paused ? Icons.play_arrow : Icons.pause)),
              ]),
            ),
          ]),
        ),
      );
    });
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
        for (final p in _projects) Padding(padding: const EdgeInsets.only(bottom: 14), child: _ProjectCard(project: p)),
        OutlinedButton.icon(
          onPressed: () => _open(context, Uri.parse(_portfolio)),
          icon: const Icon(Icons.language),
          label: Text(context.tr('devServicesPortfolio')),
        ),
      ]),
    ).webFrame(maxWidth: 1040);
  }
}


/// One project in "نماذج من شغلنا": its screens slide by themselves.
/// kind: 'phone' (app screens), 'doc' (documents), 'wide' (web tools), 'icon' (only a logo so far).
typedef _Project = ({String title, String sub, IconData icon, String kind, List<String> images});

const List<_Project> _projects = [
  (title: 'appName', sub: 'tagline', icon: Icons.storefront, kind: 'phone',
      images: ['q-home.webp', 'q-category.webp', 'q-ad.webp', 'q-search.webp']),
  (title: 'devServicesCv', sub: 'devServicesCvSub', icon: Icons.description, kind: 'doc',
      images: ['cv-template.webp', 'cv-modern.webp', 'cv-ar.webp']),
  (title: 'devServicesSamar', sub: 'devServicesSamarSub', icon: Icons.local_pharmacy, kind: 'phone',
      images: ['samar-home.webp', 'samar-products.webp']),
  (title: 'devServicesMop', sub: 'devServicesMopSub', icon: Icons.engineering, kind: 'wide', images: ['mop-ran.webp']),
  (title: 'devServicesRbs', sub: 'devServicesRbsSub', icon: Icons.settings, kind: 'wide', images: ['rbs-quick.webp']),
  (title: 'devServicesPdf', sub: 'devServicesPdfSub', icon: Icons.picture_as_pdf, kind: 'phone',
      images: ['pdf-home.webp', 'pdf-tools.webp']),
  (title: 'devServicesSahtein', sub: 'devServicesSahteinSub', icon: Icons.restaurant, kind: 'phone',
      images: ['sahtein-log.webp', 'sahtein-ai.webp', 'sahtein-workouts.webp']),
];

class _ProjectCard extends StatefulWidget {
  final _Project project;
  const _ProjectCard({required this.project});
  @override
  State<_ProjectCard> createState() => _ProjectCardState();
}

class _ProjectCardState extends State<_ProjectCard> {
  final _pages = PageController();
  Timer? _timer;
  int _index = 0;

  List<String> get _images => widget.project.images;

  @override
  void initState() {
    super.initState();
    _start();
  }

  /// Next screen every 3 seconds (restarts after the user swipes).
  void _start() {
    _timer?.cancel();
    if (_images.length < 2) return;
    _timer = Timer.periodic(const Duration(seconds: 3), (_) {
      if (!mounted || !_pages.hasClients || MediaQuery.disableAnimationsOf(context) || !TickerMode.of(context)) return;
      _pages.animateToPage((_index + 1) % _images.length,
          duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pages.dispose();
    super.dispose();
  }

  Widget _screen(String image) {
    final img = Image.asset('assets/brand/portfolio/$image',
        fit: BoxFit.contain, semanticLabel: context.tr(widget.project.title));
    switch (widget.project.kind) {
      case 'phone': // a phone frame around the app screen
        return Center(
          child: Container(
            padding: const EdgeInsets.all(5),
            decoration: BoxDecoration(
              color: const Color(0xFF1F2933),
              borderRadius: BorderRadius.circular(26),
              boxShadow: const [BoxShadow(color: Color(0x33000000), blurRadius: 14, offset: Offset(0, 6))],
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(21), child: img),
          ),
        );
      case 'icon':
        return Center(child: ClipRRect(borderRadius: BorderRadius.circular(28), child: SizedBox(width: 150, height: 150, child: img)));
      default: // documents and web tools: a light card with a shadow
        return Center(
          child: Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(10),
              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 12, offset: Offset(0, 4))],
            ),
            child: ClipRRect(borderRadius: BorderRadius.circular(10), child: img),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.project;
    final height = switch (p.kind) { 'phone' => 380.0, 'doc' => 330.0, 'icon' => 190.0, _ => 230.0 };
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        InkWell(
          onTap: () => _openProject(p.title),
          child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 14, 14, 6),
          child: Row(children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(color: _navy, borderRadius: BorderRadius.circular(12)),
              child: Icon(p.icon, color: const Color(0xFFFFB477), size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr(p.title), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                Text(context.tr(p.sub), style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
            Icon(_liveApp(p.title) != null ? Icons.download_rounded : Icons.open_in_new, color: const Color(0xFFE8590C)),
          ]),
        ),
        ),
        Container(
          height: height,
          margin: const EdgeInsets.fromLTRB(10, 6, 10, 0),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFFF1F3F5), Color(0xFFE9ECEF)],
                begin: Alignment.topCenter, end: Alignment.bottomCenter),
            borderRadius: BorderRadius.circular(16),
          ),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (n) {
              if (n.dragDetails != null) _start(); // the user swiped: wait again before moving on
              return false;
            },
            child: PageView.builder(
              controller: _pages,
              itemCount: _images.length,
              onPageChanged: (i) => setState(() => _index = i),
              itemBuilder: (_, i) => GestureDetector(onTap: () => _openProject(p.title), child: _screen(_images[i])),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: _images.length < 2
              ? const SizedBox(height: 8)
              : Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  for (var i = 0; i < _images.length; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 250),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: i == _index ? 18 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: i == _index ? const Color(0xFFE8590C) : Colors.grey.shade400,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ]),
        ),
      ]),
    );
  }
}
