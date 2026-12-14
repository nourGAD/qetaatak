import '../web_page_frame.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import 'games_screen.dart';

/// Flip two cards; find all the pairs in as few moves as possible.
class MemoryGame extends StatefulWidget {
  const MemoryGame({super.key});
  @override
  State<MemoryGame> createState() => _MemoryGameState();
}

class _MemoryGameState extends State<MemoryGame> {
  static const _emoji = ['🚗', '🏠', '📱', '⌚', '🎧', '👟', '🛋️', '🎮', '📷', '🚲', '💄', '🐱'];
  final _rnd = Random();
  int _pairs = 8; // 6 easy (3x4), 8 normal (4x4), 10 hard (4x5)
  List<String> _cards = [];
  List<bool> _open = [], _done = [];
  int? _first;
  bool _busy = false;
  int _moves = 0, _seconds = 0, _best = 0;
  Timer? _clock;

  @override
  void initState() {
    super.initState();
    _new();
  }

  @override
  void dispose() {
    _clock?.cancel();
    super.dispose();
  }

  Future<void> _new() async {
    _clock?.cancel();
    final pick = (_emoji.toList()..shuffle(_rnd)).take(_pairs).toList();
    _cards = [...pick, ...pick]..shuffle(_rnd);
    _open = List.filled(_cards.length, false);
    _done = List.filled(_cards.length, false);
    _first = null;
    _busy = false;
    _moves = _seconds = 0;
    _best = await GameScores.best('memory_$_pairs', lowerIsBetter: true);
    if (mounted) setState(() {});
  }

  void _flip(int i) {
    if (_busy || _open[i] || _done[i]) return;
    if (_clock == null || !_clock!.isActive) {
      _clock = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() => _seconds++);
      });
    }
    HapticFeedback.selectionClick();
    setState(() => _open[i] = true);
    if (_first == null) {
      _first = i;
      return;
    }
    final a = _first!;
    _first = null;
    _moves++;
    if (_cards[a] == _cards[i]) {
      setState(() => _done[a] = _done[i] = true);
      if (_done.every((d) => d)) _finish();
    } else {
      _busy = true;
      Future.delayed(const Duration(milliseconds: 750), () {
        if (!mounted) return;
        setState(() {
          _open[a] = _open[i] = false;
          _busy = false;
        });
      });
    }
  }

  Future<void> _finish() async {
    _clock?.cancel();
    HapticFeedback.mediumImpact();
    final best = await GameScores.submit('memory_$_pairs', _moves, lowerIsBetter: true);
    if (!mounted) return;
    setState(() => _best = best);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('🎉 ${context.tr('youWin')}'),
        content: Text(context.tr('memoryDone', args: {'m': '$_moves', 's': '$_seconds'})),
        actions: [
          FilledButton(
            onPressed: () {
              Navigator.pop(ctx);
              _new();
            },
            child: Text(context.tr('newGame')),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final cols = _pairs == 6 ? 3 : 4;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F0FC),
      appBar: AppBar(title: Text(context.tr('game_memory')), backgroundColor: const Color(0xFFF8F0FC)),
      body: SafeArea(
        child: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: SegmentedButton<int>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(value: 6, label: Text(context.tr('easy'))),
                ButtonSegment(value: 8, label: Text(context.tr('normal'))),
                ButtonSegment(value: 10, label: Text(context.tr('hard'))),
              ],
              selected: {_pairs},
              onSelectionChanged: (s) {
                _pairs = s.first;
                _new();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              ScoreBox(context.tr('moves'), '$_moves', color: const Color(0xFF862E9C)),
              const SizedBox(width: 10),
              ScoreBox(context.tr('time'), '${_seconds ~/ 60}:${(_seconds % 60).toString().padLeft(2, '0')}',
                  color: const Color(0xFFAE3EC9)),
              const SizedBox(width: 10),
              ScoreBox(context.tr('best'), _best == 0 ? '—' : '$_best', color: const Color(0xFF5F3DC4)),
              const SizedBox(width: 6),
              IconButton.filledTonal(onPressed: _new, icon: const Icon(Icons.refresh)),
            ]),
          ),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: GridView.count(
                  padding: const EdgeInsets.all(12),
                  crossAxisCount: cols,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  children: [
                    for (var i = 0; i < _cards.length; i++)
                      GestureDetector(
                        onTap: () => _flip(i),
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          transitionBuilder: (child, anim) => ScaleTransition(scale: anim, child: child),
                          child: Container(
                            key: ValueKey(_open[i] || _done[i]),
                            decoration: BoxDecoration(
                              gradient: _open[i] || _done[i]
                                  ? null
                                  : const LinearGradient(colors: [Color(0xFF862E9C), Color(0xFFDA77F2)]),
                              color: _done[i] ? const Color(0xFFD3F9D8) : Colors.white,
                              borderRadius: BorderRadius.circular(14),
                              boxShadow: const [BoxShadow(color: Color(0x22000000), blurRadius: 4, offset: Offset(0, 2))],
                            ),
                            alignment: Alignment.center,
                            child: _open[i] || _done[i]
                                ? FittedBox(
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Text(_cards[i], style: const TextStyle(fontSize: 40)),
                                    ),
                                  )
                                : const Icon(Icons.question_mark_rounded, color: Colors.white70, size: 30),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ]),
      ),
    ).webFrame(maxWidth: 860);
  }
}
