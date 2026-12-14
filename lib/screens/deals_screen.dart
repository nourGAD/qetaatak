import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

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
  const DealsScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: Text('🏷️ ${context.tr('deals')}'),
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: context.tr('coupons')),
              Tab(text: context.tr('storeOffers')),
              Tab(text: context.tr('offersHere')),
            ]),
          ),
          body: const Column(children: [
            PageBanners(skip: {'deals'}),
            Expanded(child: TabBarView(children: [_Coupons(), _StoreDeals(), _LocalOffers()])),
          ]),
        ).webFrame(maxWidth: 1160),
      );
}

// ---------------------------------------------------------------- coupons

class _Coupons extends StatefulWidget {
  const _Coupons();
  @override
  State<_Coupons> createState() => _CouponsState();
}

class _CouponsState extends State<_Coupons> {
  String _query = '';
  bool _codesOnly = false;
  late Future<(List<Coupon>, bool)> _future = _load();

  Future<(List<Coupon>, bool)> _load() async {
    final list = await Repo.coupons();
    final admin = list.isEmpty && ((await Repo.myProfile().catchError((_) => null))?.isAdmin ?? false);
    return (list, admin);
  }

  Future<void> _reload() async {
    setState(() => _future = _load());
    try { await _future; } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<(List<Coupon>, bool)>(
    future: _future,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      if (s.hasError) return EmptyState(icon: Icons.error_outline, text: context.tr('error'),
        action: OutlinedButton(onPressed: _reload, child: Text(context.tr('retry'))));
      final (list, admin) = s.data ?? (const <Coupon>[], false);
      if (list.isEmpty) {
        return EmptyState(icon: Icons.confirmation_number_outlined,
          text: context.tr(admin ? 'noCouponsAdmin' : 'noCoupons'),
          action: admin
            ? FilledButton.icon(onPressed: () async {
                await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AdminScreen(initialTab: 8)));
                if (mounted) await _reload();
              }, icon: const Icon(Icons.add), label: Text(context.tr('addCoupon')))
            : OutlinedButton(onPressed: _reload, child: Text(context.tr('retry'))));
      }
      final filtered = list.where((c) =>
        (!_codesOnly || (c.code?.isNotEmpty ?? false)) &&
        '${c.store} ${c.title} ${c.code ?? ''}'.toLowerCase().contains(_query)).toList();
      return Column(children: [
        Padding(padding: const EdgeInsets.fromLTRB(12, 8, 12, 4), child: TextField(
          onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
          decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: context.tr('couponSearch')),
        )),
        Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Align(alignment: AlignmentDirectional.centerStart,
            child: FilterChip(label: Text(context.tr('couponCodesOnly')), selected: _codesOnly,
              onSelected: (v) => setState(() => _codesOnly = v)))),
        Expanded(child: RefreshIndicator(onRefresh: _reload, child: ListView.builder(
          physics: const AlwaysScrollableScrollPhysics(), padding: const EdgeInsets.all(12),
          itemCount: filtered.isEmpty ? 1 : filtered.length,
          itemBuilder: (_, i) => filtered.isEmpty
            ? EmptyState(icon: Icons.search_off, text: context.tr('couponNoMatches'))
            : CouponCard(filtered[i]),
        ))),
      ]);
    },
  );
}

class CouponCard extends StatelessWidget {
  final Coupon c;
  const CouponCard(this.c, {super.key});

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
                Text(c.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (c.expiresAt != null)
                  Text(context.tr('validUntil', args: {'d': MaterialLocalizations.of(context).formatMediumDate(c.expiresAt!.toLocal())}),
                      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
                          Text(c.code!,
                              style: const TextStyle(fontWeight: FontWeight.w900, letterSpacing: 1.2, color: AppColors.primary)),
                          const SizedBox(width: 6),
                          const Icon(Icons.copy, size: 16, color: AppColors.primary),
                        ]),
                      ),
                    ),
                  if (c.url != null && c.url!.isNotEmpty)
                    FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size(0, 36)),
                      onPressed: () {
                        if (c.code == null) Repo.couponUsed(c.id);
                        launchUrl(Uri.parse(c.url!), mode: LaunchMode.externalApplication);
                      },
                      child: Text(context.tr('couponOfferLink')),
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
  const _StoreDeals();
  @override
  State<_StoreDeals> createState() => _StoreDealsState();
}

class _StoreDealsState extends State<_StoreDeals> {
  final _q = TextEditingController();
  List<ExternalProduct> _items = const [];
  bool _loading = true;

  static const _quick = ['dq_offers', 'dq_supermarket', 'dq_restaurants', 'dq_gym', 'dq_salon', 'dq_travel'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  Future<void> _load({bool live = false}) async {
    setState(() => _loading = true);
    final q = _q.text.trim().isEmpty ? context.tr('dq_offers') : _q.text.trim();
    try {
      // Saved offers are free; the sites are asked only when the person taps refresh.
      final list = await Repo.storeDeals(q, live: live);
      if (mounted) setState(() => _items = list);
    } catch (_) {
      if (mounted) setState(() => _items = const []);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) => RefreshIndicator(
        onRefresh: () => _load(),
        child: ListView(padding: const EdgeInsets.all(12), children: [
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
          Text(context.tr('autoDealAffiliateNotice'), style: Theme.of(context).textTheme.bodySmall),
          Text(context.tr('dealsFrom'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_items.isEmpty)
            EmptyState(icon: Icons.local_offer_outlined, text: context.tr('noStoreDealsYet'))
          else
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220, mainAxisExtent: 320, crossAxisSpacing: 10, mainAxisSpacing: 10),
              itemCount: _items.length,
              itemBuilder: (_, i) => StoreProductCard(product: _items[i]),
            ),
        ]),
      );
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
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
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
