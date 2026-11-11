import 'package:flutter/material.dart';

import '../app_state.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'listing_screen.dart';
import 'shell.dart';

IconData categoryIcon(String nameEn) => switch (nameEn) {
      'Engine' => Icons.settings,
      'Transmission' => Icons.settings_input_component,
      'Suspension' => Icons.height,
      'Brakes' => Icons.album_outlined,
      'Electrical' => Icons.bolt,
      'A/C & Cooling' => Icons.ac_unit,
      'Body Parts' => Icons.directions_car_filled_outlined,
      'Lights' => Icons.highlight,
      'Filters & Oils' => Icons.oil_barrel_outlined,
      'Tires & Rims' => Icons.trip_origin,
      'Interior' => Icons.event_seat_outlined,
      'Accessories' => Icons.auto_awesome_outlined,
      _ => Icons.build_outlined,
    };

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _items = <Listing>[];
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
    await _loadMore();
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
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 96,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: Repo.categories.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 10),
                    itemBuilder: (_, i) {
                      final c = Repo.categories[i];
                      return InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: () => shell?.openSearch(categoryId: c.id),
                        child: SizedBox(
                          width: 78,
                          child: Column(children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: Colors.grey.shade200),
                              ),
                              child: Icon(categoryIcon(c.nameEn), color: AppColors.primary),
                            ),
                            const SizedBox(height: 4),
                            Text(context.pick(c.nameAr, c.nameEn),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                          ]),
                        ),
                      );
                    },
                  ),
                ),
              ),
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
