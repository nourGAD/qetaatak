import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:url_launcher/url_launcher.dart';

import '../app_state.dart';
import '../banners.dart';
import '../category_widgets.dart';
import '../games/games_screen.dart';
import '../external_links.dart';
import 'notifications_screen.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import 'category_screen.dart';
import 'contact_screen.dart';
import 'deals_screen.dart';
import 'development_services_screen.dart';
import 'garage_screen.dart';
import 'jobs_screen.dart';
import 'lessons_screen.dart';
import '../compare_sheet.dart';
import 'listing_screen.dart';
import 'shell.dart';
import 'travel_screen.dart';
import 'under_price_screen.dart';

const _navy = Color(0xFF14243E);
const _orange = Color(0xFFF36A24);

/// Compact native header: same official identity as the desktop site.
class MobileMarketplaceHeader extends StatelessWidget {
  const MobileMarketplaceHeader({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(10),
              child: Image.asset('assets/brand/logo.png', width: 42, height: 42)),
            const SizedBox(width: 8),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('appName'), maxLines: 1, overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              Text('Qetaatak.com', style: Theme.of(context).textTheme.labelSmall),
            ])),
            ValueListenableBuilder<int>(
              valueListenable: NotificationsCenter.chatUnread,
              builder: (_, n, __) => IconButton(
                tooltip: context.tr('chats'),
                onPressed: () => Shell.of(context)?.openInbox(3),
                icon: Badge(isLabelVisible: n > 0, label: Text(n > 99 ? '99+' : '$n'), child: const Icon(Icons.chat_bubble_outline)),
              ),
            ),
            ValueListenableBuilder<int>(
              valueListenable: NotificationsCenter.unread,
              builder: (_, n, __) => IconButton(
                tooltip: context.tr('notifications'),
                onPressed: () => Shell.of(context)?.openInbox(4),
                icon: Badge(isLabelVisible: n > 0, label: Text(n > 99 ? '99+' : '$n'), child: const Icon(Icons.notifications_none)),
              ),
            ),
            PopupMenuButton<String>(
              tooltip: context.tr('appearance'),
              onSelected: (v) {
                if (v == 'language') {
                  app.toggle();
                } else {
                  app.setThemeMode(Theme.of(context).brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark);
                }
              },
              itemBuilder: (_) => [
                PopupMenuItem(value: 'theme', child: Text(context.tr('appearance'))),
                PopupMenuItem(value: 'language', child: Text(context.tr('language'))),
              ],
              icon: const Icon(Icons.more_vert),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Web-only navigation. The native app retains its existing navigation bar.
class WebMarketplaceHeader extends StatelessWidget {
  final int selected;
  final ValueChanged<int> onSelect;
  const WebMarketplaceHeader({super.key, required this.selected, required this.onSelect});

  Widget _navLabel(BuildContext context, int tab, String key) {
    final label = Text(context.tr(key));
    if (tab != 3 && tab != 4) return label;
    return ValueListenableBuilder<int>(
      valueListenable: tab == 3 ? NotificationsCenter.chatUnread : NotificationsCenter.unread,
      builder: (_, n, __) => Badge(isLabelVisible: n > 0, label: Text(n > 99 ? '99+' : '$n'), child: label),
    );
  }
  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final scheme = Theme.of(context).colorScheme;
    final wide = MediaQuery.sizeOf(context).width >= 1260;
    final menu = [(0, 'home', Icons.home_outlined), (1, 'comparePrices', Icons.search),
      (3, 'chats', Icons.chat_bubble_outline), (4, 'notifications', Icons.notifications_none),
      (5, 'account', Icons.person_outline)];
    return Material(
      color: scheme.surfaceContainer,
      elevation: 1,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1400),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: wide ? 24 : 10),
              // Keep the official logo physically on the left in both languages.
              child: Row(textDirection: TextDirection.ltr, children: [
                InkWell(
                  onTap: () => onSelect(0),
                  borderRadius: BorderRadius.circular(12),
                  child: Row(mainAxisSize: MainAxisSize.min, textDirection: TextDirection.ltr, children: [
                    ClipRRect(borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/brand/logo.png', width: 46, height: 46)),
                    if (wide) ...[
                      const SizedBox(width: 10),
                      Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(context.tr('appName'), style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, height: 1.1)),
                        const Text('Qetaatak.com', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                      ]),
                    ],
                  ]),
                ),
                const Spacer(),
                if (wide) ...[
                  PopupMenuButton<Category>(
                    tooltip: context.tr('categories'),
                    onSelected: (c) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c))),
                    itemBuilder: (_) => [for (final c in Repo.topCategories)
                      PopupMenuItem(value: c, child: Text(context.isAr ? c.nameAr : c.nameEn))],
                    child: Padding(padding: const EdgeInsets.all(8), child: Text(context.tr('categories'))),
                  ),
                  for (final item in menu)
                    TextButton(onPressed: () => onSelect(item.$1),
                      style: TextButton.styleFrom(foregroundColor: selected == item.$1 ? scheme.primary : scheme.onSurface),
                      child: _navLabel(context, item.$1, item.$2)),
                  TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GamesScreen())), child: Text(context.tr('games'))),
                  TextButton(onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DealsScreen())),
                    child: Text(context.tr('deals'))),
                ] else
                  PopupMenuButton<int>(
                    tooltip: context.tr('webMenu'),
                    icon: const Icon(Icons.menu),
                    onSelected: (v) {
                      if (v == 7) {
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GamesScreen()));
                      } else if (v == 6) {
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DealsScreen()));
                      } else {
                        onSelect(v);
                      }
                    },
                    itemBuilder: (_) => [for (final item in menu)
                      PopupMenuItem(value: item.$1, child: Row(children: [
                        Icon(item.$3), const SizedBox(width: 10), _navLabel(context, item.$1, item.$2),
                      ])), PopupMenuItem(value: 6, child: Text(context.tr('deals'))), PopupMenuItem(value: 7, child: Text(context.tr('games')))],
                  ),
                IconButton(tooltip: context.tr('appearance'),
                  icon: Icon(Theme.of(context).brightness == Brightness.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined),
                  onPressed: () => app.setThemeMode(Theme.of(context).brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark)),
                TextButton(onPressed: app.toggle, child: Text(context.isAr ? 'EN' : 'ع')),
                FilledButton.icon(style: FilledButton.styleFrom(minimumSize: const Size(0, 42), padding: const EdgeInsets.symmetric(horizontal: 12)), onPressed: () => onSelect(2), icon: const Icon(Icons.add),
                  label: Text(context.tr('sell'))),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

/// An honest, dismissible Google Play prompt, outside the content's hit area.
class WebDownloadBadge extends StatefulWidget {
  const WebDownloadBadge({super.key, required this.onClose});
  final VoidCallback onClose;
  @override
  State<WebDownloadBadge> createState() => _WebDownloadBadgeState();
}

class _WebDownloadBadgeState extends State<WebDownloadBadge> {
  Timer? _timer;
  bool _raised = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _timer?.cancel();
    if (MediaQuery.disableAnimationsOf(context)) {
      _raised = false;
    } else {
      _timer = Timer.periodic(const Duration(seconds: 3), (_) {
        if (mounted) setState(() => _raised = !_raised);
      });
    }
  }
  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
  Future<void> _open() async {
    final ok = await launchUrl(Uri.parse(Contacts.playLink), mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, context.tr('error'));
  }
  @override
  Widget build(BuildContext context) {
    final compact = MediaQuery.sizeOf(context).width < 620;
    final duration = MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 650);
    return AnimatedPadding(
      duration: duration,
      curve: Curves.easeInOut,
      padding: EdgeInsets.fromLTRB(12, 4, 12, _raised ? 12 : 4),
      child: Align(
        alignment: Alignment.centerLeft,
        heightFactor: 1,
        child: Container(
          constraints: BoxConstraints(maxWidth: compact ? 360 : 430),
          padding: EdgeInsets.all(compact ? 4 : 6),
          decoration: BoxDecoration(color: _navy, borderRadius: BorderRadius.circular(16),
            border: Border.all(color: _orange, width: 1.5)),
          child: Row(children: [
            ClipRRect(borderRadius: BorderRadius.circular(8), child: Image.asset('assets/brand/logo.png', width: compact ? 30 : 34, height: compact ? 30 : 34)),
            const SizedBox(width: 8),
            Expanded(child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('webGetApp'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 14)),
              if (!compact) Text(context.tr('webAppPromo'), maxLines: 2, overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Colors.white70, fontSize: 11)),
              
            ])),
            const SizedBox(width: 4),
            FilledButton.icon(
              onPressed: _open,
              style: FilledButton.styleFrom(backgroundColor: Colors.black, foregroundColor: Colors.white, minimumSize: const Size(0, 34), padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5)),
              icon: const Icon(Icons.play_arrow_rounded, color: Color(0xFF78E2A0), size: 19),
              label: const Text('Google Play', style: TextStyle(fontSize: 12)),
            ),
            IconButton(onPressed: widget.onClose, icon: const Icon(Icons.close, color: Colors.white70, size: 19),
              tooltip: MaterialLocalizations.of(context).closeButtonTooltip, visualDensity: VisualDensity.compact),
          ]),
        ),
      ),
    );
  }
}

class WebMarketplaceHome extends StatefulWidget {
  final ScrollController controller;
  final Future<void> Function() refresh;
  final List<Listing> listings, featured, forYou, recent, myParts, followed;
  final List<HomeBanner> banners;
  final bool loading, done, lookupsLoading;
  final Object? error;
  const WebMarketplaceHome({super.key, required this.controller, required this.refresh,
    required this.listings, required this.featured, required this.forYou, required this.recent,
    required this.myParts, required this.followed, required this.banners,
    required this.loading, required this.done, required this.lookupsLoading, this.error});
  @override
  State<WebMarketplaceHome> createState() => _WebMarketplaceHomeState();
}

class _WebMarketplaceHomeState extends State<WebMarketplaceHome> {
  final _query = TextEditingController();
  int? _category;
  String? _governorate;
  bool _moreCategories = false;
  Timer? _heroTimer;
  bool _heroPaused = false;
  int _heroSlide = 0;
  static const _heroKeys = ['webHeroLead', 'webHeroCompare', 'webHeroSell'];

  void _startHeroTimer() {
    _heroTimer?.cancel();
    if (!_heroPaused && !MediaQuery.disableAnimationsOf(context)) {
      _heroTimer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (mounted) setState(() => _heroSlide = (_heroSlide + 1) % _heroKeys.length);
      });
    }
  }

  String? _language;
  Future<List<Coupon>>? _coupons;
  Future<List<ExternalProduct>>? _offers, _drops;
  Future<List<String>>? _trending;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _startHeroTimer();
    final lang = context.isAr ? 'ar' : 'en';
    if (_language != lang) {
      _language = lang;
      _loadDeals();
    }
  }
  void _loadDeals() {
    _coupons = Repo.coupons();
    // Only saved offers. Browsing the homepage must never spend search credits.
    _offers = Repo.storeDeals(context.tr('dq_offers'), live: false);
    _drops = Repo.homePriceDrops();
    _trending = Repo.homeTrendingSearches();
  }
  Future<void> _refresh() async {
    setState(_loadDeals);
    await widget.refresh();
  }
  @override
  void dispose() {
    _heroTimer?.cancel();
    _query.dispose();
    super.dispose();
  }
  void _search() {
    final q = _query.text.trim();
    Repo.trackSearch(q, _category);
    Shell.of(context)?.openSearch(query: q, categoryId: _category, governorate: _governorate);
  }
  void _compareQuery(String query) {
    Repo.trackSearch(query, null);
    Shell.of(context)?.openSearch(query: query);
  }
  void _open(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
  void _listing(Listing l) => _open(ListingScreen(listingId: l.id));
  void _categoryPage(Category c) => _open(CategoryScreen(category: c));
  Future<void> _deals() async {
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DealsScreen()));
    if (mounted) setState(_loadDeals);
  }
  Widget _title(String title, {VoidCallback? more}) => Padding(
    padding: const EdgeInsets.only(top: 26, bottom: 12),
    child: Row(children: [
      Container(width: 4, height: 26, decoration: BoxDecoration(color: _orange, borderRadius: BorderRadius.circular(4))),
      const SizedBox(width: 10),
      Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900))),
      if (more != null) TextButton(onPressed: more, child: Text(context.tr('seeAll'))),
    ]),
  );
  Widget _searchField() => TextField(
    controller: _query, textInputAction: TextInputAction.search,
    onSubmitted: (_) => _search(),
    decoration: InputDecoration(hintText: context.tr('searchHint'), prefixIcon: const Icon(Icons.search)),
  );
  Widget _categoryFilter() => DropdownButtonFormField<int?>(
    initialValue: _category, isExpanded: true,
    decoration: InputDecoration(labelText: context.tr('categories'), prefixIcon: const Icon(Icons.category_outlined)),
    items: [DropdownMenuItem<int?>(value: null, child: Text(context.tr('all'))),
      for (final c in Repo.topCategories) DropdownMenuItem<int?>(value: c.id, child: Text(context.isAr ? c.nameAr : c.nameEn, overflow: TextOverflow.ellipsis))],
    onChanged: (v) => setState(() => _category = v),
  );
  Widget _regionFilter() => DropdownButtonFormField<String?>(
    initialValue: _governorate, isExpanded: true,
    decoration: InputDecoration(labelText: context.tr('governorate'), prefixIcon: const Icon(Icons.place_outlined)),
    items: [DropdownMenuItem<String?>(value: null, child: Text(context.tr('webAllEgypt'))),
      for (final g in governorates) DropdownMenuItem<String?>(value: g.$1, child: Text(context.isAr ? g.$2 : g.$3, overflow: TextOverflow.ellipsis))],
    onChanged: (v) => setState(() => _governorate = v),
  );

  Widget _mobileHero() {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      decoration: BoxDecoration(color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant)),
      clipBehavior: Clip.antiAlias,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        SizedBox(height: 148, child: Stack(fit: StackFit.expand, children: [
          Image.asset('assets/brand/web-marketplace.webp', fit: BoxFit.cover, excludeFromSemantics: true),
          const DecoratedBox(decoration: BoxDecoration(gradient: LinearGradient(
            colors: [Color(0xEE14243E), Color(0xBB14243E), Color(0x8014243E)]))),
          Padding(padding: const EdgeInsets.all(16), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(child: AnimatedSwitcher(
              duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 350),
              child: Align(key: ValueKey(_heroSlide), alignment: AlignmentDirectional.centerStart,
                child: Text(context.tr(_heroKeys[_heroSlide]), maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontSize: 23, height: 1.25, fontWeight: FontWeight.w900))),
            )),
            Row(children: [
              Text(context.tr('appName'), style: const TextStyle(color: Color(0xFFFFB47A), fontSize: 22, fontWeight: FontWeight.w900)),
              const Spacer(),
              for (var i = 0; i < _heroKeys.length; i++)
                InkWell(onTap: () => setState(() => _heroSlide = i),
                  borderRadius: BorderRadius.circular(14),
                  child: Semantics(button: true, label: context.tr(_heroKeys[i]),
                    child: SizedBox(width: 24, height: 30, child: Center(child: Icon(
                      i == _heroSlide ? Icons.circle : Icons.circle_outlined, size: 9, color: Colors.white))))),
              if (!MediaQuery.disableAnimationsOf(context))
                IconButton(visualDensity: VisualDensity.compact,
                  tooltip: context.tr(_heroPaused ? 'webResume' : 'webPause'),
                  onPressed: () { setState(() => _heroPaused = !_heroPaused); _startHeroTimer(); },
                  icon: Icon(_heroPaused ? Icons.play_arrow : Icons.pause, size: 18, color: Colors.white)),
            ]),
          ])),
        ])),
        Padding(padding: const EdgeInsets.all(12), child: Column(children: [
          _searchField(),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: _categoryFilter()),
            const SizedBox(width: 8),
            Expanded(child: _regionFilter()),
          ]),
          const SizedBox(height: 8),
          SizedBox(width: double.infinity, child: FilledButton.icon(
            onPressed: _search, icon: const Icon(Icons.compare_arrows), label: Text(context.tr('homeCompareHint')))),
          Text(context.tr('webRegionNote'), style: Theme.of(context).textTheme.bodySmall, maxLines: 3),
        ])),
      ]),
    );
  }

  Widget _hero(bool wide) {
    if (!kIsWeb && !wide) return _mobileHero();
    final content = Padding(
      padding: EdgeInsets.all(wide ? 20 : 16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        SizedBox(height: wide ? 82 : 52, child: AnimatedSwitcher(
          duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 420),
          child: Align(key: ValueKey(_heroSlide), alignment: AlignmentDirectional.centerStart,
            child: Text(context.tr(_heroKeys[_heroSlide]), maxLines: 2, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Colors.white, fontSize: wide ? 32 : 21, height: 1.18, fontWeight: FontWeight.w900))),
        )),
        Text(context.tr('appName'), style: TextStyle(color: _orange, fontSize: wide ? 38 : 25, height: 1.2, fontWeight: FontWeight.w900)),
        const SizedBox(height: 12),
        if (wide) ...[
          Text(context.tr('webHeroBody'), style: const TextStyle(color: Colors.white70, fontSize: 14, height: 1.4)),
          const SizedBox(height: 10),
        ] else const SizedBox(height: 10),
        Material(
          color: Theme.of(context).colorScheme.surfaceContainer,
          borderRadius: BorderRadius.circular(18),
          child: Padding(padding: const EdgeInsets.all(12), child: Column(children: [
            _searchField(), const SizedBox(height: 10),
            Row(children: [
              Expanded(child: _categoryFilter()), const SizedBox(width: 8),
              Expanded(child: _regionFilter()),
            ]),
            const SizedBox(height: 10),
            SizedBox(width: double.infinity, child: FilledButton.icon(onPressed: _search,
              icon: const Icon(Icons.compare_arrows), label: Text(context.tr('homeCompareHint')))),
          ])),
        ),
        Row(mainAxisSize: MainAxisSize.min, children: [
          for (var i = 0; i < _heroKeys.length; i++)
            IconButton(tooltip: context.tr(_heroKeys[i]),
              icon: Icon(i == _heroSlide ? Icons.circle : Icons.circle_outlined, size: 12, color: Colors.white),
              onPressed: () => setState(() => _heroSlide = i), visualDensity: VisualDensity.compact),
          if (!MediaQuery.disableAnimationsOf(context))
            IconButton(tooltip: context.tr(_heroPaused ? 'webResume' : 'webPause'),
              icon: Icon(_heroPaused ? Icons.play_arrow : Icons.pause, color: Colors.white, size: 18),
              onPressed: () { setState(() => _heroPaused = !_heroPaused); _startHeroTimer(); }),
        ]),
        if (wide) Text(context.tr('webRegionNote'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
      ]),
    );
    final image = Image.asset('assets/brand/web-marketplace.webp', fit: BoxFit.cover,
      alignment: Alignment.center, excludeFromSemantics: true);
    final child = wide
      ? Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
          Expanded(flex: 6, child: content),
          Expanded(flex: 5, child: AspectRatio(aspectRatio: 1.65, child: image)),
        ])
      : content; // phones: the search comes first, no big picture
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(color: _navy, borderRadius: BorderRadius.circular(24)),
      child: TweenAnimationBuilder<double>(
        duration: MediaQuery.disableAnimationsOf(context) ? Duration.zero : const Duration(milliseconds: 500),
        tween: Tween(begin: 0.0, end: 1.0),
        builder: (_, value, w) => Opacity(opacity: value, child: Transform.translate(offset: Offset(0, 12 * (1 - value)), child: w)),
        child: child,
      ),
    );
  }
  Widget _categoryCard(Category c) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(onTap: () => _categoryPage(c), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(child: DecoratedBox(decoration: const BoxDecoration(gradient: LinearGradient(colors: [_navy, Color(0xFF34506F)])),
              child: Center(child: Icon(categoryIcon(c), color: const Color(0xFFFFB47A), size: 30)))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5), child: Text(context.isAr ? c.nameAr : c.nameEn,
          maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 12, height: 1.15))),
      ])),
    );
  }

  Widget _couponSection() => FutureBuilder<List<Coupon>>(future: _coupons, builder: (context, s) {
    if (s.connectionState != ConnectionState.done) return const LinearProgressIndicator();
    final now = DateTime.now();
    final coupons = (s.data ?? const <Coupon>[]).where((c) =>
      c.active && (c.expiresAt == null || c.expiresAt!.isAfter(now)) &&
      (c.url == null || c.url!.isEmpty || safeExternalUri(c.url!) != null)).toList();
    // Actual promo codes come first; the repository already sorts newest first.
    final latest = [
      ...coupons.where((c) => c.code?.trim().isNotEmpty == true),
      ...coupons.where((c) => c.code?.trim().isNotEmpty != true),
    ].take(15).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(context.tr('newestCoupons'), more: _deals),
      if (s.hasError) OutlinedButton(onPressed: () => setState(_loadDeals), child: Text(context.tr('retry')))
      else if (latest.isEmpty) Card(child: ListTile(
        leading: const Icon(Icons.confirmation_number_outlined),
        title: Text(context.tr('noCoupons')), onTap: _deals))
      else CouponCarousel(coupons: latest),
      Text(context.tr('autoDealAffiliateNotice'), style: Theme.of(context).textTheme.bodySmall),
    ]);
  });


  Widget _trendingSection() => FutureBuilder<List<String>>(future: _trending, builder: (context, snapshot) {
    final terms = snapshot.data ?? [];
    if (terms.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(context.tr('homeTrending')),
      Wrap(spacing: 8, runSpacing: 4, children: [
        for (final q in terms) ActionChip(avatar: const Icon(Icons.trending_up, size: 18),
          label: Text(q), onPressed: () => _compareQuery(q)),
      ]),
    ]);
  });

  Widget _priceDropsSection() => FutureBuilder<List<ExternalProduct>>(future: _drops, builder: (context, snapshot) {
    final products = (snapshot.data ?? <ExternalProduct>[]).where((p) => p.hasObservedPriceDrop).toList();
    if (products.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(context.tr('homePriceDrops')),
      Text(context.tr('homeDropNote'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 8),
      SizedBox(height: 310, child: ListView.separated(scrollDirection: Axis.horizontal,
        itemCount: products.length, separatorBuilder: (_, _) => const SizedBox(width: 8),
        itemBuilder: (_, i) => StoreProductCard(product: products[i], width: 190))),
    ]);
  });

  Widget _expiringSection() => FutureBuilder<List<Coupon>>(future: _coupons, builder: (context, snapshot) {
    final now = DateTime.now();
    final soon = (snapshot.data ?? <Coupon>[]).where((c) => c.expiresSoon(now))
      .toList()..sort((a,b) => a.expiresAt!.compareTo(b.expiresAt!));
    if (soon.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(context.tr('homeExpiring'), more: _deals),
      for (final c in soon.take(3)) Card(child: ListTile(
        leading: const Icon(Icons.schedule, color: _orange),
        title: Text(c.store, maxLines: 1, overflow: TextOverflow.ellipsis),
        subtitle: Text(context.tr('validUntil', args: {'d': MaterialLocalizations.of(context).formatMediumDate(c.expiresAt!.toLocal())})),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _open(DealsScreen(initialStore: c.store)),
      )),
    ]);
  });

  Widget _storesSection() => FutureBuilder<List<Coupon>>(future: _coupons, builder: (context, couponSnapshot) {
    return FutureBuilder<List<ExternalProduct>>(future: _offers, builder: (context, offerSnapshot) {
      final names = <String, String>{};
      for (final coupon in couponSnapshot.data ?? <Coupon>[]) {
        if (coupon.store.trim().isNotEmpty) names.putIfAbsent(coupon.store.toLowerCase(), () => coupon.store);
      }
      for (final offer in offerSnapshot.data ?? <ExternalProduct>[]) {
        if (offer.source.trim().isNotEmpty) names.putIfAbsent(offer.source.toLowerCase(), () => offer.source);
      }
      if (names.isEmpty) return const SizedBox.shrink();
      return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _title(context.tr('homeShopByStore'), more: _deals),
        SizedBox(height: 64, child: ListView.separated(scrollDirection: Axis.horizontal,
          itemCount: names.length, separatorBuilder: (_, _) => const SizedBox(width: 8),
          itemBuilder: (_, i) {
            final name = names.values.elementAt(i);
            final hasCoupon = (couponSnapshot.data ?? <Coupon>[]).any((c) => c.store.toLowerCase() == name.toLowerCase());
            final (bg, fg) = storeColors(name);
            return SizedBox(width: 122, child: Material(color: bg, borderRadius: BorderRadius.circular(14),
              child: InkWell(borderRadius: BorderRadius.circular(14),
                onTap: () => _open(DealsScreen(initialTab: hasCoupon ? 0 : 1, initialStore: name)),
                child: Center(child: Padding(padding: const EdgeInsets.all(8),
                  child: Text(name, maxLines: 2, textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis, style: TextStyle(color: fg, fontWeight: FontWeight.w900)))))));
          })),
      ]);
    });
  });

  Widget _servicesSection() => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
    _title(context.tr('homeServices')),
    Wrap(spacing: 8, runSpacing: 6, children: [
      ActionChip(avatar: const Icon(Icons.work_outline), label: Text(context.tr('jobs')), onPressed: () => _open(const JobsScreen())),
      ActionChip(avatar: const Icon(Icons.school_outlined), label: Text(context.tr('lessons')), onPressed: () => _open(const LessonsScreen())),
      ActionChip(avatar: const Icon(Icons.sports_esports_outlined), label: Text(context.tr('games')), onPressed: () => _open(const GamesScreen())),
      ActionChip(avatar: const Icon(Icons.notifications_active_outlined), label: Text(context.tr('homeWatchList')),
        onPressed: () => _open(const DealsScreen(initialTab: 3))),
      ActionChip(avatar: const Icon(Icons.support_agent), label: Text(context.tr('contactUs')), onPressed: () => _open(const ContactScreen())),
    ]),
  ]);

  Widget _dealSection() => FutureBuilder<List<ExternalProduct>>(future: _offers, builder: (context, s) {
    final all = s.data ?? const <ExternalProduct>[];
    final now = DateTime.now();
    final today = all.where((p) => p.updatedAt != null && p.updatedAt!.toLocal().year == now.year &&
      p.updatedAt!.toLocal().month == now.month && p.updatedAt!.toLocal().day == now.day).toList();
    final items = (today.isNotEmpty ? today : all).take(8).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(context.tr(today.isNotEmpty ? 'homeTodayOffers' : 'storeOffers'),
        more: () => _open(const DealsScreen(initialTab: 1))),
      if (s.connectionState != ConnectionState.done) const LinearProgressIndicator()
      else if (items.isEmpty) Card(child: ListTile(
        leading: const Icon(Icons.local_offer_outlined, color: _orange),
        title: Text(context.tr('webBrowseDeals')),
        trailing: const Icon(Icons.chevron_right), onTap: () => _open(const DealsScreen(initialTab: 1)),
      )) else SizedBox(height: 310, child: ListView.separated(
        scrollDirection: Axis.horizontal, itemCount: items.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (_, i) => StoreProductCard(product: items[i], width: 205),
      )),
      Text(context.tr('storesNote'), style: Theme.of(context).textTheme.bodySmall),
      const SizedBox(height: 12),
    ]);
  });

  Widget _strip(String title, List<Listing> items, {VoidCallback? more}) => items.isEmpty
    ? const SizedBox.shrink()
    : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      _title(title, more: more),
      SizedBox(height: 294, child: ListView.separated(scrollDirection: Axis.horizontal, itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, i) => SizedBox(width: 215, child: ListingCard(listing: items[i], onTap: () => _listing(items[i]))))),
    ]);

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final wide = width >= 880;
    final pad = width > 1360 ? (width - 1312) / 2 : (wide ? 24.0 : 12.0);
    final cats = Repo.topCategories;
    final first = widget.listings.take(8).toList();
    final rest = widget.listings.skip(8).toList();
    final trending = [...widget.listings]..sort((a, b) => b.views.compareTo(a.views));
    final popular = trending.where((l) => l.views > 0).take(8).toList();
    final grid = SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: wide ? 310 : 210,
      mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: wide ? .83 : .65);
    Widget section(Widget child) => SliverPadding(padding: EdgeInsets.symmetric(horizontal: pad), sliver: SliverToBoxAdapter(child: child));
    Widget listings(List<Listing> items) => SliverPadding(
      padding: EdgeInsets.symmetric(horizontal: pad),
      sliver: SliverGrid.builder(gridDelegate: grid, itemCount: items.length,
        itemBuilder: (_, i) => ListingCard(listing: items[i], onTap: () => _listing(items[i]))),
    );
    return RefreshIndicator(
      onRefresh: _refresh,
      child: CustomScrollView(
        controller: widget.controller,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          section(Padding(padding: const EdgeInsets.only(top: 12), child: _hero(wide))),
          section(_couponSection()),
          // Sections: one row that scrolls sideways (all of them opens the full grid).
          section(_title(context.tr('categories'), more: () => setState(() => _moreCategories = !_moreCategories))),
          if (widget.lookupsLoading && cats.isEmpty)
            section(const Center(child: CircularProgressIndicator()))
          else if (!_moreCategories)
            section(SizedBox(height: 104, child: ListView.separated(
              scrollDirection: Axis.horizontal, itemCount: cats.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) => SizedBox(width: wide ? 150 : 112, child: _categoryCard(cats[i])))))
          else
            SliverPadding(padding: EdgeInsets.symmetric(horizontal: pad),
              sliver: SliverGrid.builder(
                gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(maxCrossAxisExtent: wide ? 165 : 120,
                  mainAxisExtent: 104, crossAxisSpacing: 10, mainAxisSpacing: 10),
                itemCount: cats.length, itemBuilder: (_, i) => _categoryCard(cats[i]),
              )),
          // What people come for: discounts and price comparison.
          section(const UnderPriceRow(webCompact: true)),
          section(_dealSection()),
          section(_trendingSection()),
          section(_priceDropsSection()),
          section(_expiringSection()),
          section(_storesSection()),
          section(_servicesSection()),
          section(const Padding(padding: EdgeInsets.only(bottom: 8), child: TripsTravelRow(webCompact: true))),
          if (widget.banners.isNotEmpty)
            section(Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: BannerCarousel(banners: widget.banners))),
          section(_strip(context.tr('recentlyViewed'), widget.recent)),
          section(_strip(context.tr('partsForYourCar'), widget.myParts, more: () => _open(const GarageScreen()))),
          section(_strip(context.tr('fromFollowed'), widget.followed)),
          // People's ads come last for now.
          section(_title(context.tr('latest'), more: () => Shell.of(context)?.openSearch())),
          if (widget.listings.isEmpty && widget.loading)
            SliverPadding(padding: EdgeInsets.symmetric(horizontal: pad),
              sliver: SliverGrid.builder(gridDelegate: grid, itemCount: 4, itemBuilder: (_, __) => const SkeletonCard()))
          else if (widget.listings.isEmpty)
            section(EmptyState(icon: widget.error != null ? Icons.wifi_off : Icons.inventory_2_outlined,
              text: context.tr(widget.error != null ? 'error' : 'homeNoAdsYet'),
              action: OutlinedButton(onPressed: widget.error != null ? _refresh : _deals, child: Text(context.tr(widget.error != null ? 'retry' : 'storeOffers')))))
          else listings(first),
          section(_strip(context.tr('featuredListings'), widget.featured)),
          section(_strip(context.tr('webPopular'), popular)),
          section(_strip(context.tr('forYou'), widget.forYou)),
          if (rest.isNotEmpty) ...[section(_title(context.tr('webMoreListings'))), listings(rest)],
          if (widget.loading && widget.listings.isNotEmpty) section(const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator()))),
          section(const Padding(padding: EdgeInsets.only(top: 20), child: DevelopmentServicesBanner(animated: true))),
          section(Padding(padding: const EdgeInsets.symmetric(vertical: 24), child: Center(child: TextButton.icon(
            onPressed: () => _open(const ContactScreen()), icon: const Icon(Icons.support_agent), label: Text(context.tr('contactUs')))))),
        ],
      ),
    );
  }
}
