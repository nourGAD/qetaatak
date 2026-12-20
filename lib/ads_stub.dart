import 'package:flutter/widgets.dart';

/// Web/no-op ads: AdMob is Android-only in this app, the website shows none.
class Ads {
  Ads._();

  static Future<void> init() async {}

  /// Called at natural breaks (opening a listing). No-op off Android.
  static void maybeShowInterstitial() {}
}

/// Bottom banner slot. Renders nothing off Android.
class AdBanner extends StatelessWidget {
  const AdBanner({super.key});

  @override
  Widget build(BuildContext context) => const SizedBox.shrink();
}
