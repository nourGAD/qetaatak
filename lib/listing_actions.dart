import 'package:flutter/material.dart';

import 'config.dart';
import 'l10n/strings.dart';
import 'models.dart';
import 'repo.dart';
import 'theme.dart';
import 'widgets.dart';

/// Actions on a listing shared by the listing page, "my listings" and the admin panel.
class ListingActions {
  ListingActions._();

  /// Seller asks to feature the listing (7 / 30 days); the admin gets an email.
  static Future<void> requestFeature(BuildContext context, Listing l) async {
    final days = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('⭐ ${context.tr('featureListing')}',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(context.tr('featureBody'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
            const SizedBox(height: 12),
            for (final e in AppConfig.featurePrices.entries)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.star_rounded, color: Color(0xFFF59F00)),
                  title: Text(context.tr('featureDays', args: {'n': '${e.key}'}),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: Text(formatPrice(context, e.value),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                  onTap: () => Navigator.pop(ctx, e.key),
                ),
              ),
          ]),
        ),
      ),
    );
    if (days == null) return;
    try {
      await Repo.requestFeature(l.id, days);
      if (context.mounted) showSnack(context, context.tr('featureRequested'));
    } catch (_) {
      if (context.mounted) showSnack(context, context.tr('error'));
    }
  }

  /// Seller deletes their own listing (with its photos). Returns true when deleted.
  static Future<bool> delete(BuildContext context, Listing l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(context.tr('deleteConfirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size(80, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return false;
    try {
      await Repo.deleteListing(l);
      if (context.mounted) showSnack(context, context.tr('deleted'));
      return true;
    } catch (_) {
      if (context.mounted) showSnack(context, context.tr('error'));
      return false;
    }
  }

  /// Seller changes the status: available / reserved / sold.
  static Future<bool> changeStatus(BuildContext context, Listing l) async {
    final status = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final (s, icon, color) in const [
            ('active', Icons.check_circle_outline, Color(0xFF2B8A3E)),
            ('reserved', Icons.schedule, Color(0xFFE67700)),
            ('sold', Icons.sell_outlined, Colors.grey),
          ])
            ListTile(
              leading: Icon(icon, color: color),
              title: Text(context.tr(s == 'active' ? 'st_available' : s == 'reserved' ? 'st_reserved' : 'sold')),
              trailing: l.status == s ? const Icon(Icons.check, color: AppColors.primary) : null,
              onTap: () => Navigator.pop(ctx, s),
            ),
        ]),
      ),
    );
    if (status == null || status == l.status) return false;
    try {
      await Repo.setStatus(l.id, status);
      return true;
    } catch (e) {
      if (context.mounted) showSnack(context, context.tr(Repo.errorKey(e)));
      return false;
    }
  }

  /// Free "bump": moves the listing back to the top (every 7 days; stores every day).
  static Future<bool> bump(BuildContext context, Listing l) async {
    try {
      final next = await Repo.bump(l.id);
      if (context.mounted) {
        showSnack(context, context.tr('bumped', args: {'d': MaterialLocalizations.of(context).formatMediumDate(next.toLocal())}));
      }
      return true;
    } catch (e) {
      if (!context.mounted) return false;
      final until = Repo.bumpWaitUntil(e);
      showSnack(
        context,
        until == null
            ? context.tr(Repo.errorKey(e))
            : context.tr('bumpWait', args: {'d': MaterialLocalizations.of(context).formatMediumDate(until.toLocal())}),
      );
      return false;
    }
  }

  static const _reasons = ['rm_scam', 'rm_prohibited', 'rm_wrong_category', 'rm_duplicate', 'rm_bad_photos', 'rm_sold'];

  /// Admin removes a listing and writes why; the seller gets a notification + email.
  static Future<bool> adminRemove(BuildContext context, int listingId) async {
    final ctrl = TextEditingController();
    final reason = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: Text(context.tr('removeListing')),
          content: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(context.tr('removeReasonHint'), style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final r in _reasons)
                  Pill(label: context.tr(r), selected: ctrl.text == context.tr(r), onTap: () => setState(() => ctrl.text = context.tr(r))),
              ]),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                maxLines: 3,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(hintText: context.tr('removeReason')),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: Text(context.tr('cancel'))),
            FilledButton(
              style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size(80, 40)),
              onPressed: ctrl.text.trim().isEmpty ? null : () => Navigator.pop(ctx, ctrl.text.trim()),
              child: Text(context.tr('removeAndNotify')),
            ),
          ],
        ),
      ),
    );
    ctrl.dispose();
    if (reason == null) return false;
    try {
      await Repo.adminRemoveListing(listingId, reason);
      if (context.mounted) showSnack(context, context.tr('removedNotified'));
      return true;
    } catch (e) {
      if (context.mounted) showSnack(context, '${context.tr('error')}: ${e.toString().split('\n').first}');
      return false;
    }
  }

  /// Admin features a listing for free (or stops featuring it).
  static Future<bool> adminFeature(BuildContext context, int listingId, {bool featured = false}) async {
    final days = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          for (final d in const [3, 7, 30])
            ListTile(
              leading: const Icon(Icons.star_rounded, color: Color(0xFFF59F00)),
              title: Text(context.tr('featureDays', args: {'n': '$d'})),
              onTap: () => Navigator.pop(ctx, d),
            ),
          if (featured)
            ListTile(
              leading: const Icon(Icons.star_outline_rounded),
              title: Text(context.tr('stopFeaturing')),
              onTap: () => Navigator.pop(ctx, 0),
            ),
        ]),
      ),
    );
    if (days == null) return false;
    try {
      await Repo.adminFeatureListing(listingId, days);
      if (context.mounted) showSnack(context, context.tr('done'));
      return true;
    } catch (_) {
      if (context.mounted) showSnack(context, context.tr('error'));
      return false;
    }
  }
}

/// Small colored label for reserved / sold / removed listings.
class StatusBadge extends StatelessWidget {
  final String status;
  const StatusBadge(this.status, {super.key});
  @override
  Widget build(BuildContext context) {
    final (key, color) = switch (status) {
      'reserved' => ('st_reserved', const Color(0xFFE67700)),
      'sold' => ('sold', Theme.of(context).colorScheme.onSurfaceVariant),
      'removed' => ('st_removed', Colors.red),
      'pending' => ('st_pending', const Color(0xFF1C7ED6)),
      _ => ('st_available', const Color(0xFF2B8A3E)),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
      child: Text(context.tr(key), style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: color)),
    );
  }
}
