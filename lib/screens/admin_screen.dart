import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:url_launcher/url_launcher.dart';

import '../category_widgets.dart';
import '../l10n/strings.dart';
import '../listing_actions.dart';
import '../models.dart';
import '../repo.dart';
import '../update.dart';
import '../theme.dart';
import '../widgets.dart';
import 'listing_screen.dart';
import 'seller_screen.dart';
import 'support_screen.dart';
import '../external_links.dart';

/// Admin panel (only shown to admins; every action is checked again in the database).
class AdminScreen extends StatefulWidget {
  /// -1 = the "Today" overview.
  final int initialTab;
  /// Opened from admin.qetaatak.com: no back button, with sign-out.
  final bool standalone;
  const AdminScreen({super.key, this.initialTab = -1, this.standalone = false});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

class _AdminScreenState extends State<AdminScreen> {
  late int _index = widget.initialTab < 0 ? 16 : widget.initialTab.clamp(0, 17).toInt();
  late Future<Profile?> _profile = Repo.myProfile();
  static const _labels = [
    'adminStats', 'adminReview', 'adminRequests', 'adminReports',
    'adminListings', 'adminUsers', 'adminSupportTab', 'adminBanners',
    'coupons', 'adminTools', 'adminQualityTab', 'adminActivityTab',
    'adminMarketTab', 'adminAutoDealsTab', 'adminRevenue', 'adminSecurity',
    'adminToday', 'adminInsights',
  ];
  static const _icons = [
    Icons.dashboard_outlined, Icons.fact_check_outlined, Icons.assignment_outlined,
    Icons.flag_outlined, Icons.storefront_outlined, Icons.people_outline,
    Icons.support_agent, Icons.image_outlined, Icons.confirmation_number_outlined,
    Icons.notifications_outlined, Icons.search, Icons.timeline,
    Icons.insights, Icons.discount_outlined, Icons.payments_outlined,
    Icons.security, Icons.space_dashboard_outlined, Icons.monitor_heart_outlined,
  ];
  static const _groups = {
    'adminGroupOverview': [16, 17, 0, 11, 12, 10],
    'adminGroupManagement': [1, 2, 3, 4, 5, 15],
    'adminGroupCommunication': [6, 9],
    'adminGroupMarketing': [7, 8, 13, 14],
  };
  static const _pages = <Widget>[
    _Stats(), _Review(), _Requests(), _Reports(), _Listings(), _Users(),
    AdminSupportInbox(), _Banners(), _CouponsAdmin(), _Tools(),
    _MetricPanel(title: 'adminQualityTab', keys: ['searches_today', 'searchers_today', 'online_searches_today', 'cached_searches', 'empty_searches', 'avg_results']),
    _MetricPanel(title: 'adminActivityTab', keys: ['devices_today', 'opens_today', 'installs_today', 'installs_7d', 'android_active_30d', 'devices_total', 'web_today', 'web_new_7d', 'web_facebook_7d', 'active_today', 'active_7d', 'users', 'new_users_7d', 'messages_7d']),
    _MetricPanel(title: 'adminMarketTab', keys: ['listings_active', 'new_listings_7d', 'listings_sold', 'listings_removed', 'views_7d', 'featured_now', 'stores', 'pending_featured', 'pending_stores', 'listing_reports', 'user_reports']),
    _AutoDealsAdmin(), _RevenueAdmin(), _Tools(securityOnly: true),
    SizedBox.shrink(), // 16: built in build() (needs to switch tabs)
    _Insights(),
  ];

  Widget _menu({bool sheet = false}) => ListView(
    padding: const EdgeInsets.all(12),
    children: [
      for (final group in _groups.entries) ...[
        Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(12, 18, 12, 6),
          child: Text(context.tr(group.key), style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant, fontWeight: FontWeight.bold)),
        ),
        for (final i in group.value)
          ListTile(
            dense: true,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            selected: _index == i,
            selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
            leading: Icon(_icons[i]),
            title: Text(context.tr(_labels[i])),
            onTap: () {
              if (sheet) Navigator.of(context).pop();
              setState(() => _index = i);
            },
          ),
      ],
    ],
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      automaticallyImplyLeading: !widget.standalone,
      title: Text(context.tr('adminPanel')),
      actions: [
        IconButton(tooltip: context.tr('channelPost'), icon: const Icon(Icons.campaign_outlined),
          onPressed: () => _showChannelPost(context)),
        IconButton(tooltip: context.tr('adminOpenSite'), icon: const Icon(Icons.open_in_new),
          onPressed: () => launchUrl(Uri.parse('https://qetaatak.com'), mode: LaunchMode.externalApplication)),
        if (widget.standalone)
          IconButton(tooltip: context.tr('logout'), icon: const Icon(Icons.logout),
            onPressed: () => db.auth.signOut()),
      ],
    ),
    body: FutureBuilder<Profile?>(
      future: _profile,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return EmptyState(icon: Icons.error_outline, text: context.tr('error'),
            action: OutlinedButton(onPressed: () => setState(() => _profile = Repo.myProfile()), child: Text(context.tr('retry'))));
        }
        if (snapshot.data?.isAdmin != true || snapshot.data?.id != myId) {
          return EmptyState(icon: Icons.lock_outline, text: context.tr('adminAccessDenied'));
        }
        return LayoutBuilder(builder: (context, constraints) {
          final wide = constraints.maxWidth >= 900;
          return Row(children: [
            if (wide) ...[
              SizedBox(width: 248, child: _menu()),
              const VerticalDivider(width: 1),
            ],
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: wide
                  ? Text(context.tr(_labels[_index]), style: Theme.of(context).textTheme.headlineSmall)
                  : OutlinedButton.icon(
                      onPressed: () => showModalBottomSheet<void>(
                        context: context, isScrollControlled: true,
                        builder: (_) => SafeArea(child: FractionallySizedBox(heightFactor: .85, child: _menu(sheet: true)))),
                      icon: Icon(_icons[_index]),
                      label: Row(children: [
                        Expanded(child: Text(context.tr(_labels[_index]))),
                        const Icon(Icons.expand_more),
                      ]),
                    ),
              ),
              Expanded(child: KeyedSubtree(key: ValueKey(_index),
                child: _index == 16 ? _Today(open: (i) => setState(() => _index = i)) : _pages[_index])),
            ])),
          ]);
        });
      },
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

/// Admin-only record of confirmed money received, independent of activation.
class _RevenueAdmin extends StatelessWidget {
  const _RevenueAdmin();
  static const kinds = ['store','featured','banner','affiliate'];

  Future<void> _add(BuildContext context, VoidCallback reload) async {
    final result = await showDialog<(String, num, String)>(context: context,
        builder: (_) => const _RevenueEntryDialog());
    if (result == null || !context.mounted) return;
    await _run(context, () => Repo.adminRecordRevenue(result.$1, result.$2, result.$3), reload);
  }

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
    load: Repo.adminRevenue,
    builder: (context, stats, reload) {
      final byKind = stats['by_kind'] as Map? ?? {};
      final entries = (stats['entries'] as List? ?? []).cast<Map>();
      return ListView(physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16), children: [
          Text(context.tr('revenueHint')),
          const SizedBox(height: 12),
          Card(child: Column(children: [
            ListTile(title: Text(context.tr('revenueRecorded')),
              trailing: Text(formatPrice(context, (stats['total'] as num?) ?? 0))),
            ListTile(title: Text(context.tr('revenueMonth')),
              trailing: Text(formatPrice(context, (stats['month'] as num?) ?? 0))),
          ])),
          const SizedBox(height: 12),
          Card(child: Column(children: [
            for (final kind in kinds)
              ListTile(title: Text(context.tr('revenue_$kind')),
                trailing: Text(formatPrice(context, (byKind[kind] as num?) ?? 0))),
          ])),
          const SizedBox(height: 12),
          FilledButton.icon(onPressed: () => _add(context, reload),
            icon: const Icon(Icons.add), label: Text(context.tr('revenueAdd'))),
          const SizedBox(height: 12),
          for (final entry in entries)
            Card(child: ListTile(
              title: Text('${context.tr("revenue_${entry['kind']}")} · ${formatPrice(context, (entry['amount'] as num?) ?? 0)}'),
              subtitle: Text('${entry['reference']} · ${entry['created_at']}'),
              trailing: entry['voided_at'] != null ? Text(context.tr('revenueVoided')) :
                IconButton(tooltip: context.tr('revenueVoid'), icon: const Icon(Icons.cancel_outlined),
                  onPressed: () async {
                    if (await _confirm(context, context.tr('revenueVoidConfirm')) && context.mounted) {
                      await _run(context, () => Repo.adminVoidRevenue((entry['id'] as num).toInt()), reload);
                    }
                  }),
            )),
        ]);
    },
  );
}

class _RevenueEntryDialog extends StatefulWidget {
  const _RevenueEntryDialog();
  @override
  State<_RevenueEntryDialog> createState() => _RevenueEntryDialogState();
}

class _RevenueEntryDialogState extends State<_RevenueEntryDialog> {
  final amount = TextEditingController();
  final reference = TextEditingController();
  String kind = 'store';
  bool confirmed = false;
  @override
  void dispose() {
    amount.dispose();
    reference.dispose();
    super.dispose();
  }
  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(context.tr('revenueAdd')),
    content: SingleChildScrollView(child: Column(mainAxisSize: MainAxisSize.min, children: [
      DropdownButton<String>(isExpanded: true, value: kind,
        items: [for (final k in _RevenueAdmin.kinds) DropdownMenuItem(value: k, child: Text(context.tr('revenue_$k')))],
        onChanged: (v) { if (v != null) setState(() => kind = v); }),
      TextField(controller: amount, keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(labelText: context.tr('revenueAmount'))),
      const SizedBox(height: 8),
      TextField(controller: reference, maxLength: 100,
        decoration: InputDecoration(labelText: context.tr('revenueReference'))),
      CheckboxListTile(value: confirmed, onChanged: (v) => setState(() => confirmed = v ?? false),
        title: Text(context.tr('revenueConfirm'))),
    ])),
    actions: [
      TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('cancel'))),
      FilledButton(onPressed: !confirmed ? null : () {
        final n = num.tryParse(westernDigits(amount.text).replaceAll('٫', '.').trim());
        if (n == null || !n.isFinite || n < 0.01 || n > 10000000 || reference.text.trim().length < 3) {
          showSnack(context, context.tr('revenueInvalid')); return;
        }
        Navigator.pop(context, (kind, n, reference.text.trim()));
      }, child: Text(context.tr('saveChanges'))),
    ],
  );
}

class _AutoDealsAdmin extends StatelessWidget {
  const _AutoDealsAdmin();

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
    load: Repo.adminAutoDeals,
    builder: (context, stats, reload) {
      final sources = (stats['sources'] as List? ?? const []).cast<Map>();
      return ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          Text(context.tr('adminAutoDealsTab'), style: Theme.of(context).textTheme.headlineSmall),
          Text(context.tr('adminAutoDealsFree')),
          Card(child: ListTile(
            title: Text(context.tr('adminAutoDealsActive')),
            trailing: Text('${stats['active'] ?? 0}'),
          )),
          Card(child: ListTile(
            title: Text(context.tr('adminAutoDealClicks')),
            trailing: Text('${stats['clicks_7d'] ?? 0}'),
          )),
          Text(context.tr('adminAutoDealClicksNote')),
          if (sources.isEmpty) Text(context.tr('adminAutoDealsNoFeeds')),
          for (final source in sources)
            Card(child: Column(children: [
              SwitchListTile(
                title: Text('${source['name']}'),
                subtitle: Text(context.tr(source['configured'] == true ? 'adminAutoDealsConfigured' : 'adminAutoDealsNotConfigured')),
                value: source['enabled'] == true,
                onChanged: source['configured'] != true ? null : (enabled) async {
                  await _run(context, () => Repo.adminToggleDealSource(source['id'] as String, enabled), reload);
                },
              ),
              ListTile(
                title: Text(context.tr('adminAutoDealsLastRun')),
                subtitle: Text('${source['last_run'] ?? '—'}'),
                trailing: Text(context.tr(source['last_status'] == 'ok' ? 'done' : source['last_status'] == 'error' ? 'error' : 'adminAutoDealsPending')),
              ),
              ListTile(
                title: Text(context.tr('adminAutoDealsAccepted')),
                trailing: Text('${source['accepted'] ?? 0}'),
              ),
              ListTile(
                title: Text(context.tr('adminAutoDealsRejected')),
                trailing: Text('${source['rejected'] ?? 0}'),
              ),
            ])),
        ],
      );
    },
  );
}

class _MetricPanel extends StatelessWidget {
  final String title;
  final List<String> keys;
  const _MetricPanel({required this.title, required this.keys});

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
    load: Repo.adminStats,
    builder: (context, stats, reload) => ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Text(context.tr(title), style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 16),
        for (final key in keys)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Card(child: ListTile(
              leading: const Icon(Icons.analytics_outlined, color: AppColors.primary),
              title: Text(context.tr('st_$key')),
              trailing: Text('${stats[key] ?? '—'}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            )),
          ),
      ],
    ),
  );
}

class _Stats extends StatelessWidget {
  const _Stats();

  static const _items = <(String, IconData)>[
    ('devices_today', Icons.phone_iphone),
    ('opens_today', Icons.open_in_new),
    ('installs_today', Icons.download_outlined),
    ('installs_7d', Icons.download_for_offline_outlined),
    ('devices_total', Icons.devices_other_outlined),
    ('android_active_30d', Icons.android),
    ('web_today', Icons.language),
    ('web_new_7d', Icons.public),
    ('web_facebook_7d', Icons.campaign_outlined),
    ('searches_today', Icons.search),
    ('searchers_today', Icons.person_search_outlined),
    ('online_searches_today', Icons.travel_explore),
    ('cached_searches', Icons.search),
    ('empty_searches', Icons.search_off),
    ('avg_results', Icons.analytics_outlined),
    ('users', Icons.people_alt_outlined),
    ('new_users_7d', Icons.person_add_alt),
    ('active_today', Icons.bolt),
    ('active_7d', Icons.timeline),
    ('listings_active', Icons.sell_outlined),
    ('new_listings_7d', Icons.fiber_new_outlined),
    ('listings_sold', Icons.check_circle_outline),
    ('listings_removed', Icons.remove_circle_outline),
    ('views_7d', Icons.visibility_outlined),
    ('push_devices', Icons.phone_android),
    ('banned', Icons.block),
    ('featured_now', Icons.star_outline_rounded),
    ('stores', Icons.storefront_outlined),
    ('pending_featured', Icons.hourglass_top),
    ('pending_stores', Icons.hourglass_bottom),
    ('listing_reports', Icons.flag_outlined),
    ('user_reports', Icons.report_outlined),
    ('alerts', Icons.notifications_active_outlined),
    ('messages_7d', Icons.chat_bubble_outline),
  ];

  static Future<
      (Map<String, dynamic>, List<Map<String, dynamic>>, List<Map<String, dynamic>>, List<Map<String, dynamic>>)> _load() async {
    final r = await Future.wait(
        [Repo.adminStats(), Repo.adminDaily(14), Repo.adminTopCategories(), Repo.adminTopSearches(1)]);
    return (
      r[0] as Map<String, dynamic>,
      r[1] as List<Map<String, dynamic>>,
      r[2] as List<Map<String, dynamic>>,
      r[3] as List<Map<String, dynamic>>,
    );
  }

  @override
  Widget build(BuildContext context) => _Loader<
          (Map<String, dynamic>, List<Map<String, dynamic>>, List<Map<String, dynamic>>, List<Map<String, dynamic>>)>(
        load: _load,
        builder: (context, data, _) {
          final (s, daily, top, searches) = data;
          return CustomScrollView(slivers: [
            const SliverToBoxAdapter(child: _SearchBalance()),
            SliverPadding(
              padding: const EdgeInsets.all(12),
              sliver: SliverGrid.builder(
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                    maxCrossAxisExtent: 180, mainAxisExtent: 86, crossAxisSpacing: 10, mainAxisSpacing: 10),
                itemCount: _items.length,
                itemBuilder: (_, i) {
                  final (key, icon) = _items[i];
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Icon(icon, size: 18, color: AppColors.primary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(context.tr('st_$key'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ),
                      ]),
                      const Spacer(),
                      Text('${s[key] ?? 0}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w900)),
                    ]),
                  );
                },
              ),
            ),
            SliverToBoxAdapter(child: _DailyChart(daily)),
            SliverToBoxAdapter(
              child: Container(
                margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(context.tr('topSearchesToday'), style: const TextStyle(fontWeight: FontWeight.w800)),
                  const SizedBox(height: 8),
                  if (searches.isEmpty)
                    Text(context.tr('noSearchesYet'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13))
                  else
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final t in searches)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${t['query']}  ·  ${t['n']}', style: const TextStyle(fontSize: 12)),
                        ),
                    ]),
                  const SizedBox(height: 8),
                  Text(context.tr('installsNote'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 11)),
                ]),
              ),
            ),
            if (top.isNotEmpty)
              SliverToBoxAdapter(
                child: Container(
                  margin: const EdgeInsets.fromLTRB(12, 0, 12, 24),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(context.tr('topCategories'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 10),
                    for (final c in top)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(children: [
                          SizedBox(
                            width: 110,
                            child: Text(context.pick(c['name_ar'] as String?, c['name_en'] as String?),
                                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                          ),
                          Expanded(
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: (c['listings'] as num) / ((top.first['listings'] as num) == 0 ? 1 : (top.first['listings'] as num)),
                                minHeight: 12,
                                backgroundColor: AppColors.primary.withValues(alpha: 0.08),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text('${c['listings']}  ·  👁 ${c['views']}', style: const TextStyle(fontSize: 12)),
                        ]),
                      ),
                  ]),
                ),
              ),
          ]);
        },
      );
}

/// Bars for the last 14 days: new users, new listings, messages.
class _DailyChart extends StatefulWidget {
  final List<Map<String, dynamic>> rows;
  const _DailyChart(this.rows);
  @override
  State<_DailyChart> createState() => _DailyChartState();
}

class _DailyChartState extends State<_DailyChart> {
  String _metric = 'opens';

  @override
  Widget build(BuildContext context) {
    final vals = [for (final r in widget.rows) (r[_metric] as num?)?.toInt() ?? 0];
    final maxV = vals.isEmpty ? 1 : vals.reduce((a, b) => a > b ? a : b).clamp(1, 1 << 30);
    final total = vals.fold<int>(0, (a, b) => a + b);
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Expanded(
            child: Text('${context.tr('last14Days')} · $total',
                style: const TextStyle(fontWeight: FontWeight.w800)),
          ),
        ]),
        const SizedBox(height: 8),
        Wrap(spacing: 6, children: [
          for (final m in const ['opens', 'installs', 'searches', 'listings', 'users', 'messages'])
            Pill(label: context.tr('chart_$m'), selected: _metric == m, onTap: () => setState(() => _metric = m)),
        ]),
        const SizedBox(height: 12),
        SizedBox(
          height: 140,
          child: Directionality(
            textDirection: TextDirection.ltr, // time goes left → right
            child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (var i = 0; i < vals.length; i++)
                Expanded(
                  child: Tooltip(
                    message: '${widget.rows[i]['day']}: ${vals[i]}',
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      if (vals[i] > 0)
                        Text('${vals[i]}', style: TextStyle(fontSize: 9, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      Container(
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        height: 110 * vals[i] / maxV + 2,
                        decoration: BoxDecoration(
                          color: i == vals.length - 1 ? AppColors.primary : AppColors.primary.withValues(alpha: 0.45),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 4),
        Directionality(
          textDirection: TextDirection.ltr,
          child: Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
            if (widget.rows.isNotEmpty) Text('${widget.rows.first['day']}'.substring(5), style: const TextStyle(fontSize: 10)),
            if (widget.rows.isNotEmpty) Text('${widget.rows.last['day']}'.substring(5), style: const TextStyle(fontSize: 10)),
          ]),
        ),
      ]),
    );
  }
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
                        style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    Text(context.timeAgo(DateTime.parse(r['created_at'] as String)),
                        style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 8, runSpacing: 4, children: [
                      if (status == 'pending') ...[
                        FilledButton.tonal(
                          onPressed: () async {
                            if (!featured && phone == null) {
                              final go = await askForPhoneFirst(context, '${r['user_id']}', r['user_name'] as String?);
                              if (!go || !context.mounted) return;
                            }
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
                      TextButton.icon(
                        onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                            builder: (_) => AdminSupportScreen(
                                userId: '${r['user_id']}', name: r['user_name'] as String?, phone: phone))),
                        icon: const Icon(Icons.forum_outlined, size: 18),
                        label: Text(context.tr('messageAsApp')),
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
                        style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
                            if (await ListingActions.adminRemove(context, int.parse(target))) reload();
                          },
                          child: Text(context.tr('removeListing')),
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

/// Every listing: search, filter by status, open, feature, remove with a reason.
class _Listings extends StatefulWidget {
  const _Listings();
  @override
  State<_Listings> createState() => _ListingsState();
}

class _ListingsState extends State<_Listings> {
  final _q = TextEditingController();
  String _query = '', _status = '';

  @override
  void dispose() {
    _q.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: TextField(
            controller: _q,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(hintText: context.tr('findListingHint'), prefixIcon: const Icon(Icons.search)),
            onSubmitted: (v) => setState(() => _query = v.trim()),
          ),
        ),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            for (final (v, k) in const [
              ('', 'all'), ('active', 'st_available'), ('reserved', 'st_reserved'), ('sold', 'sold'),
              ('featured', 'featured'), ('removed', 'st_removed'),
            ])
              Padding(
                padding: const EdgeInsetsDirectional.only(end: 6),
                child: Pill(label: context.tr(k), selected: _status == v, onTap: () => setState(() => _status = v)),
              ),
          ]),
        ),
        Expanded(
          child: _Loader<List<Map<String, dynamic>>>(
            key: ValueKey('$_query|$_status'),
            load: () => Repo.adminListings(_query, _status),
            builder: (context, rows, reload) {
              if (rows.isEmpty) return ListView(children: [EmptyState(icon: Icons.inventory_2_outlined, text: context.tr('noResults'))]);
              return ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: rows.length,
                itemBuilder: (_, i) {
                  final r = rows[i];
                  final id = r['id'] as int;
                  final status = r['status'] as String;
                  final featured = r['featured_until'] != null && DateTime.parse(r['featured_until'] as String).isAfter(DateTime.now());
                  final reports = (r['reports'] as num?)?.toInt() ?? 0;
                  return Card(
                    clipBehavior: Clip.antiAlias,
                    child: InkWell(
                      onTap: () async {
                        await Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: id)));
                        reload();
                      },
                      child: Row(children: [
                        SizedBox(width: 84, height: 96, child: NetImage(r['image'] as String?)),
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('${r['title']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w700)),
                              Text('${formatPrice(context, r['price'] as num)} · ${r['seller_name'] ?? r['seller_email'] ?? ''}',
                                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                              const SizedBox(height: 4),
                              Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                                StatusBadge(status),
                                if (featured) const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF59F00)),
                                if (reports > 0)
                                  Text('🚩 $reports', style: const TextStyle(fontSize: 12, color: Colors.red)),
                                Text('👁 ${r['views']} · ${context.timeAgo(DateTime.parse(r['created_at'] as String))}',
                                    style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                              ]),
                              if (status == 'removed' && r['removed_reason'] != null)
                                Text('${r['removed_reason']}', maxLines: 1, overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11, color: Colors.red)),
                            ]),
                          ),
                        ),
                        PopupMenuButton<String>(
                          onSelected: (v) async {
                            switch (v) {
                              case 'feature':
                                if (await ListingActions.adminFeature(context, id, featured: featured)) reload();
                              case 'remove':
                                if (await ListingActions.adminRemove(context, id)) reload();
                              case 'restore':
                                await _run(context, () => Repo.adminRestoreListing(id), reload);
                              case 'seller':
                                Navigator.of(context).push(MaterialPageRoute(
                                    builder: (_) => SellerScreen(sellerId: r['seller_id'] as String)));
                            }
                          },
                          itemBuilder: (_) => [
                            PopupMenuItem(value: 'feature', child: Text('⭐ ${context.tr('adminFeature')}')),
                            if (status == 'removed')
                              PopupMenuItem(value: 'restore', child: Text(context.tr('restoreListing')))
                            else
                              PopupMenuItem(
                                  value: 'remove',
                                  child: Text(context.tr('removeListing'), style: const TextStyle(color: Colors.red))),
                            PopupMenuItem(value: 'seller', child: Text(context.tr('viewSellerPage'))),
                          ],
                        ),
                      ]),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ]);
}

// ---------------------------------------------------------------------------

/// Find users and change their flags: verified, store, admin (this is how admins are added).
/// "EG" → "🇪🇬 EG".
String countryLabel(String code) {
  final c = code.toUpperCase();
  if (!RegExp(r'^[A-Z]{2}$').hasMatch(c)) return c;
  final flag = String.fromCharCodes(c.codeUnits.map((u) => 0x1F1E6 + u - 65));
  return '$flag $c';
}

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
          child: Text(context.tr('addAdminHint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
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
        onSelected: (me && (flag == 'is_banned' || (flag == 'is_admin' && on)))
            ? null // can't remove your own admin access
            : (v) async {
                if (flag == 'is_admin' && v) {
                  final ok = await _confirm(context, context.tr('makeAdminConfirm', args: {'n': '${u['email']}'}));
                  if (!ok) return;
                }
                if ((flag == 'verified' || flag == 'is_store') && v && u['phone'] == null) {
                  final go = await askForPhoneFirst(context, id, u['name'] as String?);
                  if (!go) return;
                }
                if (!context.mounted) return;
                if (flag == 'is_banned' && v) {
                  final ok = await _confirm(context, context.tr('banConfirm', args: {'n': '${u['email']}'}));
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
                  style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              Text(context.tr('userMeta', args: {
                'n': '${u['listings'] ?? 0}',
                'd': context.timeAgo(DateTime.parse(u['created_at'] as String)),
              }), style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              Text(
                [
                  if (u['country'] != null) countryLabel('${u['country']}'),
                  if (u['locale'] != null) '${u['locale']}'.toUpperCase(),
                  if (u['city'] != null) governorateName(context, '${u['city']}'),
                  if (u['platform'] != null) '${u['platform']}',
                  if (u['last_seen_at'] != null)
                    context.tr('lastSeenAgo', args: {'t': context.timeAgo(DateTime.parse('${u['last_seen_at']}'))}),
                  if (u['phone_verified'] == true) context.tr('phoneVerifiedShort'),
                  context.tr('invitesCount', args: {'n': '${u['invites'] ?? 0}', 'c': '${u['invite_code'] ?? '—'}'}),
                  if (u['invited_by'] != null) context.tr('invitedBy', args: {'n': '${u['invited_by']}'}),
                ].join(' · '),
                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
          const SizedBox(height: 6),
          Wrap(spacing: 4, children: [
            TextButton.icon(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                showDragHandle: true,
                builder: (_) => _UserOverview(id, '${u['name'] ?? u['email'] ?? ''}'),
              ),
              icon: const Icon(Icons.insights_outlined, size: 18),
              label: Text(context.tr('userDetails')),
            ),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                  builder: (_) => AdminSupportScreen(
                      userId: id,
                      name: u['name'] as String?,
                      phone: u['phone'] as String?,
                      inviteCode: u['invite_code'] as String?))),
              icon: const Icon(Icons.forum_outlined, size: 18),
              label: Text(context.tr('messageAsApp')),
            ),
            if (u['phone'] != null) ...[
              TextButton.icon(
                onPressed: () {
                  var d = '${u['phone']}'.replaceAll(RegExp(r'[^0-9]'), '');
                  if (d.startsWith('0')) d = '2$d';
                  openExternalLink(context, 'https://wa.me/$d');
                },
                icon: const Icon(Icons.chat_outlined, size: 18),
                label: Text(context.tr('whatsapp')),
              ),
              TextButton.icon(
                onPressed: () => launchUrl(Uri(scheme: 'tel', path: '${u['phone']}')),
                icon: const Icon(Icons.call_outlined, size: 18),
                label: Text(context.tr('call')),
              ),
            ],
          ]),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            flag('verified', 'verifiedFlag', Icons.verified, const Color(0xFF1C7ED6)),
            flag('is_store', 'storeFlag', Icons.storefront, const Color(0xFF2B8A3E)),
            flag('is_admin', 'adminFlag', Icons.admin_panel_settings, AppColors.primary),
            flag('trusted', 'trustedFlag', Icons.thumb_up_alt_outlined, const Color(0xFF0CA678)),
            flag('is_banned', 'bannedFlag', Icons.block, Colors.red),
          ]),
        ]),
      ),
    );
  }
}

/// One person at a glance: ads, chats, calls, devices, reports — and their daily limits, which the admin can raise.
class _UserOverview extends StatefulWidget {
  final String id, name;
  const _UserOverview(this.id, this.name);
  @override
  State<_UserOverview> createState() => _UserOverviewState();
}

class _UserOverviewState extends State<_UserOverview> {
  late Future<Map<String, dynamic>> _f = Repo.adminUserOverview(widget.id);
  static const _keys = {
    'phone': ('phone_per_day', 'limitPhone'),
    'voice': ('voice_per_day', 'limitVoice'),
    'searches': ('searches_per_day', 'limitSearches'),
    'imports': ('imports_per_day', 'limitImports'),
    'bulk': ('bulk_rows', 'limitBulk'),
  };

  Future<void> _editLimits(Map<String, dynamic> d) async {
    final limits = ((d['limits'] as Map?) ?? const {}).cast<String, dynamic>();
    final defaults = ((d['defaults'] as Map?) ?? const {}).cast<String, dynamic>();
    final ctrls = {
      for (final e in _keys.entries) e.key: TextEditingController(text: limits[e.value.$1]?.toString() ?? ''),
    };
    final note = TextEditingController(text: '${limits['note'] ?? ''}');
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(ctx.tr('userLimits')),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(ctx.tr('userLimitsHint'), style: const TextStyle(fontSize: 12)),
            const SizedBox(height: 8),
            for (final e in _keys.entries)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: TextField(
                  controller: ctrls[e.key],
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: ctx.tr(e.value.$2),
                    hintText: '${ctx.tr('limitDefault')}: ${defaults[e.key] ?? '—'}',
                    isDense: true,
                  ),
                ),
              ),
            TextField(controller: note, decoration: InputDecoration(labelText: ctx.tr('limitNote'), isDense: true)),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(ctx.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(ctx.tr('save')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    int? v(String k) => int.tryParse(ctrls[k]!.text.trim());
    try {
      await Repo.adminSetLimits(widget.id,
          phone: v('phone'), voice: v('voice'), searches: v('searches'), imports: v('imports'), bulk: v('bulk'), note: note.text);
      if (mounted) {
        showSnack(context, context.tr('saved'));
        setState(() => _f = Repo.adminUserOverview(widget.id));
      }
    } catch (e) {
      if (mounted) showSnack(context, context.tr(Repo.errorKey(e)));
    }
  }

  @override
  Widget build(BuildContext context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.95,
        builder: (context, scroll) => FutureBuilder<Map<String, dynamic>>(
          future: _f,
          builder: (context, snap) {
            if (snap.hasError) return Center(child: Text(context.tr(Repo.errorKey(snap.error!))));
            final d = snap.data;
            if (d == null) return const Center(child: CircularProgressIndicator());
            final limits = ((d['limits'] as Map?) ?? const {}).cast<String, dynamic>();
            final defaults = ((d['defaults'] as Map?) ?? const {}).cast<String, dynamic>();
            Widget stat(String key, Object? v) => SizedBox(
                  width: 104,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                      child: Column(children: [
                        Text('${v ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                        Text(context.tr(key), textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
                      ]),
                    ),
                  ),
                );
            return ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(16, 0, 16, 24), children: [
              Text(widget.name, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                stat('uoActive', d['listings_active']),
                stat('uoSold', d['listings_sold']),
                stat('uoAll', d['listings_all']),
                stat('uoViews', d['views']),
                stat('uoChats', d['chats']),
                stat('uoMessages', d['messages_7d']),
                stat('uoCalls', d['calls']),
                stat('uoReports', d['reports_against']),
                stat('uoPhones', d['phone_reveals_today']),
                stat('uoPush', d['push']),
              ]),
              const SizedBox(height: 12),
              Row(children: [
                Expanded(child: Text(context.tr('userLimits'), style: const TextStyle(fontWeight: FontWeight.w800))),
                TextButton.icon(onPressed: () => _editLimits(d), icon: const Icon(Icons.tune, size: 18), label: Text(context.tr('edit'))),
              ]),
              for (final e in _keys.entries)
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text(context.tr(e.value.$2)),
                  trailing: Text(
                    limits[e.value.$1] != null ? '${limits[e.value.$1]} ✏️' : '${defaults[e.key] ?? '—'}',
                    style: TextStyle(fontWeight: limits[e.value.$1] != null ? FontWeight.w800 : FontWeight.normal),
                  ),
                ),
              if ((limits['note'] ?? '').toString().isNotEmpty) Text('📝 ${limits['note']}'),
              const Divider(height: 24),
              Text(context.tr('uoDevices'), style: const TextStyle(fontWeight: FontWeight.w800)),
              for (final dv in ((d['devices'] as List?) ?? const []).cast<Map>())
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(dv['platform'] == 'ios' ? Icons.phone_iphone : dv['platform'] == 'web' ? Icons.language : Icons.phone_android),
                  title: Text('${dv['platform'] ?? '—'} · ${dv['country'] ?? '—'}'),
                  subtitle: dv['last_seen'] == null ? null : Text(context.timeAgo(DateTime.parse('${dv['last_seen']}').toLocal())),
                ),
              const Divider(height: 24),
              Text(context.tr('uoRecent'), style: const TextStyle(fontWeight: FontWeight.w800)),
              for (final l in ((d['recent'] as List?) ?? const []).cast<Map>())
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  title: Text('${l['title']}', maxLines: 1, overflow: TextOverflow.ellipsis),
                  subtitle: Text('${l['status']} · ${l['price']} · 👀 ${l['views']}'),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: (l['id'] as num).toInt()))),
                ),
            ]);
          },
        ),
      );
}

// ---------------------------------------------------------------------------

/// Message everybody, blocked words, app errors.
class _Tools extends StatefulWidget {
  final bool securityOnly;
  const _Tools({this.securityOnly = false});
  @override
  State<_Tools> createState() => _ToolsState();
}

class _ToolsState extends State<_Tools> {
  final _title = TextEditingController();
  final _body = TextEditingController();
  final _word = TextEditingController();
  List<String>? _words;
  List<Map<String, dynamic>>? _errors;
  bool _sending = false;
  Future<List<dynamic>>? _audit;

  Future<List<dynamic>> _loadAudit() async => (await db.rpc('admin_recent_changes')) as List<dynamic>;

  @override
  void initState() {
    super.initState();
    if (!widget.securityOnly) return;
    _loadWords();
    _audit = _loadAudit();
    Repo.adminErrors().then((e) {
      if (mounted) setState(() => _errors = e);
    }).catchError((_) {
      if (mounted) setState(() => _errors = const []);
    });
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _word.dispose();
    super.dispose();
  }

  Future<void> _loadWords({String add = '', String remove = ''}) async {
    try {
      final w = await Repo.adminBlockedWords(add: add, remove: remove);
      if (mounted) setState(() => _words = w);
    } catch (_) {}
  }

  Category? _announceCat;

  Future<void> _broadcast() async {
    if (_body.text.trim().isEmpty) return;
    if (!await _confirm(context, context.tr('broadcastConfirm'))) return;
    setState(() => _sending = true);
    try {
      await Repo.adminBroadcast(_title.text.trim(), _body.text.trim(), categoryId: _announceCat?.id);
      _body.clear();
      if (mounted) showSnack(context, context.tr('broadcastSent'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Widget _card(String title, IconData icon, List<Widget> children) => Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(icon, color: AppColors.primary),
            const SizedBox(width: 8),
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
          ]),
          const SizedBox(height: 10),
          ...children,
        ]),
      );

  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(12), children: [
        if (!widget.securityOnly) _card(context.tr('broadcast'), Icons.campaign_outlined, [
          Text(context.tr('broadcastHint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          TextField(controller: _title, maxLength: 80, decoration: InputDecoration(labelText: context.tr('notifTitle'))),
          TextField(
            controller: _body,
            maxLength: 300,
            maxLines: 3,
            decoration: InputDecoration(labelText: context.tr('notifBody')),
          ),
          PickerField(
            label: context.tr('announceOpens'),
            value: _announceCat == null ? context.tr('home') : categoryPathLabel(context, _announceCat!.id),
            onTap: () async {
              final c = await pickCategory(context);
              if (c != null) setState(() => _announceCat = c);
            },
            onClear: () => setState(() => _announceCat = null),
          ),
          const SizedBox(height: 8),
          FilledButton.icon(
            onPressed: _sending ? null : _broadcast,
            icon: const Icon(Icons.send),
            label: Text(context.tr('sendToAll')),
          ),
        ]),
        if (!widget.securityOnly) _card(context.tr('forceUpdate'), Icons.system_update, const [_UpdateSettings()]),
        if (widget.securityOnly) _card(context.tr('adminAudit'), Icons.history, [
          Text(context.tr('adminAuditHint'), style: Theme.of(context).textTheme.bodySmall),
          Align(alignment: AlignmentDirectional.centerEnd, child: IconButton(
            tooltip: context.tr('retry'), icon: const Icon(Icons.refresh),
            onPressed: () => setState(() => _audit = _loadAudit()))),
          FutureBuilder<List<dynamic>>(future: _audit, builder: (context, s) {
            if (s.connectionState != ConnectionState.done) return const LinearProgressIndicator();
            if (s.hasError) return Text(context.tr('error'));
            final rows = s.data ?? [];
            if (rows.isEmpty) return Text(context.tr('adminAuditEmpty'));
            return Column(children: [
              for (final r in rows)
                ListTile(dense: true, contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.history),
                  title: Text(context.tr(r['object_name'] == 'coupons' ? 'adminAuditCoupons' : 'adminAuditSettings')),
                  subtitle: Text(context.timeAgo(DateTime.parse(r['happened_at'] as String))),
                  trailing: Text(context.tr(switch (r['operation']) {
                    'INSERT' => 'adminAuditInsert', 'DELETE' => 'adminAuditDelete', _ => 'adminAuditUpdate',
                  }))),
            ]);
          }),
        ]),
        if (widget.securityOnly) _card(context.tr('waVerifyNumber'), Icons.verified_user_outlined, const [_WhatsappSetting()]),
        if (!widget.securityOnly) _card(context.tr('dailyPushes'), Icons.notifications_active_outlined, const [_DailyPushes()]),
        if (widget.securityOnly) _card(context.tr('blockedWords'), Icons.block, [
          Text(context.tr('blockedWordsHint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: TextField(controller: _word, decoration: InputDecoration(hintText: context.tr('addWord')))),
            const SizedBox(width: 8),
            IconButton.filled(
              onPressed: () {
                final w = _word.text.trim();
                if (w.isEmpty) return;
                _word.clear();
                _loadWords(add: w);
              },
              icon: const Icon(Icons.add),
            ),
          ]),
          const SizedBox(height: 8),
          if (_words == null)
            const Center(child: CircularProgressIndicator())
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final w in _words!) InputChip(label: Text(w), onDeleted: () => _loadWords(remove: w)),
            ]),
        ]),
        if (widget.securityOnly) _card(context.tr('appErrors'), Icons.bug_report_outlined, [
          if (_errors == null)
            const Center(child: CircularProgressIndicator())
          else if (_errors!.isEmpty)
            Text(context.tr('noErrors'))
          else
            for (final e in _errors!)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text('${e['message']}', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13)),
                subtitle: Text(
                  '×${e['times']} · ${e['app_version'] ?? ''} · ${e['platform'] ?? ''} · '
                  '${context.timeAgo(DateTime.parse(e['created_at'] as String))}${e['email'] == null ? '' : ' · ${e['email']}'}',
                  style: const TextStyle(fontSize: 11),
                ),
                children: [
                  SelectableText('${e['stack'] ?? ''}', style: const TextStyle(fontSize: 10, fontFamily: 'monospace')),
                ],
              ),
        ]),
      ]);
}

// ---------------------------------------------------------------------------

/// Paid ad banners on the home page.
class _Banners extends StatefulWidget {
  const _Banners();
  @override
  State<_Banners> createState() => _BannersState();
}

class _BannersState extends State<_Banners> {
  int _key = 0;

  Future<void> _edit([HomeBanner? b]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BannerEditor(banner: b),
    );
    if (saved == true) setState(() => _key++);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _edit(),
          icon: const Icon(Icons.add_photo_alternate_outlined),
          label: Text(context.tr('addBanner')),
        ),
        body: _Loader<List<HomeBanner>>(
          key: ValueKey(_key),
          load: () => Repo.banners(all: true),
          builder: (context, list, reload) {
            if (list.isEmpty) {
              return ListView(children: [EmptyState(icon: Icons.view_carousel_outlined, text: context.tr('bannersEmpty'))]);
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final b = list[i];
                final ctr = b.views == 0 ? 0 : (b.clicks * 1000 / b.views).round() / 10;
                final expired = b.endsAt != null && b.endsAt!.isBefore(DateTime.now());
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () => _edit(b),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      AspectRatio(aspectRatio: 2.4, child: NetImage(b.imageUrl)),
                      Padding(
                        padding: const EdgeInsets.all(10),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(b.title ?? '—', style: const TextStyle(fontWeight: FontWeight.w800)),
                              Text('👁 ${b.views} · 👆 ${b.clicks} · $ctr%'
                                  '${b.endsAt == null ? '' : ' · ${context.tr('until')} ${MaterialLocalizations.of(context).formatShortDate(b.endsAt!.toLocal())}'}',
                                  style: TextStyle(fontSize: 12, color: expired ? Colors.red : Theme.of(context).colorScheme.onSurfaceVariant)),
                            ]),
                          ),
                          Switch(
                            value: b.active,
                            onChanged: (v) => _run(context, () => Repo.saveBanner(b.id, {'active': v}), reload),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () async {
                              if (await _confirm(context, context.tr('deleteBannerConfirm')) && context.mounted) {
                                await _run(context, () => Repo.deleteBanner(b.id), reload);
                              }
                            },
                          ),
                        ]),
                      ),
                    ]),
                  ),
                );
              },
            );
          },
        ),
      );
}

class _BannerEditor extends StatefulWidget {
  final HomeBanner? banner;
  const _BannerEditor({this.banner});
  @override
  State<_BannerEditor> createState() => _BannerEditorState();
}

class _BannerEditorState extends State<_BannerEditor> {
  late final _title = TextEditingController(text: widget.banner?.title ?? '');
  late final _value = TextEditingController(text: widget.banner?.linkValue ?? '');
  late final _days = TextEditingController(
      text: widget.banner?.endsAt == null ? '30' : '${widget.banner!.endsAt!.difference(DateTime.now()).inDays.clamp(0, 3650)}');
  late String _type = widget.banner?.linkType ?? 'whatsapp';
  late String _placement = widget.banner?.placement ?? 'home';
  late int? _bannerCat = widget.banner?.categoryId;
  late String? _image = widget.banner?.imageUrl;
  bool _busy = false;

  static const _types = ['whatsapp', 'url', 'listing', 'category', 'seller', 'none'];

  @override
  void dispose() {
    _title.dispose();
    _value.dispose();
    _days.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1600, imageQuality: 85);
    if (f == null) return;
    setState(() => _busy = true);
    try {
      final url = await Repo.uploadBannerImage(await f.readAsBytes());
      setState(() => _image = url);
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _save() async {
    if (_image == null) {
      showSnack(context, context.tr('bannerNeedsImage'));
      return;
    }
    final days = int.tryParse(_days.text.trim());
    setState(() => _busy = true);
    try {
      await Repo.saveBanner(widget.banner?.id, {
        'title': _title.text.trim().isEmpty ? null : _title.text.trim(),
        'image_url': _image,
        'link_type': _type,
        'placement': _placement == 'section' && _bannerCat == null ? 'inner' : _placement,
        'category_id': _placement == 'section' ? _bannerCat : null,
        'link_value': _value.text.trim().isEmpty ? null : _value.text.trim(),
        'ends_at': (days == null || days <= 0) ? null : DateTime.now().add(Duration(days: days)).toUtc().toIso8601String(),
        if (widget.banner == null) 'active': true,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, '${context.tr('error')}: ${e.toString().split('\n').first}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr(widget.banner == null ? 'addBanner' : 'editBanner'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(context.tr('bannerSizeHint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            InkWell(
              onTap: _busy ? null : _pick,
              borderRadius: BorderRadius.circular(14),
              child: AspectRatio(
                aspectRatio: 2.4,
                child: Container(
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.06),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primary.withValues(alpha: 0.4)),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: _busy
                      ? const Center(child: CircularProgressIndicator())
                      : _image == null
                          ? Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              const Icon(Icons.add_photo_alternate_outlined, size: 36, color: AppColors.primary),
                              Text(context.tr('pickBannerImage')),
                            ])
                          : NetImage(_image),
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(controller: _title, decoration: InputDecoration(labelText: context.tr('bannerTitle'))),
            const SizedBox(height: 12),
            Text(context.tr('bannerWhere'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in const ['home', 'inner', 'everywhere', 'section'])
                Pill(label: context.tr('bp_$p'), selected: _placement == p, onTap: () => setState(() => _placement = p)),
            ]),
            if (_placement == 'section') ...[
              const SizedBox(height: 8),
              PickerField(
                label: context.tr('category'),
                value: _bannerCat == null ? null : categoryPathLabel(context, _bannerCat!),
                onTap: () async {
                  final c = await pickCategory(context);
                  if (c != null) setState(() => _bannerCat = c.id);
                },
                onClear: () => setState(() => _bannerCat = null),
              ),
            ],
            const SizedBox(height: 12),
            Text(context.tr('bannerOpens'), style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final t in _types) Pill(label: context.tr('bl_$t'), selected: _type == t, onTap: () => setState(() => _type = t)),
            ]),
            if (_type != 'none') ...[
              const SizedBox(height: 10),
              TextField(
                controller: _value,
                decoration: InputDecoration(labelText: context.tr('bl_${_type}_hint')),
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: context.tr('bannerDays'), helperText: context.tr('bannerDaysHint')),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('save'))),
          ]),
        ),
      );
}

// ---------------------------------------------------------------------------

/// Promo codes for the Offers page (Amazon codes and others).
class _CouponsAdmin extends StatefulWidget {
  const _CouponsAdmin();
  @override
  State<_CouponsAdmin> createState() => _CouponsAdminState();
}

class _CouponsAdminState extends State<_CouponsAdmin> {
  int _key = 0;

  Future<void> _edit([Coupon? c]) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CouponEditor(coupon: c),
    );
    if (saved == true) setState(() => _key++);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.transparent,
        floatingActionButton: FloatingActionButton.extended(
          onPressed: () => _edit(),
          icon: const Icon(Icons.add),
          label: Text(context.tr('addCoupon')),
        ),
        body: _Loader<List<Coupon>>(
          key: ValueKey(_key),
          load: () => Repo.coupons(all: true),
          builder: (context, list, reload) {
            if (list.isEmpty) {
              return ListView(children: [EmptyState(icon: Icons.confirmation_number_outlined, text: context.tr('couponsAdminEmpty'))]);
            }
            return ListView.builder(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 90),
              itemCount: list.length,
              itemBuilder: (_, i) {
                final c = list[i];
                final expired = c.expiresAt != null && c.expiresAt!.isBefore(DateTime.now());
                return Card(
                  child: ListTile(
                    onTap: () => _edit(c),
                    title: Text('${c.store} · ${c.title}', style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text('${c.code ?? '—'} · 📋 ${c.copies}'
                        '${c.expiresAt == null ? '' : ' · ${context.tr('until')} ${MaterialLocalizations.of(context).formatShortDate(c.expiresAt!.toLocal())}'}',
                        style: TextStyle(color: expired ? Colors.red : null)),
                    trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                      Switch(value: c.active, onChanged: (v) => _run(context, () => Repo.saveCoupon(c.id, {'active': v}), reload)),
                      IconButton(
                        icon: const Icon(Icons.delete_outline, color: Colors.red),
                        onPressed: () async {
                          if (await _confirm(context, context.tr('deleteCouponConfirm')) && context.mounted) {
                            await _run(context, () => Repo.deleteCoupon(c.id), reload);
                          }
                        },
                      ),
                    ]),
                  ),
                );
              },
            );
          },
        ),
      );
}

class _CouponEditor extends StatefulWidget {
  final Coupon? coupon;
  const _CouponEditor({this.coupon});
  @override
  State<_CouponEditor> createState() => _CouponEditorState();
}

class _CouponEditorState extends State<_CouponEditor> {
  late final _store = TextEditingController(text: widget.coupon?.store ?? 'Amazon.eg');
  late final _title = TextEditingController(text: widget.coupon?.title ?? '');
  late final _code = TextEditingController(text: widget.coupon?.code ?? '');
  late final _url = TextEditingController(text: widget.coupon?.url ?? '');
  late final _days = TextEditingController(
      text: widget.coupon?.expiresAt == null ? '' : '${widget.coupon!.expiresAt!.difference(DateTime.now()).inDays.clamp(0, 3650)}');
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_store, _title, _code, _url, _days]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_store.text.trim().isEmpty || _title.text.trim().isEmpty) {
      showSnack(context, context.tr('fixFields'));
      return;
    }
    final days = int.tryParse(_days.text.trim());
    setState(() => _busy = true);
    try {
      await Repo.saveCoupon(widget.coupon?.id, {
        'store': _store.text.trim(),
        'title': _title.text.trim(),
        'code': _code.text.trim().isEmpty ? null : _code.text.trim(),
        'url': _url.text.trim().isEmpty ? null : _url.text.trim(),
        'expires_at': (days == null || days <= 0) ? null : DateTime.now().add(Duration(days: days)).toUtc().toIso8601String(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) showSnack(context, '${context.tr('error')}: ${e.toString().split('\n').first}');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.of(context).viewInsets.bottom + 16),
        child: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(context.tr(widget.coupon == null ? 'addCoupon' : 'editCoupon'),
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final s in const ['Amazon.eg', 'noon', 'Jumia', 'Talabat', 'Carrefour'])
                Pill(label: s, selected: _store.text == s, onTap: () => setState(() => _store.text = s)),
            ]),
            const SizedBox(height: 8),
            TextField(controller: _store, decoration: InputDecoration(labelText: context.tr('couponStore'))),
            const SizedBox(height: 8),
            TextField(controller: _title, decoration: InputDecoration(labelText: context.tr('couponTitle'), hintText: context.tr('couponTitleHint'))),
            const SizedBox(height: 8),
            TextField(controller: _code, decoration: InputDecoration(labelText: context.tr('couponCode'), hintText: 'SAVE15')),
            const SizedBox(height: 8),
            TextField(controller: _url, decoration: InputDecoration(labelText: context.tr('couponUrl'), hintText: 'https://amzn.to/...')),
            const SizedBox(height: 8),
            TextField(
              controller: _days,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: context.tr('couponDays'), helperText: context.tr('bannerDaysHint')),
            ),
            const SizedBox(height: 16),
            FilledButton(onPressed: _busy ? null : _save, child: Text(context.tr('save'))),
          ]),
        ),
      );
}

/// The daily notification messages: they go out one per day, in turn (17:00 Cairo).
class _DailyPushes extends StatefulWidget {
  const _DailyPushes();
  @override
  State<_DailyPushes> createState() => _DailyPushesState();
}

class _DailyPushesState extends State<_DailyPushes> {
  List<Map<String, dynamic>>? _rows;

  static const _actions = ['home', 'sell', 'deals', 'lessons', 'jobs', 'games', 'garage', 'signup'];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final r = await db.from('daily_pushes').select().order('audience').order('sort');
      if (mounted) setState(() => _rows = (r as List).cast<Map<String, dynamic>>());
    } catch (_) {
      if (mounted) setState(() => _rows = const []);
    }
  }

  Future<void> _edit([Map<String, dynamic>? row]) async {
    final title = TextEditingController(text: row?['title_ar'] as String? ?? '');
    final body = TextEditingController(text: row?['body_ar'] as String? ?? '');
    var audience = row?['audience'] as String? ?? 'all';
    var action = row?['action'] as String? ?? 'home';
    if (!_actions.contains(action)) action = 'home';
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(context.tr('dailyPushes')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              SegmentedButton<String>(
                segments: [
                  ButtonSegment(value: 'all', label: Text(context.tr('dp_all'))),
                  ButtonSegment(value: 'guests', label: Text(context.tr('dp_guests'))),
                ],
                selected: {audience},
                onSelectionChanged: (v) => set(() => audience = v.first),
              ),
              const SizedBox(height: 8),
              TextField(controller: title, maxLength: 60, decoration: InputDecoration(labelText: context.tr('notifTitle'))),
              TextField(
                  controller: body,
                  maxLength: 200,
                  maxLines: 3,
                  decoration: InputDecoration(labelText: context.tr('notifBody'))),
              DropdownButtonFormField<String>(
                initialValue: action,
                decoration: InputDecoration(labelText: context.tr('dp_opens')),
                items: [for (final a in _actions) DropdownMenuItem(value: a, child: Text(context.tr('dpa_$a')))],
                onChanged: (v) => action = v ?? 'home',
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('cancel'))),
            FilledButton(onPressed: () => Navigator.pop(ctx, true), child: Text(context.tr('save'))),
          ],
        ),
      ),
    );
    if (ok != true || title.text.trim().isEmpty || body.text.trim().isEmpty) return;
    final data = {
      'audience': audience,
      'title_ar': title.text.trim(),
      'body_ar': body.text.trim(),
      'action': action,
      // The Arabic text is used on English phones too.
      'title_en': null,
      'body_en': null,
    };
    try {
      if (row == null) {
        await db.from('daily_pushes').insert(data);
      } else {
        await db.from('daily_pushes').update(data).eq('id', row['id'] as int);
      }
      _load();
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  Future<void> _sendNow() async {
    if (!await _confirm(context, context.tr('dp_sendNowConfirm'))) return;
    try {
      await db.rpc('admin_send_daily_push');
      if (mounted) showSnack(context, context.tr('broadcastSent'));
      Future.delayed(const Duration(seconds: 4), _load);
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final rows = _rows;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(context.tr('dp_hint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      const SizedBox(height: 8),
      if (rows == null)
        const Center(child: CircularProgressIndicator())
      else
        for (final r in rows)
          ListTile(
            contentPadding: EdgeInsets.zero,
            dense: true,
            leading: Switch(
              value: r['active'] == true,
              onChanged: (v) async {
                await db.from('daily_pushes').update({'active': v}).eq('id', r['id'] as int);
                _load();
              },
            ),
            title: Text('${r['audience'] == 'guests' ? '👋 ' : ''}${r['title_ar']}',
                maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
            subtitle: Text(
              '${r['body_ar']}\n${context.tr('dp_sent', args: {'n': '${r['sent_count'] ?? 0}'})}',
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
            ),
            onTap: () => _edit(r),
            trailing: IconButton(
              icon: const Icon(Icons.delete_outline),
              onPressed: () async {
                if (!await _confirm(context, context.tr('deleteConfirm'))) return;
                await db.from('daily_pushes').delete().eq('id', r['id'] as int);
                _load();
              },
            ),
          ),
      const SizedBox(height: 8),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(onPressed: _edit, icon: const Icon(Icons.add), label: Text(context.tr('dp_add'))),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: FilledButton.icon(onPressed: _sendNow, icon: const Icon(Icons.send), label: Text(context.tr('dp_sendNow'))),
        ),
      ]),
    ]);
  }
}

/// Force everybody on an older build to update.
class _UpdateSettings extends StatefulWidget {
  const _UpdateSettings();
  @override
  State<_UpdateSettings> createState() => _UpdateSettingsState();
}

class _UpdateSettingsState extends State<_UpdateSettings> {
  int? _min, _latest, _mine;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final c = await Repo.updateConfig();
      final mine = await AppUpdate.currentBuild();
      if (!mounted) return;
      setState(() {
        _min = c['min'];
        _latest = c['latest'];
        _mine = mine;
      });
    } catch (_) {}
  }

  Future<void> _set(int min, int latest, String confirmKey) async {
    if (!await _confirm(context, context.tr(confirmKey, args: {'n': '$min'}))) return;
    try {
      await Repo.setUpdateConfig(min, latest);
      if (mounted) showSnack(context, context.tr('saved'));
      _load();
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = _mine ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text(
        context.tr('forceUpdateInfo', args: {'mine': '$mine', 'min': '${_min ?? 0}', 'latest': '${_latest ?? 0}'}),
        style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5),
      ),
      const SizedBox(height: 10),
      FilledButton.icon(
        onPressed: mine > 1 ? () => _set(mine, mine, 'forceUpdateConfirm') : null,
        icon: const Icon(Icons.lock_clock),
        label: Text(context.tr('forceUpdateMine', args: {'n': '$mine'})),
      ),
      const SizedBox(height: 6),
      OutlinedButton.icon(
        onPressed: mine > 1 ? () => _set(_min ?? 0, mine, 'suggestUpdateConfirm') : null,
        icon: const Icon(Icons.notifications_none),
        label: Text(context.tr('suggestUpdateMine')),
      ),
      if ((_min ?? 0) > 0)
        TextButton(
          onPressed: () => _set(0, _latest ?? 0, 'stopForceConfirm'),
          child: Text(context.tr('stopForce')),
        ),
    ]);
  }
}

/// Ads from new sellers that wait for approval.
class _Review extends StatelessWidget {
  const _Review();

  @override
  Widget build(BuildContext context) => _Loader<List<Map<String, dynamic>>>(
        load: Repo.adminPending,
        builder: (context, rows, reload) {
          if (rows.isEmpty) {
            return ListView(children: [EmptyState(icon: Icons.task_alt, text: context.tr('noPendingAds'))]);
          }
          return RefreshIndicator(
            onRefresh: () async => reload(),
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: rows.length,
              itemBuilder: (_, i) {
                final r = rows[i];
                final id = r['id'] as int;
                Future<void> approve({bool trust = false}) async {
                  try {
                    await Repo.adminApprove(id, trust: trust);
                    if (context.mounted) showSnack(context, context.tr('approved'));
                    reload();
                  } catch (_) {
                    if (context.mounted) showSnack(context, context.tr('error'));
                  }
                }

                return Card(
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: id)))
                        .then((_) => reload()),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(width: 84, height: 84, child: NetImage(r['image'] as String?)),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${r['title']}',
                                maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${r['seller_name'] ?? '—'} · ${r['seller_email'] ?? ''}',
                                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            Text(context.timeAgo(DateTime.parse(r['created_at'] as String)),
                                style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            const SizedBox(height: 6),
                            Wrap(spacing: 6, runSpacing: 6, children: [
                              FilledButton.icon(
                                style: FilledButton.styleFrom(minimumSize: const Size(0, 34)),
                                onPressed: approve,
                                icon: const Icon(Icons.check, size: 18),
                                label: Text(context.tr('approve')),
                              ),
                              OutlinedButton(
                                style: OutlinedButton.styleFrom(minimumSize: const Size(0, 34)),
                                onPressed: () => approve(trust: true),
                                child: Text(context.tr('approveTrust')),
                              ),
                              TextButton.icon(
                                style: TextButton.styleFrom(foregroundColor: Colors.red, minimumSize: const Size(0, 34)),
                                onPressed: () async {
                                  await ListingActions.adminRemove(context, id);
                                  reload();
                                },
                                icon: const Icon(Icons.close, size: 18),
                                label: Text(context.tr('reject')),
                              ),
                            ]),
                          ]),
                        ),
                      ]),
                    ),
                  ),
                );
              },
            ),
          );
        },
      );
}


/// Users by country, calls, outside services (quota) and recent errors.
class _Insights extends StatelessWidget {
  const _Insights();

  static String _flag(String c) => c.length == 2 && c != '??'
      ? String.fromCharCodes(c.toUpperCase().codeUnits.map((u) => 0x1F1E6 + u - 65))
      : '🌐';

  Widget _countries(BuildContext context, String title, List rows) {
    final list = rows.cast<Map>();
    final total = list.fold<int>(0, (a, r) => a + ((r['n'] as num?)?.toInt() ?? 0));
    return Card(child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$title  ($total)', style: const TextStyle(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        for (final r in list.take(12)) Builder(builder: (context) {
          final n = (r['n'] as num?)?.toInt() ?? 0;
          final pct = total == 0 ? 0.0 : n / total;
          final c = '${r['c'] ?? '??'}';
          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              SizedBox(width: 64, child: Text('${_flag(c)} ${c == '??' ? '—' : c}')),
              Expanded(child: ClipRRect(borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(value: pct, minHeight: 10,
                  backgroundColor: Theme.of(context).colorScheme.surfaceContainerHighest))),
              const SizedBox(width: 8),
              SizedBox(width: 88, child: Text('$n · ${(pct * 100).toStringAsFixed(1)}%', textAlign: TextAlign.end)),
            ]),
          );
        }),
      ]),
    ));
  }

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
    load: Repo.adminInsights,
    builder: (context, d, reload) {
      final calls = ((d['calls_7d'] as Map?) ?? const {}).cast<String, dynamic>();
      final recent = ((d['calls'] as List?) ?? const []).cast<Map>();
      final services = ((d['services'] as List?) ?? const []).cast<Map>();
      Widget stat(String key, Object? v) => Expanded(child: Column(children: [
        Text('${v ?? 0}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
        Text(context.tr(key), style: const TextStyle(fontSize: 11), textAlign: TextAlign.center),
      ]));
      return RefreshIndicator(
        onRefresh: () async => reload(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            Row(children: [
              Expanded(child: Text(context.tr('adminInsights'), style: Theme.of(context).textTheme.headlineSmall)),
              IconButton(onPressed: reload, icon: const Icon(Icons.refresh)),
            ]),
            const SizedBox(height: 8),
            _countries(context, context.tr('insCountries'), (d['users_by_country'] as List?) ?? const []),
            _countries(context, context.tr('insDevices'), (d['devices_by_country'] as List?) ?? const []),
            // Services & quota
            Card(child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('insServices'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                if (services.isEmpty) Text(context.tr('insNoStatus')),
                for (final s in services)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(s['ok'] == true ? Icons.check_circle : Icons.error,
                      color: s['ok'] == true ? Colors.green : Colors.red),
                    title: Text('${s['key']}'.toUpperCase(), style: const TextStyle(fontWeight: FontWeight.bold)),
                    subtitle: Text([
                      if ((s['detail'] ?? '').toString().isNotEmpty) '${s['detail']}',
                      if (s['at'] != null) context.timeAgo(DateTime.parse('${s['at']}').toLocal()),
                    ].join('\n')),
                  ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.construction),
                  title: Text(context.tr('insMaterials')),
                  subtitle: Text(d['materials_at'] == null ? '—' : context.timeAgo(DateTime.parse('${d['materials_at']}').toLocal())),
                ),
                ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: Text(context.tr('insPushUsers')),
                  trailing: Text('${d['push_devices'] ?? 0}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ),
              ]),
            )),
            const _SearchBalance(),
            const SizedBox(height: 12),
            // Errors
            Card(child: ListTile(
              leading: const Icon(Icons.bug_report_outlined, color: Colors.orange),
              title: Text(context.tr('insErrors')),
              subtitle: Text(context.tr('insErrorsHint')),
              trailing: Text('${d['errors_24h'] ?? 0}', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            )),
            // Calls
            Card(child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('insCalls'), style: const TextStyle(fontWeight: FontWeight.w800)),
                const SizedBox(height: 10),
                Row(children: [
                  stat('insCallsTotal', calls['total']),
                  stat('insCallsAnswered', calls['answered']),
                  stat('insCallsConnected', calls['connected']),
                  stat('insCallsMissed', calls['missed']),
                  stat('insDelivered', calls['delivered']),
                  stat('insCallsDeclined', calls['declined']),
                  stat('insMinutes', calls['minutes']),
                ]),
                const Divider(height: 24),
                Text(context.tr('insRecentCalls'), style: const TextStyle(fontWeight: FontWeight.w700)),
                if (recent.isEmpty) Padding(padding: const EdgeInsets.all(8), child: Text(context.tr('insNoCalls'))),
                for (final c in recent)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      c['connected'] == true ? Icons.call : c['status'] == 'missed' ? Icons.call_missed : Icons.call_end,
                      color: c['connected'] == true ? Colors.green : c['status'] == 'missed' ? Colors.red : null),
                    title: Text('${c['caller'] ?? '?'}  →  ${c['callee'] ?? '?'}'),
                    subtitle: Text([
                      '${c['status']}',
                      c['delivered'] == true ? '📲 ${context.tr('insDelivered')}' : '⚠️ ${context.tr('insNotDelivered')} (${c['callee_devices'] ?? 0})',
                      if ((c['ring_error'] ?? '').toString().isNotEmpty) '❗ ${c['ring_error']}',
                      if (c['secs'] != null) '${(c['secs'] as num) ~/ 60}:${((c['secs'] as num) % 60).toInt().toString().padLeft(2, '0')}',
                      if (c['listing'] != null) '${c['listing']}',
                      if (c['at'] != null) context.timeAgo(DateTime.parse('${c['at']}').toLocal()),
                    ].join(' · ') + (c['steps'] == null ? '' : '\n${c['steps']}'),
                      maxLines: 8, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ),
              ]),
            )),
          ],
        ),
      );
    },
  );
}


/// How many outside searches are left (Serper credits, SerpApi searches) and today's use vs the daily limit.
class _SearchBalance extends StatelessWidget {
  const _SearchBalance();

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>>(
        future: Repo.searchBalance(),
        builder: (context, snap) {
          final d = snap.data;
          String v(Object? x) => x == null ? '—' : '$x';
          final serper = (d?['serper'] as Map?) ?? const {};
          final serpapi = (d?['serpapi'] as Map?) ?? const {};
          final today = (d?['today'] as Map?) ?? const {};
          return Container(
            margin: const EdgeInsets.fromLTRB(12, 12, 12, 0),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.surfaceContainer, borderRadius: BorderRadius.circular(14)),
            child: snap.connectionState != ConnectionState.done
                ? const LinearProgressIndicator(minHeight: 2)
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      const Icon(Icons.travel_explore, size: 18, color: AppColors.primary),
                      const SizedBox(width: 6),
                      Text(context.tr('searchBalance'), style: const TextStyle(fontWeight: FontWeight.w800)),
                    ]),
                    const SizedBox(height: 8),
                    Text('Serper: ${v(serper['credits_left'])} credit${serper['error'] != null ? '  (${serper['error']})' : ''}'),
                    Text('SerpApi: ${v(serpapi['searches_left'])} ${context.tr('searchesLeft')}${serpapi['error'] != null ? '  (${serpapi['error']})' : ''}'),
                    Text(context.tr('todaySearches', args: {'n': v(today['used']), 'max': v(today['limit'])}),
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                  ]),
          );
        },
      );
}


/// Qetaatak's WhatsApp number used to confirm users' phones (empty = the button stays hidden).
class _WhatsappSetting extends StatefulWidget {
  const _WhatsappSetting();
  @override
  State<_WhatsappSetting> createState() => _WhatsappSettingState();
}

class _WhatsappSettingState extends State<_WhatsappSetting> {
  final _c = TextEditingController();

  @override
  void initState() {
    super.initState();
    Repo.whatsappNumber().then((n) {
      if (mounted && n != null) _c.text = n;
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(context.tr('waVerifyHint'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 8),
        TextField(
          controller: _c,
          keyboardType: TextInputType.phone,
          decoration: const InputDecoration(hintText: '2010xxxxxxxx'),
        ),
        const SizedBox(height: 8),
        FilledButton(
          onPressed: () async {
            try {
              await Repo.setWhatsappNumber(_c.text.trim());
              if (context.mounted) showSnack(context, context.tr('saved'));
            } catch (_) {
              if (context.mounted) showSnack(context, context.tr('error'));
            }
          },
          child: Text(context.tr('save')),
        ),
      ]);
}

/// Today's deals post (also sent to the Telegram channel): copy it or open WhatsApp with it.
Future<void> _showChannelPost(BuildContext context) => showModalBottomSheet<void>(
  context: context, isScrollControlled: true, showDragHandle: true,
  builder: (context) => SafeArea(child: FutureBuilder<List<(String, String)>>(
    future: Repo.channelPosts(),
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) return const SizedBox(height: 200, child: Center(child: CircularProgressIndicator()));
      final posts = s.data ?? const <(String, String)>[];
      if (posts.isEmpty) return SizedBox(height: 160, child: Center(child: Text(context.tr('channelPostNone'), textAlign: TextAlign.center)));
      final (day, text) = posts.first;
      return Padding(padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), child: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('${context.tr('channelPost')} · $day', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        ConstrainedBox(constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(context).height * .5),
          child: SingleChildScrollView(child: SelectableText(text))),
        const SizedBox(height: 12),
        Row(children: [
          Expanded(child: OutlinedButton.icon(icon: const Icon(Icons.copy), label: Text(context.tr('copy')),
            onPressed: () { Clipboard.setData(ClipboardData(text: text)); showSnack(context, context.tr('copied')); })),
          const SizedBox(width: 8),
          Expanded(child: FilledButton.icon(icon: const Icon(Icons.share), label: const Text('WhatsApp'),
            onPressed: () => launchUrl(Uri.parse('https://wa.me/?text=${Uri.encodeComponent(text)}'),
              mode: LaunchMode.externalApplication))),
        ]),
      ]));
    },
  )),
);

/// "Today": what needs the admin now (with counts) and the main numbers, one tap from each tab.
class _Today extends StatefulWidget {
  final ValueChanged<int> open;
  const _Today({required this.open});

  @override
  State<_Today> createState() => _TodayState();
}

class _TodayState extends State<_Today> {
  late Future<List<Object>> _data = _load();

  Future<List<Object>> _load() => Future.wait<Object>([
    Repo.adminStats(),
    Repo.adminPending().catchError((_) => <Map<String, dynamic>>[]),
    Repo.adminRequests().catchError((_) => <Map<String, dynamic>>[]),
    Repo.adminReports().catchError((_) => <Map<String, dynamic>>[]),
    Repo.adminSupportInbox().catchError((_) => <Map<String, dynamic>>[]),
  ]);

  @override
  Widget build(BuildContext context) => FutureBuilder<List<Object>>(
    future: _data,
    builder: (context, s) {
      if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      if (s.hasError || s.data == null) {
        return EmptyState(icon: Icons.error_outline, text: context.tr('error'),
          action: OutlinedButton(onPressed: () => setState(() => _data = _load()), child: Text(context.tr('retry'))));
      }
      final stats = s.data![0] as Map<String, dynamic>;
      final pending = (s.data![1] as List).length;
      // Only requests still waiting (the list also keeps activated / rejected ones).
      final requests = (s.data![2] as List).where((r) => (r as Map)['status'] == 'pending').length;
      final reports = (s.data![3] as List).length;
      final inbox = (s.data![4] as List).cast<Map<String, dynamic>>();
      final unread = inbox.where((t) => ((t['unread'] as num?) ?? 0) > 0 && t['last_from_app'] != true).length;
      final scheme = Theme.of(context).colorScheme;
      num v(String k) => (stats[k] as num?) ?? 0;

      Widget todo(String label, int n, IconData icon, int tab) => SizedBox(width: 230, child: Card(
        color: n > 0 ? scheme.errorContainer : scheme.surfaceContainerLow,
        child: ListTile(
          leading: Icon(icon, color: n > 0 ? scheme.onErrorContainer : scheme.onSurfaceVariant),
          title: Text(context.tr(label), style: const TextStyle(fontWeight: FontWeight.w700)),
          trailing: Text('$n', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900,
            color: n > 0 ? scheme.onErrorContainer : scheme.onSurfaceVariant)),
          onTap: () => widget.open(tab),
        ),
      ));
      Widget kpi(String label, num n, {int? tab}) => SizedBox(width: 170, child: Card(child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: tab == null ? null : () => widget.open(tab),
        child: Padding(padding: const EdgeInsets.all(14), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$n', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
          Text(context.tr(label), style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 12.5)),
        ])),
      )));

      return RefreshIndicator(
        onRefresh: () async { setState(() => _data = _load()); await _data; },
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text(context.tr('adminNeedsYou'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            todo('adminSupportTab', unread, Icons.support_agent, 6),
            todo('adminReview', pending, Icons.fact_check_outlined, 1),
            todo('adminRequests', requests, Icons.assignment_outlined, 2),
            todo('adminReports', reports, Icons.flag_outlined, 3),
          ]),
          const SizedBox(height: 20),
          Text(context.tr('adminNumbers'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            kpi('statUsers', v('users'), tab: 5),
            kpi('statNewUsers7d', v('new_users_7d'), tab: 5),
            kpi('statActiveToday', v('active_today'), tab: 11),
            kpi('statInstalls7d', v('installs_7d'), tab: 11),
            kpi('statListingsActive', v('listings_active'), tab: 4),
            kpi('statSearchesToday', v('searches_today'), tab: 10),
            kpi('statStores', v('stores'), tab: 5),
            kpi('statMessages7d', v('messages_7d'), tab: 6),
          ]),
          const SizedBox(height: 20),
          Text(context.tr('adminQuick'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            FilledButton.tonalIcon(onPressed: () => widget.open(5), icon: const Icon(Icons.people_outline), label: Text(context.tr('adminUsers'))),
            FilledButton.tonalIcon(onPressed: () => widget.open(6), icon: const Icon(Icons.forum_outlined), label: Text(context.tr('messageAsApp'))),
            FilledButton.tonalIcon(onPressed: () => widget.open(9), icon: const Icon(Icons.notifications_outlined), label: Text(context.tr('adminTools'))),
            FilledButton.tonalIcon(onPressed: () => widget.open(8), icon: const Icon(Icons.confirmation_number_outlined), label: Text(context.tr('coupons'))),
            FilledButton.tonalIcon(onPressed: () => _showChannelPost(context), icon: const Icon(Icons.campaign_outlined), label: Text(context.tr('channelPost'))),
            OutlinedButton.icon(onPressed: () => launchUrl(Uri.parse('https://qetaatak.com'), mode: LaunchMode.externalApplication),
              icon: const Icon(Icons.open_in_new), label: Text(context.tr('adminOpenSite'))),
          ]),
          if (inbox.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text(context.tr('adminLatestMessages'), style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 4),
            for (final t in inbox.take(6))
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(child: Text(('${t['name'] ?? '?'}').characters.first)),
                title: Text('${t['name'] ?? '—'}', style: TextStyle(fontWeight: ((t['unread'] as num?) ?? 0) > 0 ? FontWeight.w800 : FontWeight.w500)),
                subtitle: Text('${t['last_from_app'] == true ? '↩ ' : ''}${t['last_body'] ?? ''}', maxLines: 1, overflow: TextOverflow.ellipsis),
                trailing: const Icon(Icons.chevron_left),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AdminSupportScreen(
                  userId: '${t['user_id']}', name: t['name'] as String?, phone: t['phone'] as String?))),
              ),
          ],
        ]),
      );
    },
  );
}
