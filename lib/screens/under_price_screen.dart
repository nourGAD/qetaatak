import '../web_page_frame.dart';
import 'package:flutter/material.dart';

import '../category_widgets.dart';
import '../l10n/strings.dart';
import '../page_banners.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import 'listing_screen.dart';

/// "بأقل من": everything at or under a price (100 / 200 / 500 / 1000 ج.م),
/// people's ads from every section plus saved store items.
class UnderPriceScreen extends StatefulWidget {
  final int max;
  const UnderPriceScreen({super.key, this.max = 100});
  static const caps = [100, 200, 500, 1000];
  @override
  State<UnderPriceScreen> createState() => _UnderPriceScreenState();
}

class _UnderPriceScreenState extends State<UnderPriceScreen> {
  late int _max = widget.max;
  List<Listing> _ads = const [];
  List<ExternalProduct> _store = const [];
  bool _loading = true;
  int _gen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final gen = ++_gen;
    setState(() => _loading = true);
    final results = await Future.wait([
      Repo.fetchListings(ListingFilter(minPrice: 1, maxPrice: _max, sort: 'price_asc')).catchError((_) => <Listing>[]),
      Repo.storeUnder(_max).catchError((_) => <ExternalProduct>[]),
    ]);
    if (!mounted || gen != _gen) return;
    setState(() {
      _ads = results[0] as List<Listing>;
      _store = results[1] as List<ExternalProduct>;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('underTitle', args: {'n': '$_max'}))),
        body: RefreshIndicator(
          onRefresh: _load,
          child: CustomScrollView(slivers: [
            const SliverToBoxAdapter(child: PageBanners()),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Wrap(spacing: 8, children: [
                  for (final c in UnderPriceScreen.caps)
                    ChoiceChip(
                      label: Text(context.tr('underN', args: {'n': '$c'})),
                      selected: c == _max,
                      onSelected: (_) {
                        if (c == _max) return;
                        setState(() => _max = c);
                        _load();
                      },
                    ),
                ]),
              ),
            ),
            if (_loading) const SliverToBoxAdapter(child: LinearProgressIndicator(minHeight: 2)),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Text(context.tr('underPeople'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
            if (!_loading && _ads.isEmpty)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Text(context.tr('underNoAds'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                ),
              )
            else
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                sliver: SliverGrid.builder(
                  gridDelegate: listingGridDelegate,
                  itemCount: _loading && _ads.isEmpty ? 4 : _ads.length,
                  itemBuilder: (_, i) => i >= _ads.length
                      ? const SkeletonCard()
                      : ListingCard(
                          listing: _ads[i],
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: _ads[i].id))),
                        ),
                ),
              ),
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
                child: Text(context.tr('underStores'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ),
            SliverToBoxAdapter(
              child: _store.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Text(_loading ? '' : context.tr('underNoStore'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    )
                  : StoreProductsStrip(products: _store, sort: 'price_asc'),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ]),
        ),
      ).webFrame(maxWidth: 1160);
}

/// Home row: "بأقل من 100 / 200 / 500 / 1000".
class UnderPriceRow extends StatelessWidget {
  const UnderPriceRow({super.key, this.webCompact = false});
  final bool webCompact;

  @override
  Widget build(BuildContext context) => Padding(
        padding: webCompact ? const EdgeInsets.symmetric(vertical: 8) : const EdgeInsets.fromLTRB(16, 8, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr('underRowTitle'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          const SizedBox(height: 8),
          Row(children: [
            for (final (i, c) in UnderPriceScreen.caps.indexed) ...[
              if (i > 0) const SizedBox(width: 8),
              Expanded(
                child: InkWell(
                  borderRadius: BorderRadius.circular(14),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => UnderPriceScreen(max: c))),
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFFFF4E6)),
                      border: Border.all(color: const Color(0xFFFFD8A8)),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Column(children: [
                      Text(context.tr('underShort'), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      Text('$c', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18, color: Color(0xFFE8590C))),
                      Text(context.tr('currency'), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ]),
                  ),
                ),
              ),
            ],
          ]),
        ]),
      );
}
