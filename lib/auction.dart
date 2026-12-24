import 'dart:async';

import 'package:flutter/material.dart';

import 'l10n/strings.dart';
import 'models.dart';
import 'repo.dart';
import 'screens/shell.dart';
import 'theme.dart';
import 'widgets.dart';

bool isAuction(Listing l) => l.attrs['auction'] == true;
DateTime? auctionEnd(Listing l) => DateTime.tryParse('${l.attrs['auction_end'] ?? ''}')?.toLocal();

/// Auction panel on an ad: highest bid, countdown, recent bids and "bid".
class AuctionBox extends StatefulWidget {
  final Listing listing;
  const AuctionBox({super.key, required this.listing});
  @override
  State<AuctionBox> createState() => _AuctionBoxState();
}

class _AuctionBoxState extends State<AuctionBox> {
  Map<String, dynamic>? _s;
  Timer? _tick, _poll;
  bool _busy = false;
  late DateTime? _end = auctionEnd(widget.listing);

  Listing get l => widget.listing;
  num get _step => (l.attrs['step'] as num?) ?? 50;
  num? get _top => _s?['top'] as num?;
  bool get _ended => _s?['closed'] == true || (_end != null && !_end!.isAfter(DateTime.now()));

  @override
  void initState() {
    super.initState();
    _load();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
    _poll = Timer.periodic(const Duration(seconds: 20), (_) => _load());
  }

  @override
  void dispose() {
    _tick?.cancel();
    _poll?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final r = await db.rpc('auction_state', params: {'p_listing': l.id});
      if (mounted && r is Map) setState(() => _s = Map<String, dynamic>.from(r));
    } catch (_) {}
  }

  String _left() {
    final e = _end;
    if (e == null) return '';
    final d = e.difference(DateTime.now());
    if (d.isNegative) return context.tr('auctionEnded');
    final days = d.inDays, h = d.inHours % 24, m = d.inMinutes % 60, s = d.inSeconds % 60;
    return days > 0
        ? context.tr('auctionLeftDays', args: {'d': '$days', 'h': '$h'})
        : '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}:${s.toString().padLeft(2, '0')}';
  }

  Future<void> _bid() async {
    if (!await requireAuth(context) || !mounted) return;
    final min = _top == null ? l.price : _top! + _step;
    final c = TextEditingController(text: '${min.round()}');
    final amount = await showDialog<num>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('🔨 ${ctx.tr('auctionBid')}'),
        content: TextField(
          controller: c,
          autofocus: true,
          keyboardType: TextInputType.number,
          decoration: InputDecoration(
            helperText: ctx.tr('auctionMin', args: {'p': formatPrice(ctx, min)}),
            suffixText: ctx.tr('currency'),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('cancel'))),
          TextButton(onPressed: () => Navigator.pop(ctx, num.tryParse(c.text.trim())), child: Text(ctx.tr('auctionBid'))),
        ],
      ),
    );
    if (amount == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final r = await db.rpc('place_bid', params: {'p_listing': l.id, 'p_amount': amount});
      if (mounted && r is Map) setState(() => _s = Map<String, dynamic>.from(r));
      final fresh = await Repo.fetchListing(l.id).catchError((_) => l);
      _end = auctionEnd(fresh);
      if (mounted) showSnack(context, context.tr('auctionBidDone'));
    } catch (e) {
      final t = '$e';
      final low = RegExp(r'bid_low:([\d.]+)').firstMatch(t);
      if (mounted) {
        showSnack(
            context,
            low != null
                ? context.tr('auctionMin', args: {'p': formatPrice(context, num.parse(low.group(1)!))})
                : t.contains('auction_ended')
                    ? context.tr('auctionEnded')
                    : t.contains('own_auction')
                        ? context.tr('auctionOwn')
                        : context.tr(Repo.errorKey(e)));
      }
      _load();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = _s;
    final recent = List<Map<String, dynamic>>.from((s?['recent'] as List?) ?? const []);
    final mine = l.sellerId == myId;
    return Card(
      color: const Color(0xFFFFF4E6),
      margin: const EdgeInsets.symmetric(vertical: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            const Icon(Icons.gavel_rounded, color: AppColors.primary),
            const SizedBox(width: 8),
            Expanded(child: Text(context.tr('auctionTitle'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: _ended ? Colors.grey : Colors.red, borderRadius: BorderRadius.circular(12)),
              child: Text(_ended ? context.tr('auctionEnded') : '⏱ ${_left()}',
                  style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 12)),
            ),
          ]),
          const SizedBox(height: 10),
          Text(_top == null ? context.tr('auctionStart') : context.tr('auctionTop'),
              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
          Text(formatPrice(context, _top ?? l.price),
              style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900, color: AppColors.primary)),
          Text(context.tr('auctionCount', args: {'n': '${s?['count'] ?? 0}', 's': formatPrice(context, _step)}),
              style: const TextStyle(fontSize: 12.5)),
          if (s?['leader_me'] == true)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('🏆 ${context.tr('auctionLeading')}', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF2B8A3E))),
            ),
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 8),
            for (final r in recent)
              Text('• ${r['name']} — ${formatPrice(context, r['amount'] as num)}', style: const TextStyle(fontSize: 12.5)),
          ],
          if (!mine && !_ended) ...[
            const SizedBox(height: 10),
            FilledButton.icon(
              onPressed: _busy ? null : _bid,
              icon: const Icon(Icons.gavel_rounded),
              label: Text(context.tr('auctionBid')),
            ),
          ],
        ]),
      ),
    );
  }
}
