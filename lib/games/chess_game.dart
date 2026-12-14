import '../web_page_frame.dart';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import 'games_screen.dart';

// ---------------------------------------------------------------- rules

/// Pieces: uppercase = white, lowercase = black. P N B R Q K, '' = empty.
/// Squares 0..63, 0 = a8 (top left from white's side), 63 = h1.
class ChessPos {
  final List<String> b;
  final bool whiteToMove;
  final String castling; // KQkq
  final int ep; // en-passant target square or -1
  ChessPos(this.b, this.whiteToMove, this.castling, this.ep);

  factory ChessPos.start() {
    const back = ['r', 'n', 'b', 'q', 'k', 'b', 'n', 'r'];
    final b = List.filled(64, '');
    for (var i = 0; i < 8; i++) {
      b[i] = back[i];
      b[8 + i] = 'p';
      b[48 + i] = 'P';
      b[56 + i] = back[i].toUpperCase();
    }
    return ChessPos(b, true, 'KQkq', -1);
  }

  static bool isWhite(String p) => p.isNotEmpty && p == p.toUpperCase();
  bool own(String p) => p.isNotEmpty && isWhite(p) == whiteToMove;
}

class ChessMove {
  final int from, to;
  final String promo; // 'Q' etc. (upper-case; colour applied on play)
  const ChessMove(this.from, this.to, [this.promo = '']);
}

class Chess {
  static const _n = [-17, -15, -10, -6, 6, 10, 15, 17];
  static const _k = [-9, -8, -7, -1, 1, 7, 8, 9];

  static int _r(int s) => s ~/ 8;
  static int _c(int s) => s % 8;

  /// Moves that may leave the king in check (filtered later).
  static List<ChessMove> _pseudo(ChessPos p, {bool attacksOnly = false}) {
    final out = <ChessMove>[];
    final b = p.b;
    for (var s = 0; s < 64; s++) {
      final pc = b[s];
      if (!p.own(pc)) continue;
      final t = pc.toUpperCase();
      final r = _r(s), c = _c(s);
      void add(int to) {
        if (t == 'P' && (_r(to) == 0 || _r(to) == 7)) {
          for (final pr in const ['Q', 'R', 'B', 'N']) {
            out.add(ChessMove(s, to, pr));
          }
        } else {
          out.add(ChessMove(s, to));
        }
      }

      bool enemy(int to) => b[to].isNotEmpty && !p.own(b[to]);
      if (t == 'P') {
        final d = p.whiteToMove ? -8 : 8;
        final startRow = p.whiteToMove ? 6 : 1;
        final one = s + d;
        if (!attacksOnly && one >= 0 && one < 64 && b[one].isEmpty) {
          add(one);
          final two = s + 2 * d;
          if (r == startRow && b[two].isEmpty) add(two);
        }
        for (final dc in const [-1, 1]) {
          final cc = c + dc;
          if (cc < 0 || cc > 7) continue;
          final to = one + dc;
          if (to < 0 || to > 63) continue;
          if (attacksOnly || enemy(to) || to == p.ep) add(to);
        }
      } else if (t == 'N') {
        for (final d in _n) {
          final to = s + d;
          if (to < 0 || to > 63 || (_c(to) - c).abs() > 2) continue;
          if (!p.own(b[to])) add(to);
        }
      } else if (t == 'K') {
        for (final d in _k) {
          final to = s + d;
          if (to < 0 || to > 63 || (_c(to) - c).abs() > 1) continue;
          if (!p.own(b[to])) add(to);
        }
        if (!attacksOnly) _castles(p, s, out);
      } else {
        final dirs = <(int, int)>[
          if (t != 'B') ...[(0, 1), (0, -1), (1, 0), (-1, 0)],
          if (t != 'R') ...[(1, 1), (1, -1), (-1, 1), (-1, -1)],
        ];
        for (final (dr, dc) in dirs) {
          var rr = r + dr, cc = c + dc;
          while (rr >= 0 && rr < 8 && cc >= 0 && cc < 8) {
            final to = rr * 8 + cc;
            if (b[to].isEmpty) {
              add(to);
            } else {
              if (!p.own(b[to])) add(to);
              break;
            }
            rr += dr;
            cc += dc;
          }
        }
      }
    }
    return out;
  }

  static void _castles(ChessPos p, int s, List<ChessMove> out) {
    final w = p.whiteToMove;
    if ((w && s != 60) || (!w && s != 4)) return;
    if (attacked(p, s, !w)) return;
    final b = p.b;
    if (p.castling.contains(w ? 'K' : 'k') && b[s + 1].isEmpty && b[s + 2].isEmpty &&
        b[s + 3] == (w ? 'R' : 'r') && !attacked(p, s + 1, !w) && !attacked(p, s + 2, !w)) {
      out.add(ChessMove(s, s + 2));
    }
    if (p.castling.contains(w ? 'Q' : 'q') && b[s - 1].isEmpty && b[s - 2].isEmpty && b[s - 3].isEmpty &&
        b[s - 4] == (w ? 'R' : 'r') && !attacked(p, s - 1, !w) && !attacked(p, s - 2, !w)) {
      out.add(ChessMove(s, s - 2));
    }
  }

  /// Is square [s] attacked by [byWhite]?
  static bool attacked(ChessPos p, int s, bool byWhite) {
    final q = ChessPos(p.b, byWhite, '', -1);
    return _pseudo(q, attacksOnly: true).any((m) => m.to == s);
  }

  static int king(ChessPos p, bool white) => p.b.indexOf(white ? 'K' : 'k');

  static bool inCheck(ChessPos p) => attacked(p, king(p, p.whiteToMove), !p.whiteToMove);

  static ChessPos play(ChessPos p, ChessMove m) {
    final b = [...p.b];
    final pc = b[m.from];
    final t = pc.toUpperCase();
    var castling = p.castling;
    var ep = -1;
    // en passant capture
    if (t == 'P' && m.to == p.ep) b[m.to + (p.whiteToMove ? 8 : -8)] = '';
    if (t == 'P' && (m.to - m.from).abs() == 16) ep = (m.to + m.from) ~/ 2;
    // castling rook
    if (t == 'K' && (m.to - m.from).abs() == 2) {
      if (m.to > m.from) {
        b[m.from + 1] = b[m.from + 3];
        b[m.from + 3] = '';
      } else {
        b[m.from - 1] = b[m.from - 4];
        b[m.from - 4] = '';
      }
    }
    b[m.to] = m.promo.isNotEmpty ? (p.whiteToMove ? m.promo : m.promo.toLowerCase()) : pc;
    b[m.from] = '';
    String drop(String s, String x) => s.replaceAll(x, '');
    if (pc == 'K') castling = drop(drop(castling, 'K'), 'Q');
    if (pc == 'k') castling = drop(drop(castling, 'k'), 'q');
    for (final (sq, f) in const [(63, 'K'), (56, 'Q'), (7, 'k'), (0, 'q')]) {
      if (m.from == sq || m.to == sq) castling = drop(castling, f);
    }
    return ChessPos(b, !p.whiteToMove, castling, ep);
  }

  static List<ChessMove> legal(ChessPos p) => _pseudo(p).where((m) {
        final n = play(p, m);
        return !attacked(n, king(n, p.whiteToMove), n.whiteToMove);
      }).toList();

  // ---------------- simple computer player (minimax + alpha-beta)
  static const _val = {'P': 100, 'N': 320, 'B': 330, 'R': 500, 'Q': 900, 'K': 0};

  static int _eval(ChessPos p) {
    var score = 0;
    for (var s = 0; s < 64; s++) {
      final pc = p.b[s];
      if (pc.isEmpty) continue;
      final t = pc.toUpperCase();
      var v = _val[t]!;
      final r = _r(s), c = _c(s);
      // Small bonuses: centre for knights/bishops/pawns, pawns that advance.
      final centre = 3.5 - ((c - 3.5).abs() + (r - 3.5).abs()) / 2;
      if (t == 'N' || t == 'B') v += (centre * 8).round();
      if (t == 'P') v += ((ChessPos.isWhite(pc) ? 6 - r : r - 1) * 6) + (centre * 3).round();
      score += ChessPos.isWhite(pc) ? v : -v;
    }
    return p.whiteToMove ? score : -score;
  }

  static int _search(ChessPos p, int depth, int alpha, int beta) {
    if (depth == 0) return _eval(p);
    final moves = legal(p);
    if (moves.isEmpty) return inCheck(p) ? -100000 - depth : 0;
    // captures first → faster pruning
    moves.sort((a, b) => (p.b[b.to].isEmpty ? 0 : 1).compareTo(p.b[a.to].isEmpty ? 0 : 1));
    for (final m in moves) {
      final v = -_search(play(p, m), depth - 1, -beta, -alpha);
      if (v >= beta) return beta;
      if (v > alpha) alpha = v;
    }
    return alpha;
  }

  static ChessMove? best(ChessPos p, int depth, Random rnd) {
    final moves = legal(p)..shuffle(rnd);
    if (moves.isEmpty) return null;
    ChessMove? bestMove;
    var bestVal = -1000000000; // (not -1 << 30: on the web that's a huge positive number)
    for (final m in moves) {
      final v = -_search(play(p, m), depth - 1, -1000000000, 1000000000);
      if (v > bestVal) {
        bestVal = v;
        bestMove = m;
      }
    }
    return bestMove;
  }
}

/// Runs the computer's search on a background thread so the board never freezes.
(int, int, String)? _bestMoveJob((List<String>, bool, String, int, int, int) a) {
  final (b, white, castling, ep, depth, seed) = a;
  final m = Chess.best(ChessPos(b, white, castling, ep), depth, Random(seed));
  return m == null ? null : (m.from, m.to, m.promo);
}

// ---------------------------------------------------------------- screen

class ChessGame extends StatefulWidget {
  const ChessGame({super.key});
  @override
  State<ChessGame> createState() => _ChessGameState();
}

class _ChessGameState extends State<ChessGame> {
  final _rnd = Random();
  ChessPos _p = ChessPos.start();
  final _history = <ChessPos>[];
  int? _sel;
  List<ChessMove> _targets = const [];
  ChessMove? _last;
  String _mode = 'easy'; // easy | medium | friend
  bool _thinking = false;
  String? _result; // 'white' | 'black' | 'draw'
  int _wins = 0;

  static const _glyph = {
    'K': '♚', 'Q': '♛', 'R': '♜', 'B': '♝', 'N': '♞', 'P': '♟',
  };

  @override
  void initState() {
    super.initState();
    GameScores.best('chess_wins').then((w) => mounted ? setState(() => _wins = w) : null);
  }

  void _new() => setState(() {
        _thinking = false;
        _p = ChessPos.start();
        _history.clear();
        _sel = null;
        _targets = const [];
        _last = null;
        _result = null;
      });

  void _tap(int s) {
    if (_thinking || _result != null) return;
    if (_mode != 'friend' && !_p.whiteToMove) return;
    final pc = _p.b[s];
    if (_sel != null) {
      final ms = _targets.where((m) => m.to == s).toList();
      if (ms.isNotEmpty) {
        _move(ms.length > 1 ? ms.firstWhere((m) => m.promo == 'Q') : ms.first);
        return;
      }
    }
    if (_p.own(pc)) {
      setState(() {
        _sel = s;
        _targets = Chess.legal(_p).where((m) => m.from == s).toList();
      });
    } else {
      setState(() {
        _sel = null;
        _targets = const [];
      });
    }
  }

  void _move(ChessMove m) {
    HapticFeedback.selectionClick();
    setState(() {
      _history.add(_p);
      _p = Chess.play(_p, m);
      _last = m;
      _sel = null;
      _targets = const [];
    });
    _checkEnd();
    if (_result == null && _mode != 'friend' && !_p.whiteToMove) _computer();
  }

  Future<void> _computer() async {
    setState(() => _thinking = true);
    final start = _p;
    ChessMove? m;
    try {
      await Future.delayed(const Duration(milliseconds: 200));
      final r = await compute(
        _bestMoveJob,
        (start.b, start.whiteToMove, start.castling, start.ep, _mode == 'easy' ? 1 : 2, _rnd.nextInt(1000000000)),
      );
      if (r != null) m = ChessMove(r.$1, r.$2, r.$3);
    } catch (_) {
      // Fallback: a quick move on this thread.
      m = Chess.best(start, 1, _rnd);
    }
    if (!mounted || !identical(start, _p)) return; // new game / undo meanwhile
    setState(() => _thinking = false);
    final move = m;
    if (move != null) {
      setState(() {
        _p = Chess.play(_p, move);
        _last = move;
      });
      _checkEnd();
    }
  }

  void _checkEnd() {
    final moves = Chess.legal(_p);
    final pieces = _p.b.where((x) => x.isNotEmpty).length;
    if (moves.isEmpty) {
      setState(() => _result = Chess.inCheck(_p) ? (_p.whiteToMove ? 'black' : 'white') : 'draw');
    } else if (pieces == 2) {
      setState(() => _result = 'draw');
    }
    if (_result == 'white' && _mode != 'friend') {
      _wins++;
      GameScores.submit('chess_wins', _wins);
    }
    if (_result != null) HapticFeedback.mediumImpact();
  }

  void _undo() {
    if (_history.isEmpty || _thinking) return;
    setState(() {
      // Against the computer, undo both moves.
      _p = _history.removeLast();
      if (_mode != 'friend' && !_p.whiteToMove && _history.isNotEmpty) _p = _history.removeLast();
      _result = null;
      _sel = null;
      _targets = const [];
      _last = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final check = _result == null && Chess.inCheck(_p);
    final status = switch (_result) {
      'white' => _mode == 'friend' ? context.tr('whiteWins') : context.tr('youWin'),
      'black' => _mode == 'friend' ? context.tr('blackWins') : context.tr('phoneWins'),
      'draw' => context.tr('draw'),
      _ => _thinking
          ? context.tr('phoneThinking')
          : '${_p.whiteToMove ? context.tr('whiteTurn') : context.tr('blackTurn')}${check ? ' — ${context.tr('check')}' : ''}',
    };
    final kingInCheck = check ? Chess.king(_p, _p.whiteToMove) : -1;

    return Scaffold(
      backgroundColor: const Color(0xFF2B2A33),
      appBar: AppBar(
        title: Text(context.tr('game_chess')),
        backgroundColor: const Color(0xFF2B2A33),
        foregroundColor: Colors.white,
        actions: [
          IconButton(onPressed: _undo, icon: const Icon(Icons.undo), tooltip: context.tr('undo')),
          IconButton(onPressed: _new, icon: const Icon(Icons.refresh), tooltip: context.tr('newGame')),
        ],
      ),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(12), children: [
          Center(
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              style: SegmentedButton.styleFrom(
                foregroundColor: Colors.white70,
                selectedForegroundColor: Colors.black,
                selectedBackgroundColor: const Color(0xFFF0D9B5),
              ),
              segments: [
                ButtonSegment(value: 'easy', label: Text(context.tr('easy'))),
                ButtonSegment(value: 'medium', label: Text(context.tr('normal'))),
                ButtonSegment(value: 'friend', label: Text(context.tr('vsFriend'))),
              ],
              selected: {_mode},
              onSelectionChanged: (s) {
                _mode = s.first;
                _new();
              },
            ),
          ),
          const SizedBox(height: 10),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            ScoreBox(context.tr('winsVsPhone'), '$_wins', color: const Color(0xFFB58863)),
          ]),
          const SizedBox(height: 10),
          Text(status,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: check ? const Color(0xFFFF8787) : Colors.white, fontSize: 18, fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: AspectRatio(
                aspectRatio: 1,
                child: Directionality(
                  textDirection: TextDirection.ltr, // board is always a-h left → right
                  child: Container(
                    decoration: BoxDecoration(border: Border.all(color: const Color(0xFF6B4F35), width: 6)),
                    child: GridView.builder(
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(crossAxisCount: 8),
                      itemCount: 64,
                      itemBuilder: (_, s) {
                        final light = (s ~/ 8 + s % 8).isEven;
                        final pc = _p.b[s];
                        final target = _targets.any((m) => m.to == s);
                        final lastMove = _last != null && (_last!.from == s || _last!.to == s);
                        Color bg = light ? const Color(0xFFF0D9B5) : const Color(0xFFB58863);
                        if (lastMove) bg = Color.lerp(bg, const Color(0xFFCDD26A), 0.6)!;
                        if (_sel == s) bg = const Color(0xFF7FA650);
                        if (s == kingInCheck) bg = const Color(0xFFE03131);
                        return GestureDetector(
                          key: ValueKey('sq$s'),
                          onTap: () => _tap(s),
                          child: Container(
                            color: bg,
                            child: Stack(alignment: Alignment.center, children: [
                              if (pc == 'P' || pc == 'p')
                                // Pawns are drawn by hand: the ♟ character shows as a grey emoji on many phones.
                                Padding(
                                  key: ValueKey('piece-$pc'),
                                  padding: const EdgeInsets.all(6),
                                  child: CustomPaint(size: Size.infinite, painter: _PawnPainter(ChessPos.isWhite(pc))),
                                )
                              else if (pc.isNotEmpty)
                                FittedBox(
                                  key: ValueKey('piece-$pc'),
                                  child: Padding(
                                    padding: const EdgeInsets.all(2),
                                    child: Text(
                                      '${_glyph[pc.toUpperCase()]!}\uFE0E', // text style, not emoji
                                      style: TextStyle(
                                        fontSize: 40,
                                        height: 1.1,
                                        color: ChessPos.isWhite(pc) ? Colors.white : Colors.black,
                                        shadows: [
                                          Shadow(
                                            color: ChessPos.isWhite(pc) ? Colors.black : Colors.white54,
                                            blurRadius: 2,
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              if (target)
                                Container(
                                  width: pc.isEmpty ? 14 : 40,
                                  height: pc.isEmpty ? 14 : 40,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: pc.isEmpty ? Colors.black26 : null,
                                    border: pc.isEmpty ? null : Border.all(color: Colors.black38, width: 3),
                                  ),
                                ),
                            ]),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          if (_result != null)
            Center(
              child: FilledButton.icon(onPressed: _new, icon: const Icon(Icons.refresh), label: Text(context.tr('newGame'))),
            ),
          const SizedBox(height: 8),
          Text(context.tr('chessHelp'), textAlign: TextAlign.center, style: const TextStyle(color: Colors.white54, fontSize: 12)),
        ]),
      ),
    ).webFrame(maxWidth: 860);
  }
}

class _PawnPainter extends CustomPainter {
  final bool white;
  _PawnPainter(this.white);

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final fill = Paint()..color = white ? Colors.white : Colors.black;
    final line = Paint()
      ..color = white ? Colors.black : Colors.white54
      ..style = PaintingStyle.stroke
      ..strokeWidth = w * 0.035;
    final path = Path()
      ..addOval(Rect.fromCircle(center: Offset(w * 0.5, h * 0.27), radius: w * 0.14))
      ..moveTo(w * 0.38, h * 0.42)
      ..lineTo(w * 0.62, h * 0.42)
      ..quadraticBezierTo(w * 0.60, h * 0.60, w * 0.70, h * 0.72)
      ..lineTo(w * 0.30, h * 0.72)
      ..quadraticBezierTo(w * 0.40, h * 0.60, w * 0.38, h * 0.42)
      ..close()
      ..addRRect(RRect.fromRectAndRadius(Rect.fromLTRB(w * 0.22, h * 0.72, w * 0.78, h * 0.86), Radius.circular(w * 0.05)));
    canvas.drawPath(path, fill);
    canvas.drawPath(path, line);
  }

  @override
  bool shouldRepaint(covariant _PawnPainter old) => old.white != white;
}
