import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/strings.dart';
import 'repo.dart';
import 'screens/contact_screen.dart';
import 'theme.dart';

/// Force / suggest updates. The admin sets min_build and latest_build (app_config 'update').
class AppUpdate {
  AppUpdate._();
  static int build = 0;
  static bool _shown = false;

  static Future<int> currentBuild() async {
    if (build > 0) return build;
    try {
      build = int.tryParse((await PackageInfo.fromPlatform()).buildNumber) ?? 0;
    } catch (_) {}
    return build;
  }

  static Future<void> check(BuildContext context) async {
    // iPhone builds count separately from Android's (min_build / latest_build are Android numbers).
    if (kIsWeb || _shown || defaultTargetPlatform == TargetPlatform.iOS) return;
    try {
      final b = await currentBuild();
      if (b <= 1) return; // local/debug builds
      final row = await db.from('app_config').select('value').eq('key', 'update').maybeSingle();
      final v = (row?['value'] as Map?) ?? const {};
      final min = (v['min_build'] as num?)?.toInt() ?? 0;
      final latest = (v['latest_build'] as num?)?.toInt() ?? 0;
      if (!context.mounted) return;
      if (b < min) {
        _shown = true;
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const ForceUpdateScreen(), fullscreenDialog: true),
          (_) => false,
        );
      } else if (b < latest) {
        _shown = true;
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: const Duration(seconds: 8),
          content: Text(context.tr('updateAvailable')),
          action: SnackBarAction(label: context.tr('updateNow'), onPressed: openStore),
        ));
      }
    } catch (_) {}
  }

  static Future<void> openStore() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      await launchUrl(Uri.parse(Contacts.appStoreLink), mode: LaunchMode.externalApplication);
      return;
    }
    try {
      if (await launchUrl(Uri.parse('market://details?id=com.Qetaatak'), mode: LaunchMode.externalApplication)) {
        return;
      }
    } catch (_) {}
    await launchUrl(Uri.parse(Contacts.playLink), mode: LaunchMode.externalApplication);
  }
}

/// Blocks the app until it is updated.
class ForceUpdateScreen extends StatelessWidget {
  const ForceUpdateScreen({super.key});

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        child: Scaffold(
          body: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(28),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: Image.asset('assets/brand/logo.png',
                        width: 96,
                        height: 96,
                        errorBuilder: (_, __, ___) =>
                            const Icon(Icons.system_update, size: 80, color: AppColors.primary)),
                  ),
                  const SizedBox(height: 20),
                  Text(context.tr('forceUpdateTitle'),
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                  const SizedBox(height: 10),
                  Text(context.tr('forceUpdateBody'),
                      textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, height: 1.5)),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: AppUpdate.openStore,
                      icon: const Icon(Icons.system_update),
                      label: Text(context.tr('updateNow')),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      );
}
