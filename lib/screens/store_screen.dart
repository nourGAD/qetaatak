import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show DateFormat;

import '../config.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../share.dart';

/// Store packages: request a subscription, or edit the store's name and bio when active.
class StoreScreen extends StatefulWidget {
  final Profile profile;
  const StoreScreen({super.key, required this.profile});
  @override
  State<StoreScreen> createState() => _StoreScreenState();
}

class _StoreScreenState extends State<StoreScreen> {
  late final _name = TextEditingController(text: widget.profile.storeName ?? widget.profile.name ?? '');
  late final _bio = TextEditingController(text: widget.profile.storeBio ?? '');
  late final _slug = TextEditingController(text: widget.profile.storeSlug ?? '');
  bool _busy = false;
  late Future<Map<String, dynamic>> _metrics = Repo.myStoreMetrics();

  // Store page: social links, address and map spot.
  static const linkKinds = ['facebook', 'instagram', 'tiktok', 'telegram', 'youtube', 'website'];
  late final Map<String, TextEditingController> _links = {
    for (final k in linkKinds) k: TextEditingController(text: widget.profile.storeLinks[k] ?? ''),
  };
  late final _address = TextEditingController(text: widget.profile.storeAddress ?? '');
  late final _map = TextEditingController(
      text: widget.profile.storeLat == null ? '' : '${widget.profile.storeLat},${widget.profile.storeLng}');

  /// "30.04,31.23" or a Google Maps link (…@30.04,31.23… / ?q=30.04,31.23) → (lat, lng).
  static (double, double)? parseSpot(String v) {
    final m = RegExp(r'(-?\d{1,2}\.\d+)\s*,\s*(-?\d{1,3}\.\d+)').firstMatch(v);
    if (m == null) return null;
    final lat = double.tryParse(m.group(1)!), lng = double.tryParse(m.group(2)!);
    return lat == null || lng == null ? null : (lat, lng);
  }

  Future<void> _savePage() async {
    final spot = _map.text.trim().isEmpty ? null : parseSpot(_map.text);
    if (_map.text.trim().isNotEmpty && spot == null) {
      showSnack(context, context.tr('storeMapBad'));
      return;
    }
    setState(() => _busy = true);
    try {
      await Repo.updateStorePage({for (final e in _links.entries) e.key: e.value.text.trim()}, _address.text, spot?.$1, spot?.$2);
      if (mounted) showSnack(context, context.tr('saved'));
    } catch (e) {
      if (mounted) showSnack(context, context.tr('$e'.contains('bad_link') ? 'storeLinkBad' : 'error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _pageCard() => Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr('storePageTitle'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(context.tr('storePageSub'), style: const TextStyle(fontSize: 12.5)),
            const SizedBox(height: 10),
            for (final k in linkKinds)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: _links[k],
                  keyboardType: TextInputType.url,
                  textDirection: TextDirection.ltr,
                  decoration: InputDecoration(labelText: context.tr('sl_$k'), prefixIcon: Icon(storeLinkIcon(k))),
                ),
              ),
            TextField(
              controller: _address,
              maxLength: 200,
              decoration: InputDecoration(labelText: context.tr('storeShopAddress'), prefixIcon: const Icon(Icons.place_outlined)),
            ),
            TextField(
              controller: _map,
              textDirection: TextDirection.ltr,
              decoration: InputDecoration(
                labelText: context.tr('storeMap'),
                helperText: context.tr('storeMapHint'),
                helperMaxLines: 2,
                prefixIcon: const Icon(Icons.map_outlined),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
              onPressed: _busy ? null : _savePage,
              child: Text(context.tr('save')),
            ),
          ]),
        ),
      );

  @override
  void dispose() {
    for (final c in _links.values) {
      c.dispose();
    }
    _address.dispose();
    _map.dispose();
    _name.dispose();
    _bio.dispose();
    super.dispose();
  }

  // Launch period: the store opens at once, free.
  Future<void> _openFree() async {
    if (_name.text.trim().length < 2) {
      showSnack(context, context.tr('storeNameRequired'));
      return;
    }
    setState(() => _busy = true);
    try {
      await Repo.openFreeStore(_name.text.trim());
      final p = await Repo.myProfile();
      if (!mounted) return;
      showSnack(context, context.tr('storeOpenedFree'));
      if (p != null) {
        Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => StoreScreen(profile: p)));
      }
    } catch (e) {
      if (mounted) showSnack(context, context.tr('$e'.contains('store_trial_used') ? 'storeTrialUsed' : 'error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _qrCard(Profile p) {
    final link = p.storeSlug != null ? storeLink(p.storeSlug!) : sellerLink(p.id);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            color: Colors.white,
            child: QrImageView(data: link, size: 110, padding: EdgeInsets.zero, backgroundColor: Colors.white),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('storeQrTitle'), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(context.tr('storeQrSub'), style: const TextStyle(fontSize: 12.5)),
              const SizedBox(height: 4),
              SelectableText(link, style: const TextStyle(fontSize: 12), textDirection: TextDirection.ltr),
              const SizedBox(height: 8),
              FilledButton.icon(
                style: FilledButton.styleFrom(minimumSize: const Size(0, 38)),
                onPressed: () => shareLink(context, link, _name.text.trim().isEmpty ? context.tr('myStore') : _name.text.trim()),
                icon: const Icon(Icons.share, size: 18),
                label: Text(context.tr('storeShare')),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Future<void> _saveInfo() async {
    setState(() => _busy = true);
    try {
      await Repo.updateStoreInfo(_name.text, _bio.text);
      if (_slug.text.trim() != (widget.profile.storeSlug ?? '')) await Repo.setStoreSlug(_slug.text);
      if (mounted) showSnack(context, context.tr('saved'));
    } catch (e) {
      final m = '$e';
      if (mounted) {
        showSnack(context, context.tr(m.contains('taken') ? 'slugTaken' : m.contains('bad_slug') ? 'slugBad' : 'error'));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    final active = p.isStore;
    final until = p.storeUntil == null ? null : westernDigits(DateFormat.yMMMd(context.isAr ? 'ar' : 'en').format(p.storeUntil!.toLocal()));

    return Scaffold(
      appBar: AppBar(title: Text(context.tr(active ? 'myStore' : 'becomeStore'))),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: const Color(0xFF2B8A3E).withValues(alpha: 0.08),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              const Icon(Icons.storefront, color: Color(0xFF2B8A3E)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(context.tr(active ? 'storeActive' : 'storeWhy'),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              ),
            ]),
            const SizedBox(height: 10),
            if (active && until != null)
              Text(context.tr('storeUntil', args: {'d': until}))
            else
              for (final k in ['storeBenefit1', 'storeBenefit2', 'storeBenefit3', 'storeBenefit4'])
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.check_circle, size: 18, color: Color(0xFF2B8A3E)),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(context.tr(k, args: {'n': '${AppConfig.freeListingLimit}'}),
                          style: const TextStyle(height: 1.4)),
                    ),
                  ]),
                ),
          ]),
        ),
        if (active) ...[
          const SizedBox(height: 16),
          Row(children: [
            Expanded(child: Text(context.tr('storePerformance'), style: Theme.of(context).textTheme.titleMedium)),
            IconButton(tooltip: context.tr('refresh'), icon: const Icon(Icons.refresh),
              onPressed: () => setState(() => _metrics = Repo.myStoreMetrics())),
          ]),
          Text(context.tr('storePerformanceHint'), style: Theme.of(context).textTheme.bodySmall),
          FutureBuilder<Map<String, dynamic>>(
            future: _metrics,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) return const LinearProgressIndicator();
              if (snapshot.hasError) return Text(context.tr('error'));
              final m = snapshot.data ?? {};
              return Card(child: Column(children: [
                for (final (key, label, icon) in [
                  ('views', 'storeViews', Icons.visibility_outlined),
                  ('active', 'storeActiveListings', Icons.inventory_2_outlined),
                  ('sold', 'storeSoldListings', Icons.check_circle_outline),
                  ('pending', 'storePendingListings', Icons.pending_actions),
                  ('featured', 'storeFeaturedListings', Icons.star_outline),
                ])
                  ListTile(dense: true, leading: Icon(icon), title: Text(context.tr(label)),
                    trailing: Text(formatNumber((m[key] as num?) ?? 0),
                      style: Theme.of(context).textTheme.titleMedium)),
              ]));
            },
          ),
        ],
        const SizedBox(height: 16),
        TextField(
          controller: _name,
          maxLength: 60,
          decoration: InputDecoration(labelText: context.tr('storeName')),
        ),
        if (active) ...[
          const SizedBox(height: 8),
          TextField(
            controller: _bio,
            maxLines: 4,
            maxLength: 300,
            decoration: InputDecoration(labelText: context.tr('storeBio'), alignLabelWithHint: true),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _slug,
            maxLength: 30,
            decoration: InputDecoration(
              labelText: context.tr('storeAddress'),
              prefixText: 'qetaatak.com/store/',
              helperText: context.tr('storeAddressHint'),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _busy ? null : _saveInfo, child: Text(context.tr('saveChanges'))),
          const SizedBox(height: 24),
        ],
        // Launch period: everything is free — no packages to pay for.
        if (active) ...[
          _qrCard(p),
          const SizedBox(height: 8),
          _pageCard(),
          const SizedBox(height: 8),
          FutureBuilder<int>(
            future: Repo.storeBoostsLeft(),
            builder: (_, snap) => Card(
              child: ListTile(
                leading: const Icon(Icons.star, color: Color(0xFFF59F00)),
                title: Text(context.tr('storeBoostsTitle', args: {'n': '${snap.data ?? 2}'})),
                subtitle: Text(context.tr('storeBoostsSub')),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (p.storeUntil != null) Text(context.tr('storeLifetimeHint'), style: const TextStyle(fontSize: 12.5)),
        ] else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0xFFFFF4E6), borderRadius: BorderRadius.circular(14)),
            child: Text(context.tr('storeFreeLaunch'), style: const TextStyle(height: 1.5)),
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
            onPressed: _busy ? null : _openFree,
            icon: const Icon(Icons.storefront),
            label: Text(context.tr('storeOpenFree')),
          ),
        ],
      ]),
    ).webFrame(maxWidth: 1160);
  }
}
