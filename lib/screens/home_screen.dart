import 'package:flutter/material.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import '../category_widgets.dart';
import 'category_screen.dart';
import 'listing_screen.dart';
import 'shell.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _items = <Listing>[];
  List<Listing> _featured = const [];
  final _scroll = ScrollController();
  int _page = 0;
  bool _loading = false, _done = false;
  Object? _error;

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
    setState(() {
      _items.clear();
      _page = 0;
      _done = false;
      _error = null;
    });
    try {
      await Repo.loadLookups();
    } catch (e) {
      _error = e;
    }
    _loadFeatured();
    await _loadMore();
  }

  Future<void> _loadFeatured() async {
    try {
      final f = await Repo.featuredListings();
      if (mounted) setState(() => _featured = f);
    } catch (_) {
      // Featured listings are optional (e.g. before migration 005 is run).
    }
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      final batch = await Repo.fetchListings(ListingFilter(), page: _page);
      _items.addAll(batch);
      _page++;
      _done = batch.length < 20;
      _error = null;
    } catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _open(Listing l) =>
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: l.id)));

  @override
  Widget build(BuildContext context) {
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
                    const Icon(Icons.settings_suggest_rounded, color: AppColors.primary, size: 30),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(context.tr('appName'),
                            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900, height: 1.1)),
                        Text(context.tr('tagline'), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
                      ]),
                    ),
                    TextButton(onPressed: app.toggle, child: Text(context.isAr ? 'EN' : 'ع')),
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
                    onSubmitted: (q) => shell?.openSearch(query: q),
                  ),
                ),
              ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                  child: Text(context.tr('categories'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                ),
              ),
              // Main categories → category page
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                sliver: SliverGrid.count(
                  crossAxisCount: 4,
                  mainAxisSpacing: 8,
                  crossAxisSpacing: 4,
                  childAspectRatio: 0.78,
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
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  sliver: SliverGrid.builder(
                    gridDelegate: listingGridDelegate,
                    itemCount: _items.length,
                    itemBuilder: (_, i) => ListingCard(listing: _items[i], onTap: () => _open(_items[i])),
                  ),
                ),
              if (_loading)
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
