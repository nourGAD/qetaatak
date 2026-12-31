import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart' show TargetPlatform, defaultTargetPlatform, kIsWeb;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'analytics.dart';
import 'errors.dart';
import 'models.dart';

SupabaseClient get db => Supabase.instance.client;
String? get myId => db.auth.currentUser?.id;

const _listingSelect = '*, listing_images(url, sort_order), '
    'car_makes(name_ar, name_en), car_models(name), categories(name_ar, name_en), '
    'owner:profiles!listings_seller_id_fkey(phone_verified)';

/// Public profile columns (visitors can read these; the phone needs a login).
const _publicProfile = 'id, name, city, avatar_url, verified, created_at, rating_avg, rating_count, '
    'is_store, store_name, store_bio, store_until, followers, phone_verified, store_slug, '
    'store_links, store_address, store_lat, store_lng';

/// All data access lives here so screens stay simple.
class Repo {
  Repo._();

  // ---------- Lookups (cached) ----------
  static List<Category>? _categories;
  static List<CarMake>? _makes;
  static List<CarModel>? _models;

  static Future<void>? _lookupRequest;

  static Future<void> loadLookups() async {
    if (_categories != null) return;
    await (_lookupRequest ??= _fetchLookups().whenComplete(() { _lookupRequest = null; }));
  }

  static Future<void> _fetchLookups() async {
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
  static Category? categoryByNameEn(String nameEn) {
    for (final c in categories) {
      if (c.nameEn == nameEn) return c;
    }
    return null;
  }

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
    final list = await _fetchListings(f, page: page);
    // Nothing found for typed words → try close spellings (typos), once, on the first page.
    final text = f.query?.trim() ?? '';
    if (list.isNotEmpty || page > 0 || text.length < 3) return list;
    try {
      final ids = ((await db.rpc('fuzzy_listing_ids', params: {'p_q': text})) as List).map((e) => e as int).toList();
      if (ids.isEmpty) return list;
      return await _fetchListings(f, page: page, fuzzyIds: ids);
    } catch (_) {
      return list;
    }
  }

  static Future<List<Listing>> _fetchListings(ListingFilter f, {int page = 0, List<int>? fuzzyIds}) async {
    // Seller columns are needed for "verified only" (inner join) and for sorting by rating.
    final needSeller = f.verifiedOnly || f.sort == 'rating';
    final select = needSeller
        ? '$_listingSelect, seller:profiles!listings_seller_id_fkey${f.verifiedOnly ? '!inner' : ''}(verified, rating_avg)'
        : _listingSelect;
    var q = db.from('listings').select(select).inFilter('status', const ['active', 'reserved']);
    if (f.verifiedOnly) q = q.eq('seller.verified', true);

    final text = f.query?.trim();
    if (text != null && text.isNotEmpty && fuzzyIds != null) {
      q = q.inFilter('id', fuzzyIds);
    } else if (text != null && text.isNotEmpty) {
      // Arabic-friendly: "ثلاجه" = "ثلاجة", "اي" = "أي" (same rules as ar_norm in the database).
      // Every word must appear somewhere in the title or description.
      // Each word may also match its other spellings ("ايفون" = "iphone", "تلاجه" = "ثلاجه").
      // (PostgREST takes one "or" per request, so only the first word with other spellings uses it.)
      var usedOr = false;
      for (final w in arNorm(text).replaceAll(RegExp(r'[,()%*\\.:"]'), ' ').split(RegExp(r'\s+'))) {
        if (w.isEmpty) continue;
        final alts = synonymsOf(w);
        if (alts.length > 1 && !usedOr) {
          usedOr = true;
          q = q.or(alts.map((a) => 'search_text.ilike.*${a.replaceAll(' ', '*')}*').join(','));
        } else {
          q = q.ilike('search_text', '%$w%');
        }
      }
    }
    if (f.categoryId != null) q = q.inFilter('category_id', subtreeIds(f.categoryId!));
    if (f.makeId != null) q = q.eq('make_id', f.makeId!);
    if (f.modelId != null) q = q.eq('model_id', f.modelId!);
    if (f.condition != null) q = q.eq('condition', f.condition!);
    if (f.governorate != null) q = q.eq('governorate', f.governorate!);
    final area = f.area?.trim().replaceAll(RegExp(r'[,()%*\\]'), ' ');
    if (area != null && area.isNotEmpty) q = q.ilike('area', '%$area%');
    // Real estate / car details live in the attrs JSON column.
    if (f.purpose != null) q = q.eq('attrs->>purpose', f.purpose!);
    if (f.brand != null) q = q.ilike('attrs->>brand', f.brand!);
    String like(String v) => '%${v.replaceAll(RegExp(r'[%_,()*]'), ' ').trim()}%';
    if ((f.rideFrom ?? '').trim().isNotEmpty) q = q.ilike('attrs->>from', like(f.rideFrom!));
    if ((f.rideTo ?? '').trim().isNotEmpty) q = q.ilike('attrs->>to', like(f.rideTo!));
    if (f.transmission != null) q = q.eq('attrs->>transmission', f.transmission!);
    if (f.fuel != null) q = q.eq('attrs->>fuel', f.fuel!);
    if (f.minRooms != null) q = q.gte('attrs->rooms', f.minRooms!);
    if (f.minAreaM2 != null) q = q.gte('attrs->area_m2', f.minAreaM2!);
    if (f.maxAreaM2 != null) q = q.lte('attrs->area_m2', f.maxAreaM2!);
    if (f.maxKm != null) q = q.lte('attrs->km', f.maxKm!);
    if (f.minPrice != null) q = q.gte('price', f.minPrice!);
    if (f.maxPrice != null) q = q.lte('price', f.maxPrice!);
    if (f.year != null) q = q.lte('year_from', f.year!).gte('year_to', f.year!);

    final from = page * AppConfig.pageSize;
    final to = from + AppConfig.pageSize - 1;
    final rows = switch (f.sort) {
      'price_asc' => await q.order('price', ascending: true).range(from, to),
      'price_desc' => await q.order('price', ascending: false).range(from, to),
      'rating' => await q
          .order('seller(rating_avg)', ascending: false, nullsFirst: false)
          .order('bumped_at', ascending: false)
          .range(from, to),
      _ => await q.order('bumped_at', ascending: false).range(from, to),
    };
    return rows.map(Listing.fromMap).toList();
  }

  static Future<Listing> fetchListing(int id) async {
    // Phone numbers are only readable by logged-in users (enforced in the database too).
    // The FK hint is required: listings ↔ profiles are also linked through
    // `conversations`, which makes a plain `profiles(...)` embed ambiguous.
    const rel = 'profiles!listings_seller_id_fkey';
    const seller = '$rel($_publicProfile, has_phone)';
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

  /// Creates or updates a listing. [photos] are in display order (first = cover):
  /// a String is an already uploaded photo, a Uint8List a new one to upload.
  static Future<int> saveListing({
    int? id,
    required Map<String, dynamic> data,
    required List<Object> photos,
  }) async {
    final uid = myId!;
    int listingId;
    if (id == null) {
      final row = await db.from('listings').insert({...data, 'seller_id': uid}).select('id, status').single();
      lastSavePending = row['status'] == 'pending';
      listingId = row['id'] as int;
    } else {
      await db.from('listings').update(data).eq('id', id);
      listingId = id;
      // Keep existing image records until all replacement uploads succeed.
    }

    final oldImages = id == null ? <Map<String, dynamic>>[] :
        await db.from('listing_images').select('id, url').eq('listing_id', listingId);
    // New photos upload together (in parallel); the order of the list is kept.
    final stamp = DateTime.now().microsecondsSinceEpoch;
    final urls = await Future.wait([
      for (var i = 0; i < photos.length; i++)
        () async {
          final p = photos[i];
          if (p is String) return p;
          final path = '$uid/$listingId/${stamp}_$i.jpg';
          await db.storage.from(AppConfig.imagesBucket).uploadBinary(
                path,
                p as Uint8List,
                fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: false),
              );
          return db.storage.from(AppConfig.imagesBucket).getPublicUrl(path);
        }(),
    ]);
    if (urls.isNotEmpty) {
      await db.from('listing_images').insert([
        for (var i = 0; i < urls.length; i++) {'listing_id': listingId, 'url': urls[i], 'sort_order': i},
      ]);
    }
    // Delete only the previous rows, never the newly inserted rows.
    if (oldImages.isNotEmpty) {
      await db.from('listing_images').delete().inFilter('id', oldImages.map((r) => r['id']).toList());
    }
    return listingId;
  }

  /// Paid "featured" listings that are currently active (optionally inside a category branch).
  static Future<List<Listing>> featuredListings({int? categoryId}) async {
    var q = db
        .from('listings')
        .select(_listingSelect)
        .inFilter('status', const ['active', 'reserved'])
        .gt('featured_until', DateTime.now().toUtc().toIso8601String());
    if (categoryId != null) q = q.inFilter('category_id', subtreeIds(categoryId));
    final rows = await q.order('featured_until', ascending: false).limit(12);
    return rows.map(Listing.fromMap).toList();
  }

  /// Seller asks to feature a listing; the admin gets an email and activates it after payment.
  static Future<void> requestFeature(int listingId, int days) =>
      db.from('feature_requests').insert({'listing_id': listingId, 'days': days});

  /// Short ad video → public link in listing-videos/<user>/.
  static Future<String> uploadListingVideo(Uint8List bytes, String ext) async {
    final type = switch (ext) { 'mov' => 'video/quicktime', 'webm' => 'video/webm', '3gp' => 'video/3gpp', _ => 'video/mp4' };
    final path = '${myId!}/${DateTime.now().microsecondsSinceEpoch}.$ext';
    await db.storage.from('listing-videos').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: type));
    return db.storage.from('listing-videos').getPublicUrl(path);
  }

  static Future<Map<String, dynamic>?> priceInsight(int listingId) async {
    try {
      final r = await db.rpc('price_insight', params: {'p_listing': listingId});
      return r is Map ? r.cast<String, dynamic>() : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> setSoldPrice(int id, num? price) => db.rpc('set_sold_price', params: {'p_listing': id, 'p_price': price});

  static Future<void> setStatus(int id, String status) =>
      db.from('listings').update({'status': status}).eq('id', id);

  static Future<void> deleteListing(Listing l) async {
    // Remove the photo files too, so storage doesn't fill up.
    final prefix = '/${AppConfig.imagesBucket}/';
    final paths = l.images
        .map((u) => u.contains(prefix) ? Uri.decodeFull(u.split(prefix).last) : null)
        .whereType<String>()
        .toList();
    if (paths.isNotEmpty) await _removeFiles(paths);
    await db.from('listings').delete().eq('id', l.id);
  }

  /// Deletes photo files and checks they are really gone (storage answers "ok" even when it
  /// deleted nothing). Anything left is reported; the nightly cleanup removes orphans too.
  static Future<int> _removeFiles(List<String> paths) async {
    try {
      final removed = await db.storage.from(AppConfig.imagesBucket).remove(paths);
      if (removed.length < paths.length) {
        ErrorReports.report('storage: removed ${removed.length} of ${paths.length} files', null);
      }
      return removed.length;
    } catch (e, st) {
      ErrorReports.report(e, st);
      return 0;
    }
  }

  static Future<void> report(int listingId, String reason) => db
      .from('reports')
      .upsert({'listing_id': listingId, 'reporter_id': myId, 'reason': reason},
          onConflict: 'listing_id,reporter_id', ignoreDuplicates: true);

  // ---------- Online stores ----------
  /// The visitor's country (from their connection), asked once per app start. Store searches use it.
  static Future<String?>? _country;
  static Future<String?> visitorCountry() => _country ??= () async {
        try {
          final c = await db.rpc('request_country');
          return c is String && c.length == 2 ? c : null;
        } catch (_) {
          _country = null;
          return null;
        }
      }();

  static const shoppingCountries = ['EG', 'SA', 'AE', 'KW', 'QA', 'US', 'GB', 'DE', 'FR'];
  static Future<String?> shoppingCountryOverride() async {
    final value = (await SharedPreferences.getInstance()).getString('shopping_country');
    return shoppingCountries.contains(value) ? value : null;
  }
  static Future<void> setShoppingCountry(String? value) async {
    final prefs = await SharedPreferences.getInstance();
    if (value != null && shoppingCountries.contains(value)) {
      await prefs.setString('shopping_country', value);
    } else {
      await prefs.remove('shopping_country');
    }
  }
  static Future<String?> shoppingCountry() async =>
      await shoppingCountryOverride() ?? await visitorCountry();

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
        'device': Analytics.deviceId,
        'country': await shoppingCountry(),
        'lang': lang,
      });
      final data = res.data;
      final list = (data is Map ? data['products'] : null) as List? ?? const [];
      return StoreSearchResult(
        list.cast<Map<String, dynamic>>().map(ExternalProduct.fromMap).toList(),
        links: ((data is Map ? data['links'] : null) as List? ?? const [])
            .cast<Map<String, dynamic>>().map(ExternalProduct.fromMap).toList(),
        limited: data is Map && data['limited'] == true,
        userLimit: data is Map && data['limit_reason'] == 'user' ? (data['user_limit'] as num?)?.toInt() : null,
        guest: data is Map && data['limit_reason'] == 'user' && data['guest'] == true,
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
  /// True when the last new ad waits for review (new sellers).
  static bool lastSavePending = false;

  static Future<Profile?> myProfile() async {
    if (myId == null) return null;
    final row = await db.from('profiles').select(_publicProfile).eq('id', myId!).maybeSingle();
    if (row == null) return null;
    // Private settings (phone, admin...) only come through my_account.
    final acc = await _myAccount();
    return Profile.fromMap({...row, ...?acc});
  }

  static Future<Map<String, dynamic>?> _myAccount() async {
    if (myId == null) return null;
    try {
      final r = await db.rpc('my_account');
      return r is Map ? Map<String, dynamic>.from(r) : null;
    } catch (_) {
      return null;
    }
  }

  /// Qetaatak's WhatsApp number for verifying phones (null until the admin sets it).
  static Future<String?> whatsappNumber() async {
    try {
      final row = await db.from('app_config').select('value').eq('key', 'whatsapp').maybeSingle();
      final n = (row?['value'] as Map?)?['number'] as String?;
      return (n == null || n.isEmpty) ? null : n;
    } catch (_) {
      return null;
    }
  }

  /// A 6-digit code the user sends on WhatsApp to confirm their number.
  static Future<String> startPhoneVerification() async => (await db.rpc('start_phone_verification')) as String;

  static Future<void> setWhatsappNumber(String number) => db.rpc('admin_set_whatsapp', params: {'p_number': number});

  /// A seller's phone for WhatsApp / call (logged in only, limited per day).
  static Future<String?> sellerPhone(String userId, {int? listingId}) async {
    final r = await db.rpc('seller_phone', params: {'p_user': userId, if (listingId != null) 'p_listing': listingId});
    final s = r as String?;
    return (s == null || s.isEmpty) ? null : s;
  }

  static Future<void> setMyPhone(String phone) async {
    await db.rpc('set_my_phone', params: {'p_phone': phone});
  }

  static Future<void> updateProfile({String? name, String? phone, String? city}) async {
    await db.from('profiles').update({'name': name, 'city': city}).eq('id', myId!);
    await db.rpc('set_my_phone', params: {'p_phone': phone ?? ''});
  }

  /// Permanently deletes the user's account and everything they posted.
  static Future<void> deleteAccount() async {
    // Remove photo files first (database rows are removed by cascade).
    final prefix = '/${AppConfig.imagesBucket}/';
    final paths = [
      for (final l in await myListings())
        ...l.images.map((u) => u.contains(prefix) ? Uri.decodeFull(u.split(prefix).last) : null).whereType<String>(),
    ];
    if (paths.isNotEmpty) await _removeFiles(paths);
    await db.rpc('delete_my_account');
    await db.auth.signOut();
  }

  static Future<void> setEmailOptOut(bool optOut) =>
      db.from('profiles').update({'email_opt_out': optOut}).eq('id', myId!);

  /// Marks the user as active (used for "we miss you" emails) and stores their language.
  /// The app's language ('ar' / 'en'), set by the shell.
  static String lang = 'ar';

  static Future<void> touchLastSeen(String locale) async {
    lang = locale;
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
    try {
      final row = await db.from('conversations')
          .insert({'listing_id': l.id, 'buyer_id': myId, 'seller_id': l.sellerId})
          .select('id').single();
      return row['id'] as int;
    } on PostgrestException catch (e) {
      if (e.code != '23505') rethrow;
      final row = await db.from('conversations').select('id')
          .eq('listing_id', l.id).eq('buyer_id', myId!).single();
      return row['id'] as int;
    }
  }

  static Future<List<Conversation>> conversations() async {
    final rows = await db
        .from('conversations')
        .select('*, listings(title, listing_images(url, sort_order)), '
            'buyer:profiles!conversations_buyer_id_fkey(id, name, avatar_url, is_store, store_name, store_until), '
            'seller:profiles!conversations_seller_id_fkey(id, name, avatar_url, is_store, store_name, store_until)')
        .order('last_message_at', ascending: false);
    return rows.map(Conversation.fromMap).toList();
  }

  static Future<Conversation> conversation(int id) async {
    final row = await db
        .from('conversations')
        .select('*, listings(title, listing_images(url, sort_order)), '
            'buyer:profiles!conversations_buyer_id_fkey(id, name, avatar_url, is_store, store_name, store_until), '
            'seller:profiles!conversations_seller_id_fkey(id, name, avatar_url, is_store, store_name, store_until)')
        .eq('id', id)
        .single();
    return Conversation.fromMap(row);
  }

  /// Live stream of messages (Supabase Realtime).
  /// Free store (launch): opens at once for 30 days; free for life at 30 products or 15 followers.
  static Future<Map<String, dynamic>> openFreeStore(String name) async =>
      ((await db.rpc('open_free_store', params: {'p_name': name})) as Map).cast<String, dynamic>();

  /// Stores: feature one product 3 days (2 a month). Returns how many are left this month.
  static Future<int> storeFeature(int listingId) async {
    final r = await db.rpc('store_feature', params: {'p_listing': listingId});
    return ((r as Map)['left'] as num?)?.toInt() ?? 0;
  }

  static Future<int> storeBoostsLeft() async => ((await db.rpc('store_boosts_left')) as num?)?.toInt() ?? 0;

  static Future<void> deleteMessage(int id) => db.rpc('delete_message', params: {'p_id': id});

  static Future<void> deleteConversation(int id) => db.rpc('delete_conversation', params: {'p_id': id});

  static Stream<List<Message>> messages(int conversationId) => db
      .from('messages')
      .stream(primaryKey: ['id'])
      .eq('conversation_id', conversationId)
      .order('created_at', ascending: true)
      .map((rows) => rows.map(Message.fromMap).toList());

  static Future<void> sendMessage(int conversationId, String body,
          {String? imageUrl, String? audioUrl, int? audioMs, String? videoUrl}) =>
      db.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': myId,
        'body': body,
        if (imageUrl != null) 'image_url': imageUrl,
        if (audioUrl != null) 'audio_url': audioUrl,
        if (audioMs != null) 'audio_ms': audioMs,
        if (videoUrl != null) 'video_url': videoUrl,
      });

  // ---------- Voice calls ----------
  static Future<String> startCall(String callee, int? listingId, Map<String, dynamic> offer) async =>
      (await db.rpc('start_call', params: {'p_callee': callee, 'p_listing': listingId, 'p_offer': offer})) as String;

  static Future<void> answerCall(String id, Map<String, dynamic> answer) =>
      db.rpc('answer_call', params: {'p_id': id, 'p_answer': answer});

  static Future<void> callConnected(String id) => db.rpc('call_connected', params: {'p_id': id});

  static Future<void> endCall(String id, String status) => db.rpc('end_call', params: {'p_id': id, 'p_status': status});

  static Future<Map<String, dynamic>?> callRow(String id) =>
      db.from('calls').select('id, status, offer, answer, caller_id, callee_id').eq('id', id).maybeSingle();

  static Future<List<Map<String, dynamic>>> callIce(String id) async =>
      List<Map<String, dynamic>>.from(await db.from('call_ice').select('id, sender_id, candidate').eq('call_id', id).order('id'));

  static Future<void> sendIce(String id, Map<String, dynamic> candidate) =>
      db.from('call_ice').insert({'call_id': id, 'candidate': candidate});

  /// Buyer offers a price in a chat (the seller accepts or declines).
  static Future<void> makeOffer(int conversationId, num price, String body) =>
      db.rpc('make_offer', params: {'p_conversation_id': conversationId, 'p_price': price, 'p_body': body});

  static Future<void> respondOffer(int messageId, bool accept, String body) =>
      db.rpc('respond_offer', params: {'p_message_id': messageId, 'p_accept': accept, 'p_body': body});

  /// Counts a call / WhatsApp / chat / share for the seller's stats (never throws).
  static Future<void> logContact(int listingId, String kind) async {
    try {
      await db.rpc('log_contact', params: {'p_listing_id': listingId, 'p_kind': kind});
    } catch (_) {}
  }

  /// The seller's numbers for one ad: views, saves, chats, calls, WhatsApp, shares, bump credits.
  static Future<Map<String, dynamic>> listingStats(int listingId) async =>
      Map<String, dynamic>.from(await db.rpc('listing_stats', params: {'p_listing_id': listingId}) as Map);

  /// Asks for 5 paid bumps (payment instructions arrive in Support).
  static Future<void> requestBumpPack() => db.rpc('request_bump_pack');

  /// Admin adds bump credits after payment. Returns the new total.
  static Future<int> adminGrantBumps(String userId, int n) async =>
      ((await db.rpc('admin_grant_bumps', params: {'p_user': userId, 'p_n': n})) as num).toInt();

  /// Exchange rates: units per 1 USD now and about a day ago.
  static Future<List<Map<String, dynamic>>> fxRates() async =>
      List<Map<String, dynamic>>.from(await db.from('fx_rates').select('code, per_usd, prev_per_usd, updated_at'));

  /// Voice notes and support photos: bucket chat-media, under chat/<conversation>/ or support/<user>/.
  static Future<String> uploadChatMedia(String folder, Uint8List bytes, String contentType, String ext) async {
    final path = '$folder/${myId!}_${DateTime.now().millisecondsSinceEpoch}.$ext';
    await db.storage.from('chat-media').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType));
    // Private bucket: the message keeps the path; the app opens it with a short-lived signed link.
    return path;
  }

  /// Signed links for private chat files (cached ~50 minutes). Full https links (old messages) pass through.
  static final _signed = <String, (String, DateTime)>{};
  static Future<String?> chatMediaUrl(String? value, {bool refresh = false}) async {
    final v = (value ?? '').trim();
    if (v.isEmpty) return null;
    var path = v;
    const pub = '/storage/v1/object/public/chat-media/';
    if (v.startsWith('https://')) {
      final i = v.indexOf(pub);
      if (i < 0) return v;
      path = v.substring(i + pub.length);
    }
    final hit = _signed[path];
    if (!refresh && hit != null && hit.$2.isAfter(DateTime.now())) return hit.$1;
    try {
      // A day-long link (kept 23 h) so long chat sessions don't end up with dead photos / voice notes.
      final url = await db.storage.from('chat-media').createSignedUrl(path, 86400);
      _signed[path] = (url, DateTime.now().add(const Duration(hours: 23)));
      return url;
    } catch (_) {
      return null;
    }
  }

  /// Voice notes left today (2 a day).
  static Future<int> voiceLeft() async => ((await db.rpc('voice_left')) as num?)?.toInt() ?? 0;

  /// Uploads a chat photo (only the two people in the chat can upload there).
  static Future<String> uploadChatPhoto(int conversationId, Uint8List bytes) async {
    final path = 'chat/$conversationId/${myId!}_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await db.storage.from('chat-media').uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return path;
  }

  /// Marks the other person's messages as seen.
  static Future<void> markRead(int conversationId) async {
    try {
      await db.rpc('mark_read', params: {'p_conversation_id': conversationId});
    } catch (_) {}
  }

  /// Friendly message key for a database error (blocked chat, listing limit...).
  static String errorKey(Object e) {
    final t = e.toString();
    if (t.contains('listing_limit')) return 'listingLimit';
    if (t.contains('banned')) return 'bannedMsg';
    if (t.contains('listing_removed')) return 'removedCantEdit';
    if (t.contains('ad_links')) return 'adLinks';
    if (t.contains('reserved_name')) return 'reservedName';
    if (t.contains('bad_words')) return 'badWords';
    if (t.contains('duplicate_listing')) return 'duplicateListing';
    if (t.contains('bump_wait')) return 'bumpWait';
    if (t.contains('offer_closed')) return 'offerClosed';
    if (t.contains('group_full')) return 'groupFull';
    if (t.contains('phone_limit')) return 'phoneLimit';
    if (t.contains('phone_required')) return 'phoneRequired';
    if (t.contains('price_phone')) return 'pricePhone';
    if (t.contains('voice_limit')) return 'voiceLimit';
    if (t.contains('rate_limited')) return 'rateLimited';
    if (t.contains('listings_title_check')) return 'titleLength';
    if (t.contains('admins_only')) return 'adminsOnly';
    if (t.contains('bad_section')) return 'error';
    if (t.contains('bad_media')) return 'error';
    if (t.contains('row-level security') && t.contains('messages')) return 'blockedCantSend';
    return 'error';
  }

  // ---------- Seller page + reviews ----------
  static Future<Profile> sellerProfile(String id) async {
    final row = await db
        .from('profiles')
        .select('$_publicProfile, has_phone')
        .eq('id', id)
        .single();
    return Profile.fromMap(row);
  }

  static Future<List<Listing>> sellerListings(String sellerId) async {
    final rows = await db
        .from('listings')
        .select(_listingSelect)
        .eq('seller_id', sellerId)
        .inFilter('status', const ['active', 'reserved'])
        .order('bumped_at', ascending: false)
        .limit(60);
    return rows.map(Listing.fromMap).toList();
  }

  static Future<List<SellerReview>> sellerReviews(String sellerId) async {
    final rows = await db
        .from('seller_reviews')
        .select('*, reviewer:profiles!seller_reviews_reviewer_id_fkey(name)')
        .eq('seller_id', sellerId)
        .order('created_at', ascending: false)
        .limit(100);
    return rows.map(SellerReview.fromMap).toList();
  }

  /// Buyers can rate a seller after chatting with them.
  static Future<bool> canReview(String sellerId) async {
    if (myId == null || myId == sellerId) return false;
    final row = await db
        .from('conversations')
        .select('id')
        .eq('buyer_id', myId!)
        .eq('seller_id', sellerId)
        .limit(1)
        .maybeSingle();
    return row != null;
  }

  static Future<void> saveReview(String sellerId, int rating, String? comment) => db.from('seller_reviews').upsert({
        'seller_id': sellerId,
        'reviewer_id': myId,
        'rating': rating,
        'comment': (comment ?? '').trim().isEmpty ? null : comment!.trim(),
      }, onConflict: 'seller_id,reviewer_id');

  // ---------- Block + report users ----------
  static Future<bool> isBlocked(String userId) async {
    final row = await db.from('user_blocks').select('blocked_id').eq('blocker_id', myId!).eq('blocked_id', userId).maybeSingle();
    return row != null;
  }

  static Future<void> setBlocked(String userId, bool blocked) async {
    if (blocked) {
      await db.from('user_blocks').upsert({'blocker_id': myId, 'blocked_id': userId});
    } else {
      await db.from('user_blocks').delete().eq('blocker_id', myId!).eq('blocked_id', userId);
    }
  }

  static Future<void> reportUser(String userId, String reason) =>
      db.from('user_reports').insert({'reported_id': userId, 'reason': reason});

  // ---------- Store packages ----------
  static Future<void> requestStore(String storeName, int months, {String? phone, Map<String, String>? answers}) =>
      db.from('store_requests').insert({'store_name': storeName.trim(), 'months': months,
        if (phone != null) 'phone': phone.trim(), if (answers != null) 'answers': answers});

  static Future<String?> pendingStoreRequest() async {
    if (myId == null) return null;
    final row = await db
        .from('store_requests')
        .select('status')
        .eq('user_id', myId!)
        .eq('status', 'pending')
        .limit(1)
        .maybeSingle();
    return row?['status'] as String?;
  }

  static Future<void> updateStoreInfo(String name, String bio) => db
      .from('profiles')
      .update({'store_name': name.trim(), 'store_bio': bio.trim().isEmpty ? null : bio.trim()}).eq('id', myId!);

  static Future<void> updateStorePage(Map<String, String> links, String address, double? lat, double? lng) =>
      db.rpc('update_store_page', params: {'p_links': links, 'p_address': address, 'p_lat': lat, 'p_lng': lng});

  // ---------- Push notifications ----------
  static Future<void> registerDevice(String token) => db.rpc('register_device', params: {
        'p_token': token,
        'p_platform': !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android',
      });

  /// iPhone: the Apple VoIP token that lets a call ring while the app is closed.
  static Future<void> registerVoip(String token) => db.rpc('register_voip', params: {'p_token': token});

  static Future<void> unregisterDevice(String token) => db.rpc('unregister_device', params: {'p_token': token});

  // ---------- Admin (the database checks is_admin on every call) ----------
  static Future<Map<String, dynamic>> adminInsights() async =>
      ((await db.rpc('admin_insights')) as Map).cast<String, dynamic>();

  static Future<Map<String, dynamic>> adminStats() async {
    final stats = ((await db.rpc('admin_stats')) as Map).cast<String, dynamic>();
    try {
      final quality = ((await db.rpc('admin_search_quality')) as Map).cast<String, dynamic>();
      return {...stats, ...quality};
    } catch (_) {
      return stats;
    }
  }

  static Future<void> trackAutoDealClick(int id) async {
    if (myId == null || id <= 0) return;
    try {
      await db.rpc('track_auto_deal_click', params: {'p_product': id});
    } catch (_) {} // Analytics must never block opening a store.
  }

  static Future<Map<String, dynamic>> myStoreMetrics() async =>
      ((await db.rpc('my_store_metrics')) as Map).cast<String, dynamic>();

  static Future<Map<String, dynamic>> adminRevenue() async =>
      ((await db.rpc('admin_revenue')) as Map).cast<String, dynamic>();

  static Future<void> adminRecordRevenue(String kind, num amount, String reference) =>
      db.rpc('admin_record_revenue', params: {'p_kind': kind, 'p_amount': amount, 'p_reference': reference});

  static Future<void> adminVoidRevenue(int id) => db.rpc('admin_void_revenue', params: {'p_id': id});

  static Future<Map<String, dynamic>> adminAutoDeals() async =>
      ((await db.rpc('admin_auto_deals')) as Map).cast<String, dynamic>();

  static Future<void> adminToggleDealSource(String id, bool enabled) =>
      db.rpc('admin_toggle_deal_source', params: {'p_id': id, 'p_enabled': enabled});

  static Future<List<Map<String, dynamic>>> adminRequests() async =>
      ((await db.rpc('admin_requests')) as List).cast<Map<String, dynamic>>();

  static Future<String> adminActivate(String kind, int id) async =>
      '${await db.rpc('admin_activate', params: {'p_kind': kind, 'p_id': id})}';

  static Future<void> adminReject(String kind, int id) =>
      db.rpc('admin_reject', params: {'p_kind': kind, 'p_id': id});

  static Future<List<Map<String, dynamic>>> adminReports() async =>
      ((await db.rpc('admin_reports')) as List).cast<Map<String, dynamic>>();

  static Future<void> adminDismissReport(String kind, int id) =>
      db.rpc('admin_dismiss_report', params: {'p_kind': kind, 'p_id': id});

  static Future<void> adminDeleteListing(int listingId) =>
      db.rpc('admin_delete_listing', params: {'p_listing_id': listingId});

  /// "Move your ad here": {url} or {image: base64}. Throws the server's error code (limit, page_blocked…).
  static Future<Map<String, dynamic>> importListing(Map<String, dynamic> body) async {
    // Phones read the ad page themselves (many sites block servers, not phones); the web can't (CORS).
    final url = body['url'];
    if (!kIsWeb && url is String && body['html'] == null) {
      try {
        final res = await http.get(Uri.parse(url), headers: {
          'user-agent': 'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36',
          'accept-language': 'ar,en;q=0.8',
          'accept': 'text/html',
        }).timeout(const Duration(seconds: 12));
        if (res.statusCode == 200 && res.body.length > 500) {
          body = {...body, 'html': res.body.length > 1500000 ? res.body.substring(0, 1500000) : res.body};
        }
      } catch (_) {
        // The server tries the link itself.
      }
    }
    try {
      final r = await db.functions.invoke('import-listing', body: body).timeout(const Duration(seconds: 90));
      return ((r.data as Map?) ?? const {}).cast<String, dynamic>();
    } on FunctionException catch (e) {
      final d = e.details;
      throw (d is Map ? '${d['error'] ?? 'server'}' : 'server');
    } on TimeoutException {
      throw 'timeout';
    }
  }

  /// Excel bulk upload. dryRun → what would be posted + row problems; otherwise posts the good rows.
  static Future<Map<String, dynamic>> bulkListings(String fileBase64, {bool dryRun = false}) async {
    try {
      final r = await db.functions
          .invoke('bulk-listings', body: {'file': fileBase64, 'dry_run': dryRun})
          .timeout(const Duration(seconds: 150));
      return ((r.data as Map?) ?? const {}).cast<String, dynamic>();
    } on FunctionException catch (e) {
      final d = e.details;
      throw (d is Map ? '${d['error'] ?? 'server'}' : 'server');
    } on TimeoutException {
      throw 'timeout';
    }
  }

  static Future<Map<String, dynamic>> adminUserOverview(String userId) async =>
      ((await db.rpc('admin_user_overview', params: {'p_user': userId})) as Map).cast<String, dynamic>();

  static Future<void> adminSetLimits(String userId,
          {int? phone, int? voice, int? searches, int? imports, int? bulk, String? note}) =>
      db.rpc('admin_set_limits', params: {
        'p_user': userId, 'p_phone': phone, 'p_voice': voice, 'p_searches': searches,
        'p_imports': imports, 'p_bulk': bulk, 'p_note': note,
      });

  static Future<List<Map<String, dynamic>>> adminFindUsers(String query) async =>
      ((await db.rpc('admin_find_users', params: {'p_query': query.trim()})) as List).cast<Map<String, dynamic>>();

  // ---------- Official chat with "قطعتك" ----------
  static Future<List<Map<String, dynamic>>> supportThread() async =>
      ((await db.from('support_messages').select().eq('user_id', myId!).order('created_at', ascending: true).order('id', ascending: true)) as List)
          .cast<Map<String, dynamic>>();
  static Future<void> supportSend(String body, {String? imageUrl, String? audioUrl, int? audioMs}) => db.rpc('support_send', params: {
        'p_body': body,
        if (imageUrl != null) 'p_image': imageUrl,
        if (audioUrl != null) 'p_audio': audioUrl,
        if (audioMs != null) 'p_audio_ms': audioMs,
      });
  static Future<void> supportMarkRead() => db.rpc('support_mark_read');
  static Future<int> supportUnread() async => ((await db.rpc('support_unread')) as num?)?.toInt() ?? 0;
  static Future<List<Map<String, dynamic>>> adminSupportThread(String userId) async =>
      ((await db.rpc('admin_support_thread', params: {'p_user': userId})) as List).cast<Map<String, dynamic>>();
  static Future<void> adminSupportSend(String userId, String body, {String? imageUrl, String? audioUrl, int? audioMs}) =>
      db.rpc('admin_support_send', params: {
        'p_user': userId,
        'p_body': body,
        if (imageUrl != null) 'p_image': imageUrl,
        if (audioUrl != null) 'p_audio': audioUrl,
        if (audioMs != null) 'p_audio_ms': audioMs,
      });
  static Future<Map<String, dynamic>> adminUserBrief(String userId) async =>
      Map<String, dynamic>.from(((await db.rpc('admin_user_brief', params: {'p_user': userId})) as Map?) ?? const {});
  static Future<List<Map<String, dynamic>>> adminSupportInbox() async =>
      ((await db.rpc('admin_support_inbox')) as List).cast<Map<String, dynamic>>();

  // ---------- Points and rewards ----------
  static final Map<String, Future<int>> _pointsCache = {};
  static Future<int> publicPoints(String userId) => _pointsCache.putIfAbsent(userId, () async {
        try {
          return ((await db.rpc('public_points', params: {'p_user': userId})) as num?)?.toInt() ?? 0;
        } catch (_) {
          _pointsCache.remove(userId);
          return 0;
        }
      });
  static Future<void> adminSendWeeklyReport() => db.rpc('admin_send_weekly_report');
  static Future<Map<String, dynamic>> myPoints() async => Map<String, dynamic>.from((await db.rpc('my_points')) as Map);
  /// Store address qetaatak.com/store/<slug> (empty clears it). Returns the saved slug.
  static Future<String?> setStoreSlug(String slug) async =>
      (await db.rpc('set_store_slug', params: {'p_slug': slug.trim()})) as String?;
  static Future<String?> sellerIdBySlug(String slug) async {
    final r = await db.from('profiles').select('id').eq('store_slug', slug.toLowerCase()).maybeSingle();
    return r?['id'] as String?;
  }

  static Future<bool> claimFollow(String platform) async =>
      (await db.rpc('claim_follow', params: {'p_platform': platform})) == true;
  static Future<void> claimReward(String reward) => db.rpc('claim_reward', params: {'p_reward': reward});
  static Future<int> adminSendWelcomeAll() async => ((await db.rpc('admin_send_welcome_all')) as num).toInt();

  // ---------- Invite codes ----------
  static Future<Map<String, dynamic>> myInvites() async =>
      Map<String, dynamic>.from((await db.rpc('my_invites')) as Map);
  static Future<String?> applyInviteCode(String code) async =>
      (await db.rpc('apply_invite_code', params: {'p_code': code.trim()})) as String?;

  static Future<void> adminSetFlag(String userId, String flag, bool value) =>
      db.rpc('admin_set_flag', params: {'p_user': userId, 'p_flag': flag, 'p_value': value});

  // ---------- Listing page extras ----------
  /// Other listings from the same category (then the parent category), newest first.
  static Future<List<Listing>> similarListings(Listing l) async {
    if (l.categoryId == null) return const [];
    Future<List<Listing>> inCats(List<int> ids) async {
      final rows = await db
          .from('listings')
          .select(_listingSelect)
          .inFilter('status', const ['active', 'reserved'])
          .inFilter('category_id', ids)
          .neq('id', l.id)
          .order('created_at', ascending: false)
          .limit(10);
      return rows.map(Listing.fromMap).toList();
    }

    var out = await inCats([l.categoryId!]);
    final parent = category(l.categoryId)?.parentId;
    if (out.length < 4 && parent != null) {
      final more = await inCats(subtreeIds(parent));
      out = [...out, ...more.where((m) => !out.any((o) => o.id == m.id))].take(10).toList();
    }
    return out;
  }

  /// Counts a view and remembers it for "suggested for you".
  static Future<void> trackView(int listingId) async {
    try {
      await db.rpc('track_view', params: {'p_listing_id': listingId});
    } catch (_) {}
  }

  static Future<void> trackSearch(String? query, int? categoryId) async {
    try {
      await db.rpc('log_search',
          params: {'p_device': Analytics.deviceId, 'p_query': query ?? '', 'p_category_id': categoryId});
    } catch (_) {
      // Older database without log_search.
      if (myId == null) return;
      try {
        await db.rpc('track_search', params: {'p_query': query ?? '', 'p_category_id': categoryId});
      } catch (_) {}
    }
  }

  /// New listings in the categories this user looked at recently.
  static Future<List<Listing>> suggestedForYou() async {
    if (myId == null) return const [];
    final views = await db
        .from('listing_views')
        .select('listing_id, category_id')
        .eq('user_id', myId!)
        .order('viewed_at', ascending: false)
        .limit(40);
    if (views.isEmpty) return const [];
    final counts = <int, int>{};
    final seen = <int>{};
    for (final v in views) {
      seen.add(v['listing_id'] as int);
      final c = v['category_id'] as int?;
      if (c != null) counts[c] = (counts[c] ?? 0) + 1;
    }
    final top = (counts.entries.toList()..sort((a, b) => b.value.compareTo(a.value))).take(3).map((e) => e.key).toList();
    if (top.isEmpty) return const [];
    final rows = await db
        .from('listings')
        .select(_listingSelect)
        .eq('status', 'active')
        .inFilter('category_id', top)
        .neq('seller_id', myId!)
        .order('created_at', ascending: false)
        .limit(30);
    return rows.map(Listing.fromMap).where((l) => !seen.contains(l.id)).take(12).toList();
  }

  static Future<SellerStats> sellerStats(String sellerId) async =>
      SellerStats.fromMap(((await db.rpc('seller_stats', params: {'p_seller': sellerId})) as Map).cast<String, dynamic>());

  static Future<void> setDailyTips(bool on) => db.from('profiles').update({'daily_tips': on}).eq('id', myId!);

  static Future<bool> dailyTipsOn() async {
    if (myId == null) return false;
    final acc = await _myAccount();
    return (acc?['daily_tips'] as bool?) ?? true;
  }

  /// Uploads a profile photo (shown on the seller page and in chats).
  static Future<String> uploadAvatar(Uint8List bytes) async {
    final path = '${myId!}/avatar_${DateTime.now().millisecondsSinceEpoch}.jpg';
    await db.storage.from(AppConfig.imagesBucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true),
        );
    final url = db.storage.from(AppConfig.imagesBucket).getPublicUrl(path);
    await db.from('profiles').update({'avatar_url': url}).eq('id', myId!);
    return url;
  }

  // ---------- Jobs from job sites ----------
  static Future<({List<ExternalJob> jobs, bool limited})> searchJobs(String query, {bool live = false}) async {
    final res = await db.functions.invoke('global-search', body: {'q': query, 'kind': 'jobs', 'live': live});
    final data = (res.data as Map).cast<String, dynamic>();
    final jobs = ((data['jobs'] as List?) ?? const []).cast<Map<String, dynamic>>().map(ExternalJob.fromMap).toList();
    return (jobs: jobs, limited: data['limited'] == true);
  }

  // ---------- More admin tools ----------
  static Future<void> adminRemoveListing(int listingId, String reason) =>
      db.rpc('admin_remove_listing', params: {'p_listing_id': listingId, 'p_reason': reason});

  static Future<void> adminRestoreListing(int listingId) =>
      db.rpc('admin_restore_listing', params: {'p_listing_id': listingId});

  static Future<void> adminFeatureListing(int listingId, int days) =>
      db.rpc('admin_feature_listing', params: {'p_listing_id': listingId, 'p_days': days});

  static Future<List<Map<String, dynamic>>> adminDaily([int days = 14]) async =>
      ((await db.rpc('admin_daily', params: {'p_days': days})) as List).cast<Map<String, dynamic>>();

  static Future<Map<String, int>> updateConfig() async {
    final row = await db.from('app_config').select('value').eq('key', 'update').maybeSingle();
    final v = (row?['value'] as Map?) ?? const {};
    return {
      'min': (v['min_build'] as num?)?.toInt() ?? 0,
      'latest': (v['latest_build'] as num?)?.toInt() ?? 0,
    };
  }

  static Future<void> setUpdateConfig(int min, int latest) =>
      db.rpc('admin_set_update', params: {'p_min_build': min, 'p_latest_build': latest});

  static Future<List<Map<String, dynamic>>> adminPending() async =>
      ((await db.rpc('admin_pending_listings')) as List).cast<Map<String, dynamic>>();

  static Future<void> adminApprove(int id, {bool trust = false}) =>
      db.rpc('admin_approve_listing', params: {'p_id': id, 'p_trust': trust});

  static Future<List<Map<String, dynamic>>> adminTopSearches([int days = 1]) async {
    try {
      return ((await db.rpc('admin_top_searches', params: {'p_days': days})) as List).cast<Map<String, dynamic>>();
    } catch (_) {
      return const [];
    }
  }

  static Future<List<Map<String, dynamic>>> adminTopCategories() async =>
      ((await db.rpc('admin_top_categories')) as List).cast<Map<String, dynamic>>();

  static Future<List<Map<String, dynamic>>> adminListings(String query, String status) async =>
      ((await db.rpc('admin_listings', params: {'p_query': query.trim(), 'p_status': status})) as List)
          .cast<Map<String, dynamic>>();

  static Future<bool> amAdmin() async {
    if (myId == null) return false;
    try {
      final acc = await _myAccount();
      return (acc?['is_admin'] as bool?) ?? false;
    } catch (_) {
      return false;
    }
  }

  // ---------- Bump (move to the top) ----------
  /// Returns when the next free bump is allowed. Throws 'bump_wait:<time>' if it's too early.
  static Future<DateTime> bump(int listingId) async =>
      DateTime.parse('${await db.rpc('bump_listing', params: {'p_listing_id': listingId})}');

  /// When the listing can be bumped again, from a 'bump_wait:<time>' error.
  static DateTime? bumpWaitUntil(Object e) {
    final m = RegExp(r'bump_wait:([0-9T:\-]+Z)').firstMatch(e.toString());
    return m == null ? null : DateTime.tryParse(m.group(1)!);
  }

  // ---------- Recently viewed ----------
  static Future<List<Listing>> recentlyViewed() async {
    if (myId == null) return const [];
    final rows = await db
        .from('listing_views')
        .select('viewed_at, listings($_listingSelect)')
        .eq('user_id', myId!)
        .order('viewed_at', ascending: false)
        .limit(15);
    return rows
        .map((r) => r['listings'])
        .whereType<Map<String, dynamic>>()
        .map(Listing.fromMap)
        .where((l) => l.status == 'active' || l.status == 'reserved')
        .toList();
  }

  // ---------- Game leaderboards ----------
  static Future<void> submitScore(String game, int score, {bool lowerIsBetter = false}) async {
    try {
      if (myId == null) return;
      await db.rpc('submit_score', params: {'p_game': game, 'p_score': score, 'p_lower_is_better': lowerIsBetter});
    } catch (_) {}
  }

  /// Points for a browser game result saved to the account (1 per game, 5 games a day; see supabase/080_game_points.sql).
  /// Returns the points added now (0 when today's limit is reached), or null when it failed.
  static Future<int?> claimGamePoints(String game) async {
    try {
      if (myId == null) return null;
      final r = await db.rpc('claim_game_points', params: {'p_game': game});
      return ((r as Map)['added'] as num?)?.toInt();
    } catch (_) {
      return null;
    }
  }

  /// This account's saved best score for a game (null when not logged in / never played).
  static Future<int?> myScore(String game) async {
    try {
      if (myId == null) return null;
      final row = await db.from('game_scores').select('score').eq('user_id', myId!).eq('game', game).maybeSingle();
      return row?['score'] as int?;
    } catch (_) {
      return null;
    }
  }

  static Future<List<Map<String, dynamic>>> leaderboard(String game, {bool lowerIsBetter = false}) async =>
      ((await db.rpc('leaderboard', params: {'p_game': game, 'p_lower_is_better': lowerIsBetter})) as List)
          .cast<Map<String, dynamic>>();

  // ---------- Admin: errors, blocked words, broadcast ----------
  static Future<List<Map<String, dynamic>>> adminErrors() async =>
      ((await db.rpc('admin_errors')) as List).cast<Map<String, dynamic>>();

  static Future<List<String>> adminBlockedWords({String add = '', String remove = ''}) async =>
      ((await db.rpc('admin_blocked_words', params: {'p_add': add, 'p_remove': remove})) as List)
          .map((e) => e is Map ? '${e.values.first}' : '$e')
          .toList();

  static Future<void> adminBroadcast(String title, String body, {int? categoryId}) =>
      db.rpc('admin_announce', params: {'p_title': title, 'p_body': body, 'p_category_id': categoryId});

  // ---------- Notifications center (bell tab) ----------
  static Future<List<Map<String, dynamic>>> notifications() async => ((await db
          .from('notifications')
          .select()
          .eq('user_id', myId!)
          .order('created_at', ascending: false)
          .limit(100)) as List)
      .cast<Map<String, dynamic>>();
  static Future<int> notificationsUnread() async => ((await db.rpc('notifications_unread')) as num?)?.toInt() ?? 0;
  static Future<void> notificationsMarkRead([int? id]) => db.rpc('notifications_mark_read', params: {'p_id': id});

  // ---------- My garage ----------
  static Future<List<UserCar>> myCars() async {
    if (myId == null) return const [];
    final rows = await db.from('user_cars').select().eq('user_id', myId!).order('created_at', ascending: true);
    return rows.map(UserCar.fromMap).toList();
  }

  static Future<void> addCar(int makeId, int? modelId, int? year) =>
      db.from('user_cars').insert({'user_id': myId, 'make_id': makeId, 'model_id': modelId, 'year': year});

  static Future<void> removeCar(int id) => db.from('user_cars').delete().eq('id', id);

  /// Listings that fit the cars in my garage.
  static Future<List<Listing>> partsForMyCars() async {
    if (myId == null) return const [];
    final rows = await db.rpc('parts_for_my_cars', params: {'p_limit': 30}).select(_listingSelect);
    return (rows as List).cast<Map<String, dynamic>>().map(Listing.fromMap).toList();
  }

  // ---------- Follow sellers ----------
  static Future<bool> isFollowing(String sellerId) async {
    if (myId == null) return false;
    final row =
        await db.from('follows').select('seller_id').eq('follower_id', myId!).eq('seller_id', sellerId).maybeSingle();
    return row != null;
  }

  static Future<void> setFollowing(String sellerId, bool follow) async {
    if (follow) {
      await db.from('follows').upsert({'follower_id': myId, 'seller_id': sellerId});
    } else {
      await db.from('follows').delete().eq('follower_id', myId!).eq('seller_id', sellerId);
    }
  }

  /// Does [userId] follow me? (both following = friends)
  static Future<bool> followsMe(String userId) async => (await db.rpc('follows_me', params: {'p_user': userId})) == true;

  static Future<List<Profile>> following() async {
    if (myId == null) return const [];
    final rows = await db
        .from('follows')
        .select('seller:profiles!follows_seller_id_fkey($_publicProfile)')
        .eq('follower_id', myId!)
        .order('created_at', ascending: false);
    return rows.map((r) => r['seller']).whereType<Map<String, dynamic>>().map(Profile.fromMap).toList();
  }

  /// Newest listings anyone posted, from every category (home "Latest offers").
  static Future<List<Listing>> latestListings() async {
    final rows = await db
        .from('listings')
        .select(_listingSelect)
        .inFilter('status', const ['active', 'reserved'])
        .order('created_at', ascending: false)
        .limit(20);
    return rows.map(Listing.fromMap).toList();
  }

  // ---------- Home banners ----------
  static List<HomeBanner>? _bannerCache;
  static DateTime? _bannerCacheAt;

  /// [inner]: banners for inner pages (every inner page, plus those for [categoryId]'s section).
  static Future<List<HomeBanner>> banners({bool all = false, bool inner = false, int? categoryId}) async {
    List<HomeBanner> list;
    if (!all && _bannerCache != null && DateTime.now().difference(_bannerCacheAt!) < const Duration(minutes: 5)) {
      list = _bannerCache!;
    } else {
      var q = db.from('banners').select();
      if (!all) q = q.eq('active', true);
      final rows = await q.order('sort', ascending: true).order('created_at', ascending: false);
      final now = DateTime.now();
      list = rows
          .map(HomeBanner.fromMap)
          .where((b) => all || ((b.startsAt == null || !b.startsAt!.isAfter(now)) && (b.endsAt == null || b.endsAt!.isAfter(now))))
          .toList();
      if (!all) {
        _bannerCache = list;
        _bannerCacheAt = DateTime.now();
      }
    }
    if (all) return list;
    if (!inner) return list.where((b) => b.placement == 'home' || b.placement == 'everywhere').toList();
    final path = pathOf(categoryId).map((c) => c.id).toSet();
    return list
        .where((b) =>
            b.placement == 'inner' ||
            b.placement == 'everywhere' ||
            (b.placement == 'section' && b.categoryId != null && path.contains(b.categoryId)))
        .toList();
  }

  static Future<void> bannerEvent(int id, {bool click = false}) async {
    try {
      await db.rpc('banner_event', params: {'p_id': id, 'p_click': click});
    } catch (_) {}
  }

  static Future<String> uploadBannerImage(Uint8List bytes) async {
    final path = 'banners/${DateTime.now().millisecondsSinceEpoch}.jpg';
    await db.storage.from(AppConfig.imagesBucket).uploadBinary(
          path,
          bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg'),
        );
    return db.storage.from(AppConfig.imagesBucket).getPublicUrl(path);
  }

  static Future<void> saveBanner(int? id, Map<String, dynamic> data) async {
    _bannerCache = null;
    if (id == null) {
      await db.from('banners').insert(data);
    } else {
      await db.from('banners').update(data).eq('id', id);
    }
  }

  static Future<void> deleteBanner(int id) => db.from('banners').delete().eq('id', id);

  // ---------- AI listing helper + price hint ----------
  /// Sends one photo to the AI. Throws a short code: not_configured / limit / login / no_item / ai_failed.
  static Future<AiSuggestion> aiSuggest(Uint8List jpeg, String lang) async {
    final FunctionResponse res;
    try {
      res = await db.functions
          .invoke('ai-listing', body: {'image': base64Encode(jpeg), 'lang': lang})
          .timeout(const Duration(seconds: 70), onTimeout: () => throw 'ai_failed');
    } on FunctionException catch (e) {
      final d = e.details;
      throw (d is Map && d['error'] != null) ? '${d['error']}' : 'ai_failed';
    }
    final d = (res.data as Map).cast<String, dynamic>();
    if (d['error'] != null) throw '${d['error']}';
    return AiSuggestion(
      '${d['title'] ?? ''}',
      '${d['description'] ?? ''}',
      d['condition'] == 'new' ? 'new' : 'used',
      d['category_id'] as int?,
      (d['price_low'] as num?)?.toInt(),
      (d['price_high'] as num?)?.toInt(),
    );
  }

  /// Typical prices of similar listings: (count, low, mid, high) or null.
  static Future<({int count, num low, num mid, num high})?> priceHint(int categoryId, String title) async {
    try {
      final r = await db.rpc('price_hint', params: {'p_category_id': categoryId, 'p_title': title});
      if (r == null) return null;
      final m = (r as Map).cast<String, dynamic>();
      return (count: (m['count'] as num).toInt(), low: m['low'] as num, mid: m['mid'] as num, high: m['high'] as num);
    } catch (_) {
      return null;
    }
  }

  // ---------- Coupons + store offers ----------
  /// The daily deals posts (admin only), newest first: (day, text).
  static Future<List<(String, String)>> channelPosts() async {
    final rows = await db.rpc('admin_channel_posts') as List;
    return rows.map<(String, String)>((r) => ('${r['day']}', r['text_ar'] as String)).toList();
  }

  /// Daily prices of a store product (oldest first), for the price chart.
  static Future<List<(DateTime, num)>> priceHistory(int productId) async {
    final rows = await db.from('external_price_history').select('day, price')
        .eq('product_id', productId).order('day', ascending: true).limit(400);
    return rows.map<(DateTime, num)>((r) => (DateTime.parse(r['day'] as String), r['price'] as num)).toList();
  }

  /// The country whose coupons show first (Egypt when unknown).
  static Future<String> couponCountry() async => (await shoppingCountry()) ?? 'EG';

  /// Ask the server to refresh a section from its sources (news_pull / deals_pull / jobs_pull).
  /// Each section refreshes at most once per cooldown; otherwise this is a cheap no-op.
  static Future<void> pullFresh(String kind) async {
    try {
      await db.functions.invoke('global-search', body: {'kind': kind});
    } catch (_) {}
  }

  // ---------- قطعتك الإخبارية ----------
  /// News exists for Egypt, Saudi Arabia and the UAE; others see Egypt.
  static Future<String> newsCountry() async {
    final c = await couponCountry();
    return const {'EG', 'SA', 'AE'}.contains(c) ? c : 'EG';
  }

  static String currencyOf(String country) =>
      const {'EG': 'EGP', 'SA': 'SAR', 'AE': 'AED', 'KW': 'KWD', 'QA': 'QAR'}[country] ?? 'USD';

  /// Headlines: the visitor's own country first (2 local, then 1 Arab/world), newest first in each.
  static Future<List<Map<String, dynamic>>> news(String country, String topic, {int limit = 40}) async {
    Future<List<Map<String, dynamic>>> load(String cc) async => List<Map<String, dynamic>>.from(await db
        .from('news_items')
        .select('title, source, url, published_at')
        .eq('country', cc)
        .eq('topic', topic)
        .order('published_at', ascending: false, nullsFirst: false)
        .limit(limit));
    final r = await Future.wait([load(country), load('ALL')]);
    final local = r[0], world = r[1], out = <Map<String, dynamic>>[], seen = <String>{};
    var i = 0, j = 0;
    while (out.length < limit && (i < local.length || j < world.length)) {
      for (var k = 0; k < 2 && i < local.length; k++) {
        if (seen.add('${local[i]['title']}')) out.add(local[i]);
        i++;
      }
      if (j < world.length) {
        if (seen.add('${world[j]['title']}')) out.add(world[j]);
        j++;
      }
    }
    return out;
  }

  static Future<List<Map<String, dynamic>>> goldPrices() async =>
      List<Map<String, dynamic>>.from(await db.from('gold_prices').select('currency, ounce, k24, k21, k18, change_pct, updated_at'));

  /// [everywhere]: every country's codes (the coupons page splits them into "your country" and "other countries").
  static Future<List<Coupon>> coupons({bool all = false, bool everywhere = false}) async {
    final query = db.from('coupons').select();
    final rows = all
        ? await query.order('sort', ascending: true).order('created_at', ascending: false)
        : await query.order('created_at', ascending: false).order('id', ascending: false);
    final now = DateTime.now();
    // Unspecified or worldwide coupons belong to the other-countries tab,
    // not to the visitor's confirmed-country rail.
    final cc = all || everywhere ? null : await couponCountry();
    return rows
        .map(Coupon.fromMap)
        .where((c) => cc == null || c.worksIn(cc))
        .where((c) => all || (c.active && (c.expiresAt == null || c.expiresAt!.isAfter(now))))
        .toList();
  }

  static Future<void> couponUsed(int id) async {
    try {
      await db.rpc('coupon_used', params: {'p_id': id});
    } catch (_) {}
  }

  static Future<void> saveCoupon(int? id, Map<String, dynamic> data) async {
    if (id == null) {
      await db.from('coupons').insert(data);
    } else {
      await db.from('coupons').update(data).eq('id', id);
    }
  }

  static Future<void> deleteCoupon(int id) => db.from('coupons').delete().eq('id', id);

  // Home discovery reads saved data only; no automatic paid searches.
  static Future<List<String>> homeTrendingSearches() async {
    final rows = await db.rpc('home_trending_searches', params: {'p_lang': lang}) as List;
    return rows.map((v) => v as String).toList();
  }

  static Future<List<ExternalProduct>> homePriceDrops() async {
    const currencies = {'EG':'EGP','SA':'SAR','AE':'AED','KW':'KWD','QA':'QAR','US':'USD','GB':'GBP','DE':'EUR','FR':'EUR'};
    final currency = currencies[await shoppingCountry() ?? 'EG'];
    if (currency == null) return [];
    final rows = await db.rpc('home_price_drops', params: {'p_currency': currency}) as List;
    return rows.cast<Map<String, dynamic>>().map(ExternalProduct.fromMap).toList();
  }

  static Future<bool> isWatchingStorePrice(int id) async {
    if (myId == null) return false;
    return await db.from('external_price_watches').select('product_id').eq('user_id', myId!)
      .eq('product_id', id).maybeSingle() != null;
  }

  static Future<void> setStorePriceWatch(int id, bool enabled) async {
    await db.rpc('set_external_price_watch', params: {'p_product': id, 'p_enabled': enabled});
  }

  static Future<List<ExternalProduct>> watchedStorePrices() async {
    if (myId == null) return [];
    final rows = await db.from('external_price_watches').select('external_products(*)')
      .eq('user_id', myId!).order('created_at', ascending: false);
    return rows.map((r) => r['external_products']).whereType<Map<String,dynamic>>()
      .map(ExternalProduct.fromMap).toList();
  }

  /// Offers from Waffarha / supermarkets (saved results; live=true searches again, max once every 3 days).
  static Future<List<ExternalProduct>> storeDeals(String query, {bool live = false}) async =>
      (await storeDealsSplit(query, live: live)).$1;

  /// Store offers for the visitor's country, and the offers sheet's deals for other countries.
  static Future<(List<ExternalProduct>, List<ExternalProduct>)> storeDealsSplit(String query, {bool live = false}) async {
    final res = await db.functions
        .invoke('global-search', body: {'q': query, 'kind': 'deals', 'country': await couponCountry(), 'live': live, 'device': Analytics.deviceId});
    final data = (res.data as Map).cast<String, dynamic>();
    List<ExternalProduct> read(String k) =>
        ((data[k] as List?) ?? const []).cast<Map<String, dynamic>>().map(ExternalProduct.fromMap).toList();
    return (read('products'), read('others'));
  }

  /// Saved store items at or under [max] pounds, from every section (no paid search).
  static Future<List<ExternalProduct>> storeUnder(int max, {int page = 0}) async {
    final res = await db.functions.invoke('global-search', body: {'kind': 'under', 'max': max, 'page': page});
    final data = (res.data as Map).cast<String, dynamic>();
    return ((data['products'] as List?) ?? const []).cast<Map<String, dynamic>>().map(ExternalProduct.fromMap).toList();
  }

  /// YouTube explanations and online courses for a subject (saved results; live=true searches again).
  static Future<({List<ExternalProduct> items, bool limited})> webLessons(String query, {bool live = false}) async {
    final res = await db.functions
        .invoke('global-search', body: {'q': query, 'kind': 'lessons', 'live': live, 'device': Analytics.deviceId});
    final data = (res.data as Map).cast<String, dynamic>();
    final items = ((data['products'] as List?) ?? const []).cast<Map<String, dynamic>>().map(ExternalProduct.fromMap).toList();
    return (items: items, limited: data['limited'] == true);
  }

  /// Admins: outside search credits left (Serper / SerpApi) and today's use.
  static Future<Map<String, dynamic>> searchBalance() async {
    final res = await db.functions.invoke('global-search', body: {'kind': 'balance'});
    return (res.data as Map).cast<String, dynamic>();
  }

  // ---------- Study groups ----------
  static Future<int> groupCount(int listingId) async =>
      ((await db.rpc('group_count', params: {'p_listing_id': listingId})) as num).toInt();

  static Future<bool> inGroup(int listingId) async {
    if (myId == null) return false;
    final r = await db.from('group_members').select('user_id').eq('listing_id', listingId).eq('user_id', myId!).maybeSingle();
    return r != null;
  }

  static Future<int> joinGroup(int listingId) async =>
      ((await db.rpc('join_group', params: {'p_listing_id': listingId})) as num).toInt();

  static Future<int> leaveGroup(int listingId) async =>
      ((await db.rpc('leave_group', params: {'p_listing_id': listingId})) as num).toInt();

  static Future<List<Map<String, dynamic>>> groupMembers(int listingId) async =>
      ((await db.rpc('group_members_of', params: {'p_listing_id': listingId})) as List).cast<Map<String, dynamic>>();
}

/// Same as ar_norm() in the database: lower case, no harakat/tatweel, أإآٱ→ا, ى→ي, ة→ه, ؤ→و, ئ→ي.
String arNorm(String t) {
  const from = 'أإآٱىةؤئ', to = 'اااايهوي';
  final b = StringBuffer();
  for (final r in t.toLowerCase().runes) {
    if ((r >= 0x064B && r <= 0x065F) || r == 0x0670 || r == 0x0640) continue;
    final ch = String.fromCharCode(r);
    final i = from.indexOf(ch);
    b.write(i >= 0 ? to[i] : ch);
  }
  return b.toString();
}


/// Words people write in different ways (normalized like [arNorm]). Each group is searched together.
const _synonymGroups = [
  ['ايفون', 'iphone', 'ابل', 'apple'],
  ['سامسونج', 'سامسونغ', 'samsung', 'جالكسي', 'galaxy'],
  ['شاومي', 'xiaomi', 'ريدمي', 'redmi'],
  ['هواوي', 'huawei'],
  ['اوبو', 'oppo'],
  ['ريلمي', 'realme'],
  ['موبايل', 'تليفون', 'هاتف', 'جوال', 'phone', 'mobile'],
  ['لابتوب', 'لاب توب', 'laptop', 'نوت بوك', 'notebook'],
  ['كمبيوتر', 'pc', 'computer'],
  ['تلاجه', 'ثلاجه', 'fridge', 'refrigerator'],
  ['غساله', 'washing'],
  ['تكييف', 'تكيف', 'مكيف', 'air conditioner'],
  ['شاشه', 'تلفزيون', 'تليفزيون', 'تلفيزيون', 'tv'],
  ['بلايستيشن', 'بلاي ستيشن', 'playstation', 'ps5', 'ps4'],
  ['عربيه', 'سياره', 'car'],
  ['موتوسيكل', 'موتسيكل', 'موتور', 'motorcycle'],
  ['شقه', 'شقق', 'apartment'],
  ['كنبه', 'كنب', 'انتريه', 'sofa'],
];

List<String> synonymsOf(String word) {
  for (final g in _synonymGroups) {
    if (g.contains(word)) return g;
  }
  return [word];
}
