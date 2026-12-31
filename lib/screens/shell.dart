import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'web_marketplace.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../season.dart';
import '../ads.dart';
import '../app_state.dart';
import '../games/games_screen.dart';
import '../games/gift_doors.dart';
import '../invites.dart';
import '../l10n/strings.dart';
import '../push.dart';
import '../rate.dart';
import '../update.dart';
import '../widgets.dart';
import '../repo.dart';
import 'account_screen.dart';
import 'auth_screen.dart';
import 'chats_screen.dart';
import 'contact_screen.dart';
import 'deals_screen.dart';
import 'edit_listing_screen.dart';
import '../share.dart';
import 'community_screen.dart';
import 'home_screen.dart';
import 'jobs_screen.dart';
import 'news_screen.dart';
import 'notifications_screen.dart';
import 'search_screen.dart';

/// Pushes the login screen if needed. Returns true when the user is logged in.
Future<bool> requireAuth(BuildContext context) async {
  if (myId != null) return true;
  final ok = await Navigator.of(context).push<bool>(
    MaterialPageRoute(builder: (_) => const AuthScreen(), fullscreenDialog: true),
  );
  return ok == true && myId != null;
}

class Shell extends StatefulWidget {
  const Shell({super.key});

  static ShellState? of(BuildContext context) => context.findAncestorStateOfType<ShellState>();

  /// The running shell (used by notification taps that open the search tab).
  static ShellState? current;

  @override
  State<Shell> createState() => ShellState();
}

class ShellState extends State<Shell> with WidgetsBindingObserver {
  int _index = 0;
  bool _showWebDownload = true;
  final _notifKey = GlobalKey<NotificationsScreenState>();
  final _searchKey = GlobalKey<SearchScreenState>();
  late final StreamSubscription<AuthState> _authSub;
  Timer? _badgeTimer;

  @override
  void initState() {
    super.initState();
    Shell.current = this;
    _badgeTimer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (myId != null) NotificationsCenter.refresh();
      NotificationsCenter.startPolling();
    });
    WidgetsBinding.instance.addObserver(this);
    if (kIsWeb) {
      _index = switch (Uri.base.queryParameters['view']) {
        'search' => 1,
        'messages' => 3,
        'notifications' => 4,
        'account' => 5,
        _ => 0,
      };
    }
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (kIsWeb && Uri.base.queryParameters['games'] == '1' && mounted) {
        final q = Uri.base.queryParameters;
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => GamesScreen(saveGame: q['save'], saveScore: q['score'])));
        GamesScreen.openClassic(context, q['play']);
      }
      if (kIsWeb && Uri.base.queryParameters['view'] == 'contact' && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ContactScreen()));
      }
      if (kIsWeb && Uri.base.queryParameters['view'] == 'offers' && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const DealsScreen()));
      }
      if (kIsWeb && Uri.base.queryParameters['view'] == 'jobs' && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const JobsScreen()));
      }
      if (kIsWeb && Uri.base.queryParameters['view'] == 'news' && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const NewsScreen()));
      }
      if (kIsWeb && Uri.base.queryParameters['view'] == 'community' && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CommunityScreen()));
      }
      final postId = postIdFromUri(Uri.base);
      if (kIsWeb && postId != null && mounted) {
        Navigator.of(context).push(MaterialPageRoute(builder: (_) => PostScreen(postId: postId)));
      }
      await AppUpdate.check(context);
      if (mounted) RateApp.countOpen(context);
    });
    // Rebuild tabs (chats / account) when the user logs in or out.
    _authSub = db.auth.onAuthStateChange.listen((e) {
      if (mounted) setState(() {});
      _touch();
      NotificationsCenter.refresh();
      _notifKey.currentState?.reload();
      if (e.event == AuthChangeEvent.signedIn) {
        Push.register();
        _afterSignIn();
      }
      Push.syncTopics();
    });
  }

  /// After sign-in: use a kept invite code, and tell Facebook about a brand-new account (once).
  Future<void> _afterSignIn() async {
    final name = await Invites.applyPending();
    if (name != null && mounted) showSnack(context, context.tr('inviteApplied', args: {'n': name}));
    final u = db.auth.currentUser;
    if (u == null) return;
    final created = DateTime.tryParse(u.createdAt);
    if (created != null && DateTime.now().toUtc().difference(created.toUtc()) < const Duration(minutes: 30)) {
      final p = await SharedPreferences.getInstance();
      final key = 'fb_reg_${u.id}';
      if (p.getBool(key) != true) {
        await p.setBool(key, true);
        NativeBridge.fbEvent('fb_mobile_complete_registration', {'fb_registration_method': u.appMetadata['provider'] ?? 'email'});
      }
    }
  }

  String? _lastLocale;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Re-runs when the language changes, so emails go out in the user's language.
    final code = AppState.of(context).locale.languageCode;
    if (code != _lastLocale) {
      _lastLocale = code;
      _touch();
      Push.syncTopics(lang: code);
    }
  }

  /// Records that the user opened the app (for "we miss you" emails).
  void _touch() {
    NotificationsCenter.refresh();
    if (_lastLocale != null) Repo.touchLastSeen(_lastLocale!);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _badgeTimer?.cancel();
    _authSub.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      NotificationsCenter.incoming();
      Season.pick(); // a season may have started or ended while the app was in the background
      Push.register();
      Push.syncTopics();
    }
  }

  /// Jump to the search tab with a query and/or category preselected.
  void openHome() => setState(() => _index = 0);

  void openSearch({String? query, int? categoryId, String? governorate, bool live = false}) {
    setState(() => _index = 1);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _searchKey.currentState?.applyExternal(query: query, categoryId: categoryId, governorate: governorate, live: live);
    });
  }

  void openInbox(int index) {
    if (index == 3 || index == 4) _onTap(index);
  }

  Future<void> _onTap(int i) async {
    if (i == 2) {
      if (!await requireAuth(context)) return;
      if (!mounted) return;
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditListingScreen()));
      return;
    }
    setState(() => _index = i);
    if (i == 4) _notifKey.currentState?.reload();
    if (i == 3) NotificationsCenter.refresh();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: kIsWeb ? PreferredSize(preferredSize: const Size.fromHeight(70),
        child: WebMarketplaceHeader(selected: _index, onSelect: _onTap)) : null,
      body: IndexedStack(
        index: _index,
        children: [
          GiftTrigger(home: _index == 0, account: myId, child: SafeArea(bottom: false,
            child: const HomeScreen())), // the daily streak line lives on the Games page
          SearchScreen(key: _searchKey),
          const SizedBox.shrink(), // "Sell" opens a full screen instead
          ChatsScreen(key: ValueKey('chats-$myId')),
          NotificationsScreen(key: _notifKey),
          AccountScreen(key: ValueKey('account-$myId')),
        ],
      ),
      bottomNavigationBar: kIsWeb
        ? (_showWebDownload ? WebDownloadBadge(onClose: () => setState(() => _showWebDownload = false)) : null)
        : Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AdBanner(),
            NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: _onTap,
        destinations: [
          NavigationDestination(icon: const Icon(Icons.home_outlined), selectedIcon: const Icon(Icons.home), label: context.tr('home')),
          NavigationDestination(icon: const Icon(Icons.search), label: context.tr('search')),
          NavigationDestination(
            icon: CircleAvatar(
              radius: 18,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Icon(Icons.add, color: Theme.of(context).colorScheme.onPrimary),
            ),
            label: context.tr('sell'),
          ),
          NavigationDestination(
            icon: ValueListenableBuilder<int>(
              valueListenable: NotificationsCenter.chatUnread,
              builder: (_, n, __) => Badge(
                isLabelVisible: n > 0,
                label: Text('$n'),
                child: const Icon(Icons.chat_bubble_outline),
              ),
            ),
            selectedIcon: const Icon(Icons.chat_bubble),
            label: context.tr('chats'),
          ),
          NavigationDestination(
            icon: ValueListenableBuilder<int>(
              valueListenable: NotificationsCenter.unread,
              builder: (_, n, __) => Badge(
                isLabelVisible: n > 0,
                label: Text(n > 99 ? '99+' : '$n'),
                child: const Icon(Icons.notifications_none),
              ),
            ),
            selectedIcon: const Icon(Icons.notifications),
            label: context.tr('notifications'),
          ),
          NavigationDestination(icon: const Icon(Icons.person_outline), selectedIcon: const Icon(Icons.person), label: context.tr('account')),
            ],
            ),
          ],
        ),
    );
  }
}
