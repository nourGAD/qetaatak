import 'dart:async';

import 'package:flutter/material.dart';

import 'banners.dart';
import 'details.dart';
import 'games/games_screen.dart';
import 'l10n/strings.dart';
import 'models.dart';
import 'repo.dart';
import 'screens/contact_screen.dart';
import 'screens/deals_screen.dart';
import 'screens/edit_listing_screen.dart';
import 'screens/points_screen.dart';
import 'screens/shell.dart';
import 'screens/travel_screen.dart';
import 'widgets.dart';

/// A built-in promo slide (no picture needed): colours, icon, two lines and where it goes.
class _Promo {
  final String title, sub;
  final IconData icon;
  final List<Color> colors;
  final void Function(BuildContext) open;
  const _Promo(this.title, this.sub, this.icon, this.colors, this.open);
}

/// Moving banners for inner pages (sections, offers, search, travel...): the admin's banners for this page
/// first (Admin → Banners → "Where"), then our own promos, changing every 4 seconds.
class PageBanners extends StatefulWidget {
  /// The section being shown (its banners and a "post in this section" slide), if any.
  final int? categoryId;

  /// Leave out promos that point to the page we're on ('deals', 'travel', 'games', 'post').
  final Set<String> skip;
  final EdgeInsetsGeometry padding;
  const PageBanners({super.key, this.categoryId, this.skip = const {}, this.padding = const EdgeInsets.fromLTRB(12, 8, 12, 4)});

  @override
  State<PageBanners> createState() => _PageBannersState();
}

class _PageBannersState extends State<PageBanners> {
  final _page = PageController();
  List<HomeBanner> _ads = const [];
  int _i = 0;
  Timer? _timer;
  final _seen = <int>{};

  @override
  void initState() {
    super.initState();
    Repo.banners(inner: true, categoryId: widget.categoryId).then((b) {
      if (mounted) setState(() => _ads = b);
    }).catchError((_) {});
    _timer = Timer.periodic(const Duration(seconds: 4), (_) {
      if (!_page.hasClients || !mounted) return;
      final n = _count;
      if (n < 2) return;
      _page.animateToPage((_i + 1) % n, duration: const Duration(milliseconds: 500), curve: Curves.easeOutCubic);
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  int get _count => _ads.length + _promos(context).length;

  List<_Promo> _promos(BuildContext context) {
    final cat = Repo.category(widget.categoryId);
    final name = cat == null ? null : context.pick(cat.nameAr, cat.nameEn);
    void push(BuildContext c, Widget w) => Navigator.of(c).push(MaterialPageRoute(builder: (_) => w));
    final list = <(String, _Promo)>[
      if (cat != null)
        ('post', _Promo(
          context.tr('bnPostIn', args: {'s': name!}),
          context.tr('bnPostInSub'),
          Icons.add_circle_outline,
          const [Color(0xFFE8590C), Color(0xFFFF922B)],
          (c) async {
            if (!await requireAuth(c) || !c.mounted) return;
            final leaf = Repo.childrenOf(cat.id).isEmpty;
            push(c, EditListingScreen(initialCategoryId: leaf ? cat.id : null, sectionId: leaf ? null : cat.id));
          },
        )),
      ('invite', _Promo(context.tr('bnInvite'), context.tr('bnInviteSub'), Icons.card_giftcard,
          const [Color(0xFF7048E8), Color(0xFFB197FC)], (c) => push(c, const PointsScreen()))),
      ('deals', _Promo(context.tr('bnCoupons'), context.tr('bnCouponsSub'), Icons.local_offer_outlined,
          const [Color(0xFF2B8A3E), Color(0xFF69DB7C)], (c) => push(c, const DealsScreen()))),
      ('follow', _Promo(context.tr('bnFollow'), context.tr('bnFollowSub'), Icons.camera_alt_outlined,
          const [Color(0xFFC2255C), Color(0xFFF783AC)], (c) => SocialRow.open(c, 'instagram', Contacts.instagram))),
      ('games', _Promo(context.tr('bnGames'), context.tr('bnGamesSub'), Icons.sports_esports_outlined,
          const [Color(0xFF1864AB), Color(0xFF74C0FC)], (c) => push(c, const GamesScreen()))),
      ('travel', _Promo(context.tr('bnTravel'), context.tr('bnTravelSub'), Icons.flight_takeoff,
          const [Color(0xFF0B7285), Color(0xFF3BC9DB)], (c) => push(c, const TravelScreen()))),
    ];
    // Rides, help, pets, tickets: the section's own safety line first.
    final kind = Details.kindOf(widget.categoryId);
    if (kind != null && hasString('safety_$kind')) {
      list.insert(0, ('safety', _Promo(context.tr('bnSafety'), context.tr('safety_$kind'), Icons.shield_outlined,
          const [Color(0xFF495057), Color(0xFF868E96)], (_) {})));
    }
    return [for (final (key, p) in list) if (!widget.skip.contains(key)) p];
  }

  void _seenAt(int i) {
    if (i < _ads.length && _seen.add(_ads[i].id)) Repo.bannerEvent(_ads[i].id);
  }

  @override
  Widget build(BuildContext context) {
    final promos = _promos(context);
    final n = _ads.length + promos.length;
    if (n == 0) return const SizedBox.shrink();
    return Padding(
      padding: widget.padding,
      child: Column(children: [
        SizedBox(
          height: 104,
          child: PageView.builder(
            controller: _page,
            itemCount: n,
            onPageChanged: (i) {
              setState(() => _i = i);
              _seenAt(i);
            },
            itemBuilder: (context, i) {
              if (i < _ads.length) {
                final b = _ads[i];
                return ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(onTap: () => openBanner(context, b), child: NetImage(b.imageUrl)),
                );
              }
              final p = promos[i - _ads.length];
              return InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => p.open(context),
                child: Ink(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(colors: p.colors, begin: AlignmentDirectional.centerStart, end: AlignmentDirectional.centerEnd),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                  child: Row(children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(14)),
                      child: Icon(p.icon, color: Colors.white, size: 28),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(p.title,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                        const SizedBox(height: 2),
                        Text(p.sub,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.35)),
                      ]),
                    ),
                  ]),
                ),
              );
            },
          ),
        ),
        if (n > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < n; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _i ? 16 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _i ? Theme.of(context).colorScheme.primary : Colors.black26,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ]),
          ),
      ]),
    );
  }
}
