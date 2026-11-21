import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/strings.dart';
import 'models.dart';
import 'repo.dart';
import 'theme.dart';
import 'widgets.dart';

/// Icon for a category: uses its `icon` key, falling back to the old English names.
IconData categoryIcon(Category c) {
  final key = c.icon ?? c.nameEn;
  return switch (key) {
    'car' || 'Cars for Sale' => Icons.directions_car_filled_outlined,
    'parts' => Icons.settings_suggest_outlined,
    'motorcycle' => Icons.two_wheeler,
    'phone' || 'Mobile Phones' => Icons.smartphone,
    'laptop' => Icons.laptop_mac,
    'tablet' => Icons.tablet_mac,
    'tv' => Icons.tv,
    'headphones' => Icons.headphones,
    'camera' => Icons.photo_camera_outlined,
    'games' => Icons.sports_esports_outlined,
    'appliance' => Icons.kitchen_outlined,
    'fridge' => Icons.kitchen,
    'washer' => Icons.local_laundry_service_outlined,
    'ac' => Icons.ac_unit,
    'oven' => Icons.microwave_outlined,
    'blender' => Icons.blender_outlined,
    'sofa' => Icons.weekend_outlined,
    'bed' => Icons.bed_outlined,
    'dining' => Icons.table_restaurant_outlined,
    'carpet' => Icons.texture,
    'lamp' => Icons.light_outlined,
    'handmade' => Icons.volunteer_activism_outlined,
    'bag' => Icons.shopping_bag_outlined,
    'decor' => Icons.local_florist_outlined,
    'yarn' => Icons.gesture,
    'fashion' => Icons.checkroom,
    'men' => Icons.man,
    'women' => Icons.woman,
    'shoes' => Icons.ice_skating_outlined,
    'watch' => Icons.watch_outlined,
    'kids' => Icons.child_care,
    'toys' => Icons.toys_outlined,
    'stroller' => Icons.child_friendly_outlined,
    'sports' => Icons.sports_soccer_outlined,
    'fitness' => Icons.fitness_center,
    'bike' => Icons.pedal_bike,
    'other' => Icons.category_outlined,
    'beauty' => Icons.spa_outlined,
    'home' => Icons.home_work_outlined,
    'apartment' => Icons.apartment,
    'key' => Icons.vpn_key_outlined,
    'villa' => Icons.villa_outlined,
    'land' => Icons.landscape_outlined,
    'shop' => Icons.storefront_outlined,
    'beach' => Icons.beach_access_outlined,
    'plot' => Icons.park_outlined,
    'truck' => Icons.local_shipping_outlined,
    'work' => Icons.work_outline,
    'person' => Icons.person_search_outlined,
    'services' => Icons.handyman_outlined,
    'repair' => Icons.build_outlined,
    'cleaning' => Icons.cleaning_services_outlined,
    'school' => Icons.school_outlined,
    'code' => Icons.code,
    'event' => Icons.celebration_outlined,
    'pets' => Icons.pets,
    'bird' => Icons.flutter_dash,
    'book' => Icons.menu_book_outlined,
    'music' => Icons.music_note_outlined,
    'ticket' => Icons.confirmation_number_outlined,
    'tools' => Icons.hardware_outlined,
    'construction' => Icons.construction,
    'restaurant' => Icons.restaurant_outlined,
    'medical' => Icons.medical_services_outlined,
    'skincare' => Icons.face_retouching_natural,
    'haircare' => Icons.content_cut,
    'makeup' => Icons.brush_outlined,
    'perfume' => Icons.local_florist_outlined,
    'personal' => Icons.soap_outlined,
    'device' => Icons.electrical_services_outlined,
    // Original car-part categories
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
    _ => Icons.category_outlined,
  };
}

/// Square icon + label used in category grids.
class CategoryTile extends StatelessWidget {
  final Category category;
  final VoidCallback onTap;
  const CategoryTile({super.key, required this.category, required this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.grey.shade200),
            ),
            child: Icon(categoryIcon(category), color: AppColors.primary, size: 28),
          ),
          const SizedBox(height: 6),
          Text(
            context.pick(category.nameAr, category.nameEn),
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12, height: 1.2),
          ),
        ]),
      );
}

/// "عربيات › قطع غيار › فرامل"
String categoryPathLabel(BuildContext context, int? id) =>
    Repo.pathOf(id).map((c) => context.pick(c.nameAr, c.nameEn)).join(' › ');

/// Drill-down category picker. With [leafOnly] the user must reach a category
/// without sub-categories (used when posting); otherwise any level can be chosen.
Future<Category?> pickCategory(BuildContext context, {bool leafOnly = false}) {
  return showModalBottomSheet<Category>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      Category? current;
      return StatefulBuilder(builder: (ctx, setS) {
        final items = current == null ? Repo.topCategories : Repo.childrenOf(current!.id);
        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.75,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 16, 4),
              child: Row(children: [
                if (current != null)
                  IconButton(
                    icon: const Icon(Icons.arrow_back),
                    onPressed: () => setS(() => current = Repo.category(current!.parentId)),
                  )
                else
                  const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    current == null ? context.tr('category') : categoryPathLabel(context, current!.id),
                    style: Theme.of(ctx).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ]),
            ),
            Expanded(
              child: ListView(children: [
                if (current != null && !leafOnly)
                  ListTile(
                    leading: const Icon(Icons.done_all, color: AppColors.primary),
                    title: Text('${context.tr('allOf')} ${context.pick(current!.nameAr, current!.nameEn)}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                    onTap: () => Navigator.pop(ctx, current),
                  ),
                for (final c in items)
                  ListTile(
                    leading: Icon(categoryIcon(c), color: AppColors.primary),
                    title: Text(context.pick(c.nameAr, c.nameEn)),
                    trailing: Repo.childrenOf(c.id).isEmpty ? null : const Icon(Icons.chevron_right),
                    onTap: () {
                      if (Repo.childrenOf(c.id).isEmpty) {
                        Navigator.pop(ctx, c);
                      } else {
                        setS(() => current = c);
                      }
                    },
                  ),
              ]),
            ),
          ]),
        );
      });
    },
  );
}

// ---------------------------------------------------------------------------
// Online-store products

class StarRating extends StatelessWidget {
  final num rating;
  final int? count;
  final double size;
  const StarRating({super.key, required this.rating, this.count, this.size = 14});

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(Icons.star_rounded, size: size + 2, color: const Color(0xFFF59F00)),
        const SizedBox(width: 2),
        Text(rating.toStringAsFixed(1), style: TextStyle(fontSize: size - 1, fontWeight: FontWeight.w700)),
        if (count != null)
          Text(' (${_compact(count!)})', style: TextStyle(fontSize: size - 2, color: Colors.grey.shade600)),
      ]);

  static String _compact(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k' : '$n';
}

/// Card for a store product: opens the store page in the browser.
class StoreProductCard extends StatelessWidget {
  final ExternalProduct product;
  const StoreProductCard({super.key, required this.product});

  @override
  Widget build(BuildContext context) {
    final p = product;
    return SizedBox(
      width: 160,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => launchUrl(Uri.parse(p.productUrl), mode: LaunchMode.externalApplication),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(
              aspectRatio: 1.1,
              child: Container(
                color: Colors.white,
                padding: const EdgeInsets.all(8),
                child: NetImage(p.imageUrl, fit: BoxFit.contain),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (p.price != null)
                  Text(formatPrice(context, p.price!),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary))
                else
                  Text(context.tr('seePriceInStore'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.primary)),
                Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12, height: 1.3)),
                const SizedBox(height: 4),
                if (p.rating != null) StarRating(rating: p.rating!, count: p.reviewsCount, size: 12),
                const SizedBox(height: 4),
                Row(children: [
                  const Icon(Icons.storefront_outlined, size: 13, color: Colors.blueGrey),
                  const SizedBox(width: 3),
                  Expanded(
                    child: Text(p.source,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, color: Colors.blueGrey, fontWeight: FontWeight.w600)),
                  ),
                  const Icon(Icons.open_in_new, size: 12, color: Colors.blueGrey),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

/// Horizontal strip of store products, sorted by the user's choice.
class StoreProductsStrip extends StatelessWidget {
  final List<ExternalProduct> products;
  final String sort; // newest | price_asc | price_desc | rating
  const StoreProductsStrip({super.key, required this.products, required this.sort});

  static List<ExternalProduct> sorted(List<ExternalProduct> list, String sort) {
    final l = [...list];
    int byPrice(ExternalProduct a, ExternalProduct b, {bool desc = false}) {
      if (a.price == null) return 1;
      if (b.price == null) return -1;
      return desc ? b.price!.compareTo(a.price!) : a.price!.compareTo(b.price!);
    }

    switch (sort) {
      case 'price_asc':
        l.sort(byPrice);
      case 'price_desc':
        l.sort((a, b) => byPrice(a, b, desc: true));
      case 'rating':
        // Rating first, then how many people rated it.
        l.sort((a, b) {
          final r = (b.rating ?? 0).compareTo(a.rating ?? 0);
          return r != 0 ? r : (b.reviewsCount ?? 0).compareTo(a.reviewsCount ?? 0);
        });
    }
    return l;
  }

  @override
  Widget build(BuildContext context) {
    final items = sorted(products, sort);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        child: Row(children: [
          const Icon(Icons.storefront, size: 18, color: Colors.blueGrey),
          const SizedBox(width: 6),
          Text(context.tr('fromStores'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          Text('(${items.length})', style: TextStyle(color: Colors.grey.shade600)),
          const Spacer(),
          TextButton.icon(
            onPressed: () => showComparePrices(context, items),
            icon: const Icon(Icons.compare_arrows, size: 18),
            label: Text(context.tr('comparePrices')),
          ),
        ]),
      ),
      SizedBox(
        height: 290,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16),
          itemCount: items.length,
          separatorBuilder: (_, __) => const SizedBox(width: 10),
          itemBuilder: (_, i) => StoreProductCard(product: items[i]),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Text(context.tr('storesNote'), style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
      ),
    ]);
  }
}

class VerifiedBadge extends StatelessWidget {
  const VerifiedBadge({super.key});
  @override
  Widget build(BuildContext context) => Tooltip(
        message: context.tr('verifiedSeller'),
        child: const Icon(Icons.verified, size: 18, color: Color(0xFF1C7ED6)),
      );
}

/// Online-store results for a query. Shows saved results right away (free) and a
/// button that runs a live search in the stores (uses the monthly search quota).
class StoreSearchSection extends StatefulWidget {
  final String query;
  final int? categoryId;
  final bool browse; // category page browsing by the category name
  final String sort;
  const StoreSearchSection({super.key, required this.query, this.categoryId, this.browse = false, required this.sort});

  @override
  State<StoreSearchSection> createState() => _StoreSearchSectionState();
}

class _StoreSearchSectionState extends State<StoreSearchSection> {
  List<ExternalProduct> _products = const [];
  bool _loading = false, _liveDone = false, _limited = false, _error = false;

  @override
  void initState() {
    super.initState();
    _load(live: false);
  }

  @override
  void didUpdateWidget(StoreSearchSection old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query || old.categoryId != widget.categoryId) {
      _products = const [];
      _liveDone = _limited = _error = false;
      _load(live: false);
    }
  }

  Future<void> _load({required bool live}) async {
    final q = widget.query;
    setState(() => _loading = true);
    final r = await Repo.searchStores(q, categoryId: widget.categoryId, browse: widget.browse, live: live);
    if (!mounted || q != widget.query) return;
    setState(() {
      _loading = false;
      if (r.products.isNotEmpty || live) _products = r.products;
      if (live) _liveDone = true;
      _limited = r.limited;
      _error = r.error;
    });
  }

  @override
  Widget build(BuildContext context) {
    final note = _error
        ? context.tr('storesError')
        : _limited
            ? context.tr('storesLimit')
            : (_liveDone && _products.isEmpty)
                ? context.tr('storesNone')
                : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      if (_products.isNotEmpty) StoreProductsStrip(products: _products, sort: widget.sort),
      if (!_liveDone)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: OutlinedButton.icon(
            onPressed: _loading ? null : () => _load(live: true),
            icon: const Icon(Icons.travel_explore),
            label: Text(context.tr(_products.isEmpty ? 'searchStores' : 'searchStoresMore')),
          ),
        ),
      if (note != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: Text(note, textAlign: TextAlign.center, style: TextStyle(color: Colors.grey.shade700, fontSize: 13)),
        ),
    ]);
  }
}


/// Every store result in one list, cheapest first, with a filter per store.
Future<void> showComparePrices(BuildContext context, List<ExternalProduct> products) {
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      String? source;
      return StatefulBuilder(builder: (ctx, setS) {
        final sources = <String, int>{};
        for (final p in products) {
          sources[p.source] = (sources[p.source] ?? 0) + 1;
        }
        final shown = StoreProductsStrip.sorted(
          products.where((p) => source == null || p.source == source).toList(),
          'price_asc',
        );
        final cheapest = shown.where((p) => p.price != null).firstOrNull;
        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.85,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(context.tr('comparePrices'),
                  style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: [
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Pill(
                      label: '${context.tr('all')} (${products.length})',
                      selected: source == null,
                      onTap: () => setS(() => source = null),
                    ),
                  ),
                  for (final e in sources.entries)
                    Padding(
                      padding: const EdgeInsetsDirectional.only(end: 8),
                      child: Pill(
                        label: '${e.key} (${e.value})',
                        selected: source == e.key,
                        onTap: () => setS(() => source = e.key),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: ListView.separated(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                itemCount: shown.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final p = shown[i];
                  final best = identical(p, cheapest);
                  return Card(
                    shape: best
                        ? RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: AppColors.fresh, width: 1.5))
                        : null,
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => launchUrl(Uri.parse(p.productUrl), mode: LaunchMode.externalApplication),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: Row(children: [
                          SizedBox(width: 64, height: 64, child: NetImage(p.imageUrl, fit: BoxFit.contain)),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 13, height: 1.3)),
                              const SizedBox(height: 4),
                              Row(children: [
                                Text(p.source,
                                    style: const TextStyle(
                                        fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.w700)),
                                if (p.rating != null) ...[
                                  const SizedBox(width: 8),
                                  StarRating(rating: p.rating!, count: p.reviewsCount, size: 12),
                                ],
                              ]),
                            ]),
                          ),
                          const SizedBox(width: 8),
                          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                            Text(p.price == null ? context.tr('seePrice') : formatPrice(context, p.price!),
                                style: TextStyle(
                                    fontWeight: FontWeight.w800,
                                    color: p.price == null ? Colors.grey : AppColors.primary)),
                            if (best)
                              Container(
                                margin: const EdgeInsets.only(top: 4),
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                                decoration: BoxDecoration(
                                    color: AppColors.fresh.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(6)),
                                child: Text(context.tr('cheapest'),
                                    style: const TextStyle(
                                        fontSize: 11, color: AppColors.fresh, fontWeight: FontWeight.w800)),
                              ),
                          ]),
                        ]),
                      ),
                    ),
                  );
                },
              ),
            ),
          ]),
        );
      });
    },
  );
}
