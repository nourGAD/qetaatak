import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import '../external_links.dart';

import '../details.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'edit_listing_screen.dart';
import 'listing_screen.dart';
import 'shell.dart';

/// Lessons & courses: teachers post lessons, students ask for a teacher, anyone can start a study group.
class LessonsScreen extends StatefulWidget {
  const LessonsScreen({super.key});
  @override
  State<LessonsScreen> createState() => _LessonsScreenState();
}

class _LessonsScreenState extends State<LessonsScreen> {
  final _q = TextEditingController();
  Category? _root;
  int? _kind; // subcategory id (null = all)
  String? _level, _mode;
  List<Listing> _items = const [];
  bool _loading = true;
  List<ExternalProduct> _web = const [];
  bool _webLoading = false;
  int _generation = 0, _webGeneration = 0;
  String? _webType;

  // Subcategories shown as kinds, in this order.
  static const _kinds = ['Private Lessons', 'Study Groups', 'Teacher Wanted', 'Online Courses', 'Courses', 'Languages'];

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

  List<Category> get _subs {
    if (_root == null) return const [];
    final subs = Repo.childrenOf(_root!.id);
    return [
      for (final k in _kinds) ...subs.where((c) => c.nameEn == k),
    ];
  }

  Future<void> _load() async {
    if (!mounted) return;
    final gen = ++_generation;
    final webGen = ++_webGeneration;
    final q = _q.text.trim();
    final kind = _kind, level = _level, mode = _mode;
    setState(() { _loading = true; _items = const []; _web = const []; _webLoading = false; });
    try {
      await Repo.loadLookups();
      if (!mounted || gen != _generation) return;
      _root ??= Repo.topCategories.where((c) => c.nameEn == 'Education & Courses').firstOrNull;
      if (_root == null) return;
      var list = await Repo.fetchListings(ListingFilter(categoryId: kind ?? _root!.id, query: q.isEmpty ? null : q));
      list = list
          .where((l) => (level == null || l.attrs['level'] == level) && (mode == null || l.attrs['mode'] == mode))
          .toList();
      if (mounted && gen == _generation) setState(() => _items = list);
    } catch (_) {
    } finally {
      if (mounted && gen == _generation) setState(() => _loading = false);
    }
    if (mounted && gen == _generation && webGen == _webGeneration) await _loadWeb();
  }

  /// Videos and courses from the internet: saved ones right away, a fresh search only on tap.
  Future<void> _loadWeb({bool live = false}) async {
    if (!mounted) return;
    final gen = ++_webGeneration;
    final query = [ _q.text.trim(), if (_level != null) context.tr(_level!) ].where((v) => v.isNotEmpty).join(" ");
    setState(() { _webLoading = true; _web = const []; });
    try {
      final r = await Repo.webLessons(query, live: live);
      if (!mounted || gen != _webGeneration) return;
      setState(() => _web = r.items);
      if (live && r.limited) showSnack(context, context.tr('storesLimit'));
    } catch (_) {
    } finally {
      if (mounted && gen == _webGeneration) setState(() => _webLoading = false);
    }
  }

  Future<void> _post() async {
    if (!await requireAuth(context) || !mounted) return;
    final pick = await showModalBottomSheet<Category>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final c in _subs.where((c) => c.nameEn != 'Courses' && c.nameEn != 'Languages'))
            ListTile(
              leading: Icon(_icon(c.nameEn), color: AppColors.primary),
              title: Text(context.tr('post_${_key(c.nameEn)}'), style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(context.tr('post_${_key(c.nameEn)}_sub')),
              onTap: () => Navigator.pop(ctx, c),
            ),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditListingScreen(initialCategoryId: pick.id)));
    if (mounted) _load();
  }

  static String _key(String nameEn) => switch (nameEn) {
        'Private Lessons' => 'lesson',
        'Study Groups' => 'group',
        'Teacher Wanted' => 'teacher',
        _ => 'course',
      };

  static IconData _icon(String nameEn) => switch (nameEn) {
        'Private Lessons' => Icons.co_present_outlined,
        'Study Groups' => Icons.groups_outlined,
        'Teacher Wanted' => Icons.person_search_outlined,
        _ => Icons.laptop_chromebook_outlined,
      };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('📚 ${context.tr('lessons')}')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _post,
          icon: const Icon(Icons.add),
          label: Text(context.tr('postLesson')),
        ),
        body: RefreshIndicator(
          onRefresh: _load,
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
            TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(hintText: context.tr('lessonsHint'), prefixIcon: const Icon(Icons.search)),
              onSubmitted: (_) => _load(),
            ),
            const SizedBox(height: 10),
            _Row(children: [
              Pill(label: context.tr('all'), selected: _kind == null, onTap: () {
                _kind = null;
                _load();
              }),
              for (final c in _subs)
                Pill(
                  label: context.pick(c.nameAr, c.nameEn),
                  icon: _icon(c.nameEn),
                  selected: _kind == c.id,
                  onTap: () {
                    _kind = _kind == c.id ? null : c.id;
                    _load();
                  },
                ),
            ]),
            const SizedBox(height: 6),
            _Row(children: [
              for (final lv in Details.levels)
                Pill(label: context.tr(lv), selected: _level == lv, onTap: () {
                  _level = _level == lv ? null : lv;
                  _load();
                }),
            ]),
            const SizedBox(height: 6),
            _Row(children: [
              for (final m in Details.modes)
                Pill(label: context.tr(m), selected: _mode == m, onTap: () {
                  _mode = _mode == m ? null : m;
                  _load();
                }),
            ]),
            const SizedBox(height: 10),
            _Row(children: [
              Pill(label: context.tr('all'), selected: _webType == null, onTap: () => setState(() => _webType = null)),
              Pill(label: context.tr('lessonVideos'), selected: _webType == 'video', onTap: () => setState(() => _webType = 'video')),
              Pill(label: context.tr('lessonCourses'), selected: _webType == 'course', onTap: () => setState(() => _webType = 'course')),
            ]),
            _WebLessons(items: _web.where((p) => _webType == null || (p.source.startsWith('YouTube') == (_webType == 'video'))).toList(), loading: _webLoading, onSearch: () => _loadWeb(live: true)),
            const SizedBox(height: 10),
            if (_loading)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (_items.isEmpty)
              EmptyState(
                icon: Icons.school_outlined,
                text: context.tr('noLessons'),
                action: FilledButton.icon(onPressed: _post, icon: const Icon(Icons.add), label: Text(context.tr('postLesson'))),
              )
            else
              for (final l in _items) _LessonCard(l),
          ]),
        ),
      ).webFrame(maxWidth: 1100);
}

class _Row extends StatelessWidget {
  final List<Widget> children;
  const _Row({required this.children});
  @override
  Widget build(BuildContext context) => SizedBox(
        height: 38,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          itemCount: children.length,
          separatorBuilder: (_, __) => const SizedBox(width: 6),
          itemBuilder: (_, i) => children[i],
        ),
      );
}

class _LessonCard extends StatelessWidget {
  final Listing l;
  const _LessonCard(this.l);

  @override
  Widget build(BuildContext context) {
    final cat = Repo.category(l.categoryId);
    final a = l.attrs;
    final group = cat?.nameEn == 'Study Groups';
    final wanted = cat?.nameEn == 'Teacher Wanted';
    final color = group ? const Color(0xFF1C7ED6) : wanted ? const Color(0xFF862E9C) : AppColors.primary;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: l.id))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: SizedBox(
                width: 56,
                height: 56,
                child: l.images.isNotEmpty
                    ? NetImage(l.images.first)
                    : Container(
                        color: color.withValues(alpha: 0.1),
                        child: Icon(group ? Icons.groups : wanted ? Icons.person_search : Icons.school, color: color),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Wrap(spacing: 6, runSpacing: 4, children: [
                  if (cat != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(6)),
                      child: Text(context.pick(cat.nameAr, cat.nameEn),
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: color)),
                    ),
                  if (a['subject'] != null)
                    Text('${a['subject']}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800)),
                ]),
                const SizedBox(height: 4),
                Text(l.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 4),
                Wrap(spacing: 10, runSpacing: 4, children: [
                  if (a['level'] != null) _Meta(Icons.school_outlined, context.tr('${a['level']}')),
                  if (a['mode'] != null) _Meta(Icons.place_outlined, context.tr('${a['mode']}')),
                  if (l.governorate != null) _Meta(Icons.location_city, governorateName(context, l.governorate)),
                  if (group && a['seats'] != null) _Meta(Icons.groups_outlined, context.tr('seatsN', args: {'n': '${a['seats']}'})),
                  _Meta(Icons.payments_outlined, listingPrice(context, l.price)),
                ]),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _Meta extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Meta(this.icon, this.text);
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icon, size: 14, color: Theme.of(context).colorScheme.onSurfaceVariant),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      ]);
}


/// YouTube explanations and online courses (Udemy, Coursera, Edraak, almentor), opened outside the app.
class _WebLessons extends StatelessWidget {
  final List<ExternalProduct> items;
  final bool loading;
  final VoidCallback onSearch;
  const _WebLessons({required this.items, required this.loading, required this.onSearch});

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          const Icon(Icons.play_circle_outline, color: Colors.red),
          const SizedBox(width: 6),
          Expanded(
            child: Text(context.tr('webLessons'), style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
          TextButton.icon(
            onPressed: loading ? null : onSearch,
            icon: loading
                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.travel_explore, size: 18),
            label: Text(context.tr('searchWebLessons')),
          ),
        ]),
        if (items.isEmpty && !loading)
          Text(context.tr('webLessonsEmpty'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant))
        else
          SizedBox(
            height: 190,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(width: 10),
              itemBuilder: (_, i) {
                final p = items[i];
                final video = p.source.startsWith('YouTube');
                return SizedBox(
                  width: 200,
                  child: Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () => openExternalLink(context, p.productUrl),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        AspectRatio(
                          aspectRatio: 16 / 9,
                          child: Stack(fit: StackFit.expand, children: [
                            NetImage(p.imageUrl),
                            if (video)
                              const Center(child: Icon(Icons.play_circle_fill, color: Colors.white, size: 40)),
                          ]),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
                          child: Text(p.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, height: 1.3)),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 2, 8, 0),
                          child: Text(p.source, maxLines: 1, overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, color: video ? Colors.red.shade700 : Colors.blueGrey)),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          ),
      ]);
}
