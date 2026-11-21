import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import 'firebase_config.dart';
import 'repo.dart';
import 'screens/chat_screen.dart';
import 'screens/listing_screen.dart';
import 'screens/shell.dart';

/// Used to open screens from a notification tap and to show in-app banners.
final navigatorKey = GlobalKey<NavigatorState>();
final messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Push notifications (Android only). Safe to call when Firebase isn't set up: it does nothing.
class Push {
  Push._();
  static bool _ready = false;
  static String? _token;

  static bool get supported => !kIsWeb && defaultTargetPlatform == TargetPlatform.android && FirebaseConfig.enabled;

  static Future<void> init() async {
    if (!supported || _ready) return;
    try {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: FirebaseConfig.apiKey,
          appId: FirebaseConfig.appId,
          messagingSenderId: FirebaseConfig.messagingSenderId,
          projectId: FirebaseConfig.projectId,
        ),
      );
      _ready = true;
      final fm = FirebaseMessaging.instance;

      // App open: show a small banner instead of a system notification.
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n == null) return;
        messengerKey.currentState?.showSnackBar(SnackBar(
          content: Text([n.title, n.body].whereType<String>().join('\n')),
          action: SnackBarAction(label: '↗', onPressed: () => _open(m.data)),
          duration: const Duration(seconds: 5),
        ));
      });
      // Tapped a notification while the app was in the background / closed.
      FirebaseMessaging.onMessageOpenedApp.listen((m) => _open(m.data));
      final initial = await fm.getInitialMessage();
      if (initial != null) {
        // Wait for the first screen to be built.
        WidgetsBinding.instance.addPostFrameCallback((_) => _open(initial.data));
      }
      fm.onTokenRefresh.listen((t) {
        _token = t;
        if (myId != null) Repo.registerDevice(t).catchError((_) {});
      });
      await register();
    } catch (e) {
      debugPrint('push init failed: $e');
    }
  }

  /// Links this phone to the logged-in user (call after login).
  static Future<void> register() async {
    if (!_ready || myId == null) return;
    try {
      await FirebaseMessaging.instance.requestPermission();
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

  static void _open(Map<String, dynamic> data) {
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    switch (data['type']) {
      case 'chat':
        final id = int.tryParse('${data['conversation_id']}');
        if (id != null && myId != null) nav.push(MaterialPageRoute(builder: (_) => ChatScreen(conversationId: id)));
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
    }
  }
}
