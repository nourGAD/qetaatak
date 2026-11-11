/// Keys are passed at build/run time so they never live in the source code:
///
///   flutter run \
///     --dart-define=SUPABASE_URL=https://xxxx.supabase.co \
///     --dart-define=SUPABASE_ANON_KEY=eyJ... \
///     --dart-define=GOOGLE_WEB_CLIENT_ID=xxxx.apps.googleusercontent.com   (optional)
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// Leave empty to hide the "Continue with Google" button.
  static const googleWebClientId = String.fromEnvironment('GOOGLE_WEB_CLIENT_ID');

  static const imagesBucket = 'listing-images';
  static const maxImages = 6;
  static const pageSize = 20;
}
