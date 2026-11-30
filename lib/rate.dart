import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/strings.dart';
import 'screens/contact_screen.dart';

/// Asks people to rate the app: after a few opens, after posting a listing, and again later
/// until they rate it. (Google doesn't allow blocking the app until people rate, so "later" is allowed.)
class RateApp {
  RateApp._();
  static const _opens = 'rate_opens', _done = 'rate_done', _next = 'rate_next_at';

  /// Call once per app start.
  static Future<void> countOpen(BuildContext context) async {
    if (kIsWeb) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_done) ?? false) return;
      final n = (p.getInt(_opens) ?? 0) + 1;
      await p.setInt(_opens, n);
      final next = p.getInt(_next) ?? 3; // first ask on the 3rd open
      if (n >= next && context.mounted) {
        await p.setInt(_next, n + 4); // then every 4 opens until rated
        await Future.delayed(const Duration(seconds: 4));
        if (context.mounted) await ask(context);
      }
    } catch (_) {}
  }

  /// After a happy moment (posted a listing): ask once more if they haven't rated yet.
  static Future<void> afterSuccess(BuildContext context) async {
    if (kIsWeb) return;
    try {
      final p = await SharedPreferences.getInstance();
      if (p.getBool(_done) ?? false) return;
      if (context.mounted) await ask(context);
    } catch (_) {}
  }

  /// Shows the stars dialog. 4–5 stars → Google Play review; 1–3 → tell us on WhatsApp.
  static Future<void> ask(BuildContext context, {bool force = false}) async {
    if (kIsWeb && !force) return;
    final stars = await showDialog<int>(
      context: context,
      barrierDismissible: false,
      builder: (_) => const _RateDialog(),
    );
    if (stars == null || !context.mounted) return;
    final p = await SharedPreferences.getInstance();
    if (stars >= 4) {
      await p.setBool(_done, true);
      // Open the app's page in the Play Store app (the in-app review sheet often doesn't show).
      final market = Uri.parse('market://details?id=com.Qetaatak');
      try {
        if (kIsWeb || !await launchUrl(market, mode: LaunchMode.externalApplication)) {
          await launchUrl(Uri.parse(Contacts.playLink), mode: LaunchMode.externalApplication);
        }
      } catch (_) {
        await launchUrl(Uri.parse(Contacts.playLink), mode: LaunchMode.externalApplication);
      }
    } else {
      await p.setBool(_done, true);
      if (context.mounted) await Contacts.whatsapp(Contacts.support, context.tr('rateFeedbackMsg', args: {'n': '$stars'}));
    }
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog();
  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  int _stars = 0;
  @override
  Widget build(BuildContext context) => AlertDialog(
        title: Text(context.tr('rateTitle'), textAlign: TextAlign.center),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          Text(context.tr('rateBody'), textAlign: TextAlign.center, style: const TextStyle(height: 1.5)),
          const SizedBox(height: 12),
          FittedBox(
            child: Row(children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_outline_rounded,
                      size: 40, color: const Color(0xFFF59F00)),
                ),
            ]),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: Text(context.tr('later'))),
          FilledButton(
            onPressed: _stars == 0 ? null : () => Navigator.pop(context, _stars),
            child: Text(context.tr(_stars >= 4 || _stars == 0 ? 'rateNow' : 'sendFeedback')),
          ),
        ],
      );
}
