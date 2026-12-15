import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'web_marketplace.dart';

import '../models.dart';
import '../repo.dart';


class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  List<Listing> _featured = const [];
  List<Listing> _forYou = const [];
  List<Listing> _recent = const [];
  List<Listing> _myParts = const [];
  List<Listing> _followed = const [];
  List<HomeBanner> _banners = const [];
  final _scroll = ScrollController();
  int _generation = 0;
  bool _lookupsLoading = true;

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    final gen = ++_generation;
    setState(() {
      _lookupsLoading = true;
    });
    try {
      await Repo.loadLookups();
    } catch (_) {
      // Keep deals and other independent home sections available.
    }
    if (!mounted || gen != _generation) return;
    setState(() => _lookupsLoading = false);
    _loadFeatured(gen);
    Repo.suggestedForYou().then((l) {
      if (mounted && gen == _generation) setState(() => _forYou = l);
    }).catchError((_) {});
    Repo.banners().then((b) {
      if (mounted && gen == _generation) setState(() => _banners = b);
    }).catchError((_) {});
    Repo.partsForMyCars().then((l) {
      if (mounted && gen == _generation) setState(() => _myParts = l);
    }).catchError((_) {});
    Repo.fromFollowed().then((l) {
      if (mounted && gen == _generation) setState(() => _followed = l);
    }).catchError((_) {});
    Repo.recentlyViewed().then((l) {
      if (mounted && gen == _generation) setState(() => _recent = l);
    }).catchError((_) {});
  }

  Future<void> _loadFeatured(int gen) async {
    try {
      final f = await Repo.featuredListings();
      if (mounted && gen == _generation) setState(() => _featured = f);
    } catch (_) {
      // Featured listings are optional (e.g. before migration 005 is run).
    }
  }

  @override
  Widget build(BuildContext context) {
    final marketplace = WebMarketplaceHome(
      controller: _scroll, refresh: _refresh,
      featured: _featured, forYou: _forYou, recent: _recent, myParts: _myParts,
      followed: _followed, banners: _banners,
      lookupsLoading: _lookupsLoading,
    );
    if (kIsWeb) return marketplace;
    return Scaffold(
      body: SafeArea(
        bottom: false,
        child: Column(children: [
          const MobileMarketplaceHeader(),
          Expanded(child: marketplace),
        ]),
      ),
    );
  }
}
