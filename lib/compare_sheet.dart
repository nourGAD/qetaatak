import 'package:flutter/material.dart';
import 'external_links.dart';
import 'repo.dart';

import 'category_widgets.dart';
import 'l10n/strings.dart';
import 'models.dart';
import 'theme.dart';
import 'widgets.dart';

/// Brand colour per store (for the chips and bars).
(Color, Color) storeColors(String source) {
  final s = source.toLowerCase();
  if (s.contains('amazon')) return (const Color(0xFF232F3E), const Color(0xFFFF9900));
  if (s.contains('noon')) return (const Color(0xFFFEEE00), const Color(0xFF1A1A1A));
  if (s.contains('dubizzle') || s.contains('olx')) return (const Color(0xFFE00000), Colors.white);
  if (s.contains('jumia')) return (const Color(0xFFF68B1E), Colors.white);
  if (s.contains('b.tech') || s.contains('btech')) return (const Color(0xFF0072BC), Colors.white);
  return (const Color(0xFF495057), Colors.white);
}

class StoreChip extends StatelessWidget {
  final String source;
  final bool small;
  const StoreChip(this.source, {super.key, this.small = false});
  @override
  Widget build(BuildContext context) {
    final (bg, fg) = storeColors(source);
    return Container(
      padding: EdgeInsets.symmetric(horizontal: small ? 6 : 8, vertical: small ? 1 : 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(6)),
      child: Text(source, style: TextStyle(color: fg, fontSize: small ? 10 : 12, fontWeight: FontWeight.w800)),
    );
  }
}

class ComparePricesSheet extends StatefulWidget {
  final List<ExternalProduct> products;
  const ComparePricesSheet({super.key, required this.products});
  @override
  State<ComparePricesSheet> createState() => _ComparePricesSheetState();
}

class _ComparePricesSheetState extends State<ComparePricesSheet> {
  String? _store;
  String? _currency;
  String _sort = 'price_asc';

  @override
  Widget build(BuildContext context) {
    final currencies = widget.products.map((p) => p.currency).toSet().toList()..sort();
    final currency = currencies.contains(_currency) ? _currency! :
        currencies.contains('EGP') ? 'EGP' : currencies.isEmpty ? 'EGP' : currencies.first;
    final all = widget.products.where((p) => p.currency == currency).toList();
    String amount(num value) => currency == 'EGP' ? formatPrice(context, value) : '${formatNumber(value)} $currency';
    final priced = all.where((p) => p.price != null && p.price! > 0).toList();

    // Per store: how many results and the lowest price.
    final stores = <String, (int, num?)>{};
    for (final p in all) {
      final (n, low) = stores[p.source] ?? (0, null);
      final pr = p.price;
      stores[p.source] = (n + 1, pr == null ? low : (low == null || pr < low ? pr : low));
    }

    var shown = all.where((p) => _store == null || p.source == _store).toList();
    final withPrice = shown.where((p) => p.price != null).toList();
    final noPrice = shown.where((p) => p.price == null).toList();
    switch (_sort) {
      case 'price_desc':
        withPrice.sort((a, b) => b.price!.compareTo(a.price!));
      case 'rating':
        withPrice.sort((a, b) => (b.rating ?? 0).compareTo(a.rating ?? 0));
      default:
        withPrice.sort((a, b) => a.price!.compareTo(b.price!));
    }
    shown = [...withPrice, ...noPrice];

    final low = priced.isEmpty ? null : priced.map((p) => p.price!).reduce((a, b) => a < b ? a : b);
    final high = priced.isEmpty ? null : priced.map((p) => p.price!).reduce((a, b) => a > b ? a : b);
    final avg = priced.isEmpty ? null : priced.map((p) => p.price!).reduce((a, b) => a + b) / priced.length;
    final save = (low != null && high != null && high > 0) ? ((high - low) * 100 / high).round() : null;

    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.88,
      child: CustomScrollView(slivers: [
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Row(children: [
              const Icon(Icons.compare_arrows, color: AppColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.tr('comparePrices'),
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
              ),
              Text(context.tr('resultsN', args: {'n': '${all.length}'}),
                  style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
            ]),
          ),
        ),

        if (currencies.length > 1)
          SliverToBoxAdapter(child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final code in currencies)
                Pill(label: code, selected: currency == code, onTap: () => setState(() {
                  _currency = code;
                  _store = null;
                })),
            ]),
          )),
        SliverToBoxAdapter(child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(context.tr('comparisonShippingNotice'), style: Theme.of(context).textTheme.bodySmall),
        )),
        // Price summary
        if (low != null)
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                gradient: const LinearGradient(colors: [Color(0xFF13286B), Color(0xFF1C4FB8)]),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  _Stat(context.tr('lowestPrice'), amount(low), const Color(0xFF8CE99A)),
                  _Stat(context.tr('averagePrice'), amount(avg!), Colors.white),
                  _Stat(context.tr('highestPrice'), amount(high!), const Color(0xFFFFA8A8)),
                ]),
                if (save != null && save > 0) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(10)),
                    child: Text('💡 ${context.tr('comparePriceRange', args: {'n': '$save', 'p': amount(high - low)})}',
                        style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 13)),
                  ),
                ],
              ]),
            ),
          ),

        // Stores
        SliverToBoxAdapter(
          child: SizedBox(
            height: 74,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                _StoreTile(
                  title: context.tr('all'),
                  subtitle: '${all.length}',
                  selected: _store == null,
                  onTap: () => setState(() => _store = null),
                ),
                for (final e in stores.entries)
                  _StoreTile(
                    chip: StoreChip(e.key, small: true),
                    subtitle: e.value.$2 == null
                        ? '${e.value.$1} · ${context.tr('seePrice')}'
                        : '${e.value.$1} · ${context.tr('from')} ${amount(e.value.$2!)}',
                    selected: _store == e.key,
                    onTap: () => setState(() => _store = _store == e.key ? null : e.key),
                  ),
              ],
            ),
          ),
        ),

        // Sort
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Wrap(spacing: 6, children: [
              for (final (k, label) in [
                ('price_asc', context.tr('cheapestFirst')),
                ('price_desc', context.tr('highestFirst')),
                ('rating', context.tr('topRated')),
              ])
                Pill(label: label, selected: _sort == k, onTap: () => setState(() => _sort = k)),
            ]),
          ),
        ),

        SliverPadding(
          padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
          sliver: SliverList.separated(
            itemCount: shown.length,
            separatorBuilder: (_, __) => const SizedBox(height: 8),
            itemBuilder: (_, i) {
              final p = shown[i];
              final best = p.price != null && p.price == low;
              final diff = (p.price != null && low != null && p.price! > low) ? p.price! - low : null;
              final ratio = (p.price != null && high != null && low != null && high > low)
                  ? (p.price! - low) / (high - low)
                  : 0.0;
              return Material(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius: BorderRadius.circular(14),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => openExternalLink(context, p.productUrl,
                      onOpened: p.isAutoDeal ? () { Repo.trackAutoDealClick(p.id); } : null),
                  child: Container(
                    decoration: best
                        ? BoxDecoration(
                            border: Border.all(color: AppColors.fresh, width: 2), borderRadius: BorderRadius.circular(14))
                        : null,
                    padding: const EdgeInsets.all(10),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Stack(children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFF1F3F5)),
                            width: 78,
                            height: 78,
                            child: ProductPhoto(p.imageUrl, title: p.title, categoryId: p.categoryId, fit: BoxFit.contain),
                          ),
                        ),
                        if (p.price != null && _sort == 'price_asc')
                          PositionedDirectional(
                            top: 0,
                            start: 0,
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                              decoration: BoxDecoration(
                                color: best ? AppColors.fresh : Colors.black54,
                                borderRadius: const BorderRadiusDirectional.only(
                                  topStart: Radius.circular(10),
                                  bottomEnd: Radius.circular(8),
                                ).resolve(Directionality.of(context)),
                              ),
                              child: Text('${i + 1}',
                                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                            ),
                          ),
                      ]),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13, height: 1.3, fontWeight: FontWeight.w600)),
                          const SizedBox(height: 6),
                          Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            StoreChip(p.source, small: true),
                            if (p.rating != null) StarRating(rating: p.rating!, count: p.reviewsCount, size: 11),
                          ]),
                          const SizedBox(height: 8),
                          Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(
                                  p.price == null ? context.tr('seePriceInStore') : amount(p.price!),
                                  style: TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: p.price == null ? 12 : 16,
                                    color: p.price == null ? Theme.of(context).colorScheme.onSurfaceVariant : (best ? AppColors.fresh : Theme.of(context).colorScheme.onSurface),
                                  ),
                                ),
                                if (p.price != null && low != null && high != null && high > low) ...[
                                  const SizedBox(height: 4),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value: 0.08 + 0.92 * ratio,
                                      minHeight: 5,
                                      backgroundColor: const Color(0xFFE9ECEF),
                                      color: Color.lerp(AppColors.fresh, const Color(0xFFE03131), ratio.toDouble()),
                                    ),
                                  ),
                                ],
                              ]),
                            ),
                            const SizedBox(width: 8),
                            if (best)
                              _Badge(context.tr('cheapest'), AppColors.fresh)
                            else if (diff != null)
                              _Badge('+${amount(diff)}', const Color(0xFFE8590C)),
                          ]),
                        ]),
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Text(context.tr('storeDisclaimer'),
                textAlign: TextAlign.center, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ),
        ),
      ]),
    );
  }
}

class _Stat extends StatelessWidget {
  final String label, value;
  final Color color;
  const _Stat(this.label, this.value, this.color);
  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: TextStyle(color: color, fontSize: 16, fontWeight: FontWeight.w900)),
          ),
        ]),
      );
}

class _Badge extends StatelessWidget {
  final String text;
  final Color color;
  const _Badge(this.text, this.color);
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: 12)),
      );
}

class _StoreTile extends StatelessWidget {
  final String? title;
  final Widget? chip;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;
  const _StoreTile({this.title, this.chip, required this.subtitle, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsetsDirectional.only(end: 8),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: selected ? AppColors.primary : const Color(0xFFE9ECEF), width: selected ? 2 : 1),
            ),
            child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              chip ?? Text(title ?? '', style: const TextStyle(fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(subtitle, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ]),
          ),
        ),
      );
}
