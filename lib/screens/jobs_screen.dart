import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import '../external_links.dart';

import '../l10n/strings.dart';
import '../models.dart';
import '../our_apps.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'edit_listing_screen.dart';
import 'listing_screen.dart';
import 'shell.dart';

/// Jobs from job sites in Egypt (Wuzzuf, LinkedIn, Bayt, Indeed... through Google Jobs).
class JobsScreen extends StatefulWidget {
  final String initialQuery;
  const JobsScreen({super.key, this.initialQuery = ''});
  @override
  State<JobsScreen> createState() => _JobsScreenState();
}

class _JobsScreenState extends State<JobsScreen> {
  late final _q = TextEditingController(text: widget.initialQuery);
  List<ExternalJob> _jobs = const [];
  bool _loading = false, _searched = false, _limited = false;

  static const _quick = ['jq_accountant', 'jq_sales', 'jq_customer_service', 'jq_driver', 'jq_engineer',
    'jq_agri_eng', 'jq_mech_eng', 'jq_petro_eng', 'jq_electrician', 'jq_doctor',
    'jq_developer', 'jq_designer', 'jq_teacher', 'jq_nurse', 'jq_remote'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _loadPosts();
      _search(live: false);
    });
  }

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  /// live=false shows saved jobs (free); live=true asks the job sites (counts toward the daily limit).
  Future<void> _search({bool live = true}) async {
    final q = _q.text.trim();
    setState(() => _loading = true);
    try {
      // Saved jobs are free; the job sites are asked only when the person taps "search the sites".
      // "Refresh from the sites" with no search words: refresh the common jobs (at most twice a day).
      if (live && q.isEmpty) await Repo.pullFresh('jobs_pull');
      final res = await Repo.searchJobs(q.isEmpty ? 'jobs' : q, live: live && q.isNotEmpty);
      if (!mounted) return;
      setState(() {
        _jobs = res.jobs;
        _limited = res.limited;
        _searched = true;
      });
      if (q.isNotEmpty) Repo.trackSearch(q, null);
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  // ---- Jobs posted in Qetaatak ----
  List<Listing> _posts = const [];
  bool _postsLoading = true;

  Future<void> _loadPosts() async {
    setState(() => _postsLoading = true);
    try {
      await Repo.loadLookups();
      final jobs = Repo.topCategories.where((c) => c.nameEn == 'Jobs').firstOrNull;
      final q = _q.text.trim();
      final list = jobs == null
          ? <Listing>[]
          : await Repo.fetchListings(ListingFilter(categoryId: jobs.id, query: q.isEmpty ? null : q));
      if (mounted) setState(() => _posts = list);
    } catch (_) {
    } finally {
      if (mounted) setState(() => _postsLoading = false);
    }
  }

  /// Post a job (hiring) or a "looking for work" ad.
  Future<void> _post() async {
    if (!await requireAuth(context) || !mounted) return;
    await Repo.loadLookups();
    if (!mounted) return;
    final jobs = Repo.topCategories.where((c) => c.nameEn == 'Jobs').firstOrNull;
    final subs = jobs == null ? <Category>[] : Repo.childrenOf(jobs.id);
    final pick = await showModalBottomSheet<Category>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final c in subs)
            ListTile(
              leading: Icon(c.nameEn == 'Hiring' ? Icons.campaign_outlined : Icons.person_search_outlined,
                  color: AppColors.primary),
              title: Text(context.tr(c.nameEn == 'Hiring' ? 'postHiring' : 'postLooking'),
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: Text(context.tr(c.nameEn == 'Hiring' ? 'postHiringSub' : 'postLookingSub')),
              onTap: () => Navigator.pop(ctx, c),
            ),
        ]),
      ),
    );
    if (pick == null || !mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => EditListingScreen(initialCategoryId: pick.id)));
    _loadPosts();
  }

  Widget _searchBox(VoidCallback onSearch) => Column(children: [
        TextField(
          controller: _q,
          textInputAction: TextInputAction.search,
          decoration: InputDecoration(
            hintText: context.tr('jobsHint'),
            prefixIcon: const Icon(Icons.work_outline),
            suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: onSearch),
          ),
          onSubmitted: (_) => onSearch(),
        ),
        const SizedBox(height: 10),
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
                onSearch();
              },
            ),
          ),
        ),
      ]);

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: Text(context.tr('jobs')),
            bottom: TabBar(tabs: [
              Tab(text: context.tr('jobsSites')),
              Tab(text: context.tr('jobsHere')),
            ]),
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: _post,
            icon: const Icon(Icons.add),
            label: Text(context.tr('postJob')),
          ),
          body: TabBarView(children: [
            // Jobs from job sites
            RefreshIndicator(
              onRefresh: () => _search(live: false),
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
                const CvMatchBanner(),
                const SizedBox(height: 8),
                _searchBox(() => _search(live: false)),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: _loading ? null : () => _search(live: true),
                  icon: const Icon(Icons.refresh),
                  label: Text(context.tr('refreshFromSites')),
                ),
                const SizedBox(height: 6),
                Text(context.tr('jobsFrom'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                if (_loading)
                  const LoadingSkeleton(count: 4)
                else if (_searched && _jobs.isEmpty)
                  EmptyState(icon: Icons.work_off_outlined, text: context.tr(_limited ? 'storesLimit' : 'noJobs'))
                else ...[
                  Text(context.tr('jobsCount', args: {'n': '${_jobs.length}'}), style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 6),
                  for (final j in _jobs) _JobCard(j),
                ],
              ]),
            ),
            // Jobs posted in the app
            RefreshIndicator(
              onRefresh: _loadPosts,
              child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 96), children: [
                const CvMatchBanner(),
                const SizedBox(height: 8),
                _searchBox(_loadPosts),
                const SizedBox(height: 10),
                if (_postsLoading)
                  const LoadingSkeleton(count: 4)
                else if (_posts.isEmpty)
                  EmptyState(
                    icon: Icons.work_outline,
                    text: context.tr('noJobPosts'),
                    action: FilledButton.icon(onPressed: _post, icon: const Icon(Icons.add), label: Text(context.tr('postJob'))),
                  )
                else
                  for (final l in _posts) _PostCard(l),
              ]),
            ),
          ]),
        ).webFrame(maxWidth: 1160),
      );
}

/// A job posted in Qetaatak (hiring or looking for work).
class _PostCard extends StatelessWidget {
  final Listing l;
  const _PostCard(this.l);

  @override
  Widget build(BuildContext context) {
    final hiring = Repo.category(l.categoryId)?.nameEn == 'Hiring';
    final type = l.attrs['job_type'];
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
                width: 52,
                height: 52,
                child: l.images.isNotEmpty
                    ? NetImage(l.images.first)
                    : Container(
                        color: (hiring ? AppColors.primary : const Color(0xFF1C7ED6)).withValues(alpha: 0.1),
                        child: Icon(hiring ? Icons.campaign_outlined : Icons.person_search_outlined,
                            color: hiring ? AppColors.primary : const Color(0xFF1C7ED6)),
                      ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(
                    color: (hiring ? AppColors.primary : const Color(0xFF1C7ED6)).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(context.tr(hiring ? 'hiringBadge' : 'lookingBadge'),
                      style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: hiring ? AppColors.primary : const Color(0xFF1C7ED6))),
                ),
                const SizedBox(height: 4),
                Text(l.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                if (l.attrs['company'] != null) Text('${l.attrs['company']}', style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Wrap(spacing: 10, runSpacing: 4, children: [
                  if (l.governorate != null) _Meta(Icons.place_outlined, governorateName(context, l.governorate)),
                  if (type != null) _Meta(Icons.schedule, context.tr('jt_$type')),
                  _Meta(Icons.payments_outlined, listingPrice(context, l.price)),
                  _Meta(Icons.history, context.timeAgo(l.createdAt)),
                ]),
                if (hiring)
                  Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: TailorCvButton(
                      title: l.title,
                      company: l.attrs['company']?.toString(),
                      description: l.description,
                      listingId: l.id,
                    ),
                  ),
              ]),
            ),
          ]),
        ),
      ),
    );
  }
}

class _JobCard extends StatelessWidget {
  final ExternalJob j;
  const _JobCard(this.j);

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => openExternalLink(context, j.url),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 48,
                  height: 48,
                  color: AppColors.primary.withValues(alpha: 0.08),
                  child: j.logo == null
                      ? const Icon(Icons.business, color: AppColors.primary)
                      : Image.network(j.logo!, fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const Icon(Icons.business, color: AppColors.primary)),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(j.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  if (j.company != null) Text(j.company!, style: const TextStyle(fontWeight: FontWeight.w600)),
                  const SizedBox(height: 4),
                  Wrap(spacing: 10, runSpacing: 4, children: [
                    if (j.location != null) _Meta(Icons.place_outlined, j.location!),
                    if (j.jobType != null) _Meta(Icons.schedule, j.jobType!),
                    if (j.posted != null) _Meta(Icons.history, j.posted!),
                  ]),
                  const SizedBox(height: 6),
                  Row(children: [
                    if (j.via != null)
                      Flexible(
                        child: Text('${context.tr('via')} ${j.via}',
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.w700)),
                      ),
                    const Spacer(),
                    TailorCvButton(title: j.title, company: j.company, url: j.url),
                    Text(context.tr('applyNow'),
                        style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
                    const SizedBox(width: 4),
                    const Icon(Icons.open_in_new, size: 14, color: AppColors.primary),
                  ]),
                ]),
              ),
            ]),
          ),
        ),
      );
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

/// Card on the Jobs category page that opens jobs from job sites.
class JobsBanner extends StatelessWidget {
  final String query;
  const JobsBanner({super.key, this.query = ''});
  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobsScreen(initialQuery: query))),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF13286B), Color(0xFF1C4FB8)]),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Row(children: [
            const Icon(Icons.work_outline, color: Colors.white, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('jobsBannerTitle'),
                    style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 16)),
                Text(context.tr('jobsBannerSub'), style: const TextStyle(color: Colors.white70, fontSize: 12)),
              ]),
            ),
            const Icon(Icons.chevron_right, color: Colors.white),
          ]),
        ),
      );
}
