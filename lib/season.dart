import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'l10n/strings.dart';
import 'repo.dart';

/// Seasonal look, set from the server (app_config 'seasons') — no app update needed.
/// value: [{"id":"xmas","from":"2026-12-20T00:00:00+02:00","to":"2027-01-01T00:00:00+02:00",
///          "color":"#C92A2A","emoji":"🎄","decor":"snow","ar":"…","en":"…"}, …]
/// The first entry whose from ≤ now < to is used; none → the normal look.
class SeasonData {
  final String id, emoji, decor, ar, en;
  final Color? color;
  const SeasonData({required this.id, this.color, this.emoji = '', this.decor = 'none', this.ar = '', this.en = ''});
}

class Season {
  Season._();
  static final current = ValueNotifier<SeasonData?>(null);
  static List<Map<String, dynamic>> _all = const [];

  static Color? _hex(Object? v) {
    final s = '${v ?? ''}'.replaceAll('#', '').trim();
    if (s.length != 6) return null;
    final n = int.tryParse(s, radix: 16);
    return n == null ? null : Color(0xFF000000 | n);
  }

  /// Loads the list once (start), then just re-picks by the clock (e.g. when the app comes back).
  static Future<void> load({bool refresh = false}) async {
    if (_all.isEmpty || refresh) {
      try {
        final row = await db.from('app_config').select('value').eq('key', 'seasons').maybeSingle();
        final v = row?['value'];
        _all = v is List ? v.whereType<Map>().map((m) => Map<String, dynamic>.from(m)).toList() : const [];
      } catch (_) {}
    }
    pick();
  }

  static void pick() {
    final now = DateTime.now();
    SeasonData? found;
    for (final m in _all) {
      final from = DateTime.tryParse('${m['from'] ?? ''}'), to = DateTime.tryParse('${m['to'] ?? ''}');
      if (from == null || to == null || now.isBefore(from) || !now.isBefore(to)) continue;
      found = SeasonData(
        id: '${m['id'] ?? ''}',
        color: _hex(m['color']),
        emoji: '${m['emoji'] ?? ''}',
        decor: '${m['decor'] ?? 'none'}',
        ar: '${m['ar'] ?? ''}',
        en: '${m['en'] ?? ''}',
      );
      break;
    }
    if (found?.id != current.value?.id) current.value = found;
  }
}

/// Home banner for the current season, with light falling snow / confetti.
class SeasonBanner extends StatelessWidget {
  const SeasonBanner({super.key});

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<SeasonData?>(
        valueListenable: Season.current,
        builder: (context, s, _) {
          if (s == null || (s.ar.isEmpty && s.en.isEmpty)) return const SizedBox.shrink();
          final color = s.color ?? Theme.of(context).colorScheme.primary;
          final text = context.isAr ? (s.ar.isEmpty ? s.en : s.ar) : (s.en.isEmpty ? s.ar : s.en);
          return Container(
            margin: const EdgeInsets.only(top: 12, bottom: 12),
            height: 92,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(18),
              gradient: LinearGradient(colors: [color, Color.lerp(color, Colors.black, 0.35)!]),
            ),
            child: Stack(children: [
              // Repaints stay inside the banner; no animation when the phone asks for less motion.
              if ((s.decor == 'snow' || s.decor == 'confetti') && !MediaQuery.of(context).disableAnimations)
                Positioned.fill(child: RepaintBoundary(child: _Falling(confetti: s.decor == 'confetti'))),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Row(children: [
                  if (s.emoji.isNotEmpty) Text(s.emoji, style: const TextStyle(fontSize: 38)),
                  if (s.emoji.isNotEmpty) const SizedBox(width: 12),
                  Expanded(
                    child: Text(text,
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w800, height: 1.4)),
                  ),
                ]),
              ),
            ]),
          );
        },
      );
}

class _Falling extends StatefulWidget {
  final bool confetti;
  const _Falling({required this.confetti});
  @override
  State<_Falling> createState() => _FallingState();
}

class _FallingState extends State<_Falling> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 6))..repeat();
  final _rnd = Random(7);
  late final _bits = List.generate(kIsWeb ? 12 : 18, (_) => (_rnd.nextDouble(), _rnd.nextDouble(), 0.5 + _rnd.nextDouble(), _rnd.nextInt(5)));

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (context, child) => CustomPaint(painter: _FallPainter(_c.value, _bits, widget.confetti)),
      );
}

class _FallPainter extends CustomPainter {
  final double t;
  final List<(double, double, double, int)> bits;
  final bool confetti;
  _FallPainter(this.t, this.bits, this.confetti);

  static const _colors = [Color(0xFFFFD43B), Color(0xFF69DB7C), Color(0xFF74C0FC), Color(0xFFFF8787), Colors.white];

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint();
    for (final (x, y0, speed, c) in bits) {
      final y = ((y0 + t * speed) % 1.0) * (size.height + 10) - 5;
      final dx = x * size.width + sin((t + y0) * pi * 2) * 6;
      if (confetti) {
        p.color = _colors[c].withValues(alpha: 0.9);
        canvas.save();
        canvas.translate(dx, y);
        canvas.rotate((t + x) * pi * 4);
        canvas.drawRect(const Rect.fromLTWH(-3, -1.5, 6, 3), p);
        canvas.restore();
      } else {
        p.color = Colors.white.withValues(alpha: 0.75);
        canvas.drawCircle(Offset(dx, y), 1.5 + c * 0.5, p);
      }
    }
  }

  @override
  bool shouldRepaint(_FallPainter old) => old.t != t;
}
