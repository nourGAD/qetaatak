import '../web_page_frame.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import 'games_screen.dart';

/// The classic Nokia snake: eat, grow, don't hit yourself.
class SnakeGame extends StatefulWidget {
  const SnakeGame({super.key});
  @override
  State<SnakeGame> createState() => _SnakeGameState();
}

class _SnakeGameState extends State<SnakeGame> {
  static const n = 18; // grid size
  final _rnd = Random();
  final _focus = FocusNode();
  List<Point<int>> _snake = [];
  Point<int> _food = const Point(0, 0);
  Point<int> _dir = const Point(1, 0);
  Point<int> _nextDir = const Point(1, 0);
  Timer? _timer;
  bool _running = false, _over = false;
  int _score = 0, _best = 0;

  @override
  void initState() {
    super.initState();
    GameScores.best('snake').then((b) => mounted ? setState(() => _best = b) : null);
    _reset();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _reset() {
    _snake = [const Point(6, 9), const Point(5, 9), const Point(4, 9)];
    _dir = _nextDir = const Point(1, 0);
    _score = 0;
    _over = false;
    _placeFood();
  }

  void _placeFood() {
    while (true) {
      final p = Point(_rnd.nextInt(n), _rnd.nextInt(n));
      if (!_snake.contains(p)) {
        _food = p;
        return;
      }
    }
  }

  void _start() {
    if (_over) _reset();
    _timer?.cancel();
    _running = true;
    _schedule();
    _focus.requestFocus();
    setState(() {});
  }

  /// Gets a little faster as the snake grows.
  void _schedule() {
    final ms = max(70, 170 - _score * 3);
    _timer = Timer(Duration(milliseconds: ms), _tick);
  }

  void _tick() {
    if (!mounted || !_running) return;
    _dir = _nextDir;
    final head = _snake.first;
    final next = Point((head.x + _dir.x) % n, (head.y + _dir.y) % n); // walls wrap around
    if (_snake.sublist(0, _snake.length - 1).contains(next)) {
      _running = false;
      _over = true;
      HapticFeedback.heavyImpact();
      GameScores.submit('snake', _score).then((b) => mounted ? setState(() => _best = b) : null);
      setState(() {});
      return;
    }
    setState(() {
      _snake.insert(0, next);
      if (next == _food) {
        _score++;
        HapticFeedback.selectionClick();
        _placeFood();
      } else {
        _snake.removeLast();
      }
    });
    _schedule();
  }

  void _turn(Point<int> d) {
    if (d.x == -_dir.x && d.y == -_dir.y) return; // can't reverse
    _nextDir = d;
    if (!_running) _start();
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _running = false);
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: const Color(0xFF1B2B1E),
        appBar: AppBar(
          title: Text(context.tr('game_snake')),
          backgroundColor: const Color(0xFF1B2B1E),
          foregroundColor: Colors.white,
        ),
        body: KeyboardListener(
          focusNode: _focus,
          autofocus: true,
          onKeyEvent: (e) {
            if (e is! KeyDownEvent) return;
            final k = e.logicalKey;
            if (k == LogicalKeyboardKey.arrowUp) _turn(const Point(0, -1));
            if (k == LogicalKeyboardKey.arrowDown) _turn(const Point(0, 1));
            if (k == LogicalKeyboardKey.arrowLeft) _turn(const Point(-1, 0));
            if (k == LogicalKeyboardKey.arrowRight) _turn(const Point(1, 0));
          },
          child: SafeArea(
            child: Column(children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                  ScoreBox(context.tr('score'), '$_score', color: const Color(0xFF2B8A3E)),
                  const SizedBox(width: 12),
                  ScoreBox(context.tr('best'), '$_best', color: const Color(0xFF5C940D)),
                ]),
              ),
              Expanded(
                child: Center(
                  child: AspectRatio(
                    aspectRatio: 1,
                    child: GestureDetector(
                      // Swipe to turn.
                      onPanUpdate: (d) {
                        final v = d.delta;
                        if (v.distance < 4) return;
                        if (v.dx.abs() > v.dy.abs()) {
                          // Screen direction, not reading direction (works the same in Arabic).
                          _turn(Point(v.dx > 0 ? 1 : -1, 0));
                        } else {
                          _turn(Point(0, v.dy > 0 ? 1 : -1));
                        }
                      },
                      onTap: () => _running ? _pause() : _start(),
                      child: Container(
                        margin: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFF9BBC0F),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFF306230), width: 4),
                        ),
                        child: Directionality(
                          textDirection: TextDirection.ltr,
                          child: Stack(children: [
                            CustomPaint(size: Size.infinite, painter: _SnakePainter(_snake, _food, n)),
                            if (!_running)
                              Center(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(14)),
                                  child: Text(
                                    _over ? '${context.tr('gameOver')}\n${context.tr('tapToRestart')}' : context.tr('tapToStart'),
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, height: 1.5),
                                  ),
                                ),
                              ),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              // Arrow buttons (some people prefer them to swiping).
              Directionality(
                textDirection: TextDirection.ltr,
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(children: [
                    _Arrow(Icons.keyboard_arrow_up, () => _turn(const Point(0, -1))),
                    Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      _Arrow(Icons.keyboard_arrow_left, () => _turn(const Point(-1, 0))),
                      const SizedBox(width: 64),
                      _Arrow(Icons.keyboard_arrow_right, () => _turn(const Point(1, 0))),
                    ]),
                    _Arrow(Icons.keyboard_arrow_down, () => _turn(const Point(0, 1))),
                  ]),
                ),
              ),
            ]),
          ),
        ),
      ).webFrame(maxWidth: 860);
}

class _Arrow extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _Arrow(this.icon, this.onTap);
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(2),
        child: Material(
          color: const Color(0xFF306230),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(padding: const EdgeInsets.all(10), child: Icon(icon, color: Colors.white, size: 30)),
          ),
        ),
      );
}

class _SnakePainter extends CustomPainter {
  final List<Point<int>> snake;
  final Point<int> food;
  final int n;
  _SnakePainter(this.snake, this.food, this.n);

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.width / n;
    final body = Paint()..color = const Color(0xFF0F380F);
    final head = Paint()..color = const Color(0xFF051F05);
    for (var i = 0; i < snake.length; i++) {
      final p = snake[i];
      canvas.drawRRect(
        RRect.fromRectAndRadius(Rect.fromLTWH(p.x * c + 1, p.y * c + 1, c - 2, c - 2), Radius.circular(c * 0.25)),
        i == 0 ? head : body,
      );
    }
    canvas.drawCircle(Offset(food.x * c + c / 2, food.y * c + c / 2), c * 0.38, Paint()..color = const Color(0xFFC92A2A));
  }

  @override
  bool shouldRepaint(covariant _SnakePainter old) => true;
}
