import 'travel_screen.dart';
import '../config.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'web_marketplace.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import '../category_widgets.dart';
import '../games/games_screen.dart';
import '../banners.dart';
import 'category_screen.dart';
import 'garage_screen.dart';
import 'contact_screen.dart';
import 'development_services_screen.dart';
import 'deals_screen.dart';
import 'lessons_screen.dart';
import 'edit_listing_screen.dart';
import 'jobs_screen.dart';
import 'listing_screen.dart';
import 'shell.dart';
import 'under_price_screen.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _items = <Listing>[];
  List<Listing> _featured = const [];
  List<Listing> _forYou = const [];
  List<Listing> _recent = const [];
  List<Listing> _myParts = const [];
  List<Listing> _followed = const [];
  List<HomeBanner> _banners = const [];
  final _scroll = ScrollController();
  int _page = 0;
  bool _loading = false, _done = false;
  Object? _error;
  int _generation = 0;
  bool _lookupsLoading = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final gen = ++_generation;
    setState(() {
      _items.clear();
      _page = 0;
      _done = false;
      _error = null;
      _loading = false;
      _lookupsLoading = true;
    });
    final listings = _loadMore();
    try {
      await Repo.loadLookups();
    } catch (e) {
      if (mounted && gen == _generation) _error = e;
    }
    if (!mounted || gen != _generation) return;
    setState(() => _lookupsLoading = false);
    _loadFeatured(gen);
    Repo.suggestedForYou().then((l) {
      if (mounted && gen == _generation) setState(() => _forYou = l);
    }).catchError((_) {});
    Repo.banners().then((b) {
      if (mounted && gen == _generation) setState(() => _banners = b);
    }).catchError((_) {});
    Repo.partsForMyCars().then((l) {
      if (mounted && gen == _generation) setState(() => _myParts = l);
    }).catchError((_) {});
    Repo.fromFollowed().then((l) {
      if (mounted && gen == _generation) setState(() => _followed = l);
    }).catchError((_) {});
    Repo.recentlyViewed().then((l) {
      if (mounted && gen == _generation) setState(() => _recent = l);
    }).catchError((_) {});
    await listings;
  }

  Future<void> _loadFeatured(int gen) async {
    try {
      final f = await Repo.featuredListings();
      if (mounted && gen == _generation) setState(() => _featured = f);
    } catch (_) {
      // Featured listings are optional (e.g. before migration 005 is run).
    }
  }

  Future<void> _loadMore() async {
    if (!mounted || _loading || _done) return;
    final gen = _generation;
    setState(() => _loading = true);
    try {
      final batch = await Repo.fetchListings(ListingFilter(), page: _page);
      if (!mounted || gen != _generation) return;
      _items.addAll(batch.where((l) => !_items.any((existing) => existing.id == l.id)));
      _page++;
      _done = batch.length < AppConfig.pageSize;
      _error = null;
    } catch (e) {
      if (mounted && gen == _generation) _error = e;
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  void _open(Listing l) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: l.id)));

  /// A titled horizontal row of listings (nothing when empty).
  List<Widget> _strip(String title, List<Listing> items, {VoidCallback? more}) => items.isEmpty
      ? const []
      : [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
              child: Row(children: [
                Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                if (more != null) TextButton(onPressed: more, child: Text(context.tr('seeAll'))),
              ]),
            ),
          ),
          SliverToBoxAdapter(
            child: SizedBox(
              height: 280,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: items.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => SizedBox(width: 170, child: ListingCard(listing: items[i], onTap: () => _open(items[i]))),
              ),
            ),
          ),
        ];

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return WebMarketplaceHome(controller: _scroll, refresh: _refresh, listings: _items,
        featured: _featured, forYou: _forYou, recent: _recent, myParts: _myParts,
        followed: _followed, banners: _banners, loading: _loading, done: _done,
        lookupsLoading: _lookupsLoading, error: _error);
    }
    final app = AppState.of(context);
    final shell = Shell.of(context);
    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: _refresh,
          child: CustomScrollView(
            controller: _scroll,
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 4),
                  child: Row(children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: Image.asset('assets/brand/logo.png', width: 42, height: 42),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(context.tr('appName'),
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, height: 1.1)),
                        Text(context.tr('tagline'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ]),
                    ),
                    IconButton(
                      tooltip: context.tr('contactUs'),
                      onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ContactScreen())),
                      icon: const Icon(Icons.support_agent, color: Color(0xFF25D366)),
                    ),
                    IconButton(
                      tooltip: context.tr('appearance'),
                      visualDensity: VisualDensity.compact,
                      onPressed: () => app.setThemeMode(Theme.of(context).brightness == Brightness.dark ? ThemeMode.light : ThemeMode.dark),
                      icon: Icon(Theme.of(context).brightness == Brightness.dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined, size: 21),
                    ),
                    TextButton(style: TextButton.styleFrom(minimumSize: const Size(36, 40), padding: const EdgeInsets.symmetric(horizontal: 4)),
                      onPressed: app.toggle, child: Text(context.isAr ? 'EN' : 'ع')),
                  ]),
                ),
              ),
              // Search box → jumps to the search tab
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: TextField(
                    textInputAction: TextInputAction.search,
                    decoration: InputDecoration(
                      hintText: context.tr('searchHint'),
                      prefixIcon: const Icon(Icons.search),
                    ),
                    onSubmitted: (q) {
                      Repo.trackSearch(q, null);
                      shell?.openSearch(query: q);
                    },
                  ),
                ),
              ),
              if (_banners.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 4, bottom: 8),
                    child: BannerCarousel(banners: _banners),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
                  child: const DevelopmentServicesBanner(animated: true),
                ),
              ),
              // Shortcuts: post, jobs, games
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                  child: Row(children: [
                    _Shortcut(
                      icon: Icons.add_circle_outline,
                      label: context.tr('sellSomething'),
                      colors: const [Color(0xFFE8590C), Color(0xFFFFA94D)],
                      onTap: () async {
                        if (!await requireAuth(context) || !context.mounted) return;
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditListingScreen()));
                        _refresh();
                      },
                    ),
                    const SizedBox(width: 6),
                    _Shortcut(
                      icon: Icons.work_outline,
                      label: context.tr('jobs'),
                      colors: const [Color(0xFF13286B), Color(0xFF1C4FB8)],
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JobsScreen())),
                    ),
                    const SizedBox(width: 6),
                    _Shortcut(
                      icon: Icons.directions_car_filled_outlined,
                      label: context.tr('rides'),
                      colors: const [Color(0xFF2B8A3E), Color(0xFF69DB7C)],
                      onTap: () {
                        final c = Repo.topCategories.where((c) => c.nameEn == 'Rides & Carpool').firstOrNull;
                        if (c != null) {
                          Navigator.of(context).push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c)));
                        }
                      },
                    ),
                    const SizedBox(width: 6),
                    _Shortcut(
                      icon: Icons.sports_esports_outlined,
                      label: context.tr('games'),
                      colors: const [Color(0xFF862E9C), Color(0xFFDA77F2)],
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GamesScreen())),
                    ),
                    const SizedBox(width: 6),
                    _Shortcut(
                      icon: Icons.school_outlined,
                      label: context.tr('lessons'),
                      colors: const [Color(0xFF0B7285), Color(0xFF3BC9DB)],
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LessonsScreen())),
                    ),
                    const SizedBox(width: 6),
                    _Shortcut(
                      icon: Icons.local_offer_outlined,
                      label: context.tr('deals'),
                      colors: const [Color(0xFFC92A2A), Color(0xFFFF8787)],
                      onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DealsScreen())),
                    ),
                  ]),
                ),
              ),
              // Everything under 100 / 200 / 500 / 1000, from all sections.
              const SliverToBoxAdapter(child: TripsTravelRow()),
              const SliverToBoxAdapter(child: UnderPriceRow()),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(context.tr('categories'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ),
              // Main categories: two rows that scroll sideways, so ads start right below.
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 196,
                  child: _lookupsLoading && Repo.topCategories.isEmpty
                      ? const Center(child: CircularProgressIndicator())
                      : GridView.count(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    crossAxisCount: 2,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                    childAspectRatio: 1.25,
                    children: [
                      for (final c in Repo.topCategories)
                        CategoryTile(
                          category: c,
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c))),
                        ),
                    ],
                  ),
                ),
              ),
              if (_featured.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text('⭐ ${context.tr('featuredListings')}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 280,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _featured.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => SizedBox(
                        width: 170,
                        child: ListingCard(listing: _featured[i], onTap: () => _open(_featured[i])),
                      ),
                    ),
                  ),
                ),
              ],
              ..._strip('🚗 ${context.tr('partsForYourCar')}', _myParts,
                  more: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GarageScreen()))),
              ..._strip('🏪 ${context.tr('fromFollowed')}', _followed),
              if (_forYou.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text('✨ ${context.tr('forYou')}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 280,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _forYou.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => SizedBox(
                        width: 170,
                        child: ListingCard(listing: _forYou[i], onTap: () => _open(_forYou[i])),
                      ),
                    ),
                  ),
                ),
              ],
              if (_recent.isNotEmpty) ...[
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text('🕘 ${context.tr('recentlyViewed')}',
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                  ),
                ),
                SliverToBoxAdapter(
                  child: SizedBox(
                    height: 280,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: _recent.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (_, i) => SizedBox(
                        width: 170,
                        child: ListingCard(listing: _recent[i], onTap: () => _open(_recent[i])),
                      ),
                    ),
                  ),
                ),
              ],
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(context.tr('latest'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ),
              if (_items.isEmpty && _error != null && !_loading)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(
                    icon: Icons.wifi_off,
                    text: context.tr('error'),
                    action: OutlinedButton(onPressed: _refresh, child: Text(context.tr('retry'))),
                  ),
                )
              else if (_items.isEmpty && _done)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: EmptyState(icon: Icons.inventory_2_outlined, text: context.tr('noListings')),
                )
              else if (_items.isEmpty && _loading)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: listingGridDelegate,
                    itemCount: 4,
                    itemBuilder: (_, __) => const SkeletonCard(),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: listingGridDelegate,
                    itemCount: _items.length,
                    itemBuilder: (_, i) => ListingCard(listing: _items[i], onTap: () => _open(_items[i])),
                  ),
                ),
              if (_loading && _items.isNotEmpty)
                const SliverToBoxAdapter(
                  child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Shortcut extends StatelessWidget {
  final IconData icon;
  final String label;
  final List<Color> colors;
  final VoidCallback onTap;
  const _Shortcut({required this.icon, required this.label, required this.colors, required this.onTap});

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 2),
            decoration: BoxDecoration(gradient: LinearGradient(colors: colors), borderRadius: BorderRadius.circular(18)),
            child: Column(children: [
              Icon(icon, color: Colors.white, size: 26),
              const SizedBox(height: 4),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 11.5)),
            ]),
          ),
        ),
      );
}
