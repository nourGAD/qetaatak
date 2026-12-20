import 'package:flutter/foundation.dart';

/// AdMob IDs for Qetaatak (Android, com.Qetaatak).
/// Debug builds use Google's official test units so we never click our own
/// real ads while developing (AdMob policy); release builds use the real ones.
class AdIds {
  AdIds._();

  /// Also set in AndroidManifest.xml (com.google.android.gms.ads.APPLICATION_ID).
  static const appId = 'ca-app-pub-7843686108266343~7855972428';

  static const _bannerReal = 'ca-app-pub-7843686108266343/9799902034';
  static const _interstitialReal = 'ca-app-pub-7843686108266343/7285419336';

  /// Native unit, created in AdMob and ready to use once a native template
  /// factory is added on the Android side.
  static const nativeReal = 'ca-app-pub-7843686108266343/1657688139';

  // Google's sample test ad units (Android).
  static const _bannerTest = 'ca-app-pub-3940256099942544/6300978111';
  static const _interstitialTest = 'ca-app-pub-3940256099942544/1033173712';
  static const nativeTest = 'ca-app-pub-3940256099942544/2247696110';

  static String get banner => kDebugMode ? _bannerTest : _bannerReal;
  static String get interstitial =>
      kDebugMode ? _interstitialTest : _interstitialReal;
  static String get native => kDebugMode ? nativeTest : nativeReal;
}
