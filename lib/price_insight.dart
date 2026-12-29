import 'package:flutter/material.dart';

import 'l10n/strings.dart';
import 'repo.dart';
import 'widgets.dart';

/// "Is this price good?" — the ad's price against similar ads (server: price_insight). Hidden when there
/// aren't enough similar ads.
class PriceInsightBar extends StatefulWidget {
  final int listingId;
  const PriceInsightBar({super.key, required this.listingId});

  @override
  State<PriceInsightBar> createState() => _PriceInsightBarState();
}

class _PriceInsightBarState extends State<PriceInsightBar> {
  late final Future<Map<String, dynamic>?> _f = Repo.priceInsight(widget.listingId);

  @override
  Widget build(BuildContext context) => FutureBuilder<Map<String, dynamic>?>(
        future: _f,
        builder: (context, snap) {
          final d = snap.data;
          if (d == null) return const SizedBox.shrink();
          final lo = (d['low'] as num).toDouble(), hi = (d['high'] as num).toDouble(), price = (d['price'] as num).toDouble();
          final verdict = '${d['verdict']}';
          final color = switch (verdict) { 'low' => const Color(0xFF2B8A3E), 'high' => const Color(0xFFE8590C), _ => const Color(0xFF1971C2) };
          // Marker position on a bar that spans a bit past the usual range.
          final min = lo * 0.7, max = hi * 1.3;
          final t = max <= min ? 0.5 : ((price - min) / (max - min)).clamp(0.02, 0.98);
          return Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.07), borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.insights, color: color, size: 20),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(context.tr('pi_$verdict'), style: TextStyle(fontWeight: FontWeight.w800, color: color)),
                ),
              ]),
              const SizedBox(height: 10),
              LayoutBuilder(builder: (context, c) {
                final w = c.maxWidth;
                final s = ((lo - min) / (max - min)) * w, e = ((hi - min) / (max - min)) * w;
                return SizedBox(
                  height: 18,
                  child: Stack(clipBehavior: Clip.none, children: [
                    Positioned.fill(top: 6, bottom: 6, child: DecoratedBox(decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(4)))),
                    PositionedDirectional(start: s, width: (e - s).clamp(4, w), top: 6, bottom: 6,
                        child: DecoratedBox(decoration: BoxDecoration(color: const Color(0xFF1971C2).withValues(alpha: 0.45), borderRadius: BorderRadius.circular(4)))),
                    PositionedDirectional(start: t * w - 9, top: 0, child: Icon(Icons.circle, size: 18, color: color)),
                  ]),
                );
              }),
              const SizedBox(height: 6),
              Text(
                context.tr('pi_range', args: {'low': formatPrice(context, lo), 'high': formatPrice(context, hi), 'n': '${d['n']}'}),
                style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ]),
          );
        },
      );
}
