import 'package:flutter/material.dart';

import '../category_widgets.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import 'edit_listing_screen.dart';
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
  List<ExternalProduct> _store = const [];
  bool _storeLoading = false;
  int _page = 0;
  bool _loading = false, _done = false;
  String _sort = 'newest';
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    // Wait for the first frame: the store search reads the app language from context.
    WidgetsBinding.instance.addPostFrameCallback((_) => _reload());
  }

  @override
  void dispose() {
    _scroll.dispose();
    _query.dispose();
    super.dispose();
  }

  String get _text => _query.text.trim();

  Future<void> _reload() async {
    _generation++;
    setState(() {
      _items.clear();
      _page = 0;
      _done = false;
      _loading = false;
    });
    _searchStores();
    await _loadMore();
  }

  /// Store products for the typed text, or for the category name when nothing is typed.
  Future<void> _searchStores() async {
    final gen = _generation;
    final c = widget.category;
    // Store product titles are mostly English, so browse by the English category name.
    final browse = _text.isEmpty;
    final q = browse ? c.nameEn : _text;
    setState(() => _storeLoading = true);
    final found = await Repo.searchStores(q, categoryId: c.id, browse: browse);
    if (!mounted || gen != _generation) return;
    setState(() {
      _store = found;
      _storeLoading = false;
    });
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    final gen = _generation;
    setState(() => _loading = true);
    try {
      final batch = await Repo.fetchListings(
        ListingFilter(categoryId: widget.category.id, query: _text.isEmpty ? null : _text, sort: _sort),
        page: _page,
      );
      if (gen != _generation) return;
      _items.addAll(batch);
      _page++;
      _done = batch.length < 20;
    } catch (_) {
      _done = true;
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  Future<void> _post() async {
    if (!await requireAuth(context)) return;
    if (!mounted) return;
    final leaf = Repo.childrenOf(widget.category.id).isEmpty;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => EditListingScreen(initialCategoryId: leaf ? widget.category.id : null),
    ));
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.category;
    final children = Repo.childrenOf(c.id);
    return Scaffold(
      appBar: AppBar(
        title: Text(context.pick(c.nameAr, c.nameEn)),
        actions: [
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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _post,
        icon: const Icon(Icons.add),
        label: Text(context.tr('addListing')),
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: CustomScrollView(controller: _scroll, slivers: [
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
                onSubmitted: (_) => _reload(),
              ),
            ),
          ),
          if (children.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
              sliver: SliverGrid.count(
                crossAxisCount: 4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 4,
                childAspectRatio: 0.78,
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
          if (_storeLoading) const SliverToBoxAdapter(child: LinearProgressIndicator(minHeight: 2)),
          if (_store.isNotEmpty) SliverToBoxAdapter(child: StoreProductsStrip(products: _store, sort: _sort)),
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
                padding: const EdgeInsets.fromLTRB(32, 24, 32, 100),
                child: EmptyState(
                  icon: Icons.inventory_2_outlined,
                  text: context.tr('beFirstToPost'),
                  action: FilledButton.tonalIcon(
                    onPressed: _post,
                    icon: const Icon(Icons.add),
                    label: Text(context.tr('addListing')),
                  ),
                ),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
              sliver: SliverGrid.builder(
                gridDelegate: listingGridDelegate,
                itemCount: _items.length,
                itemBuilder: (_, i) => ListingCard(
                  listing: _items[i],
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: _items[i].id))),
                ),
              ),
            ),
          if (_loading)
            const SliverToBoxAdapter(
              child: Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
            ),
        ]),
      ),
    );
  }
}
