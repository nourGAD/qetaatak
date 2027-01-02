import 'dart:async';
import 'package:flutter/material.dart';
import 'external_links.dart';

import 'l10n/strings.dart';
import 'compare_sheet.dart';
import 'models.dart';
import 'repo.dart';
import 'screens/shell.dart';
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
    'router' => Icons.router_outlined,
    'bolt' => Icons.bolt,
    'groups' => Icons.groups_outlined,
    'local_offer' => Icons.local_offer_outlined,
    'shopping_cart' => Icons.shopping_cart_outlined,
    'checkroom' => Icons.checkroom_outlined,
    'devices' => Icons.devices_other_outlined,
    'two_wheeler' => Icons.two_wheeler,
    'landscape' => Icons.landscape_outlined,
    'motor' => Icons.settings_input_component,
    'pump' => Icons.water_drop_outlined,
    'cable' => Icons.cable,
    'panel' => Icons.electrical_services,
    'generator' => Icons.electric_bolt,
    'battery' => Icons.battery_charging_full,
    'outlet' => Icons.outlet_outlined,
    'steel' => Icons.view_column_outlined,
    'bricks' => Icons.view_module_outlined,
    'wood' => Icons.forest_outlined,
    'layers' => Icons.layers_outlined,
    'sewing' => Icons.checkroom,
    'precision' => Icons.precision_manufacturing_outlined,
    'carpenter' => Icons.carpenter,
    'restaurant' => Icons.restaurant,
    'air' => Icons.air,
    'forklift' => Icons.forklift,
    'raw' => Icons.category_outlined,
    'science' => Icons.science_outlined,
    'music' => Icons.music_note_outlined,
    'memory' => Icons.memory,
    'print' => Icons.print_outlined,
    'grid' => Icons.grid_view,
    'plumbing' => Icons.plumbing,
    'paint' => Icons.format_paint_outlined,
    'door' => Icons.door_front_door_outlined,
    'solar' => Icons.solar_power_outlined,
    'farm' => Icons.agriculture_outlined,
    'grass' => Icons.grass,
    'plant' => Icons.local_florist_outlined,
    'tractor' => Icons.agriculture,
    'fish' => Icons.set_meal_outlined,
    'vet' => Icons.vaccines_outlined,
    'honey' => Icons.hive_outlined,
    'fruit' => Icons.eco_outlined,
    'meat' => Icons.kebab_dining_outlined,
    'egg' => Icons.egg_outlined,
    'gavel' => Icons.gavel,
    'leather' => Icons.wallet_outlined,
    'boat' => Icons.directions_boat_outlined,
    'tent' => Icons.cabin_outlined,
    'kart' => Icons.sports_motorsports_outlined,
    'mosque' => Icons.mosque_outlined,
    'flight' => Icons.flight_outlined,
    'bus' => Icons.directions_bus_outlined,
    'train' => Icons.train_outlined,
    'hotel' => Icons.hotel_outlined,
    'sos' => Icons.support_outlined,
    'walk' => Icons.directions_walk,
    'grooming' => Icons.content_cut,
    'handyman' => Icons.handyman_outlined,
    'drill' => Icons.hardware_outlined,
    'yard' => Icons.yard_outlined,
    'elderly' => Icons.elderly,
    'carwash' => Icons.local_car_wash_outlined,
    'movie' => Icons.movie_outlined,
    'tag' => Icons.local_offer_outlined,
    'card' => Icons.card_membership,
    'swap' => Icons.swap_horiz,
    'commute' => Icons.directions_car_filled_outlined,
    'hail' => Icons.hail,
    'parcel' => Icons.inventory_2_outlined,
    'food' => Icons.restaurant_menu,
    'cake' => Icons.cake_outlined,
    'bakery' => Icons.bakery_dining_outlined,
    'diamond' => Icons.diamond_outlined,
    'pencil' => Icons.edit_outlined,
    'language' => Icons.translate,
    'business' => Icons.business_center_outlined,
    'factory' => Icons.factory_outlined,
    'inventory' => Icons.inventory_2_outlined,
    'handshake' => Icons.handshake_outlined,
    'gift' => Icons.card_giftcard,
    'flower' => Icons.local_florist,
    'volunteer' => Icons.volunteer_activism_outlined,
    'accessible' => Icons.accessible,
    'health' => Icons.health_and_safety_outlined,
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
    'apps' => Icons.apps_rounded,
    'windows' => Icons.desktop_windows_outlined,
    'shield' => Icons.shield_outlined,
    'fire' => Icons.local_fire_department_outlined,
    'alarm' => Icons.notifications_active_outlined,
    'design' => Icons.design_services_outlined,
    'event' => Icons.celebration_outlined,
    'pets' => Icons.pets,
    'bird' => Icons.flutter_dash,
    'book' => Icons.menu_book_outlined,
    'ticket' => Icons.confirmation_number_outlined,
    'tools' => Icons.hardware_outlined,
    'construction' => Icons.construction,
    'medical' => Icons.medical_services_outlined,
    'clinic' => Icons.local_hospital_outlined,
    'pharmacy' => Icons.local_pharmacy_outlined,
    'lab' => Icons.biotech_outlined,
    'dental' => Icons.health_and_safety_outlined,
    'nursing' => Icons.accessibility_new,
    'medoffer' => Icons.local_offer_outlined,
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
              color: AppColors.primary.withValues(alpha: 0.07),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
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

/// Lower-case Arabic/English text with the usual spelling variants folded (أ/إ/آ→ا, ة→ه, ى→ي, no tashkeel).
String normalizeSearch(String s) => s
    .toLowerCase()
    .replaceAll(RegExp('[\u064B-\u0652\u0640]'), '')
    .replaceAll(RegExp('[أإآ]'), 'ا')
    .replaceAll('ة', 'ه')
    .replaceAll('ى', 'ي')
    .replaceAll('ؤ', 'و')
    .replaceAll('ئ', 'ي')
    .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
    .trim();

List<String> _words(String s) {
  final out = <String>[];
  for (var w in normalizeSearch(s).split(' ')) {
    if (w.length > 3 && w.startsWith('ال')) w = w.substring(2); // "الجيم" → "جيم"
    if (w.length >= 2) out.add(w);
  }
  return out;
}

/// The searchable words of one category: its names, its parent's names and its keywords.
List<String> _categoryWords(Category c) => _words('${c.nameAr} ${c.nameEn} ${c.keywords}');

/// How well [query] matches [c] (0 = no match). Every typed word must appear in the category.
int _matchScore(Category c, List<String> q) {
  if (q.isEmpty) return 0;
  final own = _categoryWords(c);
  final name = _words('${c.nameAr} ${c.nameEn}');
  var score = 0;
  for (final w in q) {
    if (name.any((x) => x == w)) {
      score += 6;
    } else if (name.any((x) => x.startsWith(w) || (w.length >= 4 && x.contains(w)))) {
      score += 4;
    } else if (own.any((x) => x == w || x.startsWith(w) || (w.length >= 4 && (x.contains(w) || w.contains(x) && x.length >= 4)))) {
      score += 3;
    } else {
      return 0;
    }
  }
  return score;
}

/// Categories whose name or keywords match what the person typed, best first.
List<Category> searchCategories(String query, {int limit = 20}) {
  final q = _words(query);
  if (q.isEmpty) return const [];
  final scored = <(Category, int)>[];
  for (final c in Repo.categories) {
    final s = _matchScore(c, q);
    if (s > 0) scored.add((c, s + (c.parentId == null ? 1 : 0)));
  }
  scored.sort((a, b) => b.$2.compareTo(a.$2));
  return scored.take(limit).map((e) => e.$1).toList();
}

/// Best leaf category for an ad's text (title + description), or null when nothing fits well enough.
/// Each word of the text that matches a category's words adds points; words in the title count double.
Category? guessCategory(String title, [String description = '']) {
  final t = _words(title).toSet();
  final d = _words(description).toSet()..removeAll(t);
  if (t.isEmpty && d.isEmpty) return null;
  final parents = {for (final c in Repo.categories) if (c.parentId != null) c.parentId};
  Category? best;
  var bestScore = 0;
  for (final c in Repo.categories) {
    if (parents.contains(c.id)) continue; // only categories an ad can be posted in
    final words = _categoryWords(c).toSet();
    final parent = Repo.category(c.parentId);
    final parentWords = parent == null ? const <String>{} : _categoryWords(parent).toSet();
    bool hit(String w, Set<String> ws) => ws.any((x) => x == w || (w.length >= 4 && x.length >= 4 && (x.startsWith(w) || w.startsWith(x))));
    var s = 0;
    for (final w in t) {
      if (hit(w, words)) {
        s += 4;
      } else if (hit(w, parentWords)) {
        s += 1;
      }
    }
    for (final w in d) {
      if (hit(w, words)) s += 1;
    }
    if (s > bestScore) {
      bestScore = s;
      best = c;
    }
  }
  return bestScore >= 4 ? best : null;
}

/// Drill-down category picker. With [leafOnly] the user must reach a category
/// without sub-categories (used when posting); otherwise any level can be chosen.
Future<Category?> pickCategory(BuildContext context, {bool leafOnly = false, Category? start}) {
  return showModalBottomSheet<Category>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) {
      Category? current = start;
      var query = '';
      final search = TextEditingController();
      return StatefulBuilder(builder: (ctx, setS) {
        final found = query.trim().isEmpty ? null : searchCategories(query, limit: 30);
        final items = current == null ? Repo.topCategories : Repo.childrenOf(current!.id);
        return SizedBox(
          height: MediaQuery.of(ctx).size.height * 0.85,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: search,
                textInputAction: TextInputAction.search,
                decoration: InputDecoration(
                  hintText: ctx.tr('catSearchHint'),
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                ),
                onChanged: (v) => setS(() => query = v),
              ),
            ),
            if (found != null)
              Expanded(
                child: found.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(ctx.tr('catSearchNone'), textAlign: TextAlign.center),
                      )
                    : ListView(children: [
                        for (final c in found)
                          ListTile(
                            leading: Icon(categoryIcon(c), color: AppColors.primary),
                            title: Text(ctx.pick(c.nameAr, c.nameEn), style: const TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: c.parentId == null ? null : Text(categoryPathLabel(ctx, c.parentId)),
                            trailing: Repo.childrenOf(c.id).isEmpty ? null : const Icon(Icons.chevron_right),
                            onTap: () {
                              if (Repo.childrenOf(c.id).isEmpty) {
                                Navigator.pop(ctx, c);
                                return;
                              }
                              search.clear();
                              setS(() {
                                current = c;
                                query = '';
                              });
                            },
                          ),
                      ]),
              )
            else ...[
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
            ],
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
          Text(' (${_compact(count!)})', style: TextStyle(fontSize: size - 2, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]);

  static String _compact(int n) => n >= 1000 ? '${(n / 1000).toStringAsFixed(n >= 10000 ? 0 : 1)}k' : '$n';
}

/// Card for a store product: opens the store page in the browser.
class DealClock extends StatefulWidget {
  final DateTime end;
  const DealClock(this.end, {super.key});
  @override
  State<DealClock> createState() => _DealClockState();
}
class _DealClockState extends State<DealClock> {
  Timer? timer;
  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!widget.end.isAfter(DateTime.now())) t.cancel();
      if (mounted) setState(() {});
    });
  }
  @override
  void dispose() { timer?.cancel(); super.dispose(); }
  @override
  Widget build(BuildContext context) {
    final d = widget.end.difference(DateTime.now());
    if (d.isNegative) return const SizedBox.shrink();
    final time = [d.inHours,d.inMinutes % 60,d.inSeconds % 60].map((n)=>n.toString().padLeft(2,'0')).join(':');
    return DecoratedBox(decoration: BoxDecoration(color: const Color(0xffa32c09), borderRadius: BorderRadius.circular(9)),
      child: Padding(padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
        child: Text('⚡ ${context.tr("dealFlash")}  $time', maxLines: 1, overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 11))));
  }
}

class StoreProductCard extends StatelessWidget {
  final ExternalProduct product;
  final double? width;
  const StoreProductCard({super.key, required this.product, this.width = 160});

  @override
  Widget build(BuildContext context) {
    final p = product;
    return SizedBox(
      width: width,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => p.expired ? null : openExternalLink(context, p.productUrl,
              onOpened: p.isAutoDeal ? () { Repo.trackAutoDealClick(p.id); } : null),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            AspectRatio(
              aspectRatio: 1.1,
              child: Stack(fit: StackFit.expand, children: [
                Container(color: Colors.white, padding: const EdgeInsets.all(8),
                  child: ProductPhoto(p.imageUrl, title: p.title, categoryId: p.categoryId, fit: BoxFit.contain)),
                if (p.flashSale && p.dealExpiry != null)
                  PositionedDirectional(start: 6, end: 6, bottom: 4, child: Align(alignment: AlignmentDirectional.centerStart,
                    child: DealClock(p.dealExpiry!, key: ValueKey(p.dealExpiry)))),
                if (p.id > 0 && (p.price ?? 0) > 0)
                  PositionedDirectional(top: 4, end: 4, child: _StoreWatchButton(key: ValueKey(p.id), product: p)),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (p.price != null && (p.comparisonPrice ?? 0) > p.price!)
                  Row(children: [
                    Expanded(child: Text('${p.comparisonPrice} ${p.currency}',
                      maxLines: 1, overflow: TextOverflow.ellipsis,
                      style: const TextStyle(decoration: TextDecoration.lineThrough, fontSize: 11))),
                    Text('-${p.savingsPercent}%',
                      style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF168A62), fontSize: 11)),
                  ]),
                if (p.price != null)
                  PriceText(p.price!, currency: p.currency)
                else
                  Text(context.tr('seePriceInStore'),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 12, color: AppColors.primary)),
                if (p.id > 0 && (p.atThirtyDayLow || p.hasObservedPriceDrop))
                  InkWell(
                    onTap: () => showPriceHistory(context, p),
                    child: Padding(padding: const EdgeInsets.symmetric(vertical: 2), child: Row(children: [
                      Icon(p.atThirtyDayLow ? Icons.verified_outlined : Icons.trending_down, size: 13, color: const Color(0xFF168A62)),
                      const SizedBox(width: 3),
                      Flexible(child: Text(context.tr(p.atThirtyDayLow ? 'lowest30' : 'priceHistory'),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Color(0xFF168A62)))),
                    ])),
                  ),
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

class _StoreWatchButton extends StatefulWidget {
  final ExternalProduct product;
  const _StoreWatchButton({super.key, required this.product});
  @override
  State<_StoreWatchButton> createState() => _StoreWatchButtonState();
}

class _StoreWatchButtonState extends State<_StoreWatchButton> {
  bool _watching = false, _busy = false;
  @override
  void initState() {
    super.initState();
    Repo.isWatchingStorePrice(widget.product.id).then((v) {
      if (mounted && !_busy) setState(() => _watching = v);
    }).catchError((_) {});
  }
  Future<void> _toggle() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (!await requireAuth(context) || !mounted) return;
      final current = await Repo.isWatchingStorePrice(widget.product.id);
      await Repo.setStorePriceWatch(widget.product.id, !current);
      if (mounted) {
        setState(() => _watching = !current);
        showSnack(context, context.tr(current ? 'homeWatchRemoved' : 'homeWatchAdded'));
      }
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
  @override
  Widget build(BuildContext context) => Material(
    color: Theme.of(context).colorScheme.surfaceContainer,
    shape: const CircleBorder(),
    child: IconButton(
      visualDensity: VisualDensity.compact,
      tooltip: context.tr(_watching ? 'homeWatchOff' : 'homeWatch'),
      onPressed: _busy ? null : _toggle,
      icon: Icon(_watching ? Icons.notifications_active : Icons.notifications_none,
        color: Theme.of(context).colorScheme.primary, size: 20),
    ),
  );
}

/// Store products in a two-column grid (6 first, then "show more"), sorted by the user's choice.
class StoreProductsStrip extends StatefulWidget {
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
  State<StoreProductsStrip> createState() => _StoreProductsStripState();
}

class _StoreProductsStripState extends State<StoreProductsStrip> {
  bool _all = false;

  @override
  Widget build(BuildContext context) {
    final items = StoreProductsStrip.sorted(widget.products, widget.sort);
    final shown = _all ? items : items.take(6).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
        child: Row(children: [
          const Icon(Icons.storefront, size: 18, color: Colors.blueGrey),
          const SizedBox(width: 6),
          Text(context.tr('fromStores'), style: const TextStyle(fontWeight: FontWeight.w800)),
          const SizedBox(width: 6),
          Text('(${items.length})', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const Spacer(),
          TextButton.icon(
            onPressed: () => showComparePrices(context, items),
            icon: const Icon(Icons.compare_arrows, size: 18),
            label: Text(context.tr('comparePrices')),
          ),
        ]),
      ),
      GridView.builder(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 12),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
          maxCrossAxisExtent: 220,
          mainAxisExtent: 290,
          mainAxisSpacing: 4,
          crossAxisSpacing: 4,
        ),
        itemCount: shown.length,
        itemBuilder: (_, i) => StoreProductCard(product: shown[i], width: null),
      ),
      if (items.length > shown.length)
        Center(
          child: TextButton.icon(
            onPressed: () => setState(() => _all = true),
            icon: const Icon(Icons.expand_more),
            label: Text('${context.tr('showMore')} (${items.length - shown.length})'),
          ),
        ),
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: Text(context.tr('storesNote'), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
  final int liveRequest; // increments only on an explicit search action
  /// Told how many store results are showing (so the page doesn't also say "no results").
  final ValueChanged<int>? onResults;
  const StoreSearchSection({super.key, required this.query, this.categoryId, this.browse = false, required this.sort, this.onResults, this.liveRequest = 0});

  @override
  State<StoreSearchSection> createState() => _StoreSearchSectionState();
}

class _StoreSearchSectionState extends State<StoreSearchSection> {
  List<ExternalProduct> _products = const [], _links = const [];
  int _request = 0;
  bool _loading = false, _liveDone = false, _limited = false, _error = false;
  int? _userLimit;
  bool _guest = false;

  @override
  void initState() {
    super.initState();
    _load(live: widget.liveRequest > 0);
  }

  @override
  void didUpdateWidget(StoreSearchSection old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query || old.categoryId != widget.categoryId || old.browse != widget.browse) {
      _products = _links = const [];
      _liveDone = _limited = _error = false;
      _load(live: widget.liveRequest > 0 && old.liveRequest != widget.liveRequest);
    } else if (widget.liveRequest > 0 && old.liveRequest != widget.liveRequest) {
      _load(live: true);
    }
  }

  Future<void> _load({required bool live}) async {
    final q = widget.query;
    final request = ++_request;
    setState(() => _loading = true);
    final r = await Repo.searchStores(q, categoryId: widget.categoryId, browse: widget.browse, live: live);
    if (!mounted || request != _request) return;
    setState(() {
      _loading = false;
      if (!r.error) {
        _products = r.products;
        _links = r.links;
      }
      if (live) _liveDone = true;
      _limited = r.limited;
      _userLimit = r.userLimit;
      _guest = r.guest;
      _error = r.error;
    });
    widget.onResults?.call(_products.length + _links.length);
  }

  @override
  Widget build(BuildContext context) {
    final note = _error
        ? context.tr('storesError')
        : _limited
            ? (_userLimit != null
                ? context.tr(_guest ? 'storesGuestLimit' : 'storesUserLimit', args: {'n': '$_userLimit'})
                : context.tr('storesLimit'))
            : (_liveDone && _products.isEmpty)
                ? context.tr(_links.isEmpty ? 'storesNone' : 'noPricedStoreResults')
                : null;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (_loading) const LinearProgressIndicator(minHeight: 2),
      if (_products.isNotEmpty) StoreProductsStrip(products: _products, sort: widget.sort),
      if (!_liveDone || _error)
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
          child: Text(note, textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
        ),
      if (_links.isNotEmpty)
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Card(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(padding: const EdgeInsets.fromLTRB(12, 12, 12, 4), child: Text(context.tr('relatedStoreLinks'), style: Theme.of(context).textTheme.titleMedium)),
            Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Text(context.tr('relatedStoreLinksNote'), style: Theme.of(context).textTheme.bodySmall)),
            for (final link in _links)
              ListTile(
                leading: const Icon(Icons.language),
                title: Text(link.provider == 'direct-search' ? context.tr('directStoreSearch', args: {'store': link.source}) : link.title),
                subtitle: link.provider == 'direct-search' ? Text(link.title) : Text(link.source),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => openExternalLink(context, link.productUrl),
              ),
          ])),
        ),
      // Out of outside searches (or nothing found): open the same search on Google, free, in the browser.
      if ((_limited || (_liveDone && _products.isEmpty)) && widget.query.trim().isNotEmpty)
        Center(
          child: TextButton.icon(
            onPressed: () => openExternalLink(context,
                Uri.https('www.google.com', '/search', {'q': '${widget.query.trim()} ${context.tr('googlePriceSuffix')}'}).toString()),
            icon: const Icon(Icons.open_in_new, size: 18),
            label: Text(context.tr('searchOnGoogle')),
          ),
        ),
      if (_limited && _guest && myId == null)
        Center(
          child: FilledButton.tonalIcon(
            onPressed: () async {
              if (await requireAuth(context) && mounted) _load(live: true);
            },
            icon: const Icon(Icons.person_add_alt_1),
            label: Text(context.tr('signupFree')),
          ),
        ),
    ]);
  }
}


/// Every store result side by side: cheapest first, price range, savings, filter per store.
Future<void> showComparePrices(BuildContext context, List<ExternalProduct> products) => showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: const Color(0xFFF7F7FA),
      builder: (_) => ComparePricesSheet(products: products),
    );

/// The product's daily prices as a small chart, with the 30-day low and high.
Future<void> showPriceHistory(BuildContext context, ExternalProduct p) => showModalBottomSheet<void>(
  context: context,
  showDragHandle: true,
  builder: (context) => SafeArea(child: Padding(
    padding: const EdgeInsets.fromLTRB(18, 0, 18, 18),
    child: FutureBuilder<List<(DateTime, num)>>(
      future: Repo.priceHistory(p.id),
      builder: (context, s) {
        final points = s.data ?? const <(DateTime, num)>[];
        return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr('priceHistory'), style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 4),
          Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
          const SizedBox(height: 12),
          if (s.connectionState != ConnectionState.done)
            const SizedBox(height: 140, child: Center(child: CircularProgressIndicator()))
          else if (points.length < 2)
            SizedBox(height: 80, child: Center(child: Text(context.tr('priceHistoryNew'), textAlign: TextAlign.center)))
          else
            SizedBox(height: 150, width: double.infinity, child: CustomPaint(painter: _PricePainter(points,
              Theme.of(context).colorScheme.outlineVariant))),
          const SizedBox(height: 10),
          if (p.low30 != null && p.high30 != null)
            Text(context.tr('priceRange30', args: {'low': '${p.low30}', 'high': '${p.high30}', 'c': p.currency}),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          if (p.atThirtyDayLow)
            Padding(padding: const EdgeInsets.only(top: 6), child: Text(context.tr('lowest30Note'),
              style: const TextStyle(color: Color(0xFF168A62), fontWeight: FontWeight.w800))),
        ]);
      },
    ),
  )),
);

class _PricePainter extends CustomPainter {
  final List<(DateTime, num)> points;
  final Color grid;
  _PricePainter(this.points, this.grid);

  @override
  void paint(Canvas canvas, Size size) {
    final prices = points.map((e) => e.$2.toDouble()).toList();
    final lo = prices.reduce((a, b) => a < b ? a : b), hi = prices.reduce((a, b) => a > b ? a : b);
    final span = (hi - lo).abs() < 0.01 ? 1.0 : hi - lo;
    final t0 = points.first.$1.millisecondsSinceEpoch.toDouble();
    final tSpan = (points.last.$1.millisecondsSinceEpoch - t0).clamp(1, double.infinity).toDouble();
    Offset at(int i) => Offset(
      (points[i].$1.millisecondsSinceEpoch - t0) / tSpan * size.width,
      8 + (1 - (prices[i] - lo) / span) * (size.height - 16));
    final g = Paint()..color = grid..strokeWidth = 1;
    canvas.drawLine(Offset(0, size.height - 1), Offset(size.width, size.height - 1), g);
    final path = Path()..moveTo(at(0).dx, at(0).dy);
    for (var i = 1; i < points.length; i++) {
      final prev = at(i - 1), cur = at(i);
      path.lineTo(cur.dx, prev.dy); // prices hold until they change
      path.lineTo(cur.dx, cur.dy);
    }
    canvas.drawPath(path, Paint()..color = const Color(0xFFE8590C)..strokeWidth = 2.5..style = PaintingStyle.stroke);
    canvas.drawCircle(at(points.length - 1), 4.5, Paint()..color = const Color(0xFF168A62));
  }

  @override
  bool shouldRepaint(covariant _PricePainter old) => old.points != points;
}
