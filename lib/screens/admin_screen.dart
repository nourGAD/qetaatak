import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'listing_screen.dart';
import 'seller_screen.dart';

/// Admin panel (only shown to admins; every action is checked again in the database).
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 4,
        child: Scaffold(
          appBar: AppBar(
            title: Text(context.tr('adminPanel')),
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              Tab(text: context.tr('adminStats')),
              Tab(text: context.tr('adminRequests')),
              Tab(text: context.tr('adminReports')),
              Tab(text: context.tr('adminUsers')),
            ]),
          ),
          body: const TabBarView(children: [_Stats(), _Requests(), _Reports(), _Users()]),
        ),
      );
}

/// Shared loader: shows a spinner, an error with retry, or the content.
class _Loader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T, VoidCallback reload) builder;
  const _Loader({super.key, required this.load, required this.builder});
  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _f = widget.load();
  void _reload() => setState(() => _f = widget.load());

  @override
  void didUpdateWidget(covariant _Loader<T> old) {
    super.didUpdateWidget(old);
    if (old.key != widget.key) _reload();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _f,
        builder: (context, s) {
          if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
          if (s.hasError) {
            return EmptyState(
              icon: Icons.error_outline,
              text: '${context.tr('error')}\n\n${s.error.toString().split('\n').first}',
              action: OutlinedButton(onPressed: _reload, child: Text(context.tr('retry'))),
            );
          }
          return RefreshIndicator(
            onRefresh: () async => _reload(),
            child: widget.builder(context, s.data as T, _reload),
          );
        },
      );
}

Future<void> _run(BuildContext context, Future<dynamic> Function() action, VoidCallback reload, {String? done}) async {
  try {
    await action();
    if (context.mounted) showSnack(context, done ?? context.tr('done'));
    reload();
  } catch (e) {
    if (context.mounted) showSnack(context, '${context.tr('error')}: ${e.toString().split('\n').first}');
  }
}

Future<bool> _confirm(BuildContext context, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('cancel'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('confirm'))),
        ],
      ),
    ) ==
    true;

// ---------------------------------------------------------------------------

class _Stats extends StatelessWidget {
  const _Stats();

  static const _items = <(String, IconData)>[
    ('users', Icons.people_alt_outlined),
    ('new_users_7d', Icons.person_add_alt),
    ('active_today', Icons.bolt),
    ('active_7d', Icons.timeline),
    ('listings_active', Icons.sell_outlined),
    ('listings_sold', Icons.check_circle_outline),
    ('featured_now', Icons.star_outline_rounded),
    ('stores', Icons.storefront_outlined),
    ('pending_featured', Icons.hourglass_top),
    ('pending_stores', Icons.hourglass_bottom),
    ('listing_reports', Icons.flag_outlined),
    ('user_reports', Icons.report_outlined),
    ('alerts', Icons.notifications_active_outlined),
    ('messages_7d', Icons.chat_bubble_outline),
  ];

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
        load: Repo.adminStats,
        builder: (context, s, _) => GridView.builder(
          padding: const EdgeInsets.all(12),
          gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 220, mainAxisExtent: 92, crossAxisSpacing: 10, mainAxisSpacing: 10),
          itemCount: _items.length,
          itemBuilder: (_, i) {
            final (key, icon) = _items[i];
            return Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Icon(icon, size: 18, color: AppColors.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(context.tr('st_$key'),
                        maxLines: 1, overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                  ),
                ]),
                const Spacer(),
                Text('${s[key] ?? 0}', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
              ]),
            );
          },
        ),
      );
}

// ---------------------------------------------------------------------------

class _Requests extends StatelessWidget {
  const _Requests();

  @override
  Widget build(BuildContext context) => _Loader<List<Map<String, dynamic>>>(
        load: Repo.adminRequests,
        builder: (context, rows, reload) {
          if (rows.isEmpty) return ListView(children: [EmptyState(icon: Icons.inbox_outlined, text: context.tr('nothingHere'))]);
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final r = rows[i];
              final kind = r['kind'] as String;
              final id = r['id'] as int;
              final status = r['status'] as String;
              final featured = kind == 'featured';
              final phone = r['user_phone'] as String?;
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(featured ? Icons.star_rounded : Icons.storefront,
                          color: featured ? const Color(0xFFF59F00) : const Color(0xFF2B8A3E)),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          featured
                              ? context.tr('reqFeatured', args: {'n': '${r['extra']}'})
                              : context.tr('reqStore', args: {'n': '${r['extra']}'}),
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      _Status(status),
                    ]),
                    const SizedBox(height: 6),
                    Text('${r['detail'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
                    Text('${r['user_name'] ?? '—'} · ${r['user_email'] ?? ''}${phone == null ? '' : ' · $phone'}',
                        style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
                    Text(context.timeAgo(DateTime.parse(r['created_at'] as String)),
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      if (status == 'pending') ...[
                        FilledButton.tonal(
                          onPressed: () async {
                            if (await _confirm(context, context.tr('activateConfirm'))) {
                              if (context.mounted) await _run(context, () => Repo.adminActivate(kind, id), reload);
                            }
                          },
                          child: Text(context.tr('activate')),
                        ),
                        OutlinedButton(
                          onPressed: () => _run(context, () => Repo.adminReject(kind, id), reload),
                          child: Text(context.tr('reject')),
                        ),
                      ],
                      if (r['listing_id'] != null)
                        TextButton(
                          onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                              builder: (_) => ListingScreen(listingId: r['listing_id'] as int))),
                          child: Text(context.tr('viewListing')),
                        ),
                      if (phone != null)
                        TextButton(
                          onPressed: () => launchUrl(Uri(scheme: 'tel', path: phone)),
                          child: Text(context.tr('call')),
                        ),
                    ]),
                  ]),
                ),
              );
            },
          );
        },
      );
}

class _Status extends StatelessWidget {
  final String status;
  const _Status(this.status);
  @override
  Widget build(BuildContext context) {
    final color = switch (status) {
      'active' => const Color(0xFF2B8A3E),
      'rejected' => Colors.red,
      _ => const Color(0xFFE67700),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(context.tr('status_$status'), style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.w700)),
    );
  }
}

// ---------------------------------------------------------------------------

class _Reports extends StatelessWidget {
  const _Reports();

  @override
  Widget build(BuildContext context) => _Loader<List<Map<String, dynamic>>>(
        load: Repo.adminReports,
        builder: (context, rows, reload) {
          if (rows.isEmpty) return ListView(children: [EmptyState(icon: Icons.verified_user_outlined, text: context.tr('noReports'))]);
          return ListView.builder(
            padding: const EdgeInsets.all(12),
            itemCount: rows.length,
            itemBuilder: (_, i) {
              final r = rows[i];
              final kind = r['kind'] as String;
              final id = r['id'] as int;
              final target = '${r['target_id']}';
              final isListing = kind == 'listing';
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Icon(isListing ? Icons.flag_outlined : Icons.person_off_outlined, color: Colors.red),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text('${context.tr(isListing ? 'reportedListing' : 'reportedUser')}: ${r['target_name'] ?? ''}',
                            style: const TextStyle(fontWeight: FontWeight.w800)),
                      ),
                    ]),
                    if ('${r['reason'] ?? ''}'.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text('${r['reason']}'),
                    ],
                    Text('${context.tr('reportedBy')} ${r['reporter_email'] ?? ''} · '
                        '${context.timeAgo(DateTime.parse(r['created_at'] as String))}',
                        style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      TextButton(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                          builder: (_) => isListing
                              ? ListingScreen(listingId: int.parse(target))
                              : SellerScreen(sellerId: target),
                        )),
                        child: Text(context.tr('view')),
                      ),
                      OutlinedButton(
                        onPressed: () => _run(context, () => Repo.adminDismissReport(kind, id), reload),
                        child: Text(context.tr('dismiss')),
                      ),
                      if (isListing)
                        FilledButton(
                          style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size(80, 40)),
                          onPressed: () async {
                            if (await _confirm(context, context.tr('deleteConfirm'))) {
                              if (context.mounted) {
                                await _run(context, () => Repo.adminDeleteListing(int.parse(target)), reload);
                              }
                            }
                          },
                          child: Text(context.tr('deleteListing')),
                        ),
                    ]),
                  ]),
                ),
              );
            },
          );
        },
      );
}

// ---------------------------------------------------------------------------

/// Find users and change their flags: verified, store, admin (this is how admins are added).
class _Users extends StatefulWidget {
  const _Users();
  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  final _q = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
          child: TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: context.tr('findUserHint'),
              prefixIcon: const Icon(Icons.search),
            ),
            onSubmitted: (v) => setState(() => _query = v.trim()),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(context.tr('addAdminHint'), style: TextStyle(fontSize: 12, color: Colors.grey.shade600)),
        ),
        Expanded(
          child: _Loader<List<Map<String, dynamic>>>(
            key: ValueKey(_query),
            load: () => Repo.adminFindUsers(_query),
            builder: (context, rows, reload) {
              if (rows.isEmpty) return ListView(children: [EmptyState(icon: Icons.person_search, text: context.tr('noResults'))]);
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: rows.length,
                itemBuilder: (_, i) => _UserCard(rows[i], reload),
              );
            },
          ),
        ),
      ]);
}

class _UserCard extends StatelessWidget {
  final Map<String, dynamic> u;
  final VoidCallback reload;
  const _UserCard(this.u, this.reload);

  @override
  Widget build(BuildContext context) {
    final id = u['id'] as String;
    final me = id == myId;

    Widget flag(String flag, String label, IconData icon, Color color) {
      final on = u[flag] == true;
      return FilterChip(
        avatar: Icon(icon, size: 16, color: on ? color : Colors.grey),
        label: Text(context.tr(label)),
        selected: on,
        selectedColor: color.withValues(alpha: 0.15),
        showCheckmark: false,
        onSelected: (me && flag == 'is_admin' && on)
            ? null // can't remove your own admin access
            : (v) async {
                if (flag == 'is_admin' && v) {
                  final ok = await _confirm(context, context.tr('makeAdminConfirm', args: {'n': '${u['email']}'}));
                  if (!ok) return;
                }
                if (context.mounted) await _run(context, () => Repo.adminSetFlag(id, flag, v), reload);
              },
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          InkWell(
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: id))),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${u['name'] ?? '—'}${me ? '  (${context.tr('you')})' : ''}',
                  style: const TextStyle(fontWeight: FontWeight.w800)),
              Text('${u['email'] ?? ''}${u['phone'] == null ? '' : ' · ${u['phone']}'}',
                  style: TextStyle(fontSize: 12, color: Colors.grey.shade700)),
              Text(context.tr('userMeta', args: {
                'n': '${u['listings'] ?? 0}',
                'd': context.timeAgo(DateTime.parse(u['created_at'] as String)),
              }), style: TextStyle(fontSize: 11, color: Colors.grey.shade500)),
            ]),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            flag('verified', 'verifiedFlag', Icons.verified, const Color(0xFF1C7ED6)),
            flag('is_store', 'storeFlag', Icons.storefront, const Color(0xFF2B8A3E)),
            flag('is_admin', 'adminFlag', Icons.admin_panel_settings, AppColors.primary),
          ]),
        ]),
      ),
    );
  }
}
