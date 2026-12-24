import 'package:flutter/material.dart';
import 'package:intl/intl.dart' show NumberFormat;

import '../l10n/strings.dart';
import '../repo.dart';
import '../theme.dart';

/// Rough building-cost calculator (concrete skeleton + walls): steel, cement and bricks for an area and
/// number of floors, priced with today's material prices. The factors per m² can be changed.
class BuildCostScreen extends StatefulWidget {
  const BuildCostScreen({super.key});
  @override
  State<BuildCostScreen> createState() => _BuildCostScreenState();
}

class _BuildCostScreenState extends State<BuildCostScreen> {
  final _area = TextEditingController(text: '150');
  final _floors = TextEditingController(text: '3');
  // Usual Egyptian rules of thumb per 1 m² of floor (skeleton + walls).
  final _steelKg = TextEditingController(text: '45');
  final _cementKg = TextEditingController(text: '350');
  final _bricks = TextEditingController(text: '110');
  num? _steelPrice, _cementPrice, _bricksPrice;
  bool _withRoof = true;

  @override
  void initState() {
    super.initState();
    for (final c in [_area, _floors, _steelKg, _cementKg, _bricks]) {
      c.addListener(() => setState(() {}));
    }
    db.from('material_prices').select('key, price').then((rows) {
      num? avg(String prefix) {
        final v = [for (final r in rows) if ('${r['key']}'.startsWith(prefix) && r['price'] != null) r['price'] as num];
        return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
      }
      if (mounted) {
        setState(() {
          _steelPrice = avg('steel_');
          _cementPrice = avg('cement_');
          _bricksPrice = avg('bricks_');
        });
      }
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_area, _floors, _steelKg, _cementKg, _bricks]) {
      c.dispose();
    }
    super.dispose();
  }

  num _n(TextEditingController c) => num.tryParse(c.text.trim()) ?? 0;

  @override
  Widget build(BuildContext context) {
    final fmt = NumberFormat.decimalPattern(context.isAr ? 'ar_EG' : 'en')..maximumFractionDigits = 1;
    final money = NumberFormat.decimalPattern(context.isAr ? 'ar_EG' : 'en');
    // Each floor has a slab; the roof slab is counted with the last floor.
    final m2 = _n(_area) * _n(_floors) + (_withRoof ? _n(_area) * 0.15 : 0);
    final steelT = m2 * _n(_steelKg) / 1000;
    final cementT = m2 * _n(_cementKg) / 1000;
    final bricksK = m2 * _n(_bricks) / 1000;
    final steelCost = _steelPrice == null ? null : steelT * _steelPrice!;
    final cementCost = _cementPrice == null ? null : cementT * _cementPrice!;
    final bricksCost = _bricksPrice == null ? null : bricksK * _bricksPrice!;
    final total = [steelCost, cementCost, bricksCost].whereType<num>().fold<num>(0, (a, b) => a + b);
    final cur = context.tr('currency');

    Widget field(TextEditingController c, String label, {String? suffix}) => TextField(
          controller: c,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(labelText: label, suffixText: suffix, isDense: true),
        );

    Widget line(String emoji, String name, String qty, num? cost) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Row(children: [
            Text(emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 8),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(name, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(qty, style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
            Text(cost == null ? '—' : '${money.format(cost.round())} $cur', style: const TextStyle(fontWeight: FontWeight.w900)),
          ]),
        );

    return Scaffold(
      appBar: AppBar(title: Text(context.tr('calcTitle'))),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        Row(children: [
          Expanded(child: field(_area, context.tr('calcArea'), suffix: 'm²')),
          const SizedBox(width: 10),
          Expanded(child: field(_floors, context.tr('calcFloors'))),
        ]),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          value: _withRoof,
          onChanged: (v) => setState(() => _withRoof = v),
          title: Text(context.tr('calcRoof')),
        ),
        const SizedBox(height: 4),
        Card(
          color: const Color(0xFFFFF4E6),
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('calcResult', args: {'m': fmt.format(m2)}), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
              const Divider(),
              line('🏗️', context.tr('matSteel'), context.tr('calcTons', args: {'n': fmt.format(steelT)}), steelCost),
              line('🧱', context.tr('matCement'), context.tr('calcTons', args: {'n': fmt.format(cementT)}), cementCost),
              line('🧱', context.tr('matOther'), context.tr('calcBricks', args: {'n': money.format((bricksK * 1000).round())}), bricksCost),
              const Divider(),
              Row(children: [
                Expanded(child: Text(context.tr('calcTotal'), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16))),
                Text('${money.format(total.round())} $cur',
                    style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: AppColors.primary)),
              ]),
              if (steelCost == null || cementCost == null || bricksCost == null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(context.tr('calcMissing'), style: const TextStyle(fontSize: 12, color: Colors.red)),
                ),
            ]),
          ),
        ),
        const SizedBox(height: 10),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: Text(context.tr('calcFactors'), style: const TextStyle(fontWeight: FontWeight.w700)),
          children: [
            field(_steelKg, context.tr('calcSteelKg'), suffix: 'kg/m²'),
            const SizedBox(height: 8),
            field(_cementKg, context.tr('calcCementKg'), suffix: 'kg/m²'),
            const SizedBox(height: 8),
            field(_bricks, context.tr('calcBricksM2'), suffix: '/m²'),
            const SizedBox(height: 8),
          ],
        ),
        Text(context.tr('calcNote'), style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
      ]),
    );
  }
}
