import '../web_page_frame.dart';
import '../config.dart';
import 'package:flutter/material.dart';

import '../category_widgets.dart';
import '../details.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../widgets.dart';
import '../theme.dart';
import 'category_screen.dart';
import 'listing_screen.dart';
import 'shell.dart';

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});
  @override
  State<SearchScreen> createState() => SearchScreenState();
}

class SearchScreenState extends State<SearchScreen> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  ListingFilter _filter = ListingFilter();
  final _items = <Listing>[];
  int _page = 0;
  bool _loading = false, _done = false;
  int _storeCount = 0;
  int _liveRequest = 0;
  Object? _error;
  int _generation = 0; // ignores stale responses when the filter changes quickly
  String? _myCity; // for the "in my governorate" shortcut

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 400) _loadMore();
    });
    _reload();
    Repo.myProfile().then((p) {
      if (mounted) setState(() => _myCity = p?.city);
    }).catchError((_) {});
  }

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// Called by the shell when the user searches / taps a category from Home.
  void applyExternal({String? query, int? categoryId, String? governorate, bool live = false}) {
    _query.text = query ?? '';
    _storeCount = 0;
    _liveRequest = live && (query ?? '').trim().length >= 2 ? _liveRequest + 1 : 0;
    _filter = ListingFilter(query: query, categoryId: categoryId, governorate: governorate);
    _reload();
  }

  Future<void> _reload() async {
    final gen = ++_generation;
    setState(() {
      _items.clear();
      _page = 0;
      _done = false;
      _loading = true;
      _error = null;
    });
    await Repo.loadLookups().catchError((_) {});
    if (!mounted || gen != _generation) return;
    _loading = false;
    await _loadMore();
  }

  Future<void> _loadMore() async {
    if (_loading || _done) return;
    final gen = _generation;
    setState(() => _loading = true);
    try {
      final batch = await Repo.fetchListings(_filter, page: _page);
      if (!mounted || gen != _generation) return;
      _items.addAll(batch.where((l) => !_items.any((existing) => existing.id == l.id)));
      _page++;
      _done = batch.length < AppConfig.pageSize;
      _error = null;
    } catch (e) {
      if (gen == _generation && mounted) _error = e;
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
  }

  void _submitSearch() {
    final q = _query.text.trim();
    if (_filter.query != q) _storeCount = 0;
    _filter.query = q.isEmpty ? null : q;
    if (q.length >= 2) {
      _liveRequest++;
      Repo.trackSearch(q, _filter.categoryId);
    } else {
      _liveRequest = 0;
    }
    _reload();
  }

  /// Saves the current search so the user gets an email when a match is posted.
  Future<void> _saveAlert() async {
    _filter.query = _query.text.trim().isEmpty ? null : _query.text.trim();
    if (_filter.query == null && _filter.activeCount == 0) {
      showSnack(context, context.tr('emptyAlert'));
      return;
    }
    if (!await requireAuth(context)) return;
    try {
      await Repo.saveSearch(_filter);
      if (mounted) showSnack(context, context.tr('alertSaved'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<ListingFilter>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => FilterSheet(initial: _filter.copy()),
    );
    if (result != null) {
      _filter = result..query = _query.text;
      _reload();
    }
  }

  Widget _categoryMatches(String q) {
    final found = searchCategories(q, limit: 8);
    if (found.isEmpty) return const SizedBox.shrink();
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
        children: [
          Center(child: Text('${context.tr('catMatches')}:', style: const TextStyle(fontWeight: FontWeight.w700))),
          const SizedBox(width: 8),
          for (final c in found)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: ActionChip(
                avatar: Icon(categoryIcon(c), size: 18, color: AppColors.primary),
                label: Text(context.pick(c.nameAr, c.nameEn)),
                onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c))),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final activeFilters = _filter.activeCount;
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(children: [
              Expanded(
                child: TextField(
                  controller: _query,
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: context.tr('searchHint'),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.close),
                            onPressed: () {
                              _query.clear();
                              _liveRequest = 0;
                              _storeCount = 0;
                              _filter.query = null;
                              _reload();
                            }),
                  ),
                  onChanged: (_) => setState(() {}),
                  onSubmitted: (_) => _submitSearch(),
                ),
              ),
              const SizedBox(width: 4),
              IconButton.filled(onPressed: _submitSearch, icon: const Icon(Icons.search), tooltip: context.tr('search')),
              IconButton(
                onPressed: _saveAlert,
                icon: const Icon(Icons.notifications_active_outlined),
                tooltip: context.tr('notifyMe'),
              ),
              Badge(
                isLabelVisible: activeFilters > 0,
                label: Text('$activeFilters'),
                child: IconButton.filledTonal(
                  onPressed: _openFilters,
                  icon: const Icon(Icons.tune),
                  tooltip: context.tr('filters'),
                ),
              ),
            ]),
          ),
          // Quick condition + sort chips
          SizedBox(
            height: 44,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              children: [
                for (final c in [null, 'new', 'used'])
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Pill(
                      label: context.tr(c ?? 'all'),
                      selected: _filter.condition == c,
                      onTap: () {
                        _filter.condition = c;
                        _reload();
                      },
                    ),
                  ),
                if (_myCity != null)
                  Padding(
                    padding: const EdgeInsetsDirectional.only(end: 8),
                    child: Pill(
                      icon: Icons.near_me_outlined,
                      label: context.tr('inMyGovernorate'),
                      selected: _filter.governorate == _myCity,
                      onTap: () {
                        _filter.governorate = _filter.governorate == _myCity ? null : _myCity;
                        _reload();
                      },
                    ),
                  ),
                const SizedBox(width: 8),
                PopupMenuButton<String>(
                  initialValue: _filter.sort,
                  onSelected: (s) {
                    _filter.sort = s;
                    _reload();
                  },
                  itemBuilder: (_) => [
                    PopupMenuItem(value: 'newest', child: Text(context.tr('sortNewest'))),
                    PopupMenuItem(value: 'price_asc', child: Text(context.tr('sortPriceLow'))),
                    PopupMenuItem(value: 'price_desc', child: Text(context.tr('sortPriceHigh'))),
                    PopupMenuItem(value: 'rating', child: Text(context.tr('sortRating'))),
                  ],
                  child: Pill(
                    icon: Icons.sort,
                    label: context.tr(switch (_filter.sort) {
                      'price_asc' => 'sortPriceLow',
                      'price_desc' => 'sortPriceHigh',
                      'rating' => 'sortRating',
                      _ => 'sortNewest',
                    }),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _reload,
              child: CustomScrollView(controller: _scroll, slivers: [
                // Sections whose name matches the words (e.g. "جيم" → رياضة وجيم): one tap opens the section.
                if (_filter.categoryId == null && (_filter.query ?? '').trim().length >= 2)
                  SliverToBoxAdapter(child: _categoryMatches(_filter.query!.trim())),
                // Online stores (noon, Jumia, ...) for the typed query
                if ((_filter.query ?? '').trim().length >= 2)
                  SliverToBoxAdapter(
                    child: StoreSearchSection(
                      query: _filter.query!.trim(),
                      categoryId: _filter.categoryId,
                      sort: _filter.sort,
                      liveRequest: _liveRequest,
                      onResults: (n) { if (mounted && n != _storeCount) setState(() => _storeCount = n); },
                    ),
                  ),
                if ((_filter.query ?? '').trim().length >= 2 && _items.isNotEmpty)
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                      child: Row(children: [
                        const Icon(Icons.people_alt_outlined, size: 18, color: Colors.blueGrey),
                        const SizedBox(width: 6),
                        Text(context.tr('fromPeople'), style: const TextStyle(fontWeight: FontWeight.w800)),
                      ]),
                    ),
                  ),
                if (_items.isEmpty && _error != null)
                  SliverFillRemaining(hasScrollBody: false, child: EmptyState(
                    icon: Icons.wifi_off, text: context.tr('error'),
                    action: OutlinedButton(onPressed: _reload, child: Text(context.tr('retry'))),
                  ))
                else if (_items.isEmpty && _done && _storeCount > 0 && (_filter.query ?? '').trim().length >= 2)
                  // Store results are showing above: just offer the alert, don't say "no results".
                  SliverToBoxAdapter(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                      child: Card(
                        child: ListTile(
                          leading: const Icon(Icons.people_alt_outlined),
                          title: Text(context.tr('noPeopleAdsYet'), style: const TextStyle(fontSize: 13.5)),
                          trailing: TextButton.icon(
                            onPressed: _saveAlert,
                            icon: const Icon(Icons.notifications_active_outlined, size: 18),
                            label: Text(context.tr('notifyMe')),
                          ),
                        ),
                      ),
                    ),
                  )
                else if (_items.isEmpty && _done)
                  SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(
                      icon: Icons.search_off,
                      text: '${context.tr('noResults')}\n\n${context.tr('notifyMeHint')}',
                      action: FilledButton.tonalIcon(
                        onPressed: _saveAlert,
                        icon: const Icon(Icons.notifications_active_outlined),
                        label: Text(context.tr('notifyMe')),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                    sliver: SliverGrid.builder(
                      gridDelegate: listingGridDelegate,
                      itemCount: _items.length + (_loading ? (_items.isEmpty ? 4 : 2) : 0),
                      itemBuilder: (_, i) {
                        if (i >= _items.length) return const SkeletonCard();
                        final l = _items[i];
                        return ListingCard(
                          listing: l,
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: l.id))),
                        );
                      },
                    ),
                  ),
                if (_items.isNotEmpty && _error != null)
                  SliverToBoxAdapter(child: Center(child: OutlinedButton(onPressed: _loadMore, child: Text(context.tr('retry'))))),
              ]),
            ),
          ),
        ]),
      ),
    ).webFrame(maxWidth: 1200);
  }
}

class FilterSheet extends StatefulWidget {
  final ListingFilter initial;
  const FilterSheet({super.key, required this.initial});
  @override
  State<FilterSheet> createState() => _FilterSheetState();
}

class _FilterSheetState extends State<FilterSheet> {
  late ListingFilter f = widget.initial;
  late final _year = TextEditingController(text: f.year?.toString() ?? '');
  late final _min = TextEditingController(text: f.minPrice?.toString() ?? '');
  late final _max = TextEditingController(text: f.maxPrice?.toString() ?? '');
  late final _area = TextEditingController(text: f.area ?? '');
  int _detailsKey = 0; // rebuilds the detail fields after "reset"

  @override
  void dispose() {
    _area.dispose();
    _year.dispose();
    _min.dispose();
    _max.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final vehicle = Repo.isVehicle(f.categoryId);
    final make = Repo.makes.where((m) => m.id == f.makeId).firstOrNull;
    final model = Repo.modelsOf(f.makeId).where((m) => m.id == f.modelId).firstOrNull;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(context.tr('filters'),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            ),
            TextButton(
              onPressed: () => setState(() {
                f = ListingFilter(query: f.query, sort: f.sort); // verifiedOnly resets too
                _detailsKey++;
                _area.clear();
                _year.clear();
                _min.clear();
                _max.clear();
              }),
              child: Text(context.tr('reset')),
            ),
          ]),
          const SizedBox(height: 8),
          PickerField(
            label: context.tr('category'),
            value: f.categoryId == null ? null : categoryPathLabel(context, f.categoryId),
            onTap: () async {
              final c = await pickCategory(context);
              if (c == null) return;
              setState(() {
                f.categoryId = c.id;
                f.clearDetails();
                _detailsKey++;
                if (!Repo.isVehicle(c.id)) {
                  // Car fields don't apply outside the vehicles branch.
                  f.makeId = f.modelId = f.year = null;
                  _year.clear();
                }
              });
            },
            onClear: () => setState(() {
              f.categoryId = null;
              f.clearDetails();
            }),
          ),
          DetailFilters(key: ValueKey('${f.categoryId}-$_detailsKey'), f: f),
          const SizedBox(height: 12),
          if (vehicle) ...[
          PickerField(
            label: context.tr('make'),
            value: make == null ? null : context.pick(make.nameAr, make.nameEn),
            onTap: () async {
              final m = await pickFromList(context,
                  title: context.tr('make'), items: Repo.makes, label: (m) => context.pick(m.nameAr, m.nameEn));
              if (m != null) {
                setState(() {
                  f.makeId = m.id;
                  f.modelId = null;
                });
              }
            },
            onClear: () => setState(() {
              f.makeId = null;
              f.modelId = null;
            }),
          ),
          const SizedBox(height: 12),
          PickerField(
            label: context.tr('model'),
            value: model?.name,
            onTap: f.makeId == null
                ? null
                : () async {
                    final m = await pickFromList(context,
                        title: context.tr('model'), items: Repo.modelsOf(f.makeId), label: (m) => m.name);
                    if (m != null) setState(() => f.modelId = m.id);
                  },
            onClear: () => setState(() => f.modelId = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _year,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(labelText: context.tr('year')),
          ),
          ],
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: TextField(
                controller: _min,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: context.tr('priceMin')),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _max,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(labelText: context.tr('priceMax')),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          PickerField(
            label: context.tr('governorate'),
            value: f.governorate == null ? null : governorateName(context, f.governorate),
            onTap: () async {
              final g = await pickFromList(context,
                  title: context.tr('governorate'), items: governorates, label: (g) => context.pick(g.$2, g.$3));
              if (g != null) setState(() => f.governorate = g.$1);
            },
            onClear: () => setState(() => f.governorate = null),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _area,
            decoration: InputDecoration(labelText: context.tr('areaDistrict'), hintText: context.tr('areaHint')),
          ),
          const SizedBox(height: 12),
          Text(context.tr('condition'), style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          SegmentedButton<String>(
            segments: [
              ButtonSegment(value: 'any', label: Text(context.tr('all'))),
              ButtonSegment(value: 'new', label: Text(context.tr('new'))),
              ButtonSegment(value: 'used', label: Text(context.tr('used'))),
            ],
            selected: {f.condition ?? 'any'},
            onSelectionChanged: (s) => setState(() => f.condition = s.first == 'any' ? null : s.first),
          ),
          const SizedBox(height: 8),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            secondary: const VerifiedBadge(),
            title: Text(context.tr('verifiedOnly')),
            value: f.verifiedOnly,
            onChanged: (v) => setState(() => f.verifiedOnly = v),
          ),
          const SizedBox(height: 12),
          FilledButton(
            onPressed: () {
              f.year = int.tryParse(_year.text.trim());
              f.minPrice = num.tryParse(_min.text.trim());
              f.maxPrice = num.tryParse(_max.text.trim());
              f.area = _area.text.trim().isEmpty ? null : _area.text.trim();
              Navigator.pop(context, f);
            },
            child: Text(context.tr('apply')),
          ),
        ]),
      ),
    );
  }
}
