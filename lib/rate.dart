import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'screens/contact_screen.dart';

/// Google Play rating, the way Play allows it: Google's own in-app review sheet, shown at
/// happy moments only, with no question or stars before it (Play forbids filtering who gets
/// sent to the store) and no reward. Android app only; at most once every 60 days, and not
/// before the 3rd day and 5th app open. Google itself also limits how often the sheet appears.
class RateApp {
  RateApp._();
  static const _opens = 'rate_opens', _first = 'rate_first_open', _asked = 'rate_asked_at';
  static const _day = 86400000;

  /// Call once per app start.
  static Future<void> countOpen(BuildContext context) async {
    if (kIsWeb) return;
    try {
      final p = await SharedPreferences.getInstance();
      await p.setInt(_opens, (p.getInt(_opens) ?? 0) + 1);
      if (p.getInt(_first) == null) await p.setInt(_first, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// After a happy moment (posted a listing, reward switched on): maybe show Google's review sheet.
  static Future<void> afterSuccess(BuildContext context) async {
    if (kIsWeb) return;
    try {
      final p = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final first = p.getInt(_first) ?? now;
      if (now - first < 3 * _day || (p.getInt(_opens) ?? 0) < 5 || now - (p.getInt(_asked) ?? 0) < 60 * _day) return;
      final r = InAppReview.instance;
      if (!await r.isAvailable()) return;
      await p.setInt(_asked, now);
      await r.requestReview();
    } catch (_) {}
  }

  /// "Rate the app" button: opens the app's Google Play / App Store page.
  static Future<void> ask(BuildContext context, {bool force = false}) async {
    try {
      if (!kIsWeb) {
        // iPhone: the App Store page (Apple ID of the app in App Store Connect).
        await InAppReview.instance.openStoreListing(appStoreId: '6852179241');
        return;
      }
    } catch (_) {}
    await launchUrl(Uri.parse(Contacts.playLink), mode: LaunchMode.externalApplication);
  }
}
