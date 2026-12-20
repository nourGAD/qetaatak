/// AdMob entry point. The real implementation is Android-only; on the web
/// (and anywhere without dart:io) this resolves to a no-op stub, so callers
/// never need kIsWeb guards around ads.
export 'ads_ids.dart';
export 'ads_stub.dart' if (dart.library.io) 'ads_mobile.dart';
