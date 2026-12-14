import '../web_page_frame.dart';
import 'package:flutter/material.dart';

import '../category_widgets.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';

/// The user's saved searches. A new matching listing triggers an email.
class AlertsScreen extends StatefulWidget {
  const AlertsScreen({super.key});
  @override
  State<AlertsScreen> createState() => _AlertsScreenState();
}

class _AlertsScreenState extends State<AlertsScreen> {
  late Future<List<SavedSearch>> _future = _load();

  Future<List<SavedSearch>> _load() async {
    await Repo.loadLookups();
    return Repo.savedSearches();
  }

  /// Human-readable summary like: "رادياتير · هيونداي Verna · 2016 · مستعمل · لحد 3,000 ج.م"
  String _describe(SavedSearch s) {
    final parts = <String>[];
    if ((s.query ?? '').isNotEmpty) parts.add('"${s.query}"');
    if (s.categoryId != null) parts.add(categoryPathLabel(context, s.categoryId));
    final make = Repo.makes.where((m) => m.id == s.makeId).firstOrNull;
    final model = Repo.modelsOf(s.makeId).where((m) => m.id == s.modelId).firstOrNull;
    if (make != null) parts.add([context.pick(make.nameAr, make.nameEn), model?.name ?? ''].join(' ').trim());
    if (s.year != null) parts.add('${s.year}');
    if (s.condition != null) parts.add(context.tr(s.condition!));
    if (s.governorate != null) parts.add(governorateName(context, s.governorate));
    if (s.maxPrice != null) parts.add('${context.tr('upTo')} ${formatPrice(context, s.maxPrice!)}');
    return parts.join(' · ');
  }

  Future<void> _delete(SavedSearch s) async {
    try {
      await Repo.deleteSavedSearch(s.id);
      setState(() => _future = _load());
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('myAlerts'))),
        body: FutureBuilder<List<SavedSearch>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            if (snap.hasError) return EmptyState(icon: Icons.error_outline, text: context.tr('error'));
            final items = snap.data!;
            if (items.isEmpty) {
              return EmptyState(icon: Icons.notifications_none, text: context.tr('noAlerts'));
            }
            return ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 8),
              itemBuilder: (_, i) {
                final s = items[i];
                return Card(
                  child: ListTile(
                    leading: const Icon(Icons.notifications_active, color: AppColors.primary),
                    title: Text(_describe(s), style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(context.timeAgo(s.createdAt)),
                    trailing: IconButton(
                      icon: const Icon(Icons.delete_outline),
                      tooltip: context.tr('delete'),
                      onPressed: () => _delete(s),
                    ),
                  ),
                );
              },
            );
          },
        ),
      ).webFrame(maxWidth: 800);
}
