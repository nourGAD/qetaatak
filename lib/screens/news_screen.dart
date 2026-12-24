import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../external_links.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../widgets.dart';
import 'build_cost_screen.dart';

/// "قطعتك الإخبارية": top news, economy, sports and gold prices — all refreshed automatically.
class NewsScreen extends StatefulWidget {
  final int initialTab;
  const NewsScreen({super.key, this.initialTab = 0});
  @override
  State<NewsScreen> createState() => _NewsScreenState();
}

class _NewsScreenState extends State<NewsScreen> {
  late Future<String> _country = Repo.newsCountry();

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 5,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('newsTitle')),
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: context.tr('newsTop')),
            Tab(text: context.tr('newsGold')),
            Tab(text: context.tr('newsMaterials')),
            Tab(text: context.tr('newsBusiness')),
            Tab(text: context.tr('newsSports')),
          ]),
        ),
        body: FutureBuilder<String>(
          future: _country,
          builder: (context, s) {
            if (!s.hasData) return const LoadingSkeleton();
            final cc = s.data!;
            return TabBarView(children: [
              _NewsList(country: cc, topic: 'top'),
              _GoldTab(country: cc),
              const MaterialsTab(),
              _NewsList(country: cc, topic: 'business'),
              _NewsList(country: cc, topic: 'sports'),
            ]);
          },
        ),
      ),
    );
  }
}

class _NewsList extends StatefulWidget {
  final String country, topic;
  const _NewsList({required this.country, required this.topic});
  @override
  State<_NewsList> createState() => _NewsListState();
}

class _NewsListState extends State<_NewsList> with AutomaticKeepAliveClientMixin {
  late Future<List<Map<String, dynamic>>> _items = Repo.news(widget.country, widget.topic);
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return RefreshIndicator(
      onRefresh: () async {
        await Repo.pullFresh('news_pull');
        final f = Repo.news(widget.country, widget.topic);
        setState(() => _items = f);
        await f;
      },
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _items,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) return const LoadingSkeleton();
          final items = s.data ?? const [];
          if (items.isEmpty) {
            return ListView(children: [Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(context.tr('newsEmpty'))))]);
          }
          return ListView.separated(
            padding: const EdgeInsets.symmetric(vertical: 8),
            itemCount: items.length + 1,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, i) {
              if (i == items.length) {
                return Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(context.tr('newsNote'), textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                );
              }
              final n = items[i];
              final at = DateTime.tryParse('${n['published_at'] ?? ''}')?.toLocal();
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                title: Text('${n['title']}', style: const TextStyle(fontWeight: FontWeight.w700, height: 1.4)),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text([if ((n['source'] ?? '').toString().isNotEmpty) n['source'], if (at != null) context.timeAgo(at)].join(' • ')),
                ),
                trailing: const Icon(Icons.open_in_new, size: 18),
                onTap: () => openExternalLink(context, '${n['url']}'),
              );
            },
          );
        },
      ),
    );
  }
}

class _GoldTab extends StatefulWidget {
  final String country;
  const _GoldTab({required this.country});
  @override
  State<_GoldTab> createState() => _GoldTabState();
}

class _GoldTabState extends State<_GoldTab> {
  late Future<List<Map<String, dynamic>>> _prices = Repo.goldPrices();
  late Future<List<Map<String, dynamic>>> _fx = Repo.fxRates().catchError((_) => <Map<String, dynamic>>[]);

  @override
  Widget build(BuildContext context) {
    final mine = Repo.currencyOf(widget.country);
    return RefreshIndicator(
      onRefresh: () async {
        await Repo.pullFresh('news_pull');
        final f = Repo.goldPrices();
        final x = Repo.fxRates().catchError((_) => <Map<String, dynamic>>[]);
        setState(() {
          _prices = f;
          _fx = x;
        });
        await f;
      },
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _prices,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) return const LoadingSkeleton(count: 2);
          final all = [...?s.data]..sort((a, b) => (a['currency'] == mine ? 0 : 1).compareTo(b['currency'] == mine ? 0 : 1));
          if (all.isEmpty) return ListView(children: [Padding(padding: const EdgeInsets.all(32), child: Center(child: Text(context.tr('newsEmpty'))))]);
          final at = DateTime.tryParse('${all.first['updated_at']}')?.toLocal();
          return ListView(padding: const EdgeInsets.all(12), children: [
            for (final p in all.take(1)) GoldCard(price: p, big: p['currency'] == mine),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: _fx,
              builder: (context, f) => (f.data ?? const []).isEmpty ? const SizedBox.shrink() : FxCard(rates: f.data!, local: mine),
            ),
            for (final p in all.skip(1)) GoldCard(price: p, big: p['currency'] == mine),
            const SizedBox(height: 8),
            Text('${context.tr('goldUpdated')} ${at == null ? '' : context.timeAgo(at)}\n${context.tr('goldNote')}',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
          ]);
        },
      ),
    );
  }
}

class GoldCard extends StatelessWidget {
  final Map<String, dynamic> price;
  final bool big;
  const GoldCard({super.key, required this.price, this.big = false});

  @override
  Widget build(BuildContext context) {
    final cur = '${price['currency']}';
    final fmt = NumberFormat.decimalPattern(context.isAr ? 'ar_EG' : 'en');
    String money(Object? v) => v == null ? '—' : '${fmt.format((v as num).round())} ${context.tr('cur_$cur')}';
    final change = (price['change_pct'] as num?)?.toDouble();
    final up = (change ?? 0) >= 0;
    const gold = Color(0xFFB8860B);
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('🪙', style: TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Expanded(child: Text(context.tr('cur_$cur'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
            if (change != null)
              Text('${up ? '▲' : '▼'} ${change.abs().toStringAsFixed(2)}%',
                  style: TextStyle(color: up ? Colors.green.shade700 : Colors.red.shade700, fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 10),
          Text('${context.tr('gold21')}: ${money(price['k21'])}',
              style: TextStyle(fontSize: big ? 24 : 18, fontWeight: FontWeight.w900, color: gold)),
          const SizedBox(height: 6),
          Wrap(spacing: 16, runSpacing: 4, children: [
            Text('${context.tr('gold24')}: ${money(price['k24'])}'),
            Text('${context.tr('gold18')}: ${money(price['k18'])}'),
            if (cur == 'EGP' && price['k21'] != null) Text('${context.tr('goldPound')}: ${money((price['k21'] as num) * 8)}'),
            Text('${context.tr('goldOunce')}: ${money(price['ounce'])}'),
          ]),
        ]),
      ),
    );
  }
}

/// What 1 dollar, euro, riyal... costs in the visitor's own currency, with the change since yesterday.
class FxCard extends StatelessWidget {
  final List<Map<String, dynamic>> rates;
  final String local;
  const FxCard({super.key, required this.rates, required this.local});

  /// 1 [code] in [local] now and a day ago (null when unknown).
  static (double, double?)? pair(List<Map<String, dynamic>> rates, String code, String local) {
    Map<String, dynamic>? r(String c) => rates.where((x) => x['code'] == c).firstOrNull;
    final a = r(code), b = r(local);
    final an = (a?['per_usd'] as num?)?.toDouble(), bn = (b?['per_usd'] as num?)?.toDouble();
    if (an == null || bn == null || an <= 0) return null;
    final ap = (a?['prev_per_usd'] as num?)?.toDouble(), bp = (b?['prev_per_usd'] as num?)?.toDouble();
    return (bn / an, ap != null && bp != null && ap > 0 ? bp / ap : null);
  }

  static const _order = ['USD', 'EUR', 'GBP', 'SAR', 'AED', 'KWD', 'QAR', 'OMR', 'BHD', 'JOD', 'EGP', 'TRY', 'CNY'];
  static const _flags = {
    'USD': '🇺🇸', 'EUR': '🇪🇺', 'GBP': '🇬🇧', 'SAR': '🇸🇦', 'AED': '🇦🇪', 'KWD': '🇰🇼', 'QAR': '🇶🇦',
    'OMR': '🇴🇲', 'BHD': '🇧🇭', 'JOD': '🇯🇴', 'EGP': '🇪🇬', 'TRY': '🇹🇷', 'CNY': '🇨🇳',
  };

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.decimalPattern(context.isAr ? 'ar_EG' : 'en')..maximumFractionDigits = 2;
    final rows = [
      for (final c in _order)
        if (c != local)
          if (pair(rates, c, local) case final p?) (c, p.$1, p.$2),
    ];
    if (rows.isEmpty) return const SizedBox.shrink();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Text('💱', style: TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Expanded(
              child: Text(context.tr('fxTitle', args: {'c': context.tr('cur_$local')}),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
          ]),
          const SizedBox(height: 6),
          for (final (code, now, before) in rows)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(children: [
                Text(_flags[code] ?? '', style: const TextStyle(fontSize: 18)),
                const SizedBox(width: 8),
                Expanded(child: Text('1 ${context.tr('cur_$code')}', style: const TextStyle(fontWeight: FontWeight.w600))),
                Text('${fmt.format(now)} ${context.tr('cur_$local')}',
                    style: TextStyle(fontWeight: FontWeight.w900, fontSize: code == 'USD' ? 17 : 15)),
                if (before != null && before > 0) ...[
                  const SizedBox(width: 8),
                  SizedBox(
                    width: 58,
                    child: Builder(builder: (_) {
                      final pct = (now - before) / before * 100;
                      final up = pct >= 0;
                      return Text('${up ? '▲' : '▼'} ${pct.abs().toStringAsFixed(2)}%',
                          textAlign: TextAlign.end,
                          style: TextStyle(fontSize: 11, color: pct.abs() < 0.005 ? Colors.grey : up ? Colors.green.shade700 : Colors.red.shade700));
                    }),
                  ),
                ],
              ]),
            ),
          const SizedBox(height: 4),
          Text(context.tr('fxNote'), style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4)),
        ]),
      ),
    );
  }
}

/// Small home card: today's 21k price + a tap into the news.
class NewsHomeCard extends StatefulWidget {
  const NewsHomeCard({super.key});
  @override
  State<NewsHomeCard> createState() => _NewsHomeCardState();
}

class _NewsHomeCardState extends State<NewsHomeCard> {
  late final Future<(Map<String, dynamic>?, Map<String, dynamic>?)> _data = () async {
    final cc = await Repo.newsCountry();
    final r = await Future.wait([Repo.goldPrices(), Repo.news(cc, 'top', limit: 1), Repo.fxRates().catchError((_) => <Map<String, dynamic>>[])]);
    final cur = Repo.currencyOf(cc);
    final gold = r[0].where((p) => p['currency'] == cur).firstOrNull;
    if (gold != null && cur != 'USD') {
      final usd = FxCard.pair(r[2], 'USD', cur);
      if (usd != null) gold['usd'] = usd.$1;
    }
    // Egypt: today's Ezz steel price per ton.
    if (gold != null && cc == 'EG') {
      try {
        final steel = await db.from('material_prices').select('price').eq('key', 'steel_ezz').maybeSingle();
        if (steel?['price'] != null) gold['steel'] = steel!['price'];
      } catch (_) {}
    }
    return (gold, r[1].firstOrNull);
  }();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<(Map<String, dynamic>?, Map<String, dynamic>?)>(
      future: _data,
      builder: (context, s) {
        final (gold, top) = s.data ?? (null, null);
        final fmt = NumberFormat.decimalPattern(context.isAr ? 'ar_EG' : 'en');
        final scheme = Theme.of(context).colorScheme;
        return Card(
          margin: const EdgeInsets.symmetric(vertical: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewsScreen())),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(children: [
                CircleAvatar(backgroundColor: scheme.primaryContainer, child: const Icon(Icons.newspaper)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('newsTitle'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (gold != null)
                      Text('🪙 ${context.tr('gold21')}: ${fmt.format((gold['k21'] as num).round())} ${context.tr('cur_${gold['currency']}')}',
                          style: const TextStyle(color: Color(0xFFB8860B), fontWeight: FontWeight.w800)),
                    if (gold?['usd'] != null)
                      Text('💵 ${context.tr('fxDollar')}: ${(gold!['usd'] as double).toStringAsFixed(2)} ${context.tr('cur_${gold['currency']}')}',
                          style: const TextStyle(color: Color(0xFF2B8A3E), fontWeight: FontWeight.w800)),
                    if (gold?['steel'] != null)
                      Text('🏗️ ${context.tr('steelEzzTon')}: ${fmt.format((gold!['steel'] as num).round())} ${context.tr('currency')}',
                          style: const TextStyle(color: Color(0xFF495057), fontWeight: FontWeight.w800)),
                    Text(top == null ? context.tr('newsHomeSub') : '${top['title']}',
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: scheme.onSurfaceVariant)),
                  ]),
                ),
                const Icon(Icons.arrow_forward_ios, size: 16),
              ]),
            ),
          ),
        );
      },
    );
  }
}


/// Building materials prices (steel, cement, bricks) — refreshed on pull; the admin can correct a price.
class MaterialsTab extends StatefulWidget {
  const MaterialsTab({super.key});
  @override
  State<MaterialsTab> createState() => _MaterialsTabState();
}

class _MaterialsTabState extends State<MaterialsTab> with AutomaticKeepAliveClientMixin {
  late Future<List<Map<String, dynamic>>> _rows = _fetch();
  bool _admin = false;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    Repo.myProfile().then((p) {
      if (mounted) setState(() => _admin = p?.isAdmin ?? false);
    }).catchError((_) {});
    // First open with no prices yet: fetch them once.
    _rows.then((r) {
      if (r.every((x) => x['price'] == null)) _refresh();
    });
  }

  Future<List<Map<String, dynamic>>> _fetch() async =>
      List<Map<String, dynamic>>.from(await db.from('material_prices').select().order('key'));

  Future<void> _refresh() async {
    try {
      await db.functions.invoke('global-search', body: {'kind': 'materials_pull'});
    } catch (_) {}
    final f = _fetch();
    if (mounted) setState(() => _rows = f);
    await f;
  }

  Future<void> _edit(Map<String, dynamic> r) async {
    final c = TextEditingController(text: r['price'] == null ? '' : '${(r['price'] as num).round()}');
    final v = await showDialog<num>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('${r[context.isAr ? 'name_ar' : 'name_en']}'),
        content: TextField(controller: c, keyboardType: TextInputType.number, decoration: InputDecoration(suffixText: ctx.tr('currency'))),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, num.tryParse(c.text.trim())), child: Text(ctx.tr('save'))),
        ],
      ),
    );
    if (v == null) return;
    await db.rpc('admin_set_material_price', params: {'p_key': r['key'], 'p_price': v});
    final f = _fetch();
    if (mounted) setState(() => _rows = f);
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final fmt = NumberFormat.decimalPattern(context.isAr ? 'ar_EG' : 'en');
    return RefreshIndicator(
      onRefresh: _refresh,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _rows,
        builder: (context, s) {
          if (!s.hasData) return const LoadingSkeleton();
          final rows = s.data!;
          Widget group(String prefix, String title) {
            final g = rows.where((r) => '${r['key']}'.startsWith(prefix)).toList();
            if (g.isEmpty) return const SizedBox.shrink();
            return Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 6),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(title, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                  const SizedBox(height: 4),
                  for (final r in g)
                    InkWell(
                      onLongPress: _admin ? () => _edit(r) : null,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 7),
                        child: Row(children: [
                          Expanded(child: Text('${r[context.isAr ? 'name_ar' : 'name_en']}', style: const TextStyle(fontWeight: FontWeight.w600))),
                          Text(
                            r['price'] == null
                                ? '—'
                                : '${fmt.format((r['price'] as num).round())} ${context.tr('currency')}/${context.tr(r['unit'] == 'ton' ? 'unitTon' : 'unitThousand')}',
                            style: const TextStyle(fontWeight: FontWeight.w900),
                          ),
                          if (r['price'] != null && r['prev_price'] != null) ...[
                            const SizedBox(width: 6),
                            Builder(builder: (_) {
                              final d = (r['price'] as num) - (r['prev_price'] as num);
                              if (d == 0) return const SizedBox.shrink();
                              return Text(d > 0 ? '▲${fmt.format(d.round())}' : '▼${fmt.format(-d.round())}',
                                  style: TextStyle(fontSize: 11, color: d > 0 ? Colors.red.shade700 : Colors.green.shade700));
                            }),
                          ],
                        ]),
                      ),
                    ),
                ]),
              ),
            );
          }

          final dates = rows.map((r) => DateTime.tryParse('${r['updated_at']}')).whereType<DateTime>().toList()..sort();
          return ListView(padding: const EdgeInsets.all(12), children: [
            Card(
              color: const Color(0xFFFFF4E6),
              child: ListTile(
                leading: const Text('🧮', style: TextStyle(fontSize: 26)),
                title: Text(context.tr('calcTitle'), style: const TextStyle(fontWeight: FontWeight.w800)),
                subtitle: Text(context.tr('calcSub')),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const BuildCostScreen())),
              ),
            ),
            group('steel_', '🏗️ ${context.tr('matSteel')}'),
            group('cement_', '🧱 ${context.tr('matCement')}'),
            group('bricks_', '🧱 ${context.tr('matOther')}'),
            if (rows.every((r) => r['price'] == null))
              Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('matEmpty'), textAlign: TextAlign.center)),
            Text(
              '${context.tr('matNote')}${dates.isEmpty ? '' : ' · ${context.timeAgo(dates.last)}'}',
              style: TextStyle(fontSize: 11.5, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.4),
            ),
          ]);
        },
      ),
    );
  }
}
