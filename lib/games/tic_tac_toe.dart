import '../web_page_frame.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import 'games_screen.dart';

/// X-O against the phone (easy / hard) or a friend on the same phone.
class TicTacToe extends StatefulWidget {
  const TicTacToe({super.key});
  @override
  State<TicTacToe> createState() => _TicTacToeState();
}

class _TicTacToeState extends State<TicTacToe> {
  static const _lines = [
    [0, 1, 2], [3, 4, 5], [6, 7, 8], [0, 3, 6], [1, 4, 7], [2, 5, 8], [0, 4, 8], [2, 4, 6],
  ];
  final _rnd = Random();
  List<String> _b = List.filled(9, '');
  String _turn = 'X';
  String _mode = 'hard'; // easy | hard | friend
  String? _winner; // X, O, or '=' for a draw
  List<int> _winLine = const [];
  int _x = 0, _o = 0, _draws = 0;

  String? _check(List<String> b) {
    for (final l in _lines) {
      if (b[l[0]] != '' && b[l[0]] == b[l[1]] && b[l[1]] == b[l[2]]) return b[l[0]];
    }
    return b.contains('') ? null : '=';
  }

  void _play(int i) {
    if (_b[i] != '' || _winner != null) return;
    if (_mode != 'friend' && _turn == 'O') return;
    HapticFeedback.selectionClick();
    setState(() {
      _b[i] = _turn;
      _turn = _turn == 'X' ? 'O' : 'X';
    });
    _finishIfDone();
    if (_winner == null && _mode != 'friend') {
      Future.delayed(const Duration(milliseconds: 350), _phoneMove);
    }
  }

  void _phoneMove() {
    if (!mounted || _winner != null) return;
    final free = [for (var i = 0; i < 9; i++) if (_b[i] == '') i];
    int move;
    if (_mode == 'easy' && _rnd.nextDouble() < 0.6) {
      move = free[_rnd.nextInt(free.length)];
    } else {
      move = _best();
    }
    setState(() {
      _b[move] = 'O';
      _turn = 'X';
    });
    _finishIfDone();
  }

  /// Minimax: the phone never loses on "hard".
  int _best() {
    int score(List<String> b, bool phone, int depth) {
      final w = _check(b);
      if (w == 'O') return 10 - depth;
      if (w == 'X') return depth - 10;
      if (w == '=') return 0;
      var best = phone ? -100 : 100;
      for (var i = 0; i < 9; i++) {
        if (b[i] != '') continue;
        b[i] = phone ? 'O' : 'X';
        final s = score(b, !phone, depth + 1);
        b[i] = '';
        best = phone ? max(best, s) : min(best, s);
      }
      return best;
    }

    var bestScore = -100;
    final bestMoves = <int>[];
    for (var i = 0; i < 9; i++) {
      if (_b[i] != '') continue;
      _b[i] = 'O';
      final s = score(_b, false, 0);
      _b[i] = '';
      if (s > bestScore) {
        bestScore = s;
        bestMoves
          ..clear()
          ..add(i);
      } else if (s == bestScore) {
        bestMoves.add(i);
      }
    }
    return bestMoves[_rnd.nextInt(bestMoves.length)];
  }

  void _finishIfDone() {
    final w = _check(_b);
    if (w == null) return;
    setState(() {
      _winner = w;
      _winLine = _lines.firstWhere(
        (l) => _b[l[0]] != '' && _b[l[0]] == _b[l[1]] && _b[l[1]] == _b[l[2]],
        orElse: () => const [],
      );
      if (w == 'X') _x++;
      if (w == 'O') _o++;
      if (w == '=') _draws++;
    });
    if (w == 'X' && _mode == 'hard') GameScores.submit('xo_hard_wins', _x);
    HapticFeedback.mediumImpact();
  }

  void _reset({bool scores = false}) => setState(() {
        _b = List.filled(9, '');
        _turn = 'X';
        _winner = null;
        _winLine = const [];
        if (scores) _x = _o = _draws = 0;
      });

  @override
  Widget build(BuildContext context) {
    final vsPhone = _mode != 'friend';
    final status = switch (_winner) {
      'X' => vsPhone ? context.tr('youWin') : context.tr('xWins'),
      'O' => vsPhone ? context.tr('phoneWins') : context.tr('oWins'),
      '=' => context.tr('draw'),
      _ => vsPhone ? (_turn == 'X' ? context.tr('yourTurn') : context.tr('phoneThinking')) : context.tr('turnOf', args: {'p': _turn}),
    };
    return Scaffold(
      backgroundColor: const Color(0xFFEEF3FF),
      appBar: AppBar(title: Text(context.tr('game_xo')), backgroundColor: const Color(0xFFEEF3FF)),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Center(
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 'easy', label: Text(context.tr('easy'))),
                ButtonSegment(value: 'hard', label: Text(context.tr('hard'))),
                ButtonSegment(value: 'friend', label: Text(context.tr('vsFriend'))),
              ],
              selected: {_mode},
              onSelectionChanged: (s) {
                _mode = s.first;
                _reset(scores: true);
              },
            ),
          ),
          const SizedBox(height: 16),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            ScoreBox(vsPhone ? context.tr('you') : 'X', '$_x', color: const Color(0xFF1C4FB8)),
            const SizedBox(width: 10),
            ScoreBox(context.tr('draw'), '$_draws'),
            const SizedBox(width: 10),
            ScoreBox(vsPhone ? '📱' : 'O', '$_o', color: const Color(0xFFE8590C)),
          ]),
          const SizedBox(height: 16),
          Text(status, textAlign: TextAlign.center, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 360),
              child: AspectRatio(
                aspectRatio: 1,
                child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: GridView.count(
                    crossAxisCount: 3,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 8,
                    crossAxisSpacing: 8,
                    children: [
                      for (var i = 0; i < 9; i++)
                        Material(
                          color: _winLine.contains(i) ? const Color(0xFFFFE066) : Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          elevation: 1,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () => _play(i),
                            child: Center(
                              child: AnimatedScale(
                                scale: _b[i] == '' ? 0 : 1,
                                duration: const Duration(milliseconds: 180),
                                child: Text(_b[i],
                                    style: TextStyle(
                                      fontSize: 56,
                                      fontWeight: FontWeight.w900,
                                      color: _b[i] == 'X' ? const Color(0xFF1C4FB8) : const Color(0xFFE8590C),
                                    )),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Center(
            child: FilledButton.icon(
              onPressed: _reset,
              icon: const Icon(Icons.refresh),
              label: Text(context.tr('newRound')),
            ),
          ),
        ]),
      ),
    ).webFrame(maxWidth: 860);
  }
}
