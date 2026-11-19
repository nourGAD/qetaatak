import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../app_state.dart';
import '../category_widgets.dart';
import '../config.dart';
import '../l10n/strings.dart';
import '../models.dart';
import '../push.dart';
import '../repo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'admin_screen.dart';
import 'alerts_screen.dart';
import 'edit_listing_screen.dart';
import 'listing_screen.dart';
import 'seller_screen.dart';
import 'shell.dart';
import 'store_screen.dart';

class AccountScreen extends StatefulWidget {
  const AccountScreen({super.key});
  @override
  State<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends State<AccountScreen> {
  Profile? _profile;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (myId == null) return;
    try {
      final p = await Repo.myProfile();
      if (mounted) setState(() => _profile = p);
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

    if (myId == null) {
      return Scaffold(
        appBar: AppBar(title: Text(context.tr('account'))),
        body: ListView(children: [
          SizedBox(
            height: 320,
            child: EmptyState(
              icon: Icons.person_outline,
              text: context.tr('loginToContinue'),
              action: FilledButton(onPressed: () => requireAuth(context), child: Text(context.tr('login'))),
            ),
          ),
          langTile,
        ]),
      );
    }

    final p = _profile;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('account'))),
      body: ListView(children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Row(children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: AppColors.primary.withValues(alpha: 0.15),
              backgroundImage: p?.avatarUrl == null ? null : NetworkImage(p!.avatarUrl!),
              child: p?.avatarUrl == null
                  ? Text((p?.name ?? '').trim().isEmpty ? '?' : p!.name!.trim().characters.first.toUpperCase(),
                      style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: AppColors.primary))
                  : null,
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
                Text(db.auth.currentUser?.email ?? '', style: TextStyle(color: Colors.grey.shade600)),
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
        ListTile(
          leading: const Icon(Icons.edit_outlined),
          title: Text(context.tr('editProfile')),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _push(EditProfileScreen(profile: p)),
        ),
        langTile,
        const Divider(),
        ListTile(
          leading: const Icon(Icons.logout, color: Colors.red),
          title: Text(context.tr('logout'), style: const TextStyle(color: Colors.red)),
          onTap: _logout,
        ),
        ListTile(
          leading: Icon(Icons.delete_forever_outlined, color: Colors.grey.shade600),
          title: Text(context.tr('deleteAccount'), style: TextStyle(color: Colors.grey.shade700)),
          onTap: _deleteAccount,
        ),
        const SizedBox(height: 24),
      ]),
    );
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

  /// Choose 7 or 30 days → a request is saved and the admin is emailed.
  Future<void> _feature(Listing l) async {
    final days = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text('⭐ ${context.tr('featureListing')}',
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 6),
            Text(context.tr('featureBody'), style: TextStyle(color: Colors.grey.shade700)),
            const SizedBox(height: 12),
            for (final e in AppConfig.featurePrices.entries)
              Card(
                child: ListTile(
                  leading: const Icon(Icons.star_rounded, color: Color(0xFFF59F00)),
                  title: Text(context.tr('featureDays', args: {'n': '${e.key}'}),
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  trailing: Text(formatPrice(context, e.value),
                      style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.primary)),
                  onTap: () => Navigator.pop(ctx, e.key),
                ),
              ),
          ]),
        ),
      ),
    );
    if (days == null) return;
    try {
      await Repo.requestFeature(l.id, days);
      if (mounted) showSnack(context, context.tr('featureRequested'));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  Future<void> _delete(Listing l) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        content: Text(context.tr('deleteConfirm')),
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
      await Repo.deleteListing(l);
      _refresh();
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(context.tr('myListings'))),
        body: FutureBuilder<List<Listing>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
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
                            Row(children: [
                              if (l.isSold)
                                Text(context.tr('sold'),
                                    style: TextStyle(color: Colors.grey.shade700, fontWeight: FontWeight.w700))
                              else
                                ConditionBadge(l.condition),
                              const SizedBox(width: 8),
                              Text(context.timeAgo(l.createdAt),
                                  style: TextStyle(fontSize: 11, color: Colors.grey.shade600)),
                            ]),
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
                              await Repo.setStatus(l.id, l.isSold ? 'active' : 'sold');
                              _refresh();
                            case 'feature':
                              _feature(l);
                            case 'delete':
                              _delete(l);
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(value: 'edit', child: Text(context.tr('edit'))),
                          PopupMenuItem(value: 'status', child: Text(context.tr(l.isSold ? 'markActive' : 'markSold'))),
                          if (!l.isSold)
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
      );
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
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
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
      );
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
      );
}
