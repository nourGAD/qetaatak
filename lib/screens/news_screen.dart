import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../external_links.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../widgets.dart';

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
      length: 4,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          title: Text(context.tr('newsTitle')),
          bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
            Tab(text: context.tr('newsTop')),
            Tab(text: context.tr('newsGold')),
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

  @override
  Widget build(BuildContext context) {
    final mine = Repo.currencyOf(widget.country);
    return RefreshIndicator(
      onRefresh: () async {
        await Repo.pullFresh('news_pull');
        final f = Repo.goldPrices();
        setState(() => _prices = f);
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
            for (final p in all) GoldCard(price: p, big: p['currency'] == mine),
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

/// Small home card: today's 21k price + a tap into the news.
class NewsHomeCard extends StatefulWidget {
  const NewsHomeCard({super.key});
  @override
  State<NewsHomeCard> createState() => _NewsHomeCardState();
}

class _NewsHomeCardState extends State<NewsHomeCard> {
  late final Future<(Map<String, dynamic>?, Map<String, dynamic>?)> _data = () async {
    final cc = await Repo.newsCountry();
    final r = await Future.wait([Repo.goldPrices(), Repo.news(cc, 'top', limit: 1)]);
    final cur = Repo.currencyOf(cc);
    final gold = r[0].where((p) => p['currency'] == cur).firstOrNull;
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
