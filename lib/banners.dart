import 'dart:async';

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'models.dart';
import 'l10n/strings.dart';
import 'repo.dart';
import 'screens/category_screen.dart';
import 'screens/contact_screen.dart';
import 'screens/listing_screen.dart';
import 'screens/seller_screen.dart';
import 'theme.dart';
import 'widgets.dart';

/// Opens what a banner points to.
Future<void> openBanner(BuildContext context, HomeBanner b) async {
  Repo.bannerEvent(b.id, click: true);
  final v = (b.linkValue ?? '').trim();
  final nav = Navigator.of(context);
  switch (b.linkType) {
    case 'url':
      if (v.isNotEmpty) await launchUrl(Uri.parse(v), mode: LaunchMode.externalApplication);
    case 'listing':
      final id = int.tryParse(v);
      if (id != null) nav.push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: id)));
    case 'category':
      await Repo.loadLookups();
      final c = Repo.category(int.tryParse(v));
      if (c != null) nav.push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c)));
    case 'seller':
      if (v.length == 36) nav.push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: v)));
    case 'whatsapp':
      await Contacts.whatsapp(v.replaceAll(RegExp(r'[^0-9]'), '').isEmpty ? Contacts.support : v.replaceAll(RegExp(r'[^0-9]'), ''));
  }
}

/// Sliding ad banners on top of the home page (changes every 5 seconds).
class BannerCarousel extends StatefulWidget {
  final List<HomeBanner> banners;
  const BannerCarousel({super.key, required this.banners});
  @override
  State<BannerCarousel> createState() => _BannerCarouselState();
}

class _BannerCarouselState extends State<BannerCarousel> {
  final _page = PageController(viewportFraction: 0.92);
  int _i = 0;
  Timer? _timer;
  final _seen = <int>{};

  @override
  void initState() {
    super.initState();
    _countView(0);
    if (widget.banners.length > 1) {
      _timer = Timer.periodic(const Duration(seconds: 5), (_) {
        if (!_page.hasClients) return;
        final next = (_i + 1) % widget.banners.length;
        _page.animateToPage(next, duration: const Duration(milliseconds: 450), curve: Curves.easeOut);
      });
    }
  }

  void _countView(int i) {
    if (i < widget.banners.length && _seen.add(widget.banners[i].id)) Repo.bannerEvent(widget.banners[i].id);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _page.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        AspectRatio(
          aspectRatio: 2.4,
          child: PageView.builder(
            controller: _page,
            itemCount: widget.banners.length,
            onPageChanged: (i) {
              setState(() => _i = i);
              _countView(i);
            },
            itemBuilder: (_, i) {
              final b = widget.banners[i];
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: InkWell(
                    onTap: () => openBanner(context, b),
                    child: Stack(fit: StackFit.expand, children: [
                      NetImage(b.imageUrl),
                      PositionedDirectional(
                        top: 6,
                        end: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(color: Colors.black38, borderRadius: BorderRadius.circular(6)),
                          child: Text(context.tr('bannerAdLabel'), style: const TextStyle(color: Colors.white, fontSize: 10)),
                        ),
                      ),
                    ]),
                  ),
                ),
              );
            },
          ),
        ),
        if (widget.banners.length > 1)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              for (var i = 0; i < widget.banners.length; i++)
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  margin: const EdgeInsets.symmetric(horizontal: 3),
                  width: i == _i ? 18 : 6,
                  height: 6,
                  decoration: BoxDecoration(
                    color: i == _i ? AppColors.primary : Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
            ]),
          ),
      ]);
}
