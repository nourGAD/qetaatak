import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../l10n/strings.dart';
import '../repo.dart';
import '../screens/shell.dart';
import 'chess_game.dart';
import 'game_2048.dart';
import 'memory_game.dart';
import 'snake_game.dart';
import 'tic_tac_toe.dart';

/// Best scores, kept on the phone.
class GameScores {
  /// Best score on this phone or on the account (whichever is better), so it follows the user's email.
  static Future<int> best(String game, {bool lowerIsBetter = false}) async {
    int? local;
    try {
      local = (await SharedPreferences.getInstance()).getInt('best_$game');
    } catch (_) {}
    final online = await Repo.myScore(game);
    if (local == null) return online ?? 0;
    if (online == null) return local;
    return lowerIsBetter ? (local < online ? local : online) : (local > online ? local : online);
  }

  /// Saves [score] if it beats the old best (or is lower, when [lowerIsBetter]). Returns the best.
  /// Also sends it to the online leaderboard (when logged in).
  static Future<int> submit(String game, int score, {bool lowerIsBetter = false}) async {
    Repo.submitScore(game, score, lowerIsBetter: lowerIsBetter);
    try {
      final prefs = await SharedPreferences.getInstance();
      final old = prefs.getInt('best_$game');
      final better = old == null || (lowerIsBetter ? score < old : score > old);
      if (better) await prefs.setInt('best_$game', score);
      return better ? score : old;
    } catch (_) {
      return score;
    }
  }
}

/// Small classic games to pass the time.
class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final games = <(String, String, IconData, List<Color>, Widget)>[
      ('arcade_hub', 'arcade_hub_desc', Icons.sports_esports_outlined, const [Color(0xFF173A56), Color(0xFF367F88)], const SizedBox.shrink()),
      ('game_snake', 'game_snake_sub', Icons.gesture, const [Color(0xFF2B8A3E), Color(0xFF69DB7C)], const SnakeGame()),
      ('game_2048', 'game_2048_sub', Icons.grid_4x4, const [Color(0xFFE8590C), Color(0xFFFFA94D)], const Game2048()),
      ('game_xo', 'game_xo_sub', Icons.close, const [Color(0xFF1C4FB8), Color(0xFF74C0FC)], const TicTacToe()),
      ('game_memory', 'game_memory_sub', Icons.style, const [Color(0xFF862E9C), Color(0xFFDA77F2)], const MemoryGame()),
      ('game_chess', 'game_chess_sub', Icons.castle_outlined, const [Color(0xFF2B2A33), Color(0xFF8D6E63)], const ChessGame()),
    ];
    return Scaffold(
      appBar: AppBar(
        title: Text('🎮 ${context.tr('games')}'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              if (!await requireAuth(context) || !context.mounted) return;
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LeaderboardScreen()));
            },
            icon: const Icon(Icons.emoji_events_outlined),
            label: Text(context.tr('leaderboard')),
          ),
        ],
      ),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: 0.85),
        itemCount: games.length,
        itemBuilder: (_, i) {
          final (title, sub, icon, colors, page) = games[i];
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () async {
              if (i == 0) {
                var opened = false;
                try {
                  opened = await launchUrl(Uri.parse('https://qetaatak.com/arcade/'), mode: LaunchMode.externalApplication);
                } catch (_) {}
                if (!opened && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(context.tr('externalLinkFailed'))));
                }
                return;
              }
              // Games are linked to the account (email) so scores and the leaderboard follow the player.
              if (!await requireAuth(context) || !context.mounted) return;
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: LinearGradient(colors: colors, begin: Alignment.topLeft, end: Alignment.bottomRight),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [BoxShadow(color: colors.first.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 6))],
              ),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(14)),
                  child: Icon(icon, color: Colors.white, size: 32),
                ),
                const Spacer(),
                Text(context.tr(title), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
                const SizedBox(height: 4),
                Text(context.tr(sub), style: const TextStyle(color: Colors.white, fontSize: 12, height: 1.4)),
                const SizedBox(height: 8),
                Row(children: [
                  const Icon(Icons.play_circle_fill, color: Colors.white, size: 20),
                  const SizedBox(width: 4),
                  Text(context.tr('play'), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ]),
              ]),
            ),
          );
        },
      ),
    );
  }
}

/// Score chip used on the game screens.
class ScoreBox extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  const ScoreBox(this.label, this.value, {super.key, this.color = const Color(0xFF495057)});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(10)),
        child: Column(children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11, fontWeight: FontWeight.w700)),
          Text(value, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
        ]),
      );
}

/// Top players for each game (online, logged-in players only).
class LeaderboardScreen extends StatelessWidget {
  const LeaderboardScreen({super.key});

  // (game key, title key, lower is better)
  static const boards = [
    ('snake', 'game_snake', false),
    ('2048', 'game_2048', false),
    ('memory_8', 'game_memory', true),
    ('chess_wins', 'game_chess', false),
    ('xo_hard_wins', 'game_xo', false),
  ];

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: boards.length,
        child: Scaffold(
          appBar: AppBar(
            title: Text('🏆 ${context.tr('leaderboard')}'),
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              for (final b in boards) Tab(text: context.tr(b.$2)),
            ]),
          ),
          body: TabBarView(children: [
            for (final b in boards)
              FutureBuilder<List<Map<String, dynamic>>>(
                future: Repo.leaderboard(b.$1, lowerIsBetter: b.$3),
                builder: (context, s) {
                  if (s.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
                  final rows = s.data ?? const [];
                  if (rows.isEmpty) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(context.tr(myId == null ? 'leaderboardLogin' : 'leaderboardEmpty'),
                            textAlign: TextAlign.center),
                      ),
                    );
                  }
                  return ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 6),
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final rank = (r['rank'] as num).toInt();
                      final me = r['me'] == true;
                      return Container(
                        decoration: BoxDecoration(
                          color: me ? const Color(0xFFFFF3BF) : Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: rank == 1
                                ? const Color(0xFFFCC419)
                                : rank == 2
                                    ? const Color(0xFFCED4DA)
                                    : rank == 3
                                        ? const Color(0xFFE8590C)
                                        : const Color(0xFFF1F3F5),
                            child: Text(rank <= 3 ? ['🥇', '🥈', '🥉'][rank - 1] : '$rank'),
                          ),
                          title: Text('${r['name']}${me ? '  (${context.tr('you')})' : ''}',
                              style: TextStyle(fontWeight: me ? FontWeight.w900 : FontWeight.w600)),
                          trailing: Text('${r['score']}',
                              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
                        ),
                      );
                    },
                  );
                },
              ),
          ]),
        ),
      );
}
