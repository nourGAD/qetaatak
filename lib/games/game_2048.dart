import '../web_page_frame.dart';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import 'games_screen.dart';

/// 2048: slide the tiles, equal numbers merge.
class Game2048 extends StatefulWidget {
  const Game2048({super.key});
  @override
  State<Game2048> createState() => _Game2048State();
}

class _Game2048State extends State<Game2048> {
  final _rnd = Random();
  final _focus = FocusNode();
  List<List<int>> _g = [];
  int _score = 0, _best = 0;
  bool _won = false, _keepGoing = false, _over = false;
  List<List<int>>? _undo;
  int _undoScore = 0;

  @override
  void initState() {
    super.initState();
    GameScores.best('2048').then((b) => mounted ? setState(() => _best = b) : null);
    _new();
  }

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  void _new() {
    _g = List.generate(4, (_) => List.filled(4, 0));
    _score = 0;
    _won = _keepGoing = _over = false;
    _undo = null;
    _add();
    _add();
    setState(() {});
  }

  void _add() {
    final empty = [for (var r = 0; r < 4; r++) for (var c = 0; c < 4; c++) if (_g[r][c] == 0) (r, c)];
    if (empty.isEmpty) return;
    final (r, c) = empty[_rnd.nextInt(empty.length)];
    _g[r][c] = _rnd.nextDouble() < 0.9 ? 2 : 4;
  }

  /// Slides one row to the left, merging pairs. Returns the new row.
  List<int> _slide(List<int> row) {
    final nums = row.where((v) => v != 0).toList();
    final out = <int>[];
    for (var i = 0; i < nums.length; i++) {
      if (i + 1 < nums.length && nums[i] == nums[i + 1]) {
        final v = nums[i] * 2;
        out.add(v);
        _score += v;
        if (v == 2048) _won = true;
        i++;
      } else {
        out.add(nums[i]);
      }
    }
    while (out.length < 4) {
      out.add(0);
    }
    return out;
  }

  /// dir: 0 left, 1 right, 2 up, 3 down (on screen).
  void _move(int dir) {
    if (_over || (_won && !_keepGoing)) return;
    final before = [for (final r in _g) [...r]];
    final beforeScore = _score;
    List<int> line(int i) => switch (dir) {
          0 => [..._g[i]],
          1 => _g[i].reversed.toList(),
          2 => [for (var r = 0; r < 4; r++) _g[r][i]],
          _ => [for (var r = 3; r >= 0; r--) _g[r][i]],
        };
    void put(int i, List<int> v) {
      for (var k = 0; k < 4; k++) {
        switch (dir) {
          case 0:
            _g[i][k] = v[k];
          case 1:
            _g[i][3 - k] = v[k];
          case 2:
            _g[k][i] = v[k];
          default:
            _g[3 - k][i] = v[k];
        }
      }
    }

    for (var i = 0; i < 4; i++) {
      put(i, _slide(line(i)));
    }
    final moved = [for (var r = 0; r < 4; r++) for (var c = 0; c < 4; c++) before[r][c] != _g[r][c]].any((x) => x);
    if (!moved) return;
    HapticFeedback.selectionClick();
    _undo = before;
    _undoScore = beforeScore;
    _add();
    _over = !_canMove();
    if (_score > _best) _best = _score;
    if (_over || _won) GameScores.submit('2048', _score);
    setState(() {});
  }

  bool _canMove() {
    for (var r = 0; r < 4; r++) {
      for (var c = 0; c < 4; c++) {
        if (_g[r][c] == 0) return true;
        if (c < 3 && _g[r][c] == _g[r][c + 1]) return true;
        if (r < 3 && _g[r][c] == _g[r + 1][c]) return true;
      }
    }
    return false;
  }

  static const _colors = {
    0: Color(0xFFCDC1B4), 2: Color(0xFFEEE4DA), 4: Color(0xFFEDE0C8), 8: Color(0xFFF2B179), 16: Color(0xFFF59563),
    32: Color(0xFFF67C5F), 64: Color(0xFFF65E3B), 128: Color(0xFFEDCF72), 256: Color(0xFFEDCC61),
    512: Color(0xFFEDC850), 1024: Color(0xFFEDC53F), 2048: Color(0xFFEDC22E),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFAF8EF),
      appBar: AppBar(title: Text(context.tr('game_2048')), backgroundColor: const Color(0xFFFAF8EF)),
      body: KeyboardListener(
        focusNode: _focus,
        autofocus: true,
        onKeyEvent: (e) {
          if (e is! KeyDownEvent) return;
          final k = e.logicalKey;
          if (k == LogicalKeyboardKey.arrowLeft) _move(0);
          if (k == LogicalKeyboardKey.arrowRight) _move(1);
          if (k == LogicalKeyboardKey.arrowUp) _move(2);
          if (k == LogicalKeyboardKey.arrowDown) _move(3);
        },
        child: SafeArea(
          child: Column(children: [
            Padding(
              padding: const EdgeInsets.all(12),
              child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                ScoreBox(context.tr('score'), '$_score', color: const Color(0xFFBBADA0)),
                const SizedBox(width: 10),
                ScoreBox(context.tr('best'), '$_best', color: const Color(0xFF8F7A66)),
                const SizedBox(width: 10),
                IconButton.filledTonal(
                  onPressed: _undo == null
                      ? null
                      : () => setState(() {
                            _g = _undo!;
                            _score = _undoScore;
                            _undo = null;
                            _over = false;
                          }),
                  icon: const Icon(Icons.undo),
                  tooltip: context.tr('undo'),
                ),
                IconButton.filledTonal(onPressed: _new, icon: const Icon(Icons.refresh), tooltip: context.tr('newGame')),
              ]),
            ),
            Text(context.tr('game_2048_help'), style: TextStyle(color: Colors.brown.shade400, fontSize: 13)),
            Expanded(
              child: Center(
                child: GestureDetector(
                  onPanEnd: (d) {
                    final v = d.velocity.pixelsPerSecond;
                    if (v.distance < 100) return;
                    if (v.dx.abs() > v.dy.abs()) {
                      _move(v.dx > 0 ? 1 : 0);
                    } else {
                      _move(v.dy > 0 ? 3 : 2);
                    }
                  },
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: Container(
                      margin: const EdgeInsets.all(14),
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(color: const Color(0xFFBBADA0), borderRadius: BorderRadius.circular(12)),
                      child: Directionality(
                        textDirection: TextDirection.ltr,
                        child: Stack(children: [
                          Column(children: [
                            for (var r = 0; r < 4; r++)
                              Expanded(
                                child: Row(children: [
                                  for (var c = 0; c < 4; c++) Expanded(child: _Tile(_g[r][c], _colors)),
                                ]),
                              ),
                          ]),
                          if (_over || (_won && !_keepGoing))
                            Container(
                              decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.75), borderRadius: BorderRadius.circular(8)),
                              alignment: Alignment.center,
                              child: Column(mainAxisSize: MainAxisSize.min, children: [
                                Text(_won && !_over ? context.tr('youWin') : context.tr('gameOver'),
                                    style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w900, color: Color(0xFF776E65))),
                                const SizedBox(height: 12),
                                Wrap(spacing: 8, children: [
                                  if (_won && !_over)
                                    OutlinedButton(
                                        onPressed: () => setState(() => _keepGoing = true),
                                        child: Text(context.tr('keepGoing'))),
                                  FilledButton(onPressed: _new, child: Text(context.tr('newGame'))),
                                ]),
                              ]),
                            ),
                        ]),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ]),
        ),
      ),
    ).webFrame(maxWidth: 860);
  }
}

class _Tile extends StatelessWidget {
  final int v;
  final Map<int, Color> colors;
  const _Tile(this.v, this.colors);
  @override
  Widget build(BuildContext context) => AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        margin: const EdgeInsets.all(5),
        decoration: BoxDecoration(color: colors[v] ?? const Color(0xFF3C3A32), borderRadius: BorderRadius.circular(8)),
        alignment: Alignment.center,
        child: v == 0
            ? null
            : FittedBox(
                child: Padding(
                  padding: const EdgeInsets.all(6),
                  child: Text('$v',
                      style: TextStyle(
                        fontSize: 32,
                        fontWeight: FontWeight.w900,
                        color: v <= 4 ? const Color(0xFF776E65) : Colors.white,
                      )),
                ),
              ),
      );
}
