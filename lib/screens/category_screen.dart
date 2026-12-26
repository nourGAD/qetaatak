import '../web_page_frame.dart';
import 'package:flutter/material.dart';

import '../category_widgets.dart';
import '../config.dart';
import '../details.dart';
import '../ride_apps.dart';
import '../sahtein_link.dart';
import '../l10n/strings.dart';
import '../page_banners.dart';
import '../models.dart';
import '../repo.dart';
import '../share.dart';
import '../widgets.dart';
import 'edit_listing_screen.dart';
import 'development_services_screen.dart';
import 'jobs_screen.dart';
import 'lessons_screen.dart';
import 'listing_screen.dart';
import 'shell.dart';

/// A category page: search box, sub-categories, products from online stores,
/// then every listing posted by people in this branch.
class CategoryScreen extends StatefulWidget {
  final Category category;
  const CategoryScreen({super.key, required this.category});
  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  final _items = <Listing>[];
  final _scroll = ScrollController();
  final _query = TextEditingController();
  int _page = 0;
  bool _loading = false, _done = false;
  String _sort = 'newest';
  int _generation = 0;
  List<Listing> _featured = const [];

  bool get _isJobs => Repo.pathOf(widget.category.id).any((c) => c.nameEn == 'Jobs');
  bool get _isEducation => Repo.pathOf(widget.category.id).any((c) => c.nameEn == 'Education & Courses');
  bool get _isFood => Repo.pathOf(widget.category.id).any((c) => const {
        'Homemade Food', 'Supermarket Offers', 'Fruits & Vegetables', 'Meat, Dairy & Eggs',
      }.contains(c.nameEn));

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    // Wait for the first frame: the store search reads the app language from context.
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
    Repo.featuredListings(categoryId: widget.category.id).then((f) {
      if (mounted) setState(() => _featured = f);
    }).catchError((_) {});
    Repo.trackSearch(null, widget.category.id);
    if (Details.isLocalHelp(widget.category.id)) {
      Repo.myProfile().then((p) {
        if (mounted && p?.city != null && _gov == null) {
          setState(() => _gov = p!.city);
          _reload();
        }
      }).catchError((_) {});
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    _rideFrom.dispose();
    _rideTo.dispose();
    super.dispose();
  }

  String get _text => _query.text.trim();
  final _rideFrom = TextEditingController(), _rideTo = TextEditingController();
  String _searchedText = ''; // last submitted search (drives the store section)
  String? _gov; // local-help sections: only ads in this governorate (starts from the user's own)

  Future<void> _reload() async {
    _generation++;
    _searchedText = _text;
    setState(() {
      _items.clear();
      _page = 0;
      _done = false;
      _loading = false;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    final gen = _generation;
    setState(() => _loading = true);
    try {
      final batch = await Repo.fetchListings(
        ListingFilter(categoryId: widget.category.id, query: _searchedText.isEmpty ? null : _searchedText, sort: _sort)
          ..rideFrom = _rideFrom.text.trim()
          ..rideTo = _rideTo.text.trim()
          ..governorate = _gov,
        page: _page,
      );
      if (!mounted || gen != _generation) return;
      final seen = _items.map((l) => l.id).toSet();
      _items.addAll(batch.where((l) => seen.add(l.id)));
      _page++;
      _done = batch.length < AppConfig.pageSize;
    } catch (_) {
      if (!mounted || gen != _generation) return;
      showSnack(context, context.tr('error'));
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _post() async {
    if (!await requireAuth(context)) return;
    if (!mounted) return;
    final leaf = Repo.childrenOf(widget.category.id).isEmpty;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EditListingScreen(
          initialCategoryId: leaf ? widget.category.id : null, sectionId: leaf ? null : widget.category.id),
    ));
    if (mounted) _reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.category;
    final children = Repo.childrenOf(c.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.pick(c.nameAr, c.nameEn)),
        actions: [
          IconButton(
            tooltip: context.tr('shareSection'),
            icon: const Icon(Icons.share_outlined),
            onPressed: () => shareLink(context, categoryLink(c.id, c.nameEn),
                context.tr('shareSectionText', args: {'s': context.pick(c.nameAr, c.nameEn)})),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.sort),
            initialValue: _sort,
            onSelected: (s) {
              _sort = s;
              _reload();
            },
            itemBuilder: (_) => [
              PopupMenuItem(value: 'newest', child: Text(context.tr('sortNewest'))),
              PopupMenuItem(value: 'price_asc', child: Text(context.tr('sortPriceLow'))),
              PopupMenuItem(value: 'price_desc', child: Text(context.tr('sortPriceHigh'))),
              PopupMenuItem(value: 'rating', child: Text(context.tr('sortRating'))),
            ],
          ),
        ],
      ),
      // Empty section: the big button in the middle is enough (two buttons overlapped at the bottom).
      floatingActionButton: _items.isEmpty && _done
          ? null
          : SafeArea(
              child: FloatingActionButton.extended(
                onPressed: _post,
                icon: const Icon(Icons.add),
                label: Text(context.trKind('addListing', Details.kindOf(widget.category.id))),
              ),
            ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: CustomScrollView(controller: _scroll, slivers: [
          // Moving banners: this section's ads, then our promos.
          SliverToBoxAdapter(child: PageBanners(categoryId: c.id)),
          if (_isFood)
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SahteinFoodBanner(),
              ),
            ),
          // Search inside this category
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: TextField(
                controller: _query,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: '${context.tr('searchIn')} ${context.pick(c.nameAr, c.nameEn)}',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _query.text.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            _query.clear();
                            _reload();
                          },
                        ),
                ),
                onChanged: (_) => setState(() {}),
                onSubmitted: (q) {
                  Repo.trackSearch(q, widget.category.id);
                  _reload();
                },
              ),
            ),
          ),
          // Pet Care / Help Nearby: people near you.
          if (Details.isLocalHelp(c.id))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(children: [
                  const Icon(Icons.near_me_outlined, size: 18, color: Color(0xFF2B8A3E)),
                  const SizedBox(width: 6),
                  Text(context.tr('inMyArea')),
                  const SizedBox(width: 8),
                  ActionChip(
                    label: Text(_gov == null ? context.tr('allEgypt') : governorateName(context, _gov)),
                    avatar: const Icon(Icons.arrow_drop_down, size: 18),
                    onPressed: () async {
                      final g = await pickFromList(context,
                          title: context.tr('governorate'),
                          items: [('', context.tr('allEgypt'), context.tr('allEgypt')), ...governorates],
                          label: (g) => context.pick(g.$2, g.$3));
                      if (g == null || !mounted) return;
                      setState(() => _gov = g.$1.isEmpty ? null : g.$1);
                      _reload();
                    },
                  ),
                ]),
              ),
            ),
          // Rides: from / to filters.
          if (Details.isRide(c.id))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(children: [
                  for (final (ctrl, key, icon) in [
                    (_rideFrom, 'rideFrom_filter', Icons.trip_origin),
                    (_rideTo, 'rideTo_filter', Icons.location_on_outlined),
                  ]) ...[
                    Expanded(
                      child: TextField(
                        controller: ctrl,
                        textInputAction: TextInputAction.search,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: context.tr(key),
                          prefixIcon: Icon(icon, size: 18, color: const Color(0xFF2B8A3E)),
                        ),
                        onSubmitted: (_) => _reload(),
                      ),
                    ),
                    if (key == 'rideFrom_filter') const SizedBox(width: 8),
                  ],
                  IconButton(onPressed: _reload, icon: const Icon(Icons.search)),
                ]),
              ),
            ),
          if (Details.isRide(c.id))
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: RideAppsPanel(from: _rideFrom.text, to: _rideTo.text),
              ),
            ),
          if (children.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              sliver: SliverGrid.extent(
                maxCrossAxisExtent: 120,
                mainAxisSpacing: 8,
                crossAxisSpacing: 4,
                childAspectRatio: 0.86,
                children: [
                  for (final sub in children)
                    CategoryTile(
                      category: sub,
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => CategoryScreen(category: sub))),
                    ),
                ],
              ),
            ),
          if (c.nameEn == 'Services' || c.nameEn == 'Design & Programming')
            const SliverToBoxAdapter(
              child: Padding(
                padding: EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: DevelopmentServicesBanner(),
              ),
            ),
          if (_isJobs)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: JobsBanner(query: _searchedText),
              ),
            ),
          if (_isEducation)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Card(
                  color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFE3FAFC)),
                  child: ListTile(
                    leading: const Icon(Icons.school, color: Color(0xFF0B7285)),
                    title: Text(context.tr('lessonsBanner'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    subtitle: Text(context.tr('lessonsBannerSub')),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LessonsScreen())),
                  ),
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
                    child: ListingCard(
                      listing: _featured[i],
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: _featured[i].id))),
                    ),
                  ),
                ),
              ),
            ),
          ],
          // Store products: the typed text, or the category's English name (store titles are mostly English).
          if (!_isJobs && !_isEducation && !Details.isRide(c.id) && !Repo.pathOf(c.id).any((x) => const {'Homemade Food', 'Free Stuff'}.contains(x.nameEn)))
            SliverToBoxAdapter(
              child: StoreSearchSection(
                query: _searchedText.isEmpty ? c.nameEn : _searchedText,
                categoryId: c.id,
                browse: _searchedText.isEmpty,
                sort: _sort,
              ),
            ),
          if (_items.isNotEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                child: Row(children: [
                  const Icon(Icons.people_alt_outlined, size: 18, color: Colors.blueGrey),
                  const SizedBox(width: 6),
                  Text(context.tr('fromPeople'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
              ),
            ),
          if (_items.isEmpty && _done)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 24, 32, 40),
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  text: context.trKind('beFirstToPost', Details.kindOf(widget.category.id)),
                  action: FilledButton.tonalIcon(
                    onPressed: _post,
                    icon: const Icon(Icons.add),
                    label: Text(context.trKind('addListing', Details.kindOf(widget.category.id))),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              sliver: SliverGrid.builder(
                gridDelegate: listingGridDelegate,
                itemCount: _items.length + (_loading && _items.isEmpty ? 4 : 0),
                itemBuilder: (_, i) => i >= _items.length ? const SkeletonCard() : ListingCard(
                  listing: _items[i],
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: _items[i].id))),
                ),
              ),
            ),
          if (_loading && _items.isNotEmpty)
            const SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            ),
        ]),
      ),
    ).webFrame(maxWidth: 1200);
  }
}
