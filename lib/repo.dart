import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'models.dart';

SupabaseClient get db => Supabase.instance.client;
String? get myId => db.auth.currentUser?.id;

const _listingSelect = '*, listing_images(url, sort_order), '
    'car_makes(name_ar, name_en), car_models(name), categories(name_ar, name_en)';

/// All data access lives here so screens stay simple.
class Repo {
  Repo._();

  // ---------- Lookups (cached) ----------
  static List<Category>? _categories;
  static List<CarMake>? _makes;
  static List<CarModel>? _models;

  static Future<void> loadLookups() async {
    if (_categories != null) return;
    final res = await Future.wait([
      db.from('categories').select().order('sort', ascending: true).order('id', ascending: true),
      db.from('car_makes').select().order('name_en', ascending: true),
      db.from('car_models').select().order('name', ascending: true),
    ]);
    _categories = res[0].map(Category.fromMap).toList();
    _makes = res[1].map(CarMake.fromMap).toList();
    _models = res[2].map(CarModel.fromMap).toList();
  }

  /// All categories (flat). Use the helpers below for the tree.
  static List<Category> get categories => _categories ?? const [];

  static Category? category(int? id) =>
      id == null ? null : categories.where((c) => c.id == id).firstOrNull;

  /// Main categories (no parent).
  static List<Category> get topCategories => categories.where((c) => c.parentId == null).toList();

  static List<Category> childrenOf(int id) => categories.where((c) => c.parentId == id).toList();

  /// The category and all categories under it.
  static List<int> subtreeIds(int id) {
    final out = <int>[id];
    for (var i = 0; i < out.length; i++) {
      out.addAll(childrenOf(out[i]).map((c) => c.id));
    }
    return out;
  }

  /// From the main category down to [id], e.g. عربيات › قطع غيار › فرامل.
  static List<Category> pathOf(int? id) {
    final path = <Category>[];
    var c = category(id);
    while (c != null && path.length < 10) {
      path.insert(0, c);
      c = category(c.parentId);
    }
    return path;
  }

  /// Whether make / model / year fields apply (anything under "Vehicles").
  static bool isVehicle(int? id) => pathOf(id).any((c) => c.vehicleFields);
  static List<CarMake> get makes => _makes ?? const [];
  static List<CarModel> modelsOf(int? makeId) =>
      makeId == null ? const [] : (_models ?? const []).where((m) => m.makeId == makeId).toList();

  // ---------- Listings ----------
  static Future<List<Listing>> fetchListings(ListingFilter f, {int page = 0}) async {
    // "Verified sellers only" needs an inner join on the seller's profile.
    final select = f.verifiedOnly
        ? '$_listingSelect, seller:profiles!listings_seller_id_fkey!inner(verified)'
        : _listingSelect;
    var q = db.from('listings').select(select).eq('status', 'active');
    if (f.verifiedOnly) q = q.eq('seller.verified', true);

    final text = f.query?.trim();
    if (text != null && text.isNotEmpty) {
      // Strip characters that have meaning in PostgREST filter syntax.
      final safe = text.replaceAll(RegExp(r'[,()%*\\]'), ' ');
      q = q.or('title.ilike.%$safe%,description.ilike.%$safe%');
    }
    if (f.categoryId != null) q = q.inFilter('category_id', subtreeIds(f.categoryId!));
    if (f.makeId != null) q = q.eq('make_id', f.makeId!);
    if (f.modelId != null) q = q.eq('model_id', f.modelId!);
    if (f.condition != null) q = q.eq('condition', f.condition!);
    if (f.governorate != null) q = q.eq('governorate', f.governorate!);
    if (f.minPrice != null) q = q.gte('price', f.minPrice!);
    if (f.maxPrice != null) q = q.lte('price', f.maxPrice!);
    if (f.year != null) q = q.lte('year_from', f.year!).gte('year_to', f.year!);

    final from = page * AppConfig.pageSize;
    final to = from + AppConfig.pageSize - 1;
    final rows = switch (f.sort) {
      'price_asc' => await q.order('price', ascending: true).range(from, to),
      'price_desc' => await q.order('price', ascending: false).range(from, to),
      _ => await q.order('created_at', ascending: false).range(from, to),
    };
    return rows.map(Listing.fromMap).toList();
  }

  static Future<Listing> fetchListing(int id) async {
    // Phone numbers are only readable by logged-in users (enforced in the database too).
    // The FK hint is required: listings ↔ profiles are also linked through
    // `conversations`, which makes a plain `profiles(...)` embed ambiguous.
    const rel = 'profiles!listings_seller_id_fkey';
    final seller = myId == null
        ? '$rel(id, name, city, avatar_url, verified)'
        : '$rel(id, name, phone, city, avatar_url, verified)';
    final row = await db
        .from('listings')
        .select('$_listingSelect, $seller')
        .eq('id', id)
        .single();
    return Listing.fromMap(row);
  }

  static Future<List<Listing>> myListings() async {
    final rows = await db
        .from('listings')
        .select(_listingSelect)
        .eq('seller_id', myId!)
        .order('created_at', ascending: false);
    return rows.map(Listing.fromMap).toList();
  }

  /// Creates or updates a listing. [newImages] are uploaded and appended after
  /// [keptImages] (existing URLs the user didn't remove).
  static Future<int> saveListing({
    int? id,
    required Map<String, dynamic> data,
    required List<String> keptImages,
    required List<Uint8List> newImages,
  }) async {
    final uid = myId!;
    int listingId;
    if (id == null) {
      final row = await db.from('listings').insert({...data, 'seller_id': uid}).select('id').single();
      listingId = row['id'] as int;
    } else {
      await db.from('listings').update(data).eq('id', id);
      listingId = id;
      await db.from('listing_images').delete().eq('listing_id', id);
    }

    final urls = [...keptImages];
    for (var i = 0; i < newImages.length; i++) {
      final path = '$uid/$listingId/${DateTime.now().microsecondsSinceEpoch}_$i.jpg';
      await db.storage.from(AppConfig.imagesBucket).uploadBinary(
            path,
            newImages[i],
            fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
          );
      urls.add(db.storage.from(AppConfig.imagesBucket).getPublicUrl(path));
    }
    if (urls.isNotEmpty) {
      await db.from('listing_images').insert([
        for (var i = 0; i < urls.length; i++) {'listing_id': listingId, 'url': urls[i], 'sort_order': i},
      ]);
    }
    return listingId;
  }

  /// Paid "featured" listings that are currently active (optionally inside a category branch).
  static Future<List<Listing>> featuredListings({int? categoryId}) async {
    var q = db
        .from('listings')
        .select(_listingSelect)
        .eq('status', 'active')
        .gt('featured_until', DateTime.now().toUtc().toIso8601String());
    if (categoryId != null) q = q.inFilter('category_id', subtreeIds(categoryId));
    final rows = await q.order('featured_until', ascending: false).limit(12);
    return rows.map(Listing.fromMap).toList();
  }

  /// Seller asks to feature a listing; the admin gets an email and activates it after payment.
  static Future<void> requestFeature(int listingId, int days) =>
      db.from('feature_requests').insert({'listing_id': listingId, 'days': days});

  static Future<void> setStatus(int id, String status) =>
      db.from('listings').update({'status': status}).eq('id', id);

  static Future<void> deleteListing(Listing l) async {
    // Remove the photo files too, so storage doesn't fill up.
    final prefix = '/${AppConfig.imagesBucket}/';
    final paths = l.images
        .map((u) => u.contains(prefix) ? Uri.decodeFull(u.split(prefix).last) : null)
        .whereType<String>()
        .toList();
    if (paths.isNotEmpty) {
      try {
        await db.storage.from(AppConfig.imagesBucket).remove(paths);
      } catch (_) {}
    }
    await db.from('listings').delete().eq('id', l.id);
  }

  static Future<void> report(int listingId, String reason) => db
      .from('reports')
      .upsert({'listing_id': listingId, 'reporter_id': myId, 'reason': reason},
          onConflict: 'listing_id,reporter_id', ignoreDuplicates: true);

  // ---------- Online stores ----------
  /// Products from online stores for [query] (via the `global-search` Edge Function).
  /// Returns an empty list if the function isn't deployed yet.
  /// With [live] false only already-saved results are returned (no outside search quota used).
  static Future<StoreSearchResult> searchStores(String query,
      {int? categoryId, bool browse = false, bool live = false}) async {
    if (query.trim().length < 2) return const StoreSearchResult([]);
    try {
      final res = await db.functions.invoke('global-search', body: {
        'q': query.trim(),
        if (categoryId != null) 'category_id': categoryId,
        if (browse) 'kind': 'category',
        'live': live,
      });
      final data = res.data;
      final list = (data is Map ? data['products'] : null) as List? ?? const [];
      return StoreSearchResult(
        list.cast<Map<String, dynamic>>().map(ExternalProduct.fromMap).toList(),
        limited: data is Map && data['limited'] == true,
      );
    } catch (e) {
      return StoreSearchResult(const [], error: true);
    }
  }

  // ---------- Favorites ----------
  static Future<Set<int>> favoriteIds() async {
    if (myId == null) return {};
    final rows = await db.from('favorites').select('listing_id').eq('user_id', myId!);
    return rows.map((r) => r['listing_id'] as int).toSet();
  }

  static Future<void> setFavorite(int listingId, bool fav) async {
    if (fav) {
      await db.from('favorites').upsert({'user_id': myId, 'listing_id': listingId});
    } else {
      await db.from('favorites').delete().eq('user_id', myId!).eq('listing_id', listingId);
    }
  }

  static Future<List<Listing>> favorites() async {
    final rows = await db
        .from('favorites')
        .select('listings($_listingSelect)')
        .eq('user_id', myId!)
        .order('created_at', ascending: false);
    return rows
        .map((r) => r['listings'])
        .whereType<Map<String, dynamic>>()
        .map(Listing.fromMap)
        .toList();
  }

  // ---------- Profile ----------
  static Future<Profile?> myProfile() async {
    if (myId == null) return null;
    final row = await db
        .from('profiles')
        .select('id, name, phone, city, avatar_url, email_opt_out, verified')
        .eq('id', myId!)
        .maybeSingle();
    return row == null ? null : Profile.fromMap(row);
  }

  static Future<void> updateProfile({String? name, String? phone, String? city}) =>
      db.from('profiles').update({'name': name, 'phone': phone, 'city': city}).eq('id', myId!);

  /// Permanently deletes the user's account and everything they posted.
  static Future<void> deleteAccount() async {
    // Remove photo files first (database rows are removed by cascade).
    for (final l in await myListings()) {
      final prefix = '/${AppConfig.imagesBucket}/';
      final paths = l.images
          .map((u) => u.contains(prefix) ? Uri.decodeFull(u.split(prefix).last) : null)
          .whereType<String>()
          .toList();
      if (paths.isNotEmpty) {
        try {
          await db.storage.from(AppConfig.imagesBucket).remove(paths);
        } catch (_) {}
      }
    }
    await db.rpc('delete_my_account');
    await db.auth.signOut();
  }

  static Future<void> setEmailOptOut(bool optOut) =>
      db.from('profiles').update({'email_opt_out': optOut}).eq('id', myId!);

  /// Marks the user as active (used for "we miss you" emails) and stores their language.
  static Future<void> touchLastSeen(String locale) async {
    if (myId == null) return;
    try {
      await db.rpc('touch_last_seen', params: {'p_locale': locale});
    } catch (_) {}
  }

  // ---------- Saved searches ("notify me") ----------
  static Future<void> saveSearch(ListingFilter f) => db.from('saved_searches').insert({
        'query': (f.query ?? '').trim().isEmpty ? null : f.query!.trim(),
        'category_id': f.categoryId,
        'make_id': f.makeId,
        'model_id': f.modelId,
        'year': f.year,
        'condition': f.condition,
        'governorate': f.governorate,
        'max_price': f.maxPrice,
      });

  static Future<List<SavedSearch>> savedSearches() async {
    final rows = await db.from('saved_searches').select().order('created_at', ascending: false);
    return rows.map(SavedSearch.fromMap).toList();
  }

  static Future<void> deleteSavedSearch(int id) => db.from('saved_searches').delete().eq('id', id);

  // ---------- Chat ----------
  static Future<int> openConversation(Listing l) async {
    final existing = await db
        .from('conversations')
        .select('id')
        .eq('listing_id', l.id)
        .eq('buyer_id', myId!)
        .maybeSingle();
    if (existing != null) return existing['id'] as int;
    final row = await db
        .from('conversations')
        .insert({'listing_id': l.id, 'buyer_id': myId, 'seller_id': l.sellerId})
        .select('id')
        .single();
    return row['id'] as int;
  }

  static Future<List<Conversation>> conversations() async {
    final rows = await db
        .from('conversations')
        .select('*, listings(title, listing_images(url, sort_order)), '
            'buyer:profiles!conversations_buyer_id_fkey(id, name, avatar_url), '
            'seller:profiles!conversations_seller_id_fkey(id, name, avatar_url)')
        .order('last_message_at', ascending: false);
    return rows.map(Conversation.fromMap).toList();
  }

  static Future<Conversation> conversation(int id) async {
    final row = await db
        .from('conversations')
        .select('*, listings(title, listing_images(url, sort_order)), '
            'buyer:profiles!conversations_buyer_id_fkey(id, name, avatar_url), '
            'seller:profiles!conversations_seller_id_fkey(id, name, avatar_url)')
        .eq('id', id)
        .single();
    return Conversation.fromMap(row);
  }

  /// Live stream of messages (Supabase Realtime).
  static Stream<List<Message>> messages(int conversationId) => db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', conversationId)
      .order('created_at', ascending: true)
      .map((rows) => rows.map(Message.fromMap).toList());

  static Future<void> sendMessage(int conversationId, String body) => db
      .from('messages')
      .insert({'conversation_id': conversationId, 'sender_id': myId, 'body': body});
}
