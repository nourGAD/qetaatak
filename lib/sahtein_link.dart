import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/strings.dart';
import 'repo.dart';
import 'widgets.dart';

/// Cross-promotion to our Sahtein (صحتين) app: calories + gym.
///
/// Tapping an option opens Sahtein on the matching screen through its
/// `sahtein://` deep link when the app is installed. Otherwise Android (and
/// the web) go to Sahtein's Play Store page. Sahtein is not on the App Store
/// yet, so iOS shows a "coming soon" message instead of a made-up store link;
/// swap [_iosStoreLink] in once the App Store listing exists.
const _playLink =
    'https://play.google.com/store/apps/details?id=com.nourgad.sahtein';
const String? _iosStoreLink = 'https://apps.apple.com/app/id6852425774';

/// Feature flag for the Sahtein cross-promotion (home card + food banner).
///
/// OFF for now (Nour, 2026-12-26): keep both hidden from users on web and in
/// every build until Sahtein is confirmed live on Play Production AND its
/// iOS version is done. To re-enable, flip this one line to true (and set
/// [_iosStoreLink] above once the App Store listing exists). The deep-link
/// code and translations stay in place on purpose.
const bool kSahteinPromoEnabled = true; // on (Nour, 2026-12-29): Sahtein is on both stores

/// Opens Sahtein at [route]: 'calories', 'workout' or 'plan'.
Future<void> openSahtein(BuildContext context, String route) async {
  // Same anonymous event pattern as searches, so taps show in the dashboard.
  Repo.trackSearch('sahtein:$route', null);
  final deepLink = Uri(scheme: 'sahtein', host: route);
  try {
    if (await launchUrl(deepLink, mode: LaunchMode.externalApplication)) {
      return;
    }
  } catch (_) {
    // Sahtein is not installed (or the scheme is unknown): fall through.
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
    final store = _iosStoreLink;
    if (store == null) {
      if (context.mounted) showSnack(context, context.tr('sahteinIosSoon'));
      return;
    }
    await launchUrl(Uri.parse(store), mode: LaunchMode.externalApplication);
    return;
  }
  await launchUrl(Uri.parse(kIsWeb ? 'https://qetaatak.com/sahtein' : _playLink), mode: LaunchMode.externalApplication);
}

/// Home card: «صحتين والجيم 💪» with the three Sahtein shortcuts.
class SahteinHomeCard extends StatelessWidget {
  const SahteinHomeCard({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kSahteinPromoEnabled) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final options = <(IconData, String, String)>[
      (Icons.restaurant_menu, 'sahteinCalories', 'calories'),
      (Icons.fitness_center, 'sahteinWorkout', 'workout'),
      (Icons.assignment_outlined, 'sahteinPlan', 'plan'),
    ];
    return Card(
      color: scheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(context.tr('sahteinCardTitle'),
                style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(context.tr('sahteinCardSub'),
                style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final (icon, labelKey, route) in options)
                  FilledButton.tonalIcon(
                    onPressed: () => openSahtein(context, route),
                    icon: Icon(icon, size: 18),
                    label: Text(context.tr(labelKey)),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Small banner for food / supermarket sections.
class SahteinFoodBanner extends StatelessWidget {
  const SahteinFoodBanner({super.key});

  @override
  Widget build(BuildContext context) {
    if (!kSahteinPromoEnabled) return const SizedBox.shrink();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.restaurant_menu, color: Color(0xFF2B8A3E)),
        title: Text(context.tr('sahteinFoodBanner')),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => openSahtein(context, 'calories'),
      ),
    );
  }
}
