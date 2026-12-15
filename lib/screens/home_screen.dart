import '../config.dart';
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
  final _items = <Listing>[];
  List<Listing> _featured = const [];
  List<Listing> _forYou = const [];
  List<Listing> _recent = const [];
  List<Listing> _myParts = const [];
  List<Listing> _followed = const [];
  List<HomeBanner> _banners = const [];
  final _scroll = ScrollController();
  int _page = 0;
  bool _loading = false, _done = false;
  Object? _error;
  int _generation = 0;
  bool _lookupsLoading = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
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
      _items.clear();
      _page = 0;
      _done = false;
      _error = null;
      _loading = false;
      _lookupsLoading = true;
    });
    final listings = _loadMore();
    try {
      await Repo.loadLookups();
    } catch (e) {
      if (mounted && gen == _generation) _error = e;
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
    await listings;
  }

  Future<void> _loadFeatured(int gen) async {
    try {
      final f = await Repo.featuredListings();
      if (mounted && gen == _generation) setState(() => _featured = f);
    } catch (_) {
      // Featured listings are optional (e.g. before migration 005 is run).
    }
  }

  Future<void> _loadMore() async {
    if (!mounted || _loading || _done) return;
    final gen = _generation;
    setState(() => _loading = true);
    try {
      final batch = await Repo.fetchListings(ListingFilter(), page: _page);
      if (!mounted || gen != _generation) return;
      _items.addAll(batch.where((l) => !_items.any((existing) => existing.id == l.id)));
      _page++;
      _done = batch.length < AppConfig.pageSize;
      _error = null;
    } catch (e) {
      if (mounted && gen == _generation) _error = e;
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final marketplace = WebMarketplaceHome(
      controller: _scroll, refresh: _refresh, listings: _items,
      featured: _featured, forYou: _forYou, recent: _recent, myParts: _myParts,
      followed: _followed, banners: _banners, loading: _loading, done: _done,
      lookupsLoading: _lookupsLoading, error: _error,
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
