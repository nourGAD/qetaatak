import 'dart:io' show Platform;

import 'package:flutter/material.dart';
import 'package:google_mobile_ads/google_mobile_ads.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'ads_ids.dart';

bool get _adsSupported => Platform.isAndroid;

/// AdMob: banner in the shell + a capped interstitial at natural breaks.
/// Android only for now (no iOS app registered in AdMob yet), so every
/// entry point quietly does nothing on other platforms.
class Ads {
  Ads._();

  static bool _started = false;
  static InterstitialAd? _interstitial;
  static bool _loadingInterstitial = false;
  static DateTime? _lastShown;
  static int _breaksSeen = 0;

  /// Frequency cap: at most one interstitial every 3 minutes, and only on
  /// every 3rd listing opened, so browsing never feels ad-walled.
  static const _minGap = Duration(minutes: 3);
  static const _everyNthBreak = 3;

  static Future<void> init() async {
    if (!_adsSupported || _started) return;
    _started = true;
    try {
      await MobileAds.instance.initialize();
    } catch (_) {
      return; // Ads must never break app start.
    }
    _loadInterstitial();
  }

  static void _loadInterstitial() {
    if (!_adsSupported || _interstitial != null || _loadingInterstitial) {
      return;
    }
    _loadingInterstitial = true;
    InterstitialAd.load(
      adUnitId: AdIds.interstitial,
      request: const AdRequest(),
      adLoadCallback: InterstitialAdLoadCallback(
        onAdLoaded: (ad) {
          _loadingInterstitial = false;
          _interstitial = ad;
        },
        onAdFailedToLoad: (_) {
          _loadingInterstitial = false;
          _interstitial = null;
        },
      ),
    );
  }

  /// Call at a natural break (opening a listing). Shows the preloaded
  /// interstitial only if the caps allow it; otherwise just keeps one ready.
  static void maybeShowInterstitial() {
    if (!_adsSupported) return;
    _breaksSeen++;
    final ad = _interstitial;
    if (ad == null) {
      _loadInterstitial();
      return;
    }
    if (_breaksSeen % _everyNthBreak != 0) return;
    final now = DateTime.now();
    if (_lastShown != null && now.difference(_lastShown!) < _minGap) return;
    _showWhenAllowed(ad, now);
  }

  static Future<void> _showWhenAllowed(InterstitialAd ad, DateTime now) async {
    // Never on the very first launch: let people see the app first.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.getBool('ads_seen_first_launch') != true) {
      await prefs.setBool('ads_seen_first_launch', true);
      return;
    }
    if (!identical(_interstitial, ad)) return;
    _interstitial = null;
    _lastShown = now;
    ad.fullScreenContentCallback = FullScreenContentCallback(
      onAdDismissedFullScreenContent: (ad) {
        ad.dispose();
        _loadInterstitial();
      },
      onAdFailedToShowFullScreenContent: (ad, _) {
        ad.dispose();
        _loadInterstitial();
      },
    );
    ad.show();
  }
}

/// Adaptive banner pinned above the bottom navigation in the shell.
/// Collapses to nothing until an ad loads (and if loading fails), so it
/// never leaves an empty gap in the layout.
class AdBanner extends StatefulWidget {
  const AdBanner({super.key});

  @override
  State<AdBanner> createState() => _AdBannerState();
}

class _AdBannerState extends State<AdBanner> {
  BannerAd? _ad;
  bool _loaded = false;
  bool _requested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_requested || !_adsSupported) return;
    _requested = true;
    _load();
  }

  Future<void> _load() async {
    final width = MediaQuery.sizeOf(context).width.truncate();
    final size = await AdSize.getCurrentOrientationAnchoredAdaptiveBannerAdSize(
      width,
    );
    if (!mounted) return;
    final ad = BannerAd(
      adUnitId: AdIds.banner,
      size: size ?? AdSize.banner,
      request: const AdRequest(),
      listener: BannerAdListener(
        onAdLoaded: (_) {
          if (mounted) setState(() => _loaded = true);
        },
        onAdFailedToLoad: (ad, _) {
          ad.dispose();
          if (mounted) {
            setState(() {
              _ad = null;
              _loaded = false;
            });
          }
        },
      ),
    );
    _ad = ad;
    await ad.load();
  }

  @override
  void dispose() {
    _ad?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ad = _ad;
    if (!_loaded || ad == null) return const SizedBox.shrink();
    return ColoredBox(
      color: Theme.of(context).colorScheme.surface,
      child: SizedBox(
        width: ad.size.width.toDouble(),
        height: ad.size.height.toDouble(),
        child: AdWidget(ad: ad),
      ),
    );
  }
}
