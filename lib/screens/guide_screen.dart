import 'package:flutter/material.dart';

import '../config.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../social.dart';
import '../theme.dart';
import 'community_screen.dart';

/// "مزايا قطعتك": what the app offers, how to use it, live numbers and Q&A (Arabic / English).
class GuideScreen extends StatefulWidget {
  const GuideScreen({super.key});
  @override
  State<GuideScreen> createState() => _GuideScreenState();
}

class _GuideScreenState extends State<GuideScreen> {
  Map<String, dynamic> _f = const {};
  List<Map<String, dynamic>> _db = const [];

  @override
  void initState() {
    super.initState();
    db.rpc('app_facts').then((r) {
      if (mounted && r is Map) setState(() => _f = Map<String, dynamic>.from(r));
    }).catchError((_) {});
    Social.features().then((list) {
      if (mounted) setState(() => _db = list);
    }).catchError((_) {});
  }

  /// {shops}, {coupons}… → live numbers; prices from the app settings.
  String _fill(String t) {
    final fp = AppConfig.featurePrices, sp = AppConfig.storePrices;
    final vals = {
      for (final k in ['shops', 'coupons', 'coupon_stores', 'sections', 'subsections', 'jobs', 'news_sources', 'listings', 'users']) k: _n(k),
      'feature7': '${fp[7]}',
      'feature30': '${fp[30]}',
      'bump': '${AppConfig.bumpPackPrice}',
      'store1': '${sp[1]}',
      'store3': '${sp[3]}',
      'store12': '${sp[12]}',
    };
    return t.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => vals[m[1]] ?? '');
  }

  String _n(String k) {
    final v = (_f[k] as num?)?.toInt();
    if (v == null) return '…';
    // Round big numbers down so "more than" stays true.
    if (v >= 1000) return '${(v ~/ 100) * 100}+';
    if (v >= 100) return '${(v ~/ 10) * 10}+';
    return '$v';
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final fp = AppConfig.featurePrices, sp = AppConfig.storePrices;
    final features = <(String, Map<String, String>)>[
      ('g1', {'n': _n('sections'), 'm': _n('subsections')}),
      ('g2', {'n': _n('shops')}),
      ('g3', {'n': _n('coupons'), 'm': _n('coupon_stores')}),
      ('g4', {'a': '${fp[7]}', 'b': '${fp[30]}'}),
      ('g5', {'p': '${AppConfig.bumpPackPrice}'}),
      ('g6', {'a': '${sp[1]}', 'b': '${sp[3]}', 'c': '${sp[12]}'}),
      ('g7', const {}),
      ('g8', const {}),
      ('g9', const {}),
      ('g10', {'n': _n('jobs')}),
      ('g11', {'n': _n('news_sources')}),
      ('g12', const {}),
      ('g13', const {}),
    ];
    final facts = [
      ('🛍️', 'shops', 'factShops'),
      ('🎟️', 'coupons', 'factCoupons'),
      ('🗂️', 'sections', 'factSections'),
      ('💼', 'jobs', 'factJobs'),
      ('📰', 'news_sources', 'factNews'),
      ('📦', 'listings', 'factListings'),
    ];
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('guideTitle'))),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        Card(
          color: AppColors.primary,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                ClipRRect(borderRadius: BorderRadius.circular(10), child: Image.asset('assets/brand/logo.png', width: 44, height: 44)),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(context.tr('guideTitle'),
                      style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w900)),
                ),
              ]),
              const SizedBox(height: 8),
              Text(context.tr('guideTagline'), style: const TextStyle(color: Colors.white, height: 1.45)),
            ]),
          ),
        ),
        const SizedBox(height: 8),
        Text(context.tr('guideNumbers'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 8),
        GridView.count(
          crossAxisCount: MediaQuery.sizeOf(context).width > 700 ? 6 : 3,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 8,
          crossAxisSpacing: 8,
          childAspectRatio: 1.05,
          children: [
            for (final (emoji, key, label) in facts)
              Container(
                decoration: BoxDecoration(color: cs.surfaceContainerHighest.withValues(alpha: 0.6), borderRadius: BorderRadius.circular(14)),
                padding: const EdgeInsets.all(8),
                child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                  Text(emoji, style: const TextStyle(fontSize: 22)),
                  Text(_n(key), style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w900, color: AppColors.primary)),
                  Text(context.tr(label), textAlign: TextAlign.center, maxLines: 2, style: const TextStyle(fontSize: 11.5)),
                ]),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(context.tr('guideFeatures'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 6),
        for (final f in _db)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              shape: const Border(),
              title: Row(children: [
                Expanded(
                  child: Text('${f['emoji'] ?? '✨'} ${_fill('${context.isAr ? f['title_ar'] : f['title_en']}')}',
                      style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
                if (DateTime.tryParse('${f['created_at']}')?.isAfter(DateTime.now().subtract(const Duration(days: 14))) ?? false)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(color: const Color(0xFF2B8A3E), borderRadius: BorderRadius.circular(10)),
                    child: Text(context.tr('guideNew'), style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.w800)),
                  ),
              ]),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(_fill('${context.isAr ? f['body_ar'] : f['body_en']}'), style: const TextStyle(height: 1.6))],
            ),
          ),
        if (_db.isEmpty)
        for (final (k, args) in features)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              shape: const Border(),
              title: Text(context.tr('${k}t'), style: const TextStyle(fontWeight: FontWeight.w800)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(context.tr('${k}b', args: args), style: const TextStyle(height: 1.6))],
            ),
          ),
        const SizedBox(height: 4),
        OutlinedButton.icon(
          onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CommunityScreen(initialSection: 'qetaatak'))),
          icon: const Icon(Icons.forum_outlined),
          label: Text(context.tr('guideCommunityLink')),
        ),
        const SizedBox(height: 12),
        Text(context.tr('guideFaq'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        const SizedBox(height: 6),
        for (var i = 1; i <= 8; i++)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            child: ExpansionTile(
              shape: const Border(),
              leading: const Icon(Icons.help_outline, color: AppColors.primary),
              title: Text(context.tr('faq${i}q'), style: const TextStyle(fontWeight: FontWeight.w700)),
              childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [Text(context.tr('faq${i}a'), style: const TextStyle(height: 1.6))],
            ),
          ),
        const SizedBox(height: 24),
      ]),
    );
  }
}

/// Home card into the guide.
class GuideHomeCard extends StatelessWidget {
  const GuideHomeCard({super.key});
  @override
  Widget build(BuildContext context) => Card(
        child: ListTile(
          leading: const CircleAvatar(backgroundColor: Color(0xFFFFF4E6), child: Icon(Icons.auto_awesome, color: AppColors.primary)),
          title: Text(context.tr('guideTitle'), style: const TextStyle(fontWeight: FontWeight.w800)),
          subtitle: Text(context.tr('guideTagline'), maxLines: 2, overflow: TextOverflow.ellipsis),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuideScreen())),
        ),
      );
}
