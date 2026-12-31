import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../ads.dart';
import '../category_widgets.dart';
import '../details.dart';
import '../ride_apps.dart';
import '../listing_actions.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../our_apps.dart';
import '../price_insight.dart';
import 'community_screen.dart' show VideoBox;
import '../repo.dart';
import '../auction.dart';
import '../calls.dart';
import '../share.dart';
import '../share_card.dart';
import '../theme.dart';
import '../widgets.dart';
import 'applicants_screen.dart';
import 'chat_screen.dart';
import 'edit_listing_screen.dart';
import 'points_screen.dart';
import 'seller_screen.dart';
import 'shell.dart';

class ListingScreen extends StatefulWidget {
  final int listingId;
  const ListingScreen({super.key, required this.listingId});
  @override
  State<ListingScreen> createState() => _ListingScreenState();
}

class _ListingScreenState extends State<ListingScreen> {
  Listing? _l;
  Object? _error;
  bool _fav = false;
  int _photo = 0;
  bool _opening = false;
  bool _admin = false;
  List<Listing> _similar = const [];

  @override
  void initState() {
    super.initState();
    _load();
    // Natural break for a capped interstitial (Android only, no-op on web).
    Ads.maybeShowInterstitial();
    Repo.trackView(widget.listingId);
    Repo.amAdmin().then((a) {
      if (mounted && a) setState(() => _admin = true);
    });
  }

  Future<void> _load() async {
    try {
      final l = await Repo.fetchListing(widget.listingId);
      final favs = await Repo.favoriteIds();
      if (!mounted) return;
      setState(() {
        _l = l;
        _fav = favs.contains(l.id);
        _error = null;
      });
      Repo.loadLookups().then((_) => Repo.similarListings(l)).then((s) {
        if (mounted) setState(() => _similar = s);
      }).catchError((_) {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _menu(String v) async {
    final l = _l!;
    switch (v) {
      case 'report':
        _report();
      case 'edit':
        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditListingScreen(listingId: l.id)));
        _load();
      case 'status':
        if (await ListingActions.changeStatus(context, l)) _load();
      case 'feature':
        await ListingActions.requestFeature(context, l);
      case 'bump':
        if (await ListingActions.bump(context, l)) _load();
      case 'stats':
        await ListingActions.showStats(context, l);
        _load();
      case 'delete':
        if (await ListingActions.delete(context, l) && mounted) Navigator.pop(context);
      case 'admin_remove':
        if (await ListingActions.adminRemove(context, l.id)) _load();
      case 'admin_restore':
        await Repo.adminRestoreListing(l.id);
        _load();
      case 'admin_feature':
        if (await ListingActions.adminFeature(context, l.id, featured: l.isFeatured)) _load();
    }
  }

  Future<void> _toggleFav() async {
    if (!await requireAuth(context)) return;
    final next = !_fav;
    setState(() => _fav = next);
    try {
      await Repo.setFavorite(_l!.id, next);
    } catch (_) {
      if (mounted) setState(() => _fav = !next);
    }
  }

  Future<void> _chat() async {
    if (!await requireAuth(context)) return;
    if (myId == _l!.sellerId) return;
    setState(() => _opening = true);
    try {
      final convId = await Repo.openConversation(_l!);
      Repo.logContact(_l!.id, 'chat');
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChatScreen(conversationId: convId, draft: context.tr('isStillAvailable')),
      ));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  /// Egyptian numbers like 010xxxxxxxx → 2010xxxxxxxx for wa.me links.
  String _intlPhone(String raw) {
    var p = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (p.startsWith('00')) p = p.substring(2);
    if (p.startsWith('0')) p = '20${p.substring(1)}';
    return p;
  }

  /// The seller's number is asked for only when needed (logged in, limited per day).
  Future<String?> _phone() async {
    if (!await requireAuth(context) || !mounted) return null;
    try {
      final p = await Repo.sellerPhone(_l!.sellerId, listingId: _l!.id);
      if (p == null && mounted) showSnack(context, context.tr('noPhone'));
      return p;
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
      return null;
    }
  }

  Future<void> _whatsapp() async {
    final l = _l!;
    final text = Uri.encodeComponent('${context.tr('isStillAvailable')}\n${l.title}');
    final phone = await _phone();
    if (phone == null) return;
    Repo.logContact(l.id, 'whatsapp');
    await launchUrl(Uri.parse('https://wa.me/${_intlPhone(phone)}?text=$text'), mode: LaunchMode.externalApplication);
  }

  /// Free voice call inside the app (no phone numbers shown).
  Future<void> _appCall() async {
    final l = _l;
    if (l == null || !await requireAuth(context) || !mounted) return;
    if (l.sellerId == myId) return;
    await Calls.start(context, userId: l.sellerId, name: l.seller?.displayName ?? '', avatar: l.seller?.avatarUrl, listingId: l.id);
  }

  Future<void> _call() async {
    final phone = await _phone();
    if (phone == null) return;
    Repo.logContact(_l!.id, 'call');
    await launchUrl(Uri(scheme: 'tel', path: phone));
  }

  Future<void> _report() async {
    if (!await requireAuth(context)) return;
    if (!mounted) return;
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('report')),
        content: TextField(
          controller: ctrl,
          maxLines: 3,
          decoration: InputDecoration(hintText: context.tr('reportReason')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, ctrl.text.trim()), child: Text(context.tr('send'))),
        ],
      ),
    );
    if (reason == null) return;
    try {
      await Repo.report(_l!.id, reason);
      if (mounted) showSnack(context, context.tr('reportSent'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = _l;
    if (l == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null
            ? const Center(child: CircularProgressIndicator())
            : '$_error'.contains('PGRST116')
                // The ad was deleted or is not public any more (e.g. an old shared link).
                ? EmptyState(icon: Icons.search_off, text: context.tr('listingGone'))
                : EmptyState(
                    icon: Icons.error_outline,
                    // Show the technical reason in small print to make bug reports easier.
                    text: '${context.tr('error')}\n\n${_error.toString().split('\n').first}',
                    action: OutlinedButton(onPressed: _load, child: Text(context.tr('retry'))),
                  ),
      ).webFrame(maxWidth: 1000);
    }

    final mine = myId == l.sellerId;
    final car = [context.pick(l.makeAr, l.makeEn), l.modelName ?? ''].where((s) => s.isNotEmpty).join(' ');
    final years = switch ((l.yearFrom, l.yearTo)) {
      (int a, int b) when a == b => '$a',
      (int a, int b) => '$a – $b',
      (int a, null) => '$a',
      (null, int b) => '$b',
      _ => '',
    };
    final hasPhone = (l.seller?.hasPhone ?? false) && !l.hidePhone;

    return Scaffold(
      body: CustomScrollView(slivers: [
        SliverAppBar(
          expandedHeight: (MediaQuery.sizeOf(context).width * 0.85).clamp(220.0, 420.0).toDouble(),
          pinned: true,
          backgroundColor: Colors.white,
          actions: [
            IconButton.filledTonal(
              onPressed: () => showShareCard(
                context,
                ShareCardData(
                  title: l.title,
                  price: formatPrice(context, l.price),
                  subtitle: [
                    if (l.governorate != null) '📍 ${governorateName(context, l.governorate)}',
                    if (l.sellerPhoneVerified || (l.seller?.phoneVerified ?? false)) '✅ ${context.tr('phoneVerified')}',
                  ].join('  '),
                  link: listingLink(l.id),
                  imageUrl: l.cover,
                  badge: l.isFeatured ? '⭐ ${context.tr('featured')}' : null,
                ),
                onShared: () => Repo.logContact(l.id, 'share'),
              ),
              icon: const Icon(Icons.share_outlined),
              tooltip: context.tr('share'),
            ),
            IconButton.filledTonal(
              onPressed: _toggleFav,
              icon: Icon(_fav ? Icons.favorite : Icons.favorite_border, color: _fav ? Colors.red : null),
            ),
            PopupMenuButton<String>(
              onSelected: _menu,
              itemBuilder: (_) => [
                if (mine && !l.isRemoved) ...[
                  PopupMenuItem(value: 'edit', child: Text(context.tr('edit'))),
                  PopupMenuItem(value: 'status', child: Text(context.tr('changeStatus'))),
                  PopupMenuItem(value: 'stats', child: Text('📊 ${context.tr('listingStats')}')),
                  PopupMenuItem(value: 'bump', child: Text('⬆️ ${context.tr('bumpListing')}')),
                  if (l.status == 'active' && !l.isFeatured)
                    PopupMenuItem(value: 'feature', child: Text('⭐ ${context.tr('featureListing')}')),
                ],
                if (mine)
                  PopupMenuItem(value: 'delete', child: Text(context.tr('delete'), style: const TextStyle(color: Colors.red))),
                if (!mine) PopupMenuItem(value: 'report', child: Text(context.tr('report'))),
                if (_admin) ...[
                  const PopupMenuDivider(),
                  PopupMenuItem(value: 'admin_feature', child: Text('🛡 ${context.tr('adminFeature')}')),
                  if (l.isRemoved)
                    PopupMenuItem(value: 'admin_restore', child: Text('🛡 ${context.tr('restoreListing')}'))
                  else
                    PopupMenuItem(
                        value: 'admin_remove',
                        child: Text('🛡 ${context.tr('removeListing')}', style: const TextStyle(color: Colors.red))),
                ],
              ],
            ),
          ],
          flexibleSpace: FlexibleSpaceBar(
            background: Stack(fit: StackFit.expand, children: [
              PageView.builder(
                itemCount: l.images.isEmpty ? 1 : l.images.length,
                onPageChanged: (i) => setState(() => _photo = i),
                itemBuilder: (_, i) => GestureDetector(
                  onTap: l.images.isEmpty
                      ? null
                      : () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => _PhotoViewer(urls: l.images, initial: i),
                          )),
                  child: ProductPhoto(l.images.isEmpty ? null : l.images[i], title: l.title, categoryId: l.categoryId),
                ),
              ),
              if (l.images.length > 1)
                Positioned(
                  bottom: 12,
                  left: 0,
                  right: 0,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < l.images.length; i++)
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          margin: const EdgeInsets.symmetric(horizontal: 3),
                          width: i == _photo ? 18 : 7,
                          height: 7,
                          decoration: BoxDecoration(
                            color: i == _photo ? AppColors.primary : Colors.white70,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                    ],
                  ),
                ),
            ]),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              if (l.isRemoved)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.red.shade50, borderRadius: BorderRadius.circular(12)),
                  child: Text(
                    '${context.tr('removedBanner')}\n${context.tr('removedReasonLabel')}: ${l.removedReason ?? '—'}',
                    style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w700, height: 1.5),
                  ),
                ),
              Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
                Expanded(
                  child: Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    PriceText(l.price, size: 24),
                    if (l.discount != null) ...[
                      Text(formatPrice(context, l.oldPrice!),
                          style: TextStyle(
                              fontSize: 15,
                              color: Theme.of(context).colorScheme.onSurfaceVariant,
                              decoration: TextDecoration.lineThrough,
                              decorationColor: Theme.of(context).colorScheme.onSurfaceVariant)),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(color: Colors.red, borderRadius: BorderRadius.circular(6)),
                        child: Text('-${l.discount}%',
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
                      ),
                    ],
                    if (l.negotiable)
                      Text(context.tr('negotiableShort'),
                          style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.w700)),
                  ]),
                ),
                StatusBadge(l.status),
              ]),
              Text(l.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
              if (isAuction(l)) AuctionBox(listing: l),
              if (!isAuction(l) && l.price > 0 && Details.kindOf(l.categoryId) == null && !l.isSold)
                PriceInsightBar(listingId: l.id),
              if (l.videoUrl != null) ...[
                const SizedBox(height: 12),
                Row(children: [
                  const Icon(Icons.movie_outlined, size: 18),
                  const SizedBox(width: 6),
                  Text(context.tr('videoOfAd'), style: const TextStyle(fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 6),
                ClipRRect(borderRadius: BorderRadius.circular(14), child: VideoBox(url: l.videoUrl!)),
              ],
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                if (Details.kindOf(l.categoryId) == null || Details.kindOf(l.categoryId) == 'service') ConditionBadge(l.condition),
                if (l.categoryAr != null) _Info(Icons.category_outlined, context.pick(l.categoryAr, l.categoryEn)),
                if (l.governorate != null)
                  _Info(
                    Icons.place_outlined,
                    [governorateName(context, l.governorate), l.area ?? ''].where((s) => s.isNotEmpty).join(' · '),
                  ),
                _Info(Icons.calendar_today_outlined,
                    '${context.tr('postedOn')} ${westernDigits(MaterialLocalizations.of(context).formatShortDate(l.createdAt.toLocal()))}'),
                _Info(Icons.visibility_outlined, context.tr('viewsN', args: {'n': '${l.views}'})),
                if (l.isFeatured) _Info(Icons.star_rounded, context.tr('featured')),
              ]),
              if (car.isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.directions_car_outlined, color: AppColors.primary),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(context.tr('fits'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        Text('$car ${years.isEmpty ? '' : '($years)'}', style: const TextStyle(fontWeight: FontWeight.w700)),
                      ]),
                    ),
                  ]),
                ),
              ],
              if (Details.rows(context, l).isNotEmpty) ...[
                const SizedBox(height: 16),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(12)),
                  child: Wrap(spacing: 18, runSpacing: 12, children: [
                    for (final (icon, label, value) in Details.rows(context, l))
                      Row(mainAxisSize: MainAxisSize.min, children: [
                        Icon(icon, size: 20, color: AppColors.primary),
                        const SizedBox(width: 6),
                        // Long values (a ride's route) wrap instead of overflowing.
                        ConstrainedBox(
                          constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width - 90),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(label, style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
                          ]),
                        ),
                      ]),
                  ]),
                ),
              ],
              if (const {'help', 'pets', 'service', 'tickets'}.contains(Details.kindOf(l.categoryId))) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFFFF4E6)), borderRadius: BorderRadius.circular(12)),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Icon(Icons.shield_outlined, color: Color(0xFFE67700)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(context.tr('safety_${Details.kindOf(l.categoryId)}'),
                          style: const TextStyle(fontSize: 12.5, height: 1.5)),
                    ),
                  ]),
                ),
              ],
              if (Details.isRide(l.categoryId)) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFEBFBEE)), borderRadius: BorderRadius.circular(12)),
                  child: Row(children: [
                    const Icon(Icons.shield_outlined, color: Color(0xFF2B8A3E)),
                    const SizedBox(width: 8),
                    Expanded(child: Text(context.tr('rideSafety'), style: const TextStyle(fontSize: 12.5, height: 1.4))),
                  ]),
                ),
                // No seat? Open a ride app with the same destination.
                const SizedBox(height: 10),
                RideAppsPanel(from: l.attrs['from']?.toString(), to: l.attrs['to']?.toString()),
                // After riding together: rate the person (the seller page has the rating form).
                if (!mine && myId != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      onPressed: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: l.sellerId))),
                      icon: const Icon(Icons.star_outline, color: Color(0xFFF59F00)),
                      label: Text(context.tr('rateRide')),
                    ),
                  ),
              ],
              GroupPanel(listing: l, mine: mine, onJoined: _chat),
              // Hiring ad: the owner sees the CVs sent from CV Match
              if (mine && Repo.pathOf(l.categoryId).any((c) => c.nameEn == 'Hiring')) ApplicantsButton(listingId: l.id, title: l.title),
              if (!mine && Details.isJob(l.categoryId) && Repo.pathOf(l.categoryId).any((c) => c.nameEn == 'Hiring'))
                Card(
                  margin: const EdgeInsets.only(top: 12),
                  color: const Color(0xFFEFF6FF),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(context.tr('applyCvMatchHint'), style: const TextStyle(fontSize: 13, height: 1.5)),
                      TailorCvButton(title: l.title, company: l.attrs['company']?.toString(), description: l.description, listingId: l.id),
                    ]),
                  ),
                ),
              if ((l.description ?? '').isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(context.tr('description'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(l.description!, style: const TextStyle(height: 1.6)),
              ],
              const SizedBox(height: 16),
              Text(context.trKind('seller', Details.kindOf(l.categoryId)), style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Card(
                margin: EdgeInsets.zero,
                child: ListTile(
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: l.sellerId))),
                  leading: CircleAvatar(
                    backgroundImage: l.seller?.avatarUrl == null ? null : NetworkImage(l.seller!.avatarUrl!),
                    child: l.seller?.avatarUrl == null
                        ? Icon((l.seller?.isStore ?? false) ? Icons.storefront : Icons.person)
                        : null,
                  ),
                  title: Row(children: [
                    Flexible(
                      child: Text(l.seller?.displayName ?? '—', style: const TextStyle(fontWeight: FontWeight.w700)),
                    ),
                    if (l.seller?.verified ?? false) ...[const SizedBox(width: 4), const VerifiedBadge()],
                    if (l.seller?.isStore ?? false) ...[const SizedBox(width: 6), const StoreBadge()],
                  ]),
                  subtitle: Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                    if (l.seller?.phoneVerified ?? false) const PhoneVerifiedBadge(),
                    if (l.seller != null) RankBadge(userId: l.seller!.id),
                    if (l.seller?.ratingAvg != null)
                      StarRating(rating: l.seller!.ratingAvg!, count: l.seller!.ratingCount, size: 12),
                    if (l.seller?.city != null) Text(governorateName(context, l.seller!.city)),
                    Text(context.tr('viewSellerPage'),
                        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w700)),
                  ]),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
              if (_similar.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(context.tr('similarListings'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                const SizedBox(height: 8),
              ],
            ]),
          ),
        ),
        if (_similar.isNotEmpty)
          SliverToBoxAdapter(
            child: SizedBox(
              height: 280,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _similar.length,
                separatorBuilder: (_, __) => const SizedBox(width: 12),
                itemBuilder: (_, i) => SizedBox(
                  width: 170,
                  child: ListingCard(
                    listing: _similar[i],
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: _similar[i].id))),
                  ),
                ),
              ),
            ),
          ),
        const SliverToBoxAdapter(child: SizedBox(height: 80)),
      ]),
      bottomNavigationBar: SafeArea(
        child: Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, border: Border(top: BorderSide(color: Theme.of(context).colorScheme.outlineVariant))),
          child: myId == null
              // Not logged in: no chat, no phone, no WhatsApp until they log in.
              ? FilledButton.icon(
                  onPressed: () async {
                    if (await requireAuth(context)) _load();
                  },
                  icon: const Icon(Icons.lock_outline),
                  label: Text(context.trKind('loginToContact', Details.kindOf(l.categoryId))),
                )
              : mine
              ? Row(children: [
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: l.isRemoved ? null : () => _menu('edit'),
                      icon: const Icon(Icons.edit),
                      label: Text(context.tr('edit')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: l.isRemoved ? null : () => _menu('status'),
                      icon: const Icon(Icons.swap_horiz),
                      label: Text(context.tr('changeStatus')),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    onPressed: () => _menu('delete'),
                    icon: const Icon(Icons.delete_outline, color: Colors.red),
                    tooltip: context.tr('delete'),
                  ),
                ])
              : Row(children: [
                  Expanded(
                    flex: 3,
                    child: FilledButton.icon(
                      onPressed: _opening || l.isSold || l.isRemoved ? null : _chat,
                      icon: const Icon(Icons.chat_bubble_outline),
                      label: Text(context.tr('chatSeller')),
                    ),
                  ),
                  // WhatsApp is offered unless the seller wants contact through the app only.
                  if (!l.hidePhone) ...[
                  const SizedBox(width: 8),
                  Expanded(
                    flex: 2,
                    child: OutlinedButton.icon(
                      onPressed: hasPhone ? _whatsapp : () => showSnack(context, context.tr('noPhone')),
                      style: OutlinedButton.styleFrom(
                          foregroundColor: hasPhone ? const Color(0xFF128C7E) : Theme.of(context).colorScheme.onSurfaceVariant),
                      icon: const Icon(Icons.chat),
                      label: Text(context.tr('whatsapp')),
                    ),
                  ),
                  ],
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: context.tr('appCall'),
                    onPressed: _appCall,
                    icon: const Icon(Icons.wifi_calling_3, color: Color(0xFF2B8A3E)),
                  ),
                  if (hasPhone) ...[
                    const SizedBox(width: 8),
                    IconButton.outlined(onPressed: _call, icon: const Icon(Icons.call)),
                  ],
                ]),
        ),
      ),
    ).webFrame(maxWidth: 1000);
  }
}

class _Info extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Info(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]);
}

class _PhotoViewer extends StatefulWidget {
  final List<String> urls;
  final int initial;
  const _PhotoViewer({required this.urls, required this.initial});
  @override
  State<_PhotoViewer> createState() => _PhotoViewerState();
}

/// Full-screen photos: swipe between them, pinch or double-tap to zoom.
class _PhotoViewerState extends State<_PhotoViewer> {
  late int _i = widget.initial;
  late final _page = PageController(initialPage: widget.initial);
  final _zoom = TransformationController();
  TapDownDetails? _tap;

  @override
  void dispose() {
    _page.dispose();
    _zoom.dispose();
    super.dispose();
  }

  void _toggleZoom() {
    if (_zoom.value != Matrix4.identity()) {
      _zoom.value = Matrix4.identity();
    } else {
      final p = _tap?.localPosition ?? Offset.zero;
      _zoom.value = Matrix4.identity()
        ..translate(-p.dx * 1.5, -p.dy * 1.5)
        ..scale(2.5);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text('${_i + 1} / ${widget.urls.length}', style: const TextStyle(color: Colors.white)),
          centerTitle: true,
        ),
        body: PageView.builder(
          controller: _page,
          itemCount: widget.urls.length,
          onPageChanged: (i) => setState(() {
            _i = i;
            _zoom.value = Matrix4.identity();
          }),
          itemBuilder: (_, i) => GestureDetector(
            onDoubleTapDown: (d) => _tap = d,
            onDoubleTap: _toggleZoom,
            child: InteractiveViewer(
              transformationController: i == _i ? _zoom : null,
              minScale: 1,
              maxScale: 5,
              child: Center(child: NetImage(widget.urls[i], fit: BoxFit.contain)),
            ),
          ),
        ),
      );
}

/// Study group: "12 of 20 joined", join / leave, and the member list for the owner.
class GroupPanel extends StatefulWidget {
  final Listing listing;
  final bool mine;
  final Future<void> Function() onJoined; // opens the chat with the organiser
  const GroupPanel({super.key, required this.listing, required this.mine, required this.onJoined});
  @override
  State<GroupPanel> createState() => _GroupPanelState();
}

class _GroupPanelState extends State<GroupPanel> {
  bool _isGroup = false, _joined = false, _busy = false;
  int _count = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await Repo.loadLookups();
    if (!Details.isGroup(widget.listing.categoryId)) return;
    final n = await Repo.groupCount(widget.listing.id);
    final joined = await Repo.inGroup(widget.listing.id).catchError((_) => false);
    if (mounted) {
      setState(() {
        _isGroup = true;
        _count = n;
        _joined = joined;
      });
    }
  }

  Future<void> _toggle() async {
    if (!await requireAuth(context) || !mounted) return;
    setState(() => _busy = true);
    try {
      final n = _joined ? await Repo.leaveGroup(widget.listing.id) : await Repo.joinGroup(widget.listing.id);
      if (!mounted) return;
      final joinedNow = !_joined;
      setState(() {
        _count = n;
        _joined = joinedNow;
      });
      showSnack(context, context.tr(joinedNow ? 'joinedGroup' : 'leftGroup'));
      if (joinedNow) await widget.onJoined();
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _members() async {
    final list = await Repo.groupMembers(widget.listing.id);
    if (!mounted) return;
    showModalBottomSheet(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: list.isEmpty
            ? Padding(padding: const EdgeInsets.all(24), child: Text(context.tr('noMembersYet')))
            : ListView(shrinkWrap: true, children: [
                for (final m in list)
                  ListTile(
                    leading: const CircleAvatar(child: Icon(Icons.person)),
                    title: Text('${m['name'] ?? '—'}'),
                    subtitle: Text(context.timeAgo(DateTime.parse(m['joined_at'] as String))),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: m['user_id'] as String))),
                  ),
              ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_isGroup) return const SizedBox.shrink();
    final seats = int.tryParse('${widget.listing.attrs['seats'] ?? ''}');
    final full = seats != null && _count >= seats;
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: (Theme.of(context).brightness == Brightness.dark ? Theme.of(context).colorScheme.surfaceContainer : const Color(0xFFE7F5FF)), borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Row(children: [
          const Icon(Icons.groups, color: Color(0xFF1C7ED6)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              seats == null
                  ? context.tr('groupJoinedN', args: {'n': '$_count'})
                  : context.tr('groupSeats', args: {'n': '$_count', 'm': '$seats'}),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
            ),
          ),
        ]),
        if (seats != null) ...[
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: seats == 0 ? 0 : (_count / seats).clamp(0, 1).toDouble(),
              minHeight: 8,
              backgroundColor: Colors.white,
              color: full ? const Color(0xFF2B8A3E) : const Color(0xFF1C7ED6),
            ),
          ),
        ],
        const SizedBox(height: 10),
        if (widget.mine)
          OutlinedButton.icon(onPressed: _members, icon: const Icon(Icons.list), label: Text(context.tr('groupMembers')))
        else if (_joined)
          OutlinedButton.icon(onPressed: _busy ? null : _toggle, icon: const Icon(Icons.check), label: Text(context.tr('leaveGroup')))
        else
          FilledButton.icon(
            onPressed: _busy || full ? null : _toggle,
            icon: const Icon(Icons.group_add),
            label: Text(context.tr(full ? 'groupIsFull' : 'joinGroup')),
          ),
      ]),
    );
  }
}
