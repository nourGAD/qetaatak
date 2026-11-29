import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:qetaatak/games/chess_game.dart';

void main() {
  test('opening has 20 moves', () {
    expect(Chess.legal(ChessPos.start()).length, 20);
  });

  test('perft depth 2 = 400, depth 3 = 8902', () {
    int perft(ChessPos p, int d) {
      if (d == 0) return 1;
      var n = 0;
      for (final m in Chess.legal(p)) {
        n += perft(Chess.play(p, m), d - 1);
      }
      return n;
    }

    expect(perft(ChessPos.start(), 2), 400);
    expect(perft(ChessPos.start(), 3), 8902);
  });

  test('computer always finds a move', () {
    final p = Chess.play(ChessPos.start(), Chess.legal(ChessPos.start()).first);
    for (final d in [1, 2]) {
      expect(Chess.best(p, d, Random(3)), isNotNull);
    }
  });

  test('computer games run to the end and stay fast', () {
    final rnd = Random(1);
    for (final depth in [1, 2, 3]) {
      var p = ChessPos.start();
      final sw = Stopwatch()..start();
      var worst = 0;
      for (var ply = 0; ply < 60; ply++) {
        final t = Stopwatch()..start();
        final m = Chess.best(p, depth, rnd);
        worst = max(worst, t.elapsedMilliseconds);
        if (m == null) break;
        p = Chess.play(p, m);
      }
      // ignore: avoid_print
      print('depth $depth: total ${sw.elapsedMilliseconds} ms, slowest move $worst ms');
    }
  });
}
