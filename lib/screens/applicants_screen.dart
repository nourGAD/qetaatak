import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../repo.dart';

/// One CV sent from CV Match to a hiring ad.
class JobApplicant {
  final int id;
  final String name, title, phone, email, location, message, cvPath;
  final int? score;
  final double? years;
  final List<String> skills;
  final DateTime createdAt;
  final bool seen;

  JobApplicant.fromMap(Map<String, dynamic> m)
      : id = (m['id'] as num).toInt(),
        name = (m['name'] ?? '').toString(),
        title = (m['title'] ?? '').toString(),
        phone = (m['phone'] ?? '').toString(),
        email = (m['email'] ?? '').toString(),
        location = (m['location'] ?? '').toString(),
        message = (m['message'] ?? '').toString(),
        cvPath = (m['cv_path'] ?? '').toString(),
        score = (m['score'] as num?)?.toInt(),
        years = (m['years'] as num?)?.toDouble(),
        skills = ((m['skills'] as List?) ?? const []).map((e) => e.toString()).toList(),
        createdAt = DateTime.tryParse((m['created_at'] ?? '').toString())?.toLocal() ?? DateTime.now(),
        seen = m['seen_at'] != null;
}

class JobApplicantsApi {
  static Future<({int total, int fresh})> count(int listingId) async {
    try {
      final r = await db.rpc('job_applications_count', params: {'p_listing': listingId});
      final m = Map<String, dynamic>.from(r as Map);
      return (total: (m['total'] as num? ?? 0).toInt(), fresh: (m['new'] as num? ?? 0).toInt());
    } catch (_) {
      return (total: 0, fresh: 0);
    }
  }

  static Future<List<JobApplicant>> list(int listingId) async {
    final rows = await db
        .from('job_applications')
        .select('id, name, title, phone, email, location, score, years, skills, message, cv_path, seen_at, created_at')
        .eq('listing_id', listingId)
        .order('score', ascending: false, nullsFirst: false)
        .order('created_at', ascending: false);
    return (rows as List).map((e) => JobApplicant.fromMap(Map<String, dynamic>.from(e as Map))).toList();
  }

  static Future<void> markSeen(int id) =>
      db.from('job_applications').update({'seen_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  static Future<void> remove(JobApplicant a) async {
    try {
      await db.storage.from('job-cvs').remove([a.cvPath]);
    } catch (_) {}
    await db.from('job_applications').delete().eq('id', a.id);
  }

  static Future<String> cvLink(JobApplicant a) => db.storage.from('job-cvs').createSignedUrl(a.cvPath, 600);
}

/// "Applicants (N)" button shown to the owner of a hiring ad.
class ApplicantsButton extends StatefulWidget {
  final int listingId;
  final String title;
  const ApplicantsButton({super.key, required this.listingId, required this.title});

  @override
  State<ApplicantsButton> createState() => _ApplicantsButtonState();
}

class _ApplicantsButtonState extends State<ApplicantsButton> {
  ({int total, int fresh})? _count;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final c = await JobApplicantsApi.count(widget.listingId);
    if (mounted) setState(() => _count = c);
  }

  @override
  Widget build(BuildContext context) {
    final c = _count;
    return Card(
      margin: const EdgeInsets.only(top: 12),
      color: const Color(0xFFEFF6FF),
      child: ListTile(
        leading: const Icon(Icons.badge_outlined, color: Color(0xFF1D4ED8)),
        title: Text('${context.tr('applicants')} (${c?.total ?? 0})', style: const TextStyle(fontWeight: FontWeight.w800)),
        subtitle: Text(
          c == null || c.total == 0 ? context.tr('applicantsNone') : '${c.fresh} ${context.tr('applicantsNew')}',
          style: const TextStyle(fontSize: 12.5),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          await Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ApplicantsScreen(listingId: widget.listingId, title: widget.title)));
          _load();
        },
      ),
    );
  }
}

class ApplicantsScreen extends StatefulWidget {
  final int listingId;
  final String title;
  const ApplicantsScreen({super.key, required this.listingId, required this.title});

  @override
  State<ApplicantsScreen> createState() => _ApplicantsScreenState();
}

class _ApplicantsScreenState extends State<ApplicantsScreen> {
  List<JobApplicant>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final items = await JobApplicantsApi.list(widget.listingId);
      if (mounted) setState(() { _items = items; _error = null; });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Color _scoreColor(int s) => s >= 75 ? const Color(0xFF2B8A3E) : s >= 50 ? const Color(0xFFE67700) : const Color(0xFF868E96);

  Future<void> _open(JobApplicant a) async {
    if (!a.seen) JobApplicantsApi.markSeen(a.id).then((_) => _load()).catchError((_) {});
    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => _ApplicantSheet(applicant: a, adTitle: widget.title, onDeleted: () {
        Navigator.of(ctx).pop();
        _load();
      }),
    );
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('applicants'))),
      body: _error != null
          ? Center(child: TextButton(onPressed: _load, child: Text(context.tr('retry'))))
          : items == null
              ? const Center(child: CircularProgressIndicator())
              : items.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(context.tr('applicantsNoneLong'), textAlign: TextAlign.center, style: const TextStyle(height: 1.6)),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _load,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length + 1,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, i) {
                          if (i == 0) {
                            return Text(context.tr('applicantsSorted'), style: const TextStyle(fontSize: 12.5, color: Color(0xFF868E96)));
                          }
                          final a = items[i - 1];
                          return Card(
                            child: ListTile(
                              onTap: () => _open(a),
                              leading: CircleAvatar(
                                backgroundColor: a.score == null ? const Color(0xFFE9ECEF) : _scoreColor(a.score!).withValues(alpha: 0.15),
                                child: Text(a.score == null ? '?' : '${a.score}%',
                                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: a.score == null ? null : _scoreColor(a.score!))),
                              ),
                              title: Row(children: [
                                Expanded(child: Text(a.name, style: const TextStyle(fontWeight: FontWeight.w800))),
                                if (!a.seen)
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                    decoration: BoxDecoration(color: const Color(0xFFE03131), borderRadius: BorderRadius.circular(8)),
                                    child: Text(context.tr('newBadge'), style: const TextStyle(color: Colors.white, fontSize: 11)),
                                  ),
                              ]),
                              subtitle: Text(
                                [
                                  if (a.title.isNotEmpty) a.title,
                                  if (a.years != null && a.years! > 0) '${a.years!.toStringAsFixed(a.years! % 1 == 0 ? 0 : 1)} ${context.tr('yearsShort')}',
                                  if (a.location.isNotEmpty) a.location,
                                ].join(' · '),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                              trailing: const Icon(Icons.chevron_right),
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}

class _ApplicantSheet extends StatelessWidget {
  final JobApplicant applicant;
  final String adTitle;
  final VoidCallback onDeleted;
  const _ApplicantSheet({required this.applicant, required this.adTitle, required this.onDeleted});

  String _waNumber(String p) {
    var d = p.replaceAll(RegExp(r'[^0-9]'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.startsWith('01') && d.length == 11) d = '2$d'; // Egyptian mobile
    if (d.startsWith('05') && d.length == 10) d = '966${d.substring(1)}'; // Saudi mobile
    return d;
  }

  Future<void> _launch(BuildContext context, Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('error'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final a = applicant;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(a.name, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
          if (a.title.isNotEmpty) Text(a.title, style: const TextStyle(color: Color(0xFF495057))),
          if (a.score != null) ...[
            const SizedBox(height: 6),
            Text('${context.tr('applicantMatch')}: ${a.score}%', style: const TextStyle(fontWeight: FontWeight.w700)),
          ],
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () async {
              try {
                final url = await JobApplicantsApi.cvLink(a);
                if (context.mounted) await _launch(context, Uri.parse(url));
              } catch (_) {
                if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('error'))));
              }
            },
            icon: const Icon(Icons.picture_as_pdf_outlined),
            label: Text(context.tr('openCv')),
          ),
          const SizedBox(height: 8),
          Row(children: [
            if (a.phone.isNotEmpty) ...[
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _launch(context, Uri.parse('tel:${a.phone}')),
                  icon: const Icon(Icons.call_outlined),
                  label: Text(context.tr('call')),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _launch(
                      context,
                      Uri.parse('https://wa.me/${_waNumber(a.phone)}?text=${Uri.encodeComponent('${context.tr('applicantWaHello')} "$adTitle"')}')),
                  icon: const Icon(Icons.chat_outlined),
                  label: const Text('WhatsApp'),
                ),
              ),
            ],
            if (a.phone.isEmpty && a.email.isNotEmpty)
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () => _launch(context, Uri.parse('mailto:${a.email}?subject=${Uri.encodeComponent(adTitle)}')),
                  icon: const Icon(Icons.email_outlined),
                  label: Text(a.email, overflow: TextOverflow.ellipsis),
                ),
              ),
          ]),
          if (a.phone.isNotEmpty && a.email.isNotEmpty)
            TextButton.icon(
              onPressed: () => _launch(context, Uri.parse('mailto:${a.email}?subject=${Uri.encodeComponent(adTitle)}')),
              icon: const Icon(Icons.email_outlined),
              label: Text(a.email),
            ),
          if (a.skills.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: a.skills.take(12).map((s) => Chip(label: Text(s), visualDensity: VisualDensity.compact)).toList()),
          ],
          if (a.message.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(context.tr('coverLetter'), style: const TextStyle(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            Text(a.message, style: const TextStyle(height: 1.6)),
          ],
          const SizedBox(height: 12),
          TextButton.icon(
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFE03131)),
            onPressed: () async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (d) => AlertDialog(
                  content: Text(context.tr('applicantDeleteQ')),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(d, false), child: Text(context.tr('cancel'))),
                    TextButton(onPressed: () => Navigator.pop(d, true), child: Text(context.tr('delete'))),
                  ],
                ),
              );
              if (ok == true) {
                await JobApplicantsApi.remove(a);
                onDeleted();
              }
            },
            icon: const Icon(Icons.delete_outline),
            label: Text(context.tr('applicantDelete')),
          ),
        ]),
      ),
    );
  }
}
