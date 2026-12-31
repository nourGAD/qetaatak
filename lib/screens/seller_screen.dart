import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import '../category_widgets.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../share.dart';
import '../share_card.dart';
import '../social.dart';
import 'community_screen.dart';
import '../theme.dart';
import '../widgets.dart';
import 'chat_screen.dart';
import 'listing_screen.dart';
import 'points_screen.dart';
import 'shell.dart';

/// A seller's public page: name, rating, store info, active listings and reviews.
class SellerScreen extends StatefulWidget {
  final String sellerId;
  /// Opens "rate this seller" right after the page loads (from a chat).
  final bool openReview;
  const SellerScreen({super.key, required this.sellerId, this.openReview = false});
  @override
  State<SellerScreen> createState() => _SellerScreenState();
}

class _SellerScreenState extends State<SellerScreen> {
  Profile? _p;
  List<Listing> _listings = const [];
  List<SellerReview> _reviews = const [];
  bool _canReview = false;
  bool _reviewOpened = false;
  bool _following = false, _followsMe = false;
  List<Post> _posts = const [];
  int _followers = 0;
  SellerStats? _stats;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final res = await Future.wait([
        Repo.sellerProfile(widget.sellerId),
        Repo.sellerListings(widget.sellerId),
        Repo.sellerReviews(widget.sellerId),
        Repo.canReview(widget.sellerId),
      ]);
      if (!mounted) return;
      setState(() {
        _p = res[0] as Profile;
        _listings = res[1] as List<Listing>;
        _reviews = res[2] as List<SellerReview>;
        _canReview = res[3] as bool;
        _followers = (res[0] as Profile).followers;
        _error = null;
      });
      if (widget.openReview && !_reviewOpened) {
        _reviewOpened = true;
        WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _rate(); });
      }
      Repo.isFollowing(widget.sellerId).then((f) {
        if (mounted) setState(() => _following = f);
      }).catchError((_) {});
      if (myId != null && myId != widget.sellerId) {
        Repo.followsMe(widget.sellerId).then((f) {
          if (mounted) setState(() => _followsMe = f);
        }).catchError((_) {});
      }
      Social.feed(userId: widget.sellerId, limit: 10).then((p) {
        if (mounted) setState(() => _posts = p);
      }).catchError((_) {});
      Repo.sellerStats(widget.sellerId).then((st) {
        if (mounted) setState(() => _stats = st);
      }).catchError((_) {});
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _toggleFollow() async {
    if (!await requireAuth(context) || !mounted) return;
    final now = !_following;
    setState(() {
      _following = now;
      _followers += now ? 1 : -1;
    });
    try {
      await Repo.setFollowing(widget.sellerId, now);
      if (mounted && now) showSnack(context, context.tr('followedMsg'));
    } catch (_) {
      if (mounted) {
        setState(() {
          _following = !now;
          _followers += now ? -1 : 1;
        });
        showSnack(context, context.tr('error'));
      }
    }
  }

  Future<void> _rate() async {
    if (!await requireAuth(context)) return;
    if (!mounted) return;
    if (!_canReview) {
      showSnack(context, context.tr('reviewNeedsChat'));
      return;
    }
    final mine = _reviews.where((r) => r.reviewerId == myId).firstOrNull;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _ReviewDialog(sellerId: widget.sellerId, initial: mine),
    );
    if (ok == true) {
      if (mounted) showSnack(context, context.tr('reviewSaved'));
      _load();
    }
  }

  // In-store search and section filter.
  String _q = '';
  int? _cat;
  /// The top sections this store sells in.
  List<Category> get _storeCats {
    final ids = <int>{};
    for (final l in _listings) {
      final top = Repo.pathOf(l.categoryId).firstOrNull;
      if (top != null) ids.add(top.id);
    }
    return Repo.topCategories.where((c) => ids.contains(c.id)).toList();
  }

  List<Listing> get _shown => _listings.where((l) {
        if (_cat != null && Repo.pathOf(l.categoryId).firstOrNull?.id != _cat) return false;
        if (_q.isNotEmpty && !'${l.title} ${l.description ?? ''}'.toLowerCase().contains(_q)) return false;
        return true;
      }).toList();

  // Order basket: a buyer picks several products from one store and sends them as one order in chat.
  final Map<int, int> _cart = {};
  bool get _isMine => widget.sellerId == myId;

  void _toggleCart(Listing l) => setState(() => _cart.containsKey(l.id) ? _cart.remove(l.id) : _cart[l.id] = 1);

  Future<void> _sendOrder() async {
    if (_cart.isEmpty || !await requireAuth(context) || !mounted) return;
    final items = _listings.where((l) => _cart.containsKey(l.id)).toList();
    if (items.isEmpty) return;
    num total = 0;
    final lines = <String>[context.tr('orderIntro')];
    for (final l in items) {
      final q = _cart[l.id] ?? 1;
      total += l.price * q;
      lines.add('• ${l.title} × $q — ${formatPrice(context, l.price * q)}');
    }
    lines.add('${context.tr('orderTotal')}: ${formatPrice(context, total)}');
    try {
      final id = await Repo.openConversation(items.first);
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ChatScreen(conversationId: id, draft: lines.join('\n'))));
      if (mounted) setState(_cart.clear);
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    }
  }

  Widget _orderBar() {
    final items = _listings.where((l) => _cart.containsKey(l.id));
    final total = items.fold<num>(0, (a, l) => a + l.price * (_cart[l.id] ?? 1));
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
        child: FilledButton.icon(
          style: FilledButton.styleFrom(minimumSize: const Size(0, 50), backgroundColor: const Color(0xFF2B8A3E)),
          onPressed: _sendOrder,
          icon: const Icon(Icons.shopping_basket_outlined),
          label: Text(context.tr('orderSend', args: {'n': '${_cart.length}', 'total': formatPrice(context, total)})),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return Scaffold(
        appBar: AppBar(),
        body: _error == null
            ? const Center(child: CircularProgressIndicator())
            : EmptyState(
                icon: Icons.error_outline,
                text: context.tr('error'),
                action: OutlinedButton(onPressed: _load, child: Text(context.tr('retry'))),
              ),
      ).webFrame(maxWidth: 1100);
    }
    final since = p.createdAt == null ? null : westernDigits(DateFormat.yMMMM(context.isAr ? 'ar' : 'en').format(p.createdAt!));

    return Scaffold(
      bottomNavigationBar: _cart.isEmpty ? null : _orderBar(),
      appBar: AppBar(
        title: Text(p.displayName),
        actions: [
          IconButton(
            icon: const Icon(Icons.share_outlined),
            tooltip: context.tr('share'),
            onPressed: () => showShareCard(
              context,
              ShareCardData(
                title: '${p.isStore ? '🏪' : '👤'} ${p.displayName}',
                subtitle: [
                  if ((p.storeBio ?? '').isNotEmpty) p.storeBio!,
                  context.tr('storeAdsCount', args: {'n': '${_listings.length}'}),
                ].join('\n'),
                link: p.storeSlug != null && p.isStore ? storeLink(p.storeSlug!) : sellerLink(p.id),
                imageUrl: p.avatarUrl ?? (_listings.isEmpty ? null : _listings.first.cover),
                badge: p.isStore ? context.tr('storeBadge') : null,
              ),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(slivers: [
          SliverToBoxAdapter(
            child: Container(
              margin: const EdgeInsets.all(16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(16)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: AppColors.primary.withValues(alpha: 0.12),
                    backgroundImage: p.avatarUrl == null ? null : NetworkImage(p.avatarUrl!),
                    child: p.avatarUrl == null
                        ? Icon(p.isStore ? Icons.storefront : Icons.person, color: AppColors.primary, size: 30)
                        : null,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Flexible(
                          child: Text(p.displayName,
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                        ),
                        if (p.verified) ...[const SizedBox(width: 4), const VerifiedBadge()],
                      ]),
                      const SizedBox(height: 4),
                      Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        if (p.isStore) const StoreBadge(),
                        RankBadge(userId: p.id),
                        if (p.ratingAvg != null)
                          StarRating(rating: p.ratingAvg!, count: p.ratingCount)
                        else
                          Text(context.tr('noReviewsYet'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ]),
                    ]),
                  ),
                ]),
                if ((p.storeBio ?? '').isNotEmpty && p.isStore) ...[
                  const SizedBox(height: 12),
                  Text(p.storeBio!, style: const TextStyle(height: 1.5)),
                ],
                if (p.isStore && p.storeLinks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final e in p.storeLinks.entries)
                      ActionChip(
                        avatar: Icon(storeLinkIcon(e.key), size: 18),
                        label: Text(context.tr('sl_${e.key}')),
                        onPressed: () => launchUrl(Uri.parse(e.value), mode: LaunchMode.externalApplication),
                      ),
                  ]),
                ],
                if (p.isStore && ((p.storeAddress ?? '').isNotEmpty || p.storeLat != null)) ...[
                  const SizedBox(height: 10),
                  InkWell(
                    onTap: p.storeLat == null
                        ? null
                        : () => launchUrl(
                            Uri.https('www.google.com', '/maps/search/', {'api': '1', 'query': '${p.storeLat},${p.storeLng}'}),
                            mode: LaunchMode.externalApplication),
                    child: Row(children: [
                      const Icon(Icons.place, color: Color(0xFFC92A2A), size: 20),
                      const SizedBox(width: 6),
                      Expanded(child: Text(p.storeAddress ?? context.tr('storeOnMap'))),
                      if (p.storeLat != null) Text(context.tr('storeOpenMap'), style: const TextStyle(color: Color(0xFF1971C2), fontWeight: FontWeight.w700)),
                    ]),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(spacing: 14, runSpacing: 6, children: [
                  if (p.city != null) _Meta(Icons.place_outlined, governorateName(context, p.city)),
                  if (since != null) _Meta(Icons.calendar_month_outlined, context.tr('memberSince', args: {'d': since})),
                  _Meta(Icons.sell_outlined, context.tr('activeListingsN', args: {'n': '${_listings.length}'})),
                  _Meta(Icons.group_outlined, context.tr('followersN', args: {'n': '$_followers'})),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  _Stat(
                    value: p.ratingAvg == null ? '—' : p.ratingAvg!.toStringAsFixed(1),
                    label: context.tr('ratingN', args: {'n': '${p.ratingCount}'}),
                    icon: Icons.star_rounded,
                    color: const Color(0xFFF59F00),
                  ),
                  _Stat(
                    value: _stats?.replyRate == null ? '—' : '${_stats!.replyRate}%',
                    label: context.tr('replyRate'),
                    icon: Icons.forum_outlined,
                    color: const Color(0xFF1C7ED6),
                  ),
                  _Stat(
                    value: _replyTime(context, _stats?.replyMinutes),
                    label: context.tr('replyTime'),
                    icon: Icons.timer_outlined,
                    color: const Color(0xFF2B8A3E),
                  ),
                  _Stat(
                    value: '${_stats?.sold ?? 0}',
                    label: context.tr('soldItems'),
                    icon: Icons.sell_outlined,
                    color: AppColors.primary,
                  ),
                ]),
                if (myId != p.id) ...[
                  const SizedBox(height: 12),
                  Row(children: [
                    Expanded(
                      child: _following
                          ? OutlinedButton.icon(
                              onPressed: _toggleFollow,
                              icon: Icon(_followsMe ? Icons.handshake_outlined : Icons.check),
                              label: Text(context.tr(_followsMe ? 'friendsBtn' : 'followingBtn'),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            )
                          : FilledButton.icon(
                              onPressed: _toggleFollow,
                              icon: const Icon(Icons.person_add_alt_1),
                              label: Text(context.tr(_followsMe ? 'followBack' : 'addFriendFollow'),
                                  maxLines: 1, overflow: TextOverflow.ellipsis),
                            ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _rate,
                        icon: const Icon(Icons.star_outline_rounded),
                        label: Text(context.tr(_reviews.any((r) => r.reviewerId == myId) ? 'editReview' : 'rateSeller'),
                            maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    ),
                  ]),
                ],
              ]),
            ),
          ),
          if (_reviews.isNotEmpty) ...[
            _Header(context.tr('reviews')),
            SliverList.builder(
              itemCount: _reviews.length > 5 ? 5 : _reviews.length,
              itemBuilder: (_, i) => _ReviewTile(_reviews[i]),
            ),
            if (_reviews.length > 5)
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () => showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        showDragHandle: true,
                        builder: (_) => DraggableScrollableSheet(
                          expand: false,
                          initialChildSize: 0.8,
                          builder: (_, c) => ListView.builder(
                            controller: c,
                            itemCount: _reviews.length,
                            itemBuilder: (_, i) => _ReviewTile(_reviews[i]),
                          ),
                        ),
                      ),
                      child: Text(context.tr('allReviews', args: {'n': '${_reviews.length}'})),
                    ),
                  ),
                ),
              ),
          ],
          _Header(context.tr('listings')),
          if (p.isStore && _listings.length > 6)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  TextField(
                    onChanged: (v) => setState(() => _q = v.trim().toLowerCase()),
                    decoration: InputDecoration(
                      hintText: context.tr('storeSearch'),
                      prefixIcon: const Icon(Icons.search),
                      isDense: true,
                    ),
                  ),
                  if (_storeCats.length > 1) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 38,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        Padding(
                          padding: const EdgeInsetsDirectional.only(end: 6),
                          child: ChoiceChip(
                            label: Text(context.tr('all')),
                            selected: _cat == null,
                            onSelected: (_) => setState(() => _cat = null),
                          ),
                        ),
                        for (final c in _storeCats)
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 6),
                            child: ChoiceChip(
                              label: Text(context.isAr ? c.nameAr : c.nameEn),
                              selected: _cat == c.id,
                              onSelected: (_) => setState(() => _cat = _cat == c.id ? null : c.id),
                            ),
                          ),
                      ]),
                    ),
                  ],
                ]),
              ),
            ),
          if (_listings.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Center(child: Text(context.tr('noListings'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              sliver: SliverGrid.builder(
                gridDelegate: listingGridDelegate,
                itemCount: _shown.length,
                itemBuilder: (_, i) {
                  final l = _shown[i];
                  final card = ListingCard(
                    listing: l,
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: l.id))),
                  );
                  if (_isMine || l.isSold || l.price <= 0) return card;
                  final inCart = _cart.containsKey(l.id);
                  return Stack(children: [
                    Positioned.fill(child: card),
                    PositionedDirectional(
                      top: 6,
                      start: 6,
                      child: Material(
                        color: inCart ? const Color(0xFF2B8A3E) : Colors.white,
                        shape: const CircleBorder(),
                        elevation: 2,
                        child: IconButton(
                          visualDensity: VisualDensity.compact,
                          tooltip: context.tr(inCart ? 'orderRemove' : 'orderAdd'),
                          onPressed: () => _toggleCart(l),
                          icon: Icon(inCart ? Icons.check : Icons.add_shopping_cart, size: 18,
                              color: inCart ? Colors.white : const Color(0xFF2B8A3E)),
                        ),
                      ),
                    ),
                  ]);
                },
              ),
            ),
          if (_posts.isNotEmpty) ...[
            _Header(context.tr('theirPosts')),
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 24),
              sliver: SliverList.builder(
                itemCount: _posts.length,
                itemBuilder: (_, i) => PostCard(post: _posts[i], onRemoved: () => setState(() => _posts = [..._posts]..removeAt(i))),
              ),
            ),
          ],
        ]),
      ),
    ).webFrame(maxWidth: 1100);
  }
}

String _replyTime(BuildContext context, int? minutes) {
  if (minutes == null) return '—';
  if (minutes < 60) return context.tr('minutesN', args: {'n': '${minutes < 1 ? 1 : minutes}'});
  if (minutes < 60 * 24) return context.tr('hoursN', args: {'n': '${(minutes / 60).round()}'});
  return context.tr('daysN', args: {'n': '${(minutes / 1440).round()}'});
}

class _Stat extends StatelessWidget {
  final String value, label;
  final IconData icon;
  final Color color;
  const _Stat({required this.value, required this.label, required this.icon, required this.color});
  @override
  Widget build(BuildContext context) => Expanded(
        child: Container(
          margin: const EdgeInsets.symmetric(horizontal: 3),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
          decoration: BoxDecoration(color: color.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(12)),
          child: Column(children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(height: 2),
            Text(value, maxLines: 1, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 15)),
            Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
        ),
      );
}

class StoreBadge extends StatelessWidget {
  const StoreBadge({super.key});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        decoration: BoxDecoration(
          color: const Color(0xFF2B8A3E).withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.storefront, size: 14, color: Color(0xFF2B8A3E)),
          const SizedBox(width: 4),
          Text(context.tr('store'),
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: Color(0xFF2B8A3E))),
        ]),
      );
}

class _Header extends StatelessWidget {
  final String text;
  const _Header(this.text);
  @override
  Widget build(BuildContext context) => SliverToBoxAdapter(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: Text(text, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
        ),
      );
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Meta(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 15, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 4),
        Text(text, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]);
}

class _ReviewTile extends StatelessWidget {
  final SellerReview r;
  const _ReviewTile(this.r);
  @override
  Widget build(BuildContext context) => ListTile(
        leading: CircleAvatar(
          backgroundColor: const Color(0xFFF59F00).withValues(alpha: 0.15),
          child: Text('${r.rating}', style: const TextStyle(fontWeight: FontWeight.w900, color: Color(0xFFE67700))),
        ),
        title: Row(children: [
          for (var i = 1; i <= 5; i++)
            Icon(i <= r.rating ? Icons.star_rounded : Icons.star_outline_rounded, size: 16, color: const Color(0xFFF59F00)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(r.reviewerName ?? '—',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
          ),
        ]),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if ((r.comment ?? '').isNotEmpty) Text(r.comment!, style: TextStyle(color: Theme.of(context).colorScheme.onSurface)),
          Text(context.timeAgo(r.createdAt), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      );
}

class _ReviewDialog extends StatefulWidget {
  final String sellerId;
  final SellerReview? initial;
  const _ReviewDialog({required this.sellerId, this.initial});
  @override
  State<_ReviewDialog> createState() => _ReviewDialogState();
}

class _ReviewDialogState extends State<_ReviewDialog> {
  late int _stars = widget.initial?.rating ?? 0;
  late final _comment = TextEditingController(text: widget.initial?.comment ?? '');
  bool _saving = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_stars == 0) return;
    setState(() => _saving = true);
    try {
      await Repo.saveReview(widget.sellerId, _stars, _comment.text);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() => _saving = false);
        showSnack(context, context.tr('error'));
      }
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr('rateSeller')),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            for (var i = 1; i <= 5; i++)
              IconButton(
                onPressed: () => setState(() => _stars = i),
                icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 34, color: const Color(0xFFF59F00)),
              ),
          ]),
          TextField(
            controller: _comment,
            maxLines: 3,
            maxLength: 500,
            decoration: InputDecoration(hintText: context.tr('reviewHint')),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
          FilledButton(onPressed: _stars == 0 || _saving ? null : _save, child: Text(context.tr('send'))),
        ],
      );
}
