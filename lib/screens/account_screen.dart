import '../web_page_frame.dart';
import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:image_picker/image_picker.dart';

import '../app_state.dart';
import '../category_widgets.dart';
import '../external_links.dart';
import '../listing_actions.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../push.dart';
import '../our_apps.dart';
import '../repo.dart';
import '../rate.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_screen.dart';
import 'contact_screen.dart';
import 'garage_screen.dart';
import 'alerts_screen.dart';
import 'community_screen.dart';
import 'guide_screen.dart';
import 'edit_listing_screen.dart';
import 'bulk_upload_screen.dart';
import 'listing_screen.dart';
import 'seller_screen.dart';
import 'shell.dart';
import 'store_screen.dart';
import 'points_screen.dart';
import 'support_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Profile? _profile;
  String? _waNumber; // Qetaatak's WhatsApp for confirming phones (null = not set up yet)
  bool _tips = true;
  bool? _couponAlerts;
  bool _couponBusy = false;
  bool _uploading = false;

  Future<void> _changePhoto() async {
    final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 600, maxHeight: 600, imageQuality: 80);
    if (f == null) return;
    setState(() => _uploading = true);
    try {
      await Repo.uploadAvatar(await f.readAsBytes());
      await _load();
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _load();
    if (Push.supported) _loadCouponAlerts();
  }

  Future<void> _loadCouponAlerts() async {
    try {
      final enabled = await Push.couponAlertsEnabled();
      if (mounted) setState(() => _couponAlerts = enabled);
    } catch (_) {}
  }

  Widget _couponAlertTile() => SwitchListTile(
    secondary: const Icon(Icons.local_offer_outlined),
    title: Text(context.tr('couponPushTitle')),
    subtitle: Text(context.tr('couponPushSubtitle')),
    value: _couponAlerts ?? false,
    onChanged: _couponAlerts == null || _couponBusy ? null : (on) async {
      setState(() => _couponBusy = true);
      try {
        await Push.setCouponAlerts(on);
        if (on && await Push.notificationsEnabled() == false) {
          await Push.openNotificationSettings();
        }
      } catch (_) {
        if (mounted) showSnack(context, context.tr('error'));
      } finally {
        await _loadCouponAlerts();
        if (mounted) setState(() => _couponBusy = false);
      }
    },
  );

  Future<void> _load() async {
    if (myId == null) return;
    try {
      final p = await Repo.myProfile();
      final tips = await Repo.dailyTipsOn().catchError((_) => true);
      _waNumber = await Repo.whatsappNumber();
      if (mounted) {
        setState(() {
          _profile = p;
          _tips = tips;
        });
      }
    } catch (_) {}
  }

  Future<void> _logout() async {
    await Push.unregister();
    try {
      await GoogleSignIn().signOut();
    } catch (_) {}
    await db.auth.signOut();
  }

  Future<void> _deleteAccount() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(context.tr('deleteAccount')),
        content: Text(context.tr('deleteAccountConfirm')),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: Text(context.tr('cancel'))),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red, minimumSize: const Size(80, 40)),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(context.tr('delete')),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Repo.deleteAccount();
      if (mounted) showSnack(context, context.tr('accountDeleted'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  /// Free phone check: the user sends a code on WhatsApp to Qetaatak's number.
  Future<void> _verifyPhone() async {
    try {
      final code = await Repo.startPhoneVerification();
      if (!mounted) return;
      final text = Uri.encodeComponent('تأكيد $code');
      await openExternalLink(context, 'https://wa.me/$_waNumber?text=$text');
      if (mounted) showSnack(context, context.tr('verifySent'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  void _push(Widget page) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => page)).then((_) => _load());

  @override
  Widget build(BuildContext context) {
    final app = AppState.of(context);
    final langTile = ListTile(
      leading: const Icon(Icons.language),
      title: Text(context.tr('language')),
      trailing: SegmentedButton<String>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(value: 'ar', label: Text('ع')),
          ButtonSegment(value: 'en', label: Text('EN')),
        ],
        selected: {app.locale.languageCode},
        onSelectionChanged: (s) => app.setLocale(Locale(s.first)),
      ),
    );

    final themeTile = ListTile(
      leading: const Icon(Icons.palette_outlined),
      title: Text(context.tr('appearance')),
      trailing: DropdownButton<ThemeMode>(
        value: app.themeMode,
        onChanged: (mode) { if (mode != null) app.setThemeMode(mode); },
        items: [
          for (final mode in ThemeMode.values)
            DropdownMenuItem(value: mode, child: Text(context.tr('themeMode_${mode.name}'))),
        ],
      ),
    );

    if (myId == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('account'))),
        body: ListView(
          padding: kIsWeb ? const EdgeInsets.all(20) : EdgeInsets.zero,
          children: [
            SizedBox(
              height: 320,
              child: EmptyState(
                icon: Icons.person_outline,
                text: context.tr('loginToContinue'),
                action: FilledButton(onPressed: () => requireAuth(context), child: Text(context.tr('login'))),
              ),
            ),
            if (kIsWeb)
              Card(child: Column(children: [langTile, const Divider(height: 1), themeTile]))
            else ...[langTile, themeTile],
            if (Push.supported) _couponAlertTile(),
          ],
        ),
      ).webFrame(maxWidth: 820);
    }

    final p = _profile;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('account'))),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            GestureDetector(
              onTap: _uploading ? null : _changePhoto,
              child: Stack(children: [
                CircleAvatar(
                  radius: 32,
                  backgroundColor: AppColors.primary.withValues(alpha: 0.15),
                  backgroundImage: p?.avatarUrl == null ? null : NetworkImage(p!.avatarUrl!),
                  child: _uploading
                      ? const CircularProgressIndicator()
                      : p?.avatarUrl == null
                          ? Text((p?.name ?? '').trim().isEmpty ? '?' : p!.name!.trim().characters.first.toUpperCase(),
                              style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.primary))
                          : null,
                ),
                const PositionedDirectional(
                  bottom: 0,
                  end: 0,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.camera_alt, size: 13, color: Colors.white),
                  ),
                ),
              ]),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Flexible(
                    child: Text(p?.displayName ?? '', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
                  ),
                  if (p?.verified ?? false) ...[const SizedBox(width: 4), const VerifiedBadge()],
                  if (p?.isStore ?? false) ...[const SizedBox(width: 6), const StoreBadge()],
                ]),
                Text(db.auth.currentUser?.email ?? '', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ]),
            ),
          ]),
        ),
        if (p?.isAdmin ?? false)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: FilledButton.tonalIcon(
              onPressed: () => _push(const AdminScreen()),
              icon: const Icon(Icons.admin_panel_settings_outlined),
              label: Text(context.tr('adminPanel')),
            ),
          ),
        const Divider(),
        ListTile(
          leading: const Icon(Icons.emoji_events_outlined, color: Color(0xFFF08C00)),
          title: Text(context.tr('myPoints')),
          subtitle: Text(context.tr('myPointsSub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const PointsScreen()),
        ),
        const InviteCard(),
        ListTile(
          leading: const Icon(Icons.auto_awesome, color: AppColors.primary),
          title: Text(context.tr('guideTitle')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const GuideScreen())),
        ),
        ListTile(
          leading: const Icon(Icons.forum_outlined, color: Color(0xFF1971C2)),
          title: Text(context.tr('community')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CommunityScreen())),
        ),
        if (!kIsWeb)
          ListTile(
            leading: const Icon(Icons.star_rate_rounded, color: Color(0xFFF59F00)),
            title: Text(context.tr(defaultTargetPlatform == TargetPlatform.iOS ? 'rateAppStore' : 'rateAppPlay')),
            subtitle: Text(context.tr('rateAppSub')),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => RateApp.ask(context, force: true),
          ),
        const OurAppsSection(),
        ListTile(
          leading: const AppAvatar(size: 28),
          title: Text(context.tr('talkToApp')),
          subtitle: Text(context.tr('officialChatSub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const SupportChatScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.directions_car_outlined, color: Color(0xFF1C7ED6)),
          title: Text(context.tr('myGarage')),
          subtitle: Text(context.tr('myGarageSub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const GarageScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.storefront_outlined, color: AppColors.primary),
          title: Text(context.tr('followingList')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const FollowingScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: Text(context.tr('mySellerPage')),
          subtitle: p?.ratingAvg == null
              ? null
              : Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: StarRating(rating: p!.ratingAvg!, count: p.ratingCount),
                ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(SellerScreen(sellerId: myId!)),
        ),
        ListTile(
          leading: const Icon(Icons.storefront_outlined),
          title: Text(context.tr((p?.isStore ?? false) ? 'myStore' : 'becomeStore')),
          subtitle: Text(context.tr((p?.isStore ?? false) ? 'myStoreSub' : 'becomeStoreSub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: p == null ? null : () => _push(StoreScreen(profile: p)),
        ),
        ListTile(
          leading: const Icon(Icons.inventory_2_outlined),
          title: Text(context.tr('myListings')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const MyListingsScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.favorite_border),
          title: Text(context.tr('favorites')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const FavoritesScreen()),
        ),
        ListTile(
          leading: const Icon(Icons.notifications_active_outlined),
          title: Text(context.tr('myAlerts')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const AlertsScreen()),
        ),
        const Padding(padding: EdgeInsets.fromLTRB(12, 4, 12, 8), child: SocialRow()),
        ListTile(
          leading: const Icon(Icons.support_agent, color: Color(0xFF25D366)),
          title: Text(context.tr('contactUs')),
          subtitle: Text(context.tr('contactUsSub')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(const ContactScreen()),
        ),
        if (Push.supported) _couponAlertTile(),
        SwitchListTile(
          secondary: const Icon(Icons.tips_and_updates_outlined),
          title: Text(context.tr('dailyTips')),
          subtitle: Text(context.tr('dailyTipsSub')),
          value: _tips,
          onChanged: (on) async {
            setState(() => _tips = on);
            try {
              await Repo.setDailyTips(on);
            } catch (_) {
              if (mounted) setState(() => _tips = !on);
            }
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.mail_outline),
          title: Text(context.tr('emailNotifications')),
          subtitle: Text(context.tr('emailNotificationsSub')),
          value: !(p?.emailOptOut ?? false),
          onChanged: p == null
              ? null
              : (on) async {
                  try {
                    await Repo.setEmailOptOut(!on);
                    await _load();
                  } catch (_) {
                    if (mounted) showSnack(context, context.tr('error'));
                  }
                },
        ),
        if (p != null && p.hasPhone && p.phoneVerified)
          ListTile(
            leading: const Icon(Icons.verified_user, color: Color(0xFF087F5B)),
            title: Text(context.tr('phoneVerified')),
          )
        else if (p != null && p.hasPhone && _waNumber != null)
          ListTile(
            leading: const Icon(Icons.verified_user_outlined, color: Color(0xFF087F5B)),
            title: Text(context.tr('verifyPhone')),
            subtitle: Text(context.tr('verifyPhoneHint')),
            trailing: IconButton(tooltip: context.tr('refresh'), icon: const Icon(Icons.refresh), onPressed: _load),
            onTap: _verifyPhone,
          ),
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text(context.tr('editProfile')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(EditProfileScreen(profile: p)),
        ),
        langTile,
        themeTile,
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.red),
          title: Text(context.tr('logout'), style: const TextStyle(color: Colors.red)),
          onTap: _logout,
        ),
        ListTile(
          leading: Icon(Icons.delete_forever_outlined, color: Theme.of(context).colorScheme.onSurfaceVariant),
          title: Text(context.tr('deleteAccount'), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          onTap: _deleteAccount,
        ),
        const SizedBox(height: 24),
      ]),
    ).webFrame(maxWidth: 820);
  }
}

// ---------------------------------------------------------------------------

class MyListingsScreen extends StatefulWidget {
  const MyListingsScreen({super.key});
  @override
  State<MyListingsScreen> createState() => _MyListingsScreenState();
}

class _MyListingsScreenState extends State<MyListingsScreen> {
  late Future<List<Listing>> _future = Repo.myListings();

  void _refresh() => setState(() => _future = Repo.myListings());

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('myListings')), actions: [
          IconButton(
            tooltip: context.tr('bulkTitle'),
            icon: const Icon(Icons.table_view_outlined),
            onPressed: () async {
              final r = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const BulkUploadScreen()));
              if (r == true) _refresh();
            },
          ),
        ]),
        body: FutureBuilder<List<Listing>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingSkeleton();
            if (snap.hasError) return EmptyState(icon: Icons.error_outline, text: context.tr('error'));
            final items = snap.data!;
            if (items.isEmpty) {
              return EmptyState(
                icon: Icons.inventory_2_outlined,
                text: context.tr('noMyListings'),
                action: FilledButton.icon(
                  onPressed: () async {
                    await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const EditListingScreen()));
                    _refresh();
                  },
                  icon: const Icon(Icons.add),
                  label: Text(context.tr('addListing')),
                ),
              );
            }
            return ListView.separated(
              padding: const EdgeInsets.all(12),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final l = items[i];
                return Card(
                  clipBehavior: Clip.antiAlias,
                  child: InkWell(
                    onTap: () async {
                      await Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: l.id)));
                      _refresh();
                    },
                    child: Row(children: [
                      SizedBox(width: 100, height: 100, child: NetImage(l.cover)),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(l.title, maxLines: 1, overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontWeight: FontWeight.w700)),
                            Text(formatPrice(context, l.price),
                                style: const TextStyle(color: AppColors.primary, fontWeight: FontWeight.w800)),
                            const SizedBox(height: 4),
                            Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                              StatusBadge(l.status),
                              if (l.isFeatured) const Icon(Icons.star_rounded, size: 18, color: Color(0xFFF59F00)),
                              Text('👁 ${l.views} · ${context.timeAgo(l.createdAt)}',
                                  style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                            ]),
                            if (l.isRemoved && l.removedReason != null)
                              Text('${context.tr('removedReasonLabel')}: ${l.removedReason}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11, color: Colors.red)),
                          ]),
                        ),
                      ),
                      PopupMenuButton<String>(
                        onSelected: (v) async {
                          switch (v) {
                            case 'edit':
                              await Navigator.of(context).push(
                                  MaterialPageRoute(builder: (_) => EditListingScreen(listingId: l.id)));
                              _refresh();
                            case 'status':
                              if (await ListingActions.changeStatus(context, l)) _refresh();
                            case 'feature':
                              await ListingActions.requestFeature(context, l);
                            case 'bump':
                              if (await ListingActions.bump(context, l)) _refresh();
                            case 'stats':
                              await ListingActions.showStats(context, l);
                              _refresh();
                            case 'delete':
                              if (await ListingActions.delete(context, l)) _refresh();
                          }
                        },
                        itemBuilder: (_) => [
                          if (!l.isRemoved) ...[
                            PopupMenuItem(value: 'stats', child: Text('📊 ${context.tr('listingStats')}')),
                            PopupMenuItem(value: 'edit', child: Text(context.tr('edit'))),
                            PopupMenuItem(value: 'status', child: Text(context.tr('changeStatus'))),
                            PopupMenuItem(value: 'bump', child: Text('⬆️ ${context.tr('bumpListing')}')),
                          ],
                          if (l.status == 'active' && !l.isFeatured)
                            PopupMenuItem(value: 'feature', child: Text('⭐ ${context.tr('featureListing')}')),
                          PopupMenuItem(
                              value: 'delete',
                              child: Text(context.tr('delete'), style: const TextStyle(color: Colors.red))),
                        ],
                      ),
                    ]),
                  ),
                );
              },
            );
          },
        ),
      ).webFrame(maxWidth: 820);
}

// ---------------------------------------------------------------------------

class FavoritesScreen extends StatefulWidget {
  const FavoritesScreen({super.key});
  @override
  State<FavoritesScreen> createState() => _FavoritesScreenState();
}

class _FavoritesScreenState extends State<FavoritesScreen> {
  late Future<List<Listing>> _future = Repo.favorites();

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('favorites'))),
        body: FutureBuilder<List<Listing>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const LoadingSkeleton();
            if (snap.hasError) return EmptyState(icon: Icons.error_outline, text: context.tr('error'));
            final items = snap.data!;
            if (items.isEmpty) return EmptyState(icon: Icons.favorite_border, text: context.tr('noFavorites'));
            return GridView.builder(
              padding: const EdgeInsets.all(16),
              gridDelegate: listingGridDelegate,
              itemCount: items.length,
              itemBuilder: (_, i) => ListingCard(
                listing: items[i],
                onTap: () async {
                  await Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => ListingScreen(listingId: items[i].id)));
                  setState(() => _future = Repo.favorites());
                },
              ),
            );
          },
        ),
      ).webFrame(maxWidth: 820);
}

// ---------------------------------------------------------------------------

class EditProfileScreen extends StatefulWidget {
  final Profile? profile;
  const EditProfileScreen({super.key, this.profile});
  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late final _name = TextEditingController(text: widget.profile?.name ?? '');
  late final _phone = TextEditingController(text: widget.profile?.phone ?? '');
  late String? _city = widget.profile?.city;
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    try {
      await Repo.updateProfile(
        name: _name.text.trim(),
        phone: _phone.text.trim().isEmpty ? null : _phone.text.trim(),
        city: _city,
      );
      if (!mounted) return;
      showSnack(context, context.tr('saved'));
      Navigator.pop(context);
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('editProfile'))),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          TextField(controller: _name, decoration: InputDecoration(labelText: context.tr('fullName'))),
          const SizedBox(height: 12),
          TextField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            textDirection: TextDirection.ltr,
            decoration: InputDecoration(labelText: context.tr('phone'), hintText: '01xxxxxxxxx'),
          ),
          const SizedBox(height: 12),
          PickerField(
            label: context.tr('governorate'),
            value: _city == null ? null : governorateName(context, _city),
            onTap: () async {
              final g = await pickFromList(context,
                  title: context.tr('governorate'), items: governorates, label: (g) => context.pick(g.$2, g.$3));
              if (g != null) setState(() => _city = g.$1);
            },
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: _saving ? null : _save,
            child: _saving
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Text(context.tr('saveChanges')),
          ),
        ]),
      ).webFrame(maxWidth: 820);
}

/// Sellers and stores I follow.
class FollowingScreen extends StatelessWidget {
  const FollowingScreen({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('followingList'))),
        body: FutureBuilder<List<Profile>>(
          future: Repo.following(),
          builder: (context, s) {
            if (s.connectionState != ConnectionState.done) return const LoadingSkeleton();
            final list = s.data ?? const [];
            if (list.isEmpty) return EmptyState(icon: Icons.storefront_outlined, text: context.tr('followingEmpty'));
            return ListView.separated(
              itemCount: list.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (_, i) {
                final p = list[i];
                return ListTile(
                  leading: CircleAvatar(
                    backgroundImage: p.avatarUrl == null ? null : NetworkImage(p.avatarUrl!),
                    child: p.avatarUrl == null ? Icon(p.isStore ? Icons.storefront : Icons.person) : null,
                  ),
                  title: Text(p.displayName, style: const TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: Text(context.tr('followersN', args: {'n': '${p.followers}'})),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => SellerScreen(sellerId: p.id))),
                );
              },
            );
          },
        ),
      ).webFrame(maxWidth: 820);
}
