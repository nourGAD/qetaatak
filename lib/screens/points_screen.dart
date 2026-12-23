import '../web_page_frame.dart';
import 'package:flutter/material.dart';

import '../growth.dart';
import '../l10n/strings.dart';
import '../repo.dart';
import '../rate.dart';
import '../widgets.dart';
import 'contact_screen.dart';

/// A rank: name key, points needed, reward key, colour, emoji.
typedef Rank = ({String key, int need, String reward, Color color, String emoji});

const List<Rank> ranks = [
  (key: 'rankNew', need: 0, reward: '', color: Color(0xFF868E96), emoji: '🌱'),
  (key: 'rankBronze', need: 100, reward: 'bronze', color: Color(0xFFB8732E), emoji: '🥉'),
  (key: 'rankSilver', need: 300, reward: 'silver', color: Color(0xFF868E96), emoji: '🥈'),
  (key: 'rankGold', need: 700, reward: 'gold', color: Color(0xFFF08C00), emoji: '🥇'),
  (key: 'rankPartner', need: 1500, reward: 'partner', color: Color(0xFF1C7ED6), emoji: '💎'),
];

Rank rankFor(int points) => ranks.lastWhere((r) => points >= r.need);

/// Points, rank, the starter mission and rewards to ask for.
class PointsScreen extends StatefulWidget {
  const PointsScreen({super.key});
  @override
  State<PointsScreen> createState() => _PointsScreenState();
}

class _PointsScreenState extends State<PointsScreen> {
  Map<String, dynamic>? _p;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final p = await Repo.myPoints();
      if (mounted) setState(() => _p = p);
    } catch (e) {
      if (mounted) {
        setState(() => _p = const {});
        showSnack(context, context.tr(Repo.errorKey(e)));
      }
    }
  }

  Future<void> _claim(String reward) async {
    setState(() => _busy = true);
    try {
      await Repo.claimReward(reward);
      if (mounted) showSnack(context, context.tr('rewardRequested'));
        RateApp.afterSuccess(context);
      await _load();
    } catch (e) {
      if (!mounted) return;
      final m = '$e';
      showSnack(context, context.tr(m.contains('already') ? 'rewardAlready' : m.contains('not_yet') ? 'rewardNotYet' : Repo.errorKey(e)));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _p;
    if (p == null) {
      return Scaffold(appBar: AppBar(title: Text(context.tr('myPoints'))), body: const Center(child: CircularProgressIndicator())).webFrame(maxWidth: 850);
    }
    final points = (p['points'] as num?)?.toInt() ?? 0;
    final listings = (p['listings'] as num?)?.toInt() ?? 0;
    final invites = (p['invites'] as num?)?.toInt() ?? 0;
    final claimed = ((p['claimed'] as List?) ?? const []).map((e) => '$e').toSet();
    final rank = rankFor(points);
    final i = ranks.indexOf(rank);
    final next = i + 1 < ranks.length ? ranks[i + 1] : null;
    final progress = next == null ? 1.0 : ((points - rank.need) / (next.need - rank.need)).clamp(0.0, 1.0);
    final starterDone = invites >= 3 && listings >= 1;

    Widget claimButton(String reward, bool reached) {
      if (claimed.contains(reward)) {
        return Chip(label: Text(context.tr('rewardRequestedShort')), avatar: const Icon(Icons.check, size: 16));
      }
      return FilledButton.tonal(
        onPressed: reached && !_busy ? () => _claim(reward) : null,
        child: Text(context.tr('claimReward')),
      );
    }

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('myPoints'))),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          // Rank card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(colors: [rank.color, rank.color.withValues(alpha: 0.7)]),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('${rank.emoji} ${context.tr(rank.key)}',
                  style: const TextStyle(color: Colors.white, fontSize: 22, fontWeight: FontWeight.w900)),
              const SizedBox(height: 4),
              Text(context.tr('pointsCount', args: {'n': '$points'}),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                    value: progress, minHeight: 8, backgroundColor: Colors.white24, color: Colors.white),
              ),
              const SizedBox(height: 6),
              Text(
                next == null
                    ? context.tr('topRank')
                    : context.tr('toNextRank', args: {'n': '${next.need - points}', 'r': context.tr(next.key)}),
                style: const TextStyle(color: Colors.white70, fontSize: 12),
              ),
            ]),
          ),
          const SizedBox(height: 16),

          const InviteContestCard(),
          const SizedBox(height: 8),

          // Starter mission
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('starterMission'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 4),
                Text(context.tr('starterMissionSub'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
                const SizedBox(height: 8),
                _Step(done: invites >= 3, text: context.tr('starterInvites', args: {'n': '${invites.clamp(0, 3)}'})),
                _Step(done: listings >= 1, text: context.tr('starterPost')),
                const SizedBox(height: 8),
                Align(alignment: AlignmentDirectional.centerEnd, child: claimButton('starter', starterDone)),
              ]),
            ),
          ),
          const SizedBox(height: 8),

          // How to earn
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('howToEarn'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 6),
                _Earn(icon: Icons.post_add, text: context.tr('earnListing'), value: '+10', count: listings),
                _Earn(icon: Icons.group_add_outlined, text: context.tr('earnInvite'), value: '+50', count: invites),
                _Earn(
                    icon: Icons.verified_user_outlined,
                    text: context.tr('earnPhone'),
                    value: '+20',
                    count: p['phone_verified'] == true ? 1 : 0),
                _Earn(
                    icon: Icons.star_outline,
                    text: context.tr('earnReview'),
                    value: '+5',
                    count: (p['reviews'] as num?)?.toInt() ?? 0),
                _Earn(
                    icon: Icons.favorite_border,
                    text: context.tr('earnFollow'),
                    value: '+10',
                    count: (p['follows'] as num?)?.toInt() ?? 0),
                _Earn(icon: Icons.forum_outlined, text: context.tr('earnPost'), value: '+5', count: (p['posts'] as num?)?.toInt() ?? 0),
                _Earn(icon: Icons.thumb_up_alt_outlined, text: context.tr('earnLike'), value: '+1', count: (p['likes'] as num?)?.toInt() ?? 0),
                _Earn(icon: Icons.chat_bubble_outline, text: context.tr('earnComment'), value: '+1', count: (p['comments'] as num?)?.toInt() ?? 0),
              ]),
            ),
          ),
          const SizedBox(height: 8),

          // Follow us: 10 points per platform, once.
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(context.tr('followForPoints'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                const SizedBox(height: 4),
                Text(context.tr('followForPointsSub'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 8),
                for (final (platform, label, icon, color, url) in [
                  ('facebook', 'Facebook', Icons.facebook, const Color(0xFF1877F2), Contacts.facebook),
                  ('instagram', 'Instagram', Icons.camera_alt_outlined, const Color(0xFFE1306C), Contacts.instagram),
                  ('youtube', 'YouTube', Icons.smart_display, const Color(0xFFFF0000), Contacts.youtube),
                  ('tiktok', 'TikTok', Icons.music_note, const Color(0xFF111111), Contacts.tiktok),
                  ('whatsapp', context.tr('dealsWhatsapp'), Icons.campaign_outlined, const Color(0xFF25D366), Contacts.whatsappChannel),
                  ('telegram', context.tr('dealsTelegram'), Icons.send_rounded, const Color(0xFF229ED9), Contacts.telegram),
                ])
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CircleAvatar(backgroundColor: color, child: Icon(icon, color: Colors.white, size: 20)),
                    title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                    trailing: ((p['followed'] as List?) ?? const []).contains(platform)
                        ? const Icon(Icons.check_circle, color: Color(0xFF2B8A3E))
                        : Text('+10', style: TextStyle(fontWeight: FontWeight.w900, color: color)),
                    onTap: () async {
                      await SocialRow.open(context, platform, url);
                      _load();
                    },
                  ),
              ]),
            ),
          ),
          const SizedBox(height: 8),

          // Rewards
          Text(context.tr('ranksAndRewards'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 6),
          for (final r in ranks.skip(1))
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r.emoji, style: const TextStyle(fontSize: 30)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text('${context.tr(r.key)} · ${context.tr('pointsCount', args: {'n': '${r.need}'})}',
                          style: const TextStyle(fontWeight: FontWeight.w800)),
                      const SizedBox(height: 2),
                      Text(context.tr('reward_${r.reward}'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      const SizedBox(height: 8),
                      Align(alignment: AlignmentDirectional.centerEnd, child: claimButton(r.reward, points >= r.need)),
                    ]),
                  ),
                ]),
              ),
            ),
          const SizedBox(height: 8),
          Text(context.tr('rewardsNote'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant)),
        ]),
      ),
    ).webFrame(maxWidth: 850);
  }
}

class _Step extends StatelessWidget {
  final bool done;
  final String text;
  const _Step({required this.done, required this.text});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Icon(done ? Icons.check_circle : Icons.radio_button_unchecked,
              color: done ? const Color(0xFF2B8A3E) : Colors.grey, size: 22),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: TextStyle(fontWeight: done ? FontWeight.w700 : FontWeight.w500))),
        ]),
      );
}

class _Earn extends StatelessWidget {
  final IconData icon;
  final String text;
  final String value;
  final int count;
  const _Earn({required this.icon, required this.text, required this.value, required this.count});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(children: [
          Icon(icon, size: 20, color: const Color(0xFFE8590C)),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
          Text('$value  ×$count', style: const TextStyle(fontWeight: FontWeight.w800)),
        ]),
      );
}

/// Small rank badge next to a seller's name (nothing for new accounts).
class RankBadge extends StatelessWidget {
  final String userId;
  const RankBadge({super.key, required this.userId});
  @override
  Widget build(BuildContext context) => FutureBuilder<int>(
        future: Repo.publicPoints(userId),
        builder: (context, snap) {
          final pts = snap.data;
          if (pts == null) return const SizedBox.shrink();
          final r = rankFor(pts);
          if (r.need == 0) return const SizedBox.shrink();
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
            decoration: BoxDecoration(color: r.color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
            child: Text('${r.emoji} ${context.tr(r.key)}',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: r.color)),
          );
        },
      );
}
