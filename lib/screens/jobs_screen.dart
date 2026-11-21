import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';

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
    'jq_developer', 'jq_designer', 'jq_teacher', 'jq_nurse', 'jq_remote'];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _search(live: _q.text.trim().isNotEmpty));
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
      var res = await Repo.searchJobs(q.isEmpty ? 'jobs' : q, live: false);
      if (live || res.jobs.isEmpty) res = await Repo.searchJobs(q.isEmpty ? 'jobs' : q, live: true);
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

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('jobs'))),
        body: RefreshIndicator(
          onRefresh: () => _search(live: false),
          child: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
            TextField(
              controller: _q,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: context.tr('jobsHint'),
                prefixIcon: const Icon(Icons.work_outline),
                suffixIcon: IconButton(icon: const Icon(Icons.search), onPressed: _search),
              ),
              onSubmitted: (_) => _search(),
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
                    _search();
                  },
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(context.tr('jobsFrom'), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
            else if (_searched && _jobs.isEmpty)
              EmptyState(icon: Icons.work_off_outlined, text: context.tr(_limited ? 'storesLimit' : 'noJobs'))
            else
              for (final j in _jobs) _JobCard(j),
          ]),
        ),
      );
}

class _JobCard extends StatelessWidget {
  final ExternalJob j;
  const _JobCard(this.j);

  @override
  Widget build(BuildContext context) => Card(
        margin: const EdgeInsets.only(bottom: 10),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () => launchUrl(Uri.parse(j.url), mode: LaunchMode.externalApplication),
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
                      Text('${context.tr('via')} ${j.via}',
                          style: const TextStyle(fontSize: 12, color: Colors.blueGrey, fontWeight: FontWeight.w700)),
                    const Spacer(),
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
        Icon(icon, size: 14, color: Colors.grey.shade600),
        const SizedBox(width: 3),
        Text(text, style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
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
