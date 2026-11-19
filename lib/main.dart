import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'config.dart';
import 'push.dart';
import 'screens/listing_screen.dart';
import 'screens/seller_screen.dart';
import 'screens/shell.dart';
import 'share.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  assert(AppConfig.supabaseUrl.isNotEmpty,
      'Run with --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...');
  await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  final controller = AppController();
  await controller.load();
  runApp(AppState(controller: controller, child: const QetaatakApp()));
  Push.init(); // Android only; does nothing on the website
  if (kIsWeb) _openSharedLink();
}

/// The website opened from a shared link (/l/<listing> or /s/<seller>): show that page.
void _openSharedLink() {
  final link = parseDeepLink(Uri.base);
  if (link.listingId == null && link.sellerId == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    navigatorKey.currentState?.push(MaterialPageRoute(
      builder: (_) => link.listingId != null
          ? ListingScreen(listingId: link.listingId!)
          : SellerScreen(sellerId: link.sellerId!),
    ));
  });
}

class QetaatakApp extends StatelessWidget {
  const QetaatakApp({super.key});

  @override
  Widget build(BuildContext context) {
    final locale = AppState.of(context).locale;
    return MaterialApp(
      title: 'قطعتك',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      scaffoldMessengerKey: messengerKey,
      locale: locale,
      supportedLocales: const [Locale('ar'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildTheme(locale),
      home: const Shell(),
    );
  }
}
