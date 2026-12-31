import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:app_links/app_links.dart';

import 'ads.dart';
import 'analytics.dart';
import 'app_state.dart';
import 'config.dart';
import 'errors.dart';
import 'invites.dart';
import 'calls.dart';
import 'push.dart';
import 'repo.dart';
import 'screens/admin_gate.dart';
import 'screens/category_screen.dart';
import 'screens/listing_screen.dart';
import 'screens/seller_screen.dart';
import 'screens/shell.dart';
import 'share.dart';
import 'season.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Calls must ring while the app is closed: register the push handler first thing.
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    try {
      FirebaseMessaging.onBackgroundMessage(callBackgroundHandler);
    } catch (_) {}
  }
  if (!kIsWeb) {
    // Draw edge to edge (Android 15+ does it anyway): the app paints behind clear system bars,
    // Scaffold / AppBar / SafeArea keep content clear of them.
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      systemNavigationBarColor: Colors.transparent,
      systemNavigationBarContrastEnforced: false,
    ));
  }
  assert(AppConfig.supabaseUrl.isNotEmpty,
      'Run with --dart-define=SUPABASE_URL=... --dart-define=SUPABASE_ANON_KEY=...');
  await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  final controller = AppController();
  await controller.load();
  await ErrorReports.init();
  runApp(AppState(controller: controller, child: const QetaatakApp()));
  Season.load(); // Christmas / New Year / Ramadan look, set from the server
  Analytics.init(); // counts app opens / installs for the dashboard
  Push.init(); // Android only; does nothing on the website
  Calls.init(); // in-app voice calls (ringing screen)
  Ads.init(); // AdMob, Android only; no-op on the website
  Invites.checkReferrer().then((_) => Invites.applyPending()).catchError((_) => null);
  if (kIsWeb) {
    // admin.qetaatak.com opens the admin panel (it checks that the account is an admin).
    // admin.qetaatak.com or /admin: the admin dashboard with its own email + password sign-in.
    if (Uri.base.host.startsWith('admin.') || Uri.base.path == '/admin') {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        navigatorKey.currentState?.pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const AdminGate()), (_) => false);
      });
    }
    Invites.capture(Uri.base);
    _openSharedLink(Uri.base);
  } else {
    // qetaatak.com (and the old qatatak.web.app) links open inside the app (Android App Links).
    final links = AppLinks();
    links.getInitialLink().then((u) {
      if (u != null) {
        Invites.capture(u);
        _openSharedLink(u);
      }
    }).catchError((_) {});
    links.uriLinkStream.listen((u) {
      Invites.capture(u).then((_) => Invites.applyPending());
      _openSharedLink(u);
    }, onError: (_) {});
  }
}

/// A shared link (/l/<listing>, /s/<seller> or /c/<section>) opened the app or website: show that page.
void _openSharedLink(Uri uri) {
  final view = uri.queryParameters['view'];
  final postId = postIdFromUri(uri);
  if (!kIsWeb && postId != null) {
    WidgetsBinding.instance.addPostFrameCallback((_) => Push.openData({'type': 'post', 'post_id': '$postId'}));
    return;
  }
  if (!kIsWeb && const {'offers', 'jobs', 'news', 'community'}.contains(view)) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final nav = navigatorKey.currentState;
      if (nav != null) Push.openScreen(nav, view == 'offers' ? 'deals' : view!);
    });
    return;
  }
  // qetaatak.com/?q=... (price comparison pages): open the search with that query.
  final q = uri.queryParameters['q']?.trim() ?? '';
  if (q.length >= 2) {
    Future<void> open([int tries = 0]) async {
      final shell = Shell.current;
      if (shell != null && shell.mounted) {
        shell.openSearch(query: q, live: true);
      } else if (tries < 40) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
        await open(tries + 1);
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) { open(); });
    return;
  }
  final link = parseDeepLink(uri);
  if (link.categoryId != null) {
    _openSection(link.categoryId!);
    return;
  }
  if (link.storeSlug != null) {
    Repo.sellerIdBySlug(link.storeSlug!).then((id) {
      if (id != null) navigatorKey.currentState?.push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: id)));
    }).catchError((_) {});
    return;
  }
  if (link.listingId == null && link.sellerId == null) return;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    navigatorKey.currentState?.push(MaterialPageRoute(
      builder: (_) => link.listingId != null
          ? ListingScreen(listingId: link.listingId!)
          : SellerScreen(sellerId: link.sellerId!),
    ));
  });
}

/// Sections load with the app: wait for them (up to ~20 s), then open the section.
Future<void> _openSection(int id) async {
  for (var i = 0; i < 40; i++) {
    final c = Repo.category(id);
    final nav = navigatorKey.currentState;
    if (c != null && nav != null) {
      nav.push(MaterialPageRoute(builder: (_) => CategoryScreen(category: c)));
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }
}

class QetaatakApp extends StatelessWidget {
  const QetaatakApp({super.key});

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final locale = app.locale;
    return ValueListenableBuilder<SeasonData?>(
      valueListenable: Season.current,
      builder: (context, season, _) => MaterialApp(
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
      theme: buildTheme(locale, seasonColor: season?.color),
      darkTheme: buildTheme(locale, dark: true, seasonColor: season?.color),
      themeMode: app.themeMode,
      home: const Shell(),
      ),
    );
  }
}
