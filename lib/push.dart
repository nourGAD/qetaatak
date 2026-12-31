import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'l10n/strings.dart';

import 'calls.dart';
import 'firebase_config.dart';
import 'games/games_screen.dart';
import 'repo.dart';
import 'update.dart';
import 'screens/admin_screen.dart';
import 'screens/auth_screen.dart';
import 'screens/category_screen.dart';
import 'screens/notifications_screen.dart';
import 'screens/points_screen.dart';
import 'screens/support_screen.dart';
import 'screens/chat_screen.dart';
import 'screens/community_screen.dart';
import 'screens/deals_screen.dart';
import 'screens/edit_listing_screen.dart';
import 'screens/garage_screen.dart';
import 'screens/jobs_screen.dart';
import 'screens/news_screen.dart';
import 'screens/lessons_screen.dart';
import 'screens/listing_screen.dart';
import 'screens/seller_screen.dart';
import 'screens/shell.dart';

/// Used to open screens from a notification tap and to show in-app banners.
final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Push notifications (Android only). Safe to call when Firebase isn't set up: it does nothing.
class Push {
  Push._();
  static bool _ready = false;
  static String? _token;
  static Future<bool?> notificationsEnabled() async {
    if (!supported || !_ready) return null;
    try {
      final status = await FirebaseMessaging.instance.getNotificationSettings();
      return status.authorizationStatus == AuthorizationStatus.authorized ||
          status.authorizationStatus == AuthorizationStatus.provisional;
    } catch (_) { return null; }
  }

  static Future<void> openNotificationSettings() async {
    if (!supported || !_ready) return;
    try { await FirebaseMessaging.instance.requestPermission(); } catch (_) {}
    await syncTopics();
    final context = navigatorKey.currentContext;
    if (context != null && context.mounted && await notificationsEnabled() == false) {
      if (!context.mounted) return;
      messengerKey.currentState?.showSnackBar(SnackBar(content: Text(context.tr('pushSettingsManual'))));
    }
  }

  static Future<void> _openWhenReady(Map<String, dynamic> data) async {
    for (var i = 0; i < 100 && (navigatorKey.currentState == null || Shell.current == null); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    await openData(data);
  }


  static const _native = MethodChannel('qetaatak/native');

  /// App open: show it in the phone's notification bar too (like when the app is closed).
  /// Falls back to an in-app banner if notifications are off.
  static Future<void> _showForeground(RemoteMessage m, RemoteNotification n) async {
    bool shown = false;
    try {
      shown = await _native.invokeMethod<bool>('notify', {
            'title': n.title ?? 'قطعتك',
            'body': n.body ?? '',
            'data': m.data.map((k, v) => MapEntry(k, '$v')),
          }) ??
          false;
    } catch (_) {}
    if (shown) return;
    final context = navigatorKey.currentContext;
    messengerKey.currentState?.showSnackBar(SnackBar(
      content: Text([n.title, n.body].whereType<String>().join('\n')),
      action: SnackBarAction(label: context?.tr('notifOpen') ?? '↗', onPressed: () => openData(m.data)),
      duration: const Duration(seconds: 5),
    ));
  }

  static bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get supported =>
      !kIsWeb &&
      FirebaseConfig.enabled &&
      (defaultTargetPlatform == TargetPlatform.android || (_ios && FirebaseConfig.iosAppId.isNotEmpty));

  static Future<void> init() async {
    if (!supported || _ready) return;
    try {
      await Firebase.initializeApp(
        options: _ios
            ? FirebaseOptions(
                apiKey: FirebaseConfig.iosApiKey.isEmpty ? FirebaseConfig.apiKey : FirebaseConfig.iosApiKey,
                appId: FirebaseConfig.iosAppId,
                messagingSenderId: FirebaseConfig.messagingSenderId,
                projectId: FirebaseConfig.projectId,
                iosBundleId: 'com.Qetaatak',
              )
            : const FirebaseOptions(
                apiKey: FirebaseConfig.apiKey,
                appId: FirebaseConfig.appId,
                messagingSenderId: FirebaseConfig.messagingSenderId,
                projectId: FirebaseConfig.projectId,
              ),
      );
      _ready = true;
      final fm = FirebaseMessaging.instance;

      // Background handler is registered once in main() before runApp; registering again here can replace it.
      // Foreground: refresh the inbox and display an actionable in-app alert.
      FirebaseMessaging.onMessage.listen((m) {
        if (m.data['type'] == 'call') {
          unawaited(Calls.showIncoming(m.data));
          return;
        }
        NotificationsCenter.incoming();
        final n = m.notification;
        if (n == null) return;
        unawaited(_showForeground(m, n));
      });
      FirebaseMessaging.onMessageOpenedApp.listen((m) {
        NotificationsCenter.incoming();
        unawaited(_openWhenReady(m.data));
      });
      _native.setMethodCallHandler((call) async {
        if (call.method == 'openPush' && call.arguments is Map) {
          NotificationsCenter.incoming();
          await _openWhenReady((call.arguments as Map).map((k, v) => MapEntry('$k', v)));
        }
      });
      final initial = await fm.getInitialMessage();
      if (initial != null) unawaited(_openWhenReady(initial.data));
      fm.onTokenRefresh.listen((t) {
        _token = t;
        if (myId != null) Repo.registerDevice(t).catchError((_) {});
      });
      // Everybody (also without an account) gets the daily news notification.
      await fm.requestPermission(alert: true, badge: true, sound: true);
      // iPhone: Firebase can only give a token / join topics after Apple's push token has arrived.
      await _waitForApns();
      await syncTopics();
      await register();
      // If Apple's token was slow, try again a bit later (topics + linking this phone to the account).
      if (_ios && _token == null) {
        unawaited(Future<void>.delayed(const Duration(seconds: 20), () async {
          await _waitForApns();
          _subscribed = null;
          await syncTopics();
          await register();
        }));
      }
    } catch (e) {
      debugPrint('push init failed: $e');
    }
  }

  /// iPhone only: waits (up to ~10 s) for the APNs token that FCM needs for getToken / topics.
  static Future<void> _waitForApns() async {
    if (!_ios) return;
    for (var i = 0; i < 20; i++) {
      try {
        if (await FirebaseMessaging.instance.getAPNSToken() != null) return;
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 500));
    }
  }

  static String _lang = 'ar';
  static String? _subscribed;
  static Future<void> _topicWork = Future.value();
  static const _couponPreference = 'coupon_push_enabled';

  static Future<bool> couponAlertsEnabled() async =>
      (await SharedPreferences.getInstance()).getBool(_couponPreference) ?? true;

  static Future<void> setCouponAlerts(bool enabled) async {
    await (await SharedPreferences.getInstance()).setBool(_couponPreference, enabled);
    await syncTopics();
    if (_ready && _subscribed == null) throw StateError('Coupon topic sync failed');
  }

  /// FCM topics: news_<lang> for everybody, guests_<lang> while logged out.
  /// Call when the language changes and after login/logout.
  static Future<void> syncTopics({String? lang}) async {
    if (lang != null) _lang = lang;
    if (!_ready) return;
    _topicWork = _topicWork.then((_) => _syncTopicsNow());
    await _topicWork;
  }

  static Future<void> _syncTopicsNow() async {
    try {
      final lang = _lang;
      final guest = myId == null;
      final coupons = await couponAlertsEnabled() && await notificationsEnabled() == true;
      final want = '$lang|$guest|$coupons';
      if (_subscribed == want) return;
      _subscribed = want;
      final fm = FirebaseMessaging.instance;
      if (_ios && await fm.getAPNSToken() == null) {
        _subscribed = null; // not ready yet — the retry in init() joins the topics
        return;
      }
      final other = lang == 'ar' ? 'en' : 'ar';
      await fm.subscribeToTopic('news_$lang');
      await fm.unsubscribeFromTopic('news_$other');
      await fm.unsubscribeFromTopic('guests_$other');
      if (guest) {
        await fm.subscribeToTopic('guests_$lang');
      } else {
        await fm.unsubscribeFromTopic('guests_$lang');
      }
      await fm.unsubscribeFromTopic('coupons_$other');
      if (coupons) {
        await fm.subscribeToTopic('coupons_$lang');
      } else {
        await fm.unsubscribeFromTopic('coupons_$lang');
      }
    } catch (e) {
      _subscribed = null;
      debugPrint('push topics failed: $e');
    }
  }

  /// Links this phone to the logged-in user (call after login).
  static Future<void> register() async {
    if (!_ready || myId == null) return;
    try {
      await _waitForApns();
      _token ??= await FirebaseMessaging.instance.getToken();
      if (_token != null) await Repo.registerDevice(_token!);
    } catch (e) {
      debugPrint('push register failed: $e');
    }
  }

  /// Stops notifications for this phone (call before logout).
  static Future<void> unregister() async {
    if (!_ready || _token == null) return;
    try {
      await Repo.unregisterDevice(_token!);
    } catch (_) {}
  }

  /// Opens the page a notification points to (push tap, or a tap in the bell tab).
  static Future<void> openData(Map<String, dynamic> data) async {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    switch (data['type']) {
      case 'chat':
        final id = int.tryParse('${data['conversation_id']}');
        if (id != null && id > 0 && myId != null && nav.mounted) {
          nav.push(MaterialPageRoute(builder: (_) => ChatScreen(conversationId: id)));
        }
      case 'listing':
        final id = int.tryParse('${data['listing_id']}');
        if (id != null) nav.push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: id)));
      case 'search':
        nav.popUntil((r) => r.isFirst);
        final q = '${data['q'] ?? ''}';
        Shell.current?.openSearch(
          query: q.isEmpty ? null : q,
          categoryId: int.tryParse('${data['category_id'] ?? ''}'),
        );
      case 'home':
        nav.popUntil((r) => r.isFirst);
        Shell.current?.openHome();
      case 'open':
        await openScreen(nav, '${data['screen'] ?? 'home'}');
      case 'support':
        if (myId != null) nav.push(MaterialPageRoute(builder: (_) => const SupportChatScreen()));
      case 'admin_support':
        if ((await Repo.myProfile().catchError((_) => null))?.isAdmin != true || !nav.mounted) return;
        final uid = '${data['user_id'] ?? ''}';
        if (uid.isNotEmpty) {
          nav.push(MaterialPageRoute(
              builder: (_) => AdminSupportScreen(userId: uid, name: '${data['name'] ?? ''}')));
        }
      case 'admin_review':
        if ((await Repo.myProfile().catchError((_) => null))?.isAdmin != true || !nav.mounted) return;
        nav.push(MaterialPageRoute(builder: (_) => const AdminScreen(initialTab: 1)));
      case 'points':
        if (myId != null) nav.push(MaterialPageRoute(builder: (_) => const PointsScreen()));
      case 'seller':
        final sid = '${data['seller_id'] ?? ''}';
        if (sid.isNotEmpty) nav.push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: sid)));
      case 'update':
        await AppUpdate.openStore();
      case 'post':
        final id = int.tryParse('${data['post_id']}');
        if (id != null) nav.push(MaterialPageRoute(builder: (_) => PostScreen(postId: id)));
    }
  }

  /// Opens a section of the app by name (used by the daily notification and banners).
  static Future<void> openScreen(NavigatorState nav, String screen) async {
    Widget? page;
    switch (screen) {
      case 'lessons':
        page = const LessonsScreen();
      case 'priceWatch':
        page = const DealsScreen(initialTab: 3);
      case 'deals':
        page = const DealsScreen();
      case 'jobs':
        page = const JobsScreen();
      case 'news':
        page = const NewsScreen();
      case 'community':
        page = const CommunityScreen();
      case 'games':
        page = const GamesScreen();
      case 'garage':
        page = myId == null ? const AuthScreen(startWithSignup: true) : const GarageScreen();
      case 'sell':
        page = myId == null ? const AuthScreen(startWithSignup: true) : const EditListingScreen();
      case 'signup':
        if (myId == null) page = const AuthScreen(startWithSignup: true);
      default:
        if (screen.startsWith('search:')) {
          nav.popUntil((r) => r.isFirst);
          Shell.current?.openSearch(query: screen.substring(7));
          return;
        }
        if (screen.startsWith('category:')) {
          await Repo.loadLookups().catchError((_) {});
          final c = Repo.category(int.tryParse(screen.substring(9)));
          if (c != null) page = CategoryScreen(category: c);
        }
    }
    nav.popUntil((r) => r.isFirst);
    if (page == null) {
      Shell.current?.openHome();
    } else {
      final p = page;
      nav.push(MaterialPageRoute(builder: (_) => p));
    }
  }
}
