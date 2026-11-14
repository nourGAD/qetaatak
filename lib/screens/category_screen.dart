import 'package:flutter/material.dart';

import '../category_widgets.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import 'listing_screen.dart';

/// A category page: its sub-categories on top, then every listing in the branch.
class CategoryScreen extends StatefulWidget {
  final Category category;
  const CategoryScreen({super.key, required this.category});
  @override
  State<CategoryScreen> createState() => _CategoryScreenState();
}

class _CategoryScreenState extends State<CategoryScreen> {
  final _items = <Listing>[];
  final _scroll = ScrollController();
  int _page = 0;
  bool _loading = false, _done = false;
  String _sort = 'newest';

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    _loadMore();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _reload() async {
    setState(() {
      _items.clear();
      _page = 0;
      _done = false;
    });
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    setState(() => _loading = true);
    try {
      final batch = await Repo.fetchListings(ListingFilter(categoryId: widget.category.id, sort: _sort), page: _page);
      _items.addAll(batch);
      _page++;
      _done = batch.length < 20;
    } catch (_) {
      _done = true;
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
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
            ],
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _reload,
        child: CustomScrollView(controller: _scroll, slivers: [
          if (children.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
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
          if (_items.isEmpty && _done)
            SliverFillRemaining(
              hasScrollBody: false,
              child: EmptyState(icon: Icons.inventory_2_outlined, text: context.tr('noListings')),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.all(16),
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
