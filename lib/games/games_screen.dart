import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/strings.dart';
import 'game_2048.dart';
import 'memory_game.dart';
import 'snake_game.dart';
import 'tic_tac_toe.dart';

/// Best scores, kept on the phone.
class GameScores {
  static Future<int> best(String game) async {
    try {
      return (await SharedPreferences.getInstance()).getInt('best_$game') ?? 0;
    } catch (_) {
      return 0;
    }
  }

  /// Saves [score] if it beats the old best (or is lower, when [lowerIsBetter]). Returns the best.
  static Future<int> submit(String game, int score, {bool lowerIsBetter = false}) async {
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
      ('game_snake', 'game_snake_sub', Icons.gesture, const [Color(0xFF2B8A3E), Color(0xFF69DB7C)], const SnakeGame()),
      ('game_2048', 'game_2048_sub', Icons.grid_4x4, const [Color(0xFFE8590C), Color(0xFFFFA94D)], const Game2048()),
      ('game_xo', 'game_xo_sub', Icons.close, const [Color(0xFF1C4FB8), Color(0xFF74C0FC)], const TicTacToe()),
      ('game_memory', 'game_memory_sub', Icons.style, const [Color(0xFF862E9C), Color(0xFFDA77F2)], const MemoryGame()),
    ];
    return Scaffold(
      appBar: AppBar(title: Text('🎮 ${context.tr('games')}')),
      body: GridView.builder(
        padding: const EdgeInsets.all(16),
        gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
            maxCrossAxisExtent: 260, mainAxisSpacing: 14, crossAxisSpacing: 14, childAspectRatio: 0.85),
        itemCount: games.length,
        itemBuilder: (_, i) {
          final (title, sub, icon, colors, page) = games[i];
          return InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)),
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
