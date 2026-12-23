import 'package:flutter/material.dart';

import 'l10n/strings.dart';
import 'repo.dart';
import 'screens/guide_screen.dart';
import 'screens/points_screen.dart';
import 'screens/shell.dart';
import 'theme.dart';

/// Launch period settings (app_config 'launch'): until when everything is free.
class Launch {
  Launch._();
  static Map<String, dynamic>? _cfg;

  static Future<Map<String, dynamic>?> config() async {
    if (_cfg != null) return _cfg;
    try {
      final row = await db.from('app_config').select('value').eq('key', 'launch').maybeSingle();
      _cfg = row == null ? null : Map<String, dynamic>.from(row['value'] as Map);
    } catch (_) {}
    return _cfg;
  }

  static DateTime? until(Map<String, dynamic>? c) => DateTime.tryParse('${c?['free_until'] ?? ''}');
}

/// Home banner: "Launch period — featuring and verified stores are free until …" + invite contest.
class LaunchBanner extends StatefulWidget {
  const LaunchBanner({super.key});
  @override
  State<LaunchBanner> createState() => _LaunchBannerState();
}

class _LaunchBannerState extends State<LaunchBanner> {
  DateTime? _until;

  @override
  void initState() {
    super.initState();
    Launch.config().then((c) {
      final u = Launch.until(c);
      if (mounted && u != null && u.add(const Duration(days: 1)).isAfter(DateTime.now())) setState(() => _until = u);
    });
  }

  @override
  Widget build(BuildContext context) {
    final u = _until;
    if (u == null) return const SizedBox.shrink();
    final date = MaterialLocalizations.of(context).formatMediumDate(u);
    return Card(
      color: AppColors.primary,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(context.tr('launchTitle'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 17)),
          const SizedBox(height: 4),
          Text(context.tr('launchBody', args: {'d': date}), style: const TextStyle(color: Colors.white, height: 1.45)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, children: [
            ActionChip(
              avatar: const Icon(Icons.emoji_events_outlined, size: 18),
              label: Text(context.tr('launchContest')),
              onPressed: () async {
                if (!await requireAuth(context) || !context.mounted) return;
                Navigator.of(context).push(MaterialPageRoute(builder: (_) => const PointsScreen()));
              },
            ),
            ActionChip(
              avatar: const Icon(Icons.auto_awesome, size: 18),
              label: Text(context.tr('launchMore')),
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuideScreen())),
            ),
          ]),
        ]),
      ),
    );
  }
}

/// Monthly invite contest: prize, top 10 and my place.
class InviteContestCard extends StatefulWidget {
  const InviteContestCard({super.key});
  @override
  State<InviteContestCard> createState() => _InviteContestCardState();
}

class _InviteContestCardState extends State<InviteContestCard> {
  Map<String, dynamic>? _b;

  @override
  void initState() {
    super.initState();
    db.rpc('invite_leaderboard').then((r) {
      if (mounted && r is Map) setState(() => _b = Map<String, dynamic>.from(r));
    }).catchError((_) {});
  }

  @override
  Widget build(BuildContext context) {
    final b = _b;
    if (b == null) return const SizedBox.shrink();
    final top = List<Map<String, dynamic>>.from((b['top'] as List?) ?? const []);
    final ends = DateTime.tryParse('${b['ends'] ?? ''}');
    final medals = ['🥇', '🥈', '🥉'];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('🏆 ${context.tr('contestTitle')}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 4),
          Text('${(context.isAr ? b['prize_ar'] : b['prize_en']) ?? ''}', style: const TextStyle(height: 1.5)),
          if (ends != null)
            Text(context.tr('contestEnds', args: {'d': MaterialLocalizations.of(context).formatMediumDate(ends)}),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          const SizedBox(height: 8),
          if (top.isEmpty)
            Text(context.tr('contestEmpty'), style: const TextStyle(fontWeight: FontWeight.w600))
          else
            for (final r in top)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: SizedBox(
                  width: 34,
                  child: Center(
                    child: Text(
                      (r['pos'] as num).toInt() <= 3 ? medals[(r['pos'] as num).toInt() - 1] : '${r['pos']}',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
                title: Text('${r['name']}${r['me'] == true ? ' (${context.tr('you')})' : ''}',
                    style: TextStyle(fontWeight: r['me'] == true ? FontWeight.w900 : FontWeight.w600)),
                trailing: Text(context.tr('contestInvites', args: {'n': '${r['n']}'}),
                    style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
              ),
          const Divider(),
          Text(
            b['me_pos'] == null
                ? context.tr('contestMeNone')
                : context.tr('contestMe', args: {'p': '${b['me_pos']}', 'n': '${b['me_n']}'}),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ]),
      ),
    );
  }
}
