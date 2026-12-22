/// Supabase URL + publishable key have defaults below; override with
///   --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...
/// Optional: --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com
class AppConfig {
  // The URL and *publishable* key are public by design (they ship inside every
  // app build; the database is protected by Row Level Security), so they have
  // defaults here. --dart-define values override them.
  // NEVER put the sb_secret_... key in the app.
  static const _url = String.fromEnvironment('SUPABASE_URL');
  static const _key = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const supabaseUrl = _url != '' ? _url : 'https://bzwowgnodhctdygdbrip.supabase.co';
  static const supabaseAnonKey = _key != '' ? _key : 'sb_publishable_5LjZ39HVVf6Ovwd50PIkEg_2vZRV5Vt';

  /// Google sign-in: the *Web* OAuth client of the Google Cloud project "qatatak" (public, not a secret).
  /// Empty hides the "Continue with Google" button.
  static const _googleId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');
  static const googleWebClientId =
      _googleId != '' ? _googleId : '88027637431-2io3lrlu78tqp0ln2aemcnldslc7v71s.apps.googleusercontent.com';

  static const imagesBucket = 'listing-images';
  static const maxImages = 6;
  static const pageSize = 20;

  /// Featured listing prices (EGP) by number of days. Change freely.
  static const featurePrices = {7: 50, 30: 150};

  /// 5 "move to top" any time (EGP).
  static const bumpPackPrice = 30;

  /// Store package prices (EGP) by number of months. Change freely.
  /// Stores get: a store badge + name, a verified badge, and no limit on active listings.
  static const storePrices = {1: 200, 3: 500, 12: 1500};

  /// Free accounts can have this many active listings (also enforced in the database).
  static const freeListingLimit = 20;
}
