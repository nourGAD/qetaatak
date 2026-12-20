import 'package:flutter/foundation.dart' show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Google Play rating, asked at happy moments only (Play's own dialog, no rewards — Play forbids paid reviews).
/// Rules: Android app only, after 3+ days and 5+ opens, at most once every 60 days.
class ReviewPrompt {
  ReviewPrompt._();
  static const _firstKey = 'review_first_open', _opensKey = 'review_opens', _askedKey = 'review_asked_at';
  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Call once per app start.
  static Future<void> countOpen() async {
    if (!_android) return;
    try {
      final p = await SharedPreferences.getInstance();
      p.setInt(_firstKey, p.getInt(_firstKey) ?? DateTime.now().millisecondsSinceEpoch);
      p.setInt(_opensKey, (p.getInt(_opensKey) ?? 0) + 1);
    } catch (_) {}
  }

  /// Call after something good happened (listing posted, marked sold, reward switched on…).
  static Future<void> maybeAsk() async {
    if (!_android) return;
    try {
      final p = await SharedPreferences.getInstance();
      final now = DateTime.now().millisecondsSinceEpoch;
      final first = p.getInt(_firstKey) ?? now;
      final opens = p.getInt(_opensKey) ?? 0;
      final asked = p.getInt(_askedKey) ?? 0;
      const day = 86400000;
      if (now - first < 3 * day || opens < 5 || now - asked < 60 * day) return;
      final r = InAppReview.instance;
      if (!await r.isAvailable()) return;
      await p.setInt(_askedKey, now);
      await r.requestReview();
    } catch (_) {}
  }

  /// "Rate us" button: opens the Play Store page.
  static Future<void> openStore() async {
    try {
      await InAppReview.instance.openStoreListing();
    } catch (_) {}
  }
}
