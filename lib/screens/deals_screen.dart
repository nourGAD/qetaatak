import 'dart:async';
import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';
import '../external_links.dart';

import '../category_widgets.dart';
import '../compare_sheet.dart';
import '../l10n/strings.dart';
import '../page_banners.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_screen.dart';
import 'edit_listing_screen.dart';
import 'listing_screen.dart';
import 'shell.dart';

/// Offers: promo codes (Amazon & others), offers from Waffarha / supermarkets, and offers stores post here.
class DealsScreen extends StatelessWidget {
  final int initialTab;
  final String? initialStore;
  const DealsScreen({super.key, this.initialTab = 0, this.initialStore});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        initialIndex: initialTab,
        child: Scaffold(
          appBar: AppBar(
            title: Text('🏷️ ${context.tr('deals')}'),
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: context.tr('coupons')),
              Tab(text: context.tr('storeOffers')),
              Tab(text: context.tr('offersHere')),
              Tab(text: context.tr('homeWatchList')),
            ]),
          ),
          body: Column(children: [
            const PageBanners(skip: {'deals'}),
            Expanded(child: TabBarView(children: [_Coupons(initialStore: initialStore), _StoreDeals(initialStore: initialStore), const _LocalOffers(), const _WatchedPrices()])),
          ]),
        ).webFrame(maxWidth: 1160),
      );
}

// ---------------------------------------------------------------- coupons

class _Coupons extends StatefulWidget {
  final String? initialStore;
  const _Coupons({this.initialStore});
  @override
  State<_Coupons> createState() => _CouponsState();
}

class _CouponsState extends State<_Coupons> {
  String _query = '';
  late final TextEditingController _searchController = TextEditingController(text: widget.initialStore ?? '');
  bool _codesOnly = false, _others = false, _installments = false;
  String? _country;
  String _cc = 'EG';

  @override
  void initState() {
    super.initState();
    _query = (widget.initialStore ?? '').toLowerCase();
    Repo.shoppingCountryOverride().then((v) {
      if (mounted) setState(() => _country = v);
    });
  }
  @override
  void dispose() { _searchController.dispose(); super.dispose(); }

  Widget _countryPicker() => Padding(
    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
    child: DropdownButtonFormField<String>(
      initialValue: _country ?? '',
      key: ValueKey(_country),
      isExpanded: true,
      decoration: InputDecoration(labelText: context.tr('shoppingCountry'), prefixIcon: const Icon(Icons.public)),
      items: [
        DropdownMenuItem(value: '', child: Text(context.tr('countryAutomatic'))),
        for (final c in Repo.shoppingCountries)
          DropdownMenuItem(value: c, child: Text(context.tr('shopCountry$c'))),
      ],
      onChanged: (v) async {
        await Repo.setShoppingCountry(v == '' ? null : v);
        if (!mounted) return;
        setState(() => _country = v == '' ? null : v);
        await _reload();
      },
    ),
  );
  late Future<(List<Coupon>, bool)> _future = _load();

  Future<(List<Coupon>, bool)> _load() async {
    final list = await Repo.coupons(everywhere: true);
    _cc = await Repo.couponCountry(); // read by the FutureBuilder when this completes
    final admin = list.isEmpty && ((await Repo.myProfile().catchError((_) => null))?.isAdmin ?? false);
    return (list, admin);
  }

  Future<void> _reload() async {
    await Repo.pullFresh('deals_pull');
    setState(() => _future = _load());
    try { await _future; } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<(List<Coupon>, bool)>(
    future: _future,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) return const LoadingSkeleton();
      if (s.hasError) return EmptyState(icon: Icons.error_outline, text: context.tr('error'),
        action: OutlinedButton(onPressed: _reload, child: Text(context.tr('retry'))));
      final (list, admin) = s.data ?? (const <Coupon>[], false);
      if (list.isEmpty) {
        return Column(children: [_countryPicker(), Expanded(child: EmptyState(icon: Icons.confirmation_number_outlined,
          text: context.tr(admin ? 'noCouponsAdmin' : 'noCoupons'),
          action: admin
            ? FilledButton.icon(onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen(initialTab: 8)));
                if (mounted) await _reload();
              }, icon: const Icon(Icons.add), label: Text(context.tr('addCoupon')))
            : OutlinedButton(onPressed: _reload, child: Text(context.tr('retry')))))]);
      }
      final here = list.where((c) => c.worksIn(_cc)).toList();
      final others = list.where((c) => !c.worksIn(_cc)).toList();
      final countryName = hasString('shopCountry$_cc') ? context.tr('shopCountry$_cc') : _cc;
      final filtered = (_others ? others : here).where((c) =>
        (!_codesOnly || (c.code?.isNotEmpty ?? false)) && (!_installments || c.isInstallment) &&
        '${c.store} ${c.title} ${c.code ?? ''}'.toLowerCase().contains(_query)).toList();
      return Column(children: [
        _countryPicker(),
        Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: TextField(
          controller: _searchController,
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('couponSearch')),
        )),
        // Your country first; every other country's codes one tap away.
        Padding(padding: const EdgeInsets.fromLTRB(12, 6, 12, 0), child: SizedBox(width: double.infinity,
          child: SegmentedButton<bool>(
            segments: [
              ButtonSegment(value: false, icon: Text(_flag(_cc)),
                label: Text('${context.tr('couponsHere', args: {'c': countryName})} (${here.length})')),
              ButtonSegment(value: true, icon: const Icon(Icons.public, size: 18),
                label: Text('${context.tr('couponsOther')} (${others.length})')),
            ],
            selected: {_others},
            showSelectedIcon: false,
            onSelectionChanged: (v) => setState(() => _others = v.first),
          ))),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Align(alignment: AlignmentDirectional.centerStart,
            child: Wrap(spacing: 8, children: [
              FilterChip(label: Text(context.tr('couponCodesOnly')), selected: _codesOnly,
                onSelected: (v) => setState(() => _codesOnly = v)),
              FilterChip(avatar: const Icon(Icons.account_balance_outlined, size: 16),
                label: Text(context.tr('bankInstallments')), selected: _installments,
                onSelected: (v) => setState(() => _installments = v)),
            ]))),
        if (_others) Padding(padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(context.tr('couponsOtherNote'), style: Theme.of(context).textTheme.bodySmall)),
        Expanded(child: RefreshIndicator(onRefresh: _reload, child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12),
          itemCount: filtered.isEmpty ? 1 : filtered.length,
          itemBuilder: (_, i) => filtered.isEmpty
            ? EmptyState(icon: Icons.search_off, text: context.tr('couponNoMatches'))
            : _others
              ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Padding(padding: const EdgeInsetsDirectional.only(start: 6, top: 4, bottom: 2),
                    child: Text(_countriesLabel(filtered[i].countries.where(filtered[i].worksIn).toList()), style: Theme.of(context).textTheme.labelMedium)),
                  CouponCard(filtered[i]),
                ])
              : CouponCard(filtered[i]),
        ))),
      ]);
    },
  );
}

/// A responsive newest-first coupon rail, with manual pause and swipe/arrow controls.
class CouponCarousel extends StatefulWidget {
  final List<Coupon> coupons;
  const CouponCarousel({super.key, required this.coupons});

  @override
  State<CouponCarousel> createState() => _CouponCarouselState();
}

class _CouponCarouselState extends State<CouponCarousel> with WidgetsBindingObserver {
  final _controller = ScrollController();
  Timer? _timer;
  bool _paused = false, _hover = false, _active = true;
  double _step = 300;
  DateTime _lastInteraction = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted || !_active || _paused || _hover || MediaQuery.disableAnimationsOf(context)
          || DateTime.now().difference(_lastInteraction) < const Duration(seconds: 7)
          || !_controller.hasClients || _controller.position.isScrollingNotifier.value) return;
      _move(1, automatic: true);
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _active = state == AppLifecycleState.resumed;
  }

  @override
  void didUpdateWidget(covariant CouponCarousel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.coupons.isNotEmpty && widget.coupons.isNotEmpty &&
        oldWidget.coupons.first.id != widget.coupons.first.id) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _controller.hasClients) _controller.jumpTo(0);
      });
    }
  }

  void _move(int direction, {bool automatic = false}) {
    if (!_controller.hasClients) return;
    if (!automatic) _lastInteraction = DateTime.now();
    final position = _controller.position;
    final max = position.maxScrollExtent;
    if (max <= 1) return;
    final current = position.pixels;
    final target = direction > 0 && current >= max - 1 ? 0.0 :
      direction < 0 && current <= 1 ? max : (current + direction * _step).clamp(0.0, max).toDouble();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.jumpTo(target);
    } else {
      _controller.animateTo(target, duration: const Duration(milliseconds: 450), curve: Curves.easeInOut);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, bounds) {
    final width = bounds.maxWidth;
    final cardWidth = width >= 960 ? (width - 24) / 3 :
      width >= 620 ? (width - 12) / 2 : (width - 22).clamp(0.0, 380.0).toDouble();
    _step = cardWidth + 12;
    final canScroll = cardWidth * widget.coupons.length + 12 * (widget.coupons.length - 1) > width + 1;
    final rtl = Directionality.of(context) == TextDirection.rtl;
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    final textScale = MediaQuery.textScalerOf(context).scale(1);
    return Column(children: [
      if (canScroll) Row(mainAxisAlignment: MainAxisAlignment.end, children: [
        IconButton(tooltip: context.tr('couponPrevious'), onPressed: () => _move(-1),
          icon: Icon(rtl ? Icons.chevron_right : Icons.chevron_left)),
        if (!reducedMotion)
          IconButton(tooltip: context.tr(_paused ? 'webResume' : 'webPause'),
            onPressed: () => setState(() => _paused = !_paused),
            icon: Icon(_paused ? Icons.play_arrow : Icons.pause)),
        IconButton(tooltip: context.tr('couponNext'), onPressed: () => _move(1),
          icon: Icon(rtl ? Icons.chevron_left : Icons.chevron_right)),
      ]),
      MouseRegion(onEnter: (_) => _hover = true, onExit: (_) => _hover = false,
        child: NotificationListener<ScrollNotification>(
          onNotification: (n) {
            if (n is ScrollStartNotification && n.dragDetails != null) _lastInteraction = DateTime.now();
            return false;
          },
          child: SizedBox(height: 162.0 + (textScale - 1).clamp(0.0, 3.0).toDouble() * 96,
            child: ListView.separated(controller: _controller, scrollDirection: Axis.horizontal,
              itemCount: widget.coupons.length, separatorBuilder: (_, _) => const SizedBox(width: 12),
              itemBuilder: (_, i) => SizedBox(width: cardWidth,
                child: _CouponTicket(coupon: widget.coupons[i])))),
        )),
    ]);
  });
}

class _CouponTicket extends StatelessWidget {
  final Coupon coupon;
  const _CouponTicket({required this.coupon});

  @override
  Widget build(BuildContext context) {
    final c = coupon;
    final scheme = Theme.of(context).colorScheme;
    final (bg, fg) = storeColors(c.store);
    final code = c.code?.trim() ?? '';
    final hasLink = c.url != null && safeExternalUri(c.url!) != null;
    return DecoratedBox(decoration: BoxDecoration(
      color: scheme.surfaceContainer, borderRadius: BorderRadius.circular(16),
      border: Border.all(color: scheme.outlineVariant)),
      child: Padding(padding: const EdgeInsets.all(12), child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Flexible(child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(8)),
              child: Text(c.store, maxLines: 1, overflow: TextOverflow.ellipsis,
                style: TextStyle(color: fg, fontWeight: FontWeight.w800)))),
            const Spacer(),
            if (c.expiresAt != null) Flexible(child: Text(MaterialLocalizations.of(context).formatShortDate(c.expiresAt!.toLocal()),
              maxLines: 1, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.labelSmall)),
          ]),
          const SizedBox(height: 8),
          Expanded(child: Text(c.title.split('\n')[context.isAr || !c.title.contains('\n') ? 0 : 1],
            maxLines: 3, overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800))),
          Row(children: [
            if (code.isNotEmpty) Expanded(child: OutlinedButton(
              style: OutlinedButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                Repo.couponUsed(c.id);
                if (context.mounted) showSnack(context, context.tr('codeCopied'));
              },
              child: Row(children: [
                Expanded(child: Text(code, maxLines: 1, overflow: TextOverflow.ellipsis,
                  textDirection: TextDirection.ltr, style: const TextStyle(fontWeight: FontWeight.w900))),
                const Icon(Icons.copy, size: 17),
              ]),
            )),
            if (code.isNotEmpty && hasLink) const SizedBox(width: 8),
            if (hasLink) Expanded(child: FilledButton(
              style: FilledButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)),
              onPressed: () => openExternalLink(context, c.url!, onOpened: () {
                if (code.isEmpty) Repo.couponUsed(c.id);
              }),
              child: Text(context.tr('couponOfferLink'), maxLines: 1, overflow: TextOverflow.ellipsis),
            )),
          ]),
        ],
      )),
    );
  }
}

class CouponCard extends StatelessWidget {
  final Coupon c;
  final bool compact;
  const CouponCard(this.c, {super.key, this.compact = false});

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = storeColors(c.store);
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 84,
            color: bg,
            alignment: Alignment.center,
            padding: const EdgeInsets.all(6),
            child: Text(c.store,
                textAlign: TextAlign.center, style: TextStyle(color: fg, fontWeight: FontWeight.w900, fontSize: 13)),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.title, maxLines: compact ? 2 : null, overflow: compact ? TextOverflow.ellipsis : null, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (!compact && c.expiresAt != null)
                  Text(context.tr('validUntil', args: {'d': MaterialLocalizations.of(context).formatMediumDate(c.expiresAt!.toLocal())}),
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                if (!compact)
                  Text(c.verifiedAt == null ? context.tr('couponNotVerified') :
                    context.tr('couponCheckedAt', args: {'d': MaterialLocalizations.of(context).formatMediumDate(c.verifiedAt!.toLocal())}),
                    style: Theme.of(context).textTheme.bodySmall),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (c.code != null && c.code!.isNotEmpty)
                    InkWell(
                      onTap: () async {
                        await Clipboard.setData(ClipboardData(text: c.code!));
                        Repo.couponUsed(c.id);
                        if (context.mounted) showSnack(context, context.tr('codeCopied'));
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          border: Border.all(color: AppColors.primary, width: 1.5),
                          borderRadius: BorderRadius.circular(8),
                          color: AppColors.primary.withValues(alpha: 0.06),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Flexible(child: Text(c.code!, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2, color: AppColors.primary))),
                          const SizedBox(width: 6),
                          const Icon(Icons.copy, size: 16, color: AppColors.primary),
                        ]),
                      ),
                    ),
                  if (c.url != null && safeExternalUri(c.url!) != null)
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                      onPressed: () {
                        openExternalLink(context, c.url!, onOpened: () { if (c.code == null) Repo.couponUsed(c.id); });
                      },
                      child: Text(context.tr('couponOfferLink')),
                    ),
                  if (!compact)
                    IconButton(
                      tooltip: context.tr('share'),
                      onPressed: () => Share.share([c.store, c.title, if (c.code?.isNotEmpty == true) c.code!,
                        if (c.url != null && safeExternalUri(c.url!) != null) c.url!,
                        'https://qetaatak.com/?view=offers'].join('\n')),
                      icon: const Icon(Icons.share_outlined),
                    ),
                ]),
              ]),
            ),
          ),
        ]),
      ),
    );
  }
}

// ---------------------------------------------------------------- Waffarha / supermarkets

class _StoreDeals extends StatefulWidget {
  final String? initialStore;
  const _StoreDeals({this.initialStore});
  @override
  State<_StoreDeals> createState() => _StoreDealsState();
}

class _StoreDealsState extends State<_StoreDeals> {
  bool? _alerts;
  bool _saving = false;
  Timer? _expiry;
  Future<void> _readAlerts() async {
    if (myId == null) return;
    try {
      final market = await Repo.couponCountry();
      final saved = await db.from('deal_subscriptions').select('market').eq('user_id',myId!).maybeSingle();
      if (mounted && const ['EG','SA','AE','US','GB','KW','QA','JO'].contains(market)) {
        setState(() => _alerts = saved?['market'] == market);
      }
    } catch (_) { /* Keep browsing available during migration. */ }
  }
  Future<void> _toggleAlerts(bool value) async {
    final uid = myId;
    if (uid == null || _saving) return;
    final lang = context.isAr ? 'ar' : 'en';
    setState(() => _saving = true);
    try {
      if (value) {
        await db.from('deal_subscriptions').upsert({'user_id':uid,'market':await Repo.couponCountry(),'lang':lang});
      } else {
        await db.from('deal_subscriptions').delete().eq('user_id',uid);
      }
      if (mounted) setState(() => _alerts = value);
    } catch (_) {
      if (mounted) showSnack(context,context.tr('error'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
  final _q = TextEditingController();
  String? _store;
  List<ExternalProduct> _items = const [], _abroad = const [];
  bool _loading = true, _showAbroad = false;

  static const _quick = ['dq_offers', 'dq_supermarket', 'dq_restaurants', 'dq_gym', 'dq_salon', 'dq_travel'];

  @override
  void initState() {
    super.initState();
    _store = widget.initialStore;
    _readAlerts();
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _load(); });
  }

  @override
  void dispose() {
    _expiry?.cancel();
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool live = false}) async {
    setState(() => _loading = true);
    final q = _q.text.trim().isEmpty ? context.tr('dq_offers') : _q.text.trim();
    try {
      // Saved offers are free; the sites are asked only when the person taps refresh.
      final (list, abroad) = await Repo.storeDealsSplit(q, live: live);
      if (!mounted) return;
      _abroad = abroad;
      _expiry?.cancel();
      final times = list.map((p)=>p.dealExpiry).whereType<DateTime>().where((d)=>d.isAfter(DateTime.now())).toList()..sort();
      if (times.isNotEmpty) {
        _expiry = Timer(times.first.difference(DateTime.now()) + const Duration(seconds:1), () { if(mounted) _load(); });
      }
      setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final shown = (_showAbroad ? _abroad : _items)
        .where((p) => !p.expired && (_store == null || p.source.toLowerCase() == _store!.toLowerCase())).toList();
    return RefreshIndicator(
        onRefresh: () async {
          await Repo.pullFresh('deals_pull');
          await _load();
        },
        child: ListView(padding: const EdgeInsets.all(12), children: [
          if (myId != null) const _DealReport(),
          if (_alerts != null) SwitchListTile.adaptive(
            title: Text(context.tr('dealBell')), value: _alerts!, onChanged: _saving ? null : _toggleAlerts),
          if (_store != null) Align(alignment: AlignmentDirectional.centerStart,
            child: InputChip(label: Text(context.tr('homeStoreFilter', args: {'store': _store!})),
              onDeleted: () => setState(() => _store = null))),
          TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.tr('dealsHint'),
              prefixIcon: const Icon(Icons.search),
            ),
            onSubmitted: (_) => _load(),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: _loading ? null : () => _load(live: true),
            icon: const Icon(Icons.refresh),
            label: Text(context.tr('refreshFromSites')),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 38,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: _quick.length,
              separatorBuilder: (_, __) => const SizedBox(width: 8),
              itemBuilder: (_, i) => Pill(
                label: context.tr(_quick[i]),
                selected: _q.text == context.tr(_quick[i]),
                onTap: () {
                  _q.text = context.tr(_quick[i]);
                  _load();
                },
              ),
            ),
          ),
          const SizedBox(height: 6),
          if (_abroad.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 6), child: SizedBox(width: double.infinity,
            child: SegmentedButton<bool>(
              segments: [
                ButtonSegment(value: false, icon: const Icon(Icons.home_outlined, size: 18), label: Text('${context.tr('dealsYourCountry')} (${_items.length})')),
                ButtonSegment(value: true, icon: const Icon(Icons.public, size: 18), label: Text('${context.tr('couponsOther')} (${_abroad.length})')),
              ],
              selected: {_showAbroad}, showSelectedIcon: false,
              onSelectionChanged: (v) => setState(() => _showAbroad = v.first),
            ))),
          Text(context.tr('autoDealAffiliateNotice'), style: Theme.of(context).textTheme.bodySmall),
          Text(context.tr('dealsFrom'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (shown.isEmpty)
            EmptyState(icon: Icons.local_offer_outlined, text: context.tr('noStoreDealsYet'))
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220, mainAxisExtent: 365, crossAxisSpacing: 10, mainAxisSpacing: 10),
              itemCount: shown.length,
              itemBuilder: (_, i) => StoreProductCard(product: shown[i]),
            ),
        ]),
      );
  }
}

class _WatchedPrices extends StatefulWidget {
  const _WatchedPrices();
  @override
  State<_WatchedPrices> createState() => _WatchedPricesState();
}
class _WatchedPricesState extends State<_WatchedPrices> {
  late Future<List<ExternalProduct>> _future = Repo.watchedStorePrices();
  Future<void> _reload() async {
    setState(() => _future = Repo.watchedStorePrices());
    try { await _future; } catch (_) {}
  }
  @override
  Widget build(BuildContext context) {
    if (myId == null) return EmptyState(icon: Icons.notifications_outlined, text: context.tr('loginToContinue'),
      action: FilledButton(onPressed: () async { if (await requireAuth(context) && mounted) await _reload(); },
        child: Text(context.tr('login'))));
    return FutureBuilder<List<ExternalProduct>>(future: _future, builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const LoadingSkeleton();
      if (snapshot.hasError) return EmptyState(icon: Icons.error_outline, text: context.tr('error'),
        action: OutlinedButton(onPressed: _reload, child: Text(context.tr('retry'))));
      final items = snapshot.data ?? [];
      return RefreshIndicator(onRefresh: _reload, child: ListView(
        physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12), children: [
          Text(context.tr('homeWatchNote'), style: Theme.of(context).textTheme.bodySmall),
          if (items.isEmpty) Padding(padding: const EdgeInsets.all(16), child: Text(context.tr('homeWatchEmpty'))),
          for (final p in items) Card(child: ListTile(
            leading: const Icon(Icons.notifications_active_outlined),
            title: Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text('${p.source} · ${context.tr('homeLastPrice')}: ${p.price ?? '—'} ${p.currency}'),
            onTap: () => openExternalLink(context, p.productUrl),
            trailing: IconButton(tooltip: context.tr('homeWatchOff'), icon: const Icon(Icons.notifications_off_outlined), onPressed: () async {
              try { await Repo.setStorePriceWatch(p.id, false); if (mounted) await _reload(); }
              catch (_) { if (context.mounted) showSnack(context, context.tr('error')); }
            }),
          )),
        ]));
    });
  }
}

// ---------------------------------------------------------------- offers posted in the app

class _LocalOffers extends StatefulWidget {
  const _LocalOffers();
  @override
  State<_LocalOffers> createState() => _LocalOffersState();
}

class _LocalOffersState extends State<_LocalOffers> {
  late Future<List<Listing>> _future = _load();

  Future<List<Listing>> _load() async {
    await Repo.loadLookups();
    final deals = _dealsCat;
    if (deals == null) return const [];
    return Repo.fetchListings(ListingFilter(categoryId: deals.id));
  }

  Category? get _dealsCat => Repo.topCategories.where((c) => c.nameEn == 'Offers & Deals').firstOrNull;

  Future<void> _post() async {
    if (!await requireAuth(context) || !mounted) return;
    await Navigator.of(context)
        .push(MaterialPageRoute(builder: (_) => EditListingScreen(initialCategoryId: _dealsCat?.id)));
    if (mounted) setState(() => _future = _load());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Listing>>(
        future: _future,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) return const LoadingSkeleton();
          final list = s.data ?? const [];
          if (list.isEmpty) {
            return EmptyState(
              icon: Icons.storefront_outlined,
              text: context.tr('noLocalOffers'),
              action: FilledButton.icon(onPressed: _post, icon: const Icon(Icons.add), label: Text(context.tr('postOffer'))),
            );
          }
          return GridView.builder(
            padding: const EdgeInsets.all(12),
            gridDelegate: listingGridDelegate,
            itemCount: list.length,
            itemBuilder: (_, i) => ListingCard(
              listing: list[i],
              onTap: () =>
                  Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: list[i].id))),
            ),
          );
        },
      );
}

/// 🇪🇬 from "EG".
String _flag(String cc) => cc.length == 2
    ? String.fromCharCodes(cc.toUpperCase().codeUnits.map((c) => 0x1F1E6 + c - 65))
    : '🌍';

String _countriesLabel(List<String> countries) {
  if (countries.isEmpty) return '🌍';
  final shown = countries.take(6).map(_flag).join(' ');
  return countries.length > 6 ? '$shown +${countries.length - 6}' : shown;
}

class _DealReport extends StatefulWidget {
  const _DealReport();
  @override
  State<_DealReport> createState() => _DealReportState();
}

class _DealReportState extends State<_DealReport> {
  late final Future<bool> admin = Repo.myProfile().then((p) => p?.isAdmin ?? false);
  Future<Map<String,dynamic>> _report() async {
    final stats = await Repo.adminAutoDeals();
    final breakdown = await db.rpc('admin_deal_breakdown') as Map;
    return {...stats,...breakdown.cast<String,dynamic>()};
  }
  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(future: admin,builder:(context,auth) {
    if (auth.data != true) return const SizedBox.shrink();
    return FutureBuilder<Map<String,dynamic>>(future:_report(),builder:(context,s) {
      if (s.hasError) return Text(context.tr('error'));
      final stats = s.data;
      if (stats == null) return const LinearProgressIndicator();
      final sources = (stats['sources'] as List).cast<Map>();
      return Column(children:[
        if (sources.any((source) => source['enabled'] == true && source['configured'] == true &&
          (source['last_status']=='error' || (DateTime.tryParse('${source['last_run']}')?.isBefore(DateTime.now().subtract(const Duration(hours:7))) ?? true))))
          ListTile(leading: const Icon(Icons.warning_amber,color:Colors.orange),title: Text(context.tr('dealSyncWarning'))),
        for (final group in ['stores','products'])
          ExpansionTile(title:Text(context.tr(group=='stores'?'dealStoreStats':'dealItemStats')),children:[
            if ((stats[group] as List).isEmpty) const ListTile(title:Text('0')),
            for (final row in (stats[group] as List).cast<Map>())
              ListTile(title: Text('${row['source']}'),subtitle:group=='products'?Text('${row['title']}'):null,
                trailing: Text('${row['clicks']}')),
          ]),
      ]);
    });
  });
}
