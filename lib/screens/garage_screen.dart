import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'listing_screen.dart';

/// "My garage": the user's cars. We show parts that fit them and send a notification when one is posted.
class GarageScreen extends StatefulWidget {
  const GarageScreen({super.key});
  @override
  State<GarageScreen> createState() => _GarageScreenState();
}

class _GarageScreenState extends State<GarageScreen> {
  List<UserCar>? _cars;
  List<Listing> _parts = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      await Repo.loadLookups();
      final cars = await Repo.myCars();
      final parts = cars.isEmpty ? <Listing>[] : await Repo.partsForMyCars();
      if (mounted) {
        setState(() {
          _cars = cars;
          _parts = parts;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _cars = const []);
    }
  }

  Future<void> _add() async {
    final make = await pickFromList(context,
        title: context.tr('make'), items: Repo.makes, label: (m) => context.pick(m.nameAr, m.nameEn));
    if (make == null || !mounted) return;
    final models = Repo.modelsOf(make.id);
    final model = models.isEmpty
        ? null
        : await pickFromList(context, title: context.tr('model'), items: models, label: (m) => m.name);
    if (!mounted) return;
    final yearCtrl = TextEditingController();
    final year = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('carYear')),
        content: TextField(
          controller: yearCtrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
          decoration: InputDecoration(hintText: '2018', helperText: context.tr('optional')),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, ''), child: Text(context.tr('skip'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, yearCtrl.text.trim()), child: Text(context.tr('save'))),
        ],
      ),
    );
    yearCtrl.dispose();
    try {
      await Repo.addCar(make.id, model?.id, int.tryParse(year ?? ''));
      _load();
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  String _carName(UserCar c) {
    final make = Repo.makes.where((m) => m.id == c.makeId).firstOrNull;
    final model = Repo.modelsOf(c.makeId).where((m) => m.id == c.modelId).firstOrNull;
    return [
      if (make != null) context.pick(make.nameAr, make.nameEn),
      if (model != null) model.name,
      if (c.year != null) '${c.year}',
    ].join(' ');
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text('🚗 ${context.tr('myGarage')}')),
        floatingActionButton: FloatingActionButton.extended(
          onPressed: _add,
          icon: const Icon(Icons.add),
          label: Text(context.tr('addCar')),
        ),
        body: _cars == null
            ? const Center(child: CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _load,
                child: ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 96), children: [
                  Text(context.tr('garageIntro'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.6)),
                  const SizedBox(height: 12),
                  if (_cars!.isEmpty)
                    EmptyState(icon: Icons.directions_car_outlined, text: context.tr('garageEmpty'))
                  else
                    for (final c in _cars!)
                      Card(
                        child: ListTile(
                          leading: const CircleAvatar(
                            backgroundColor: Color(0xFFE7F5FF),
                            child: Icon(Icons.directions_car, color: Color(0xFF1C7ED6)),
                          ),
                          title: Text(_carName(c), style: const TextStyle(fontWeight: FontWeight.w800)),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline, color: Colors.red),
                            onPressed: () async {
                              await Repo.removeCar(c.id);
                              _load();
                            },
                          ),
                        ),
                      ),
                  if (_cars!.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(context.tr('partsForYourCar'), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    const SizedBox(height: 8),
                    if (_parts.isEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(context.tr('noPartsYet'),
                            textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      )
                    else
                      GridView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        gridDelegate: listingGridDelegate,
                        itemCount: _parts.length,
                        itemBuilder: (_, i) => ListingCard(
                          listing: _parts[i],
                          onTap: () => Navigator.of(context)
                              .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: _parts[i].id))),
                        ),
                      ),
                  ],
                  const SizedBox(height: 8),
                  Row(children: [
                    const Icon(Icons.notifications_active_outlined, size: 18, color: AppColors.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(context.tr('garageNotify'),
                          style: const TextStyle(fontSize: 12, color: AppColors.primary, fontWeight: FontWeight.w700)),
                    ),
                  ]),
                ]),
              ),
      ).webFrame(maxWidth: 900);
}
