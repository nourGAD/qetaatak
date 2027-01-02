class Category {
  final int id;
  final int? parentId;
  final String nameAr, nameEn;
  final String? icon;
  final int sort;

  /// True for the vehicles branch: shows make / model / year fields.
  final bool vehicleFields;

  /// Other words people use for this category (Arabic/English), used by category search. Edited in the database.
  final String keywords;

  Category(this.id, this.nameAr, this.nameEn,
      {this.parentId, this.icon, this.sort = 100, this.vehicleFields = false, this.keywords = ''});

  factory Category.fromMap(Map<String, dynamic> m) => Category(
        m['id'] as int,
        m['name_ar'] as String,
        m['name_en'] as String,
        parentId: m['parent_id'] as int?,
        icon: m['icon'] as String?,
        sort: (m['sort'] as int?) ?? 100,
        vehicleFields: (m['vehicle_fields'] as bool?) ?? false,
        keywords: (m['keywords'] as String?) ?? '',
      );
}

class StoreSearchResult {
  final List<ExternalProduct> products;
  final List<ExternalProduct> links;
  final bool limited; // daily outside-search limit reached
  final int? userLimit; // set when this person used their own daily searches
  final bool guest; // ...and isn't logged in (logging in gives more)
  final bool error;
  const StoreSearchResult(this.products,
      {this.links = const [], this.limited = false, this.userLimit, this.guest = false, this.error = false});
}

/// A product found in an online store (noon, Jumia, ...). Opens the store's page.
class ExternalProduct {
  final int id;
  final String source, title, productUrl, currency;
  final String? provider;
  bool get isAutoDeal => provider?.startsWith('auto-deals:') ?? false;
  final num? price, rating, originalPrice, previousPrice, low30, high30;
  final DateTime? priceDroppedAt, updatedAt, trackedSince, dealExpiry;
  final bool flashSale;
  bool get expired => dealExpiry?.isAfter(DateTime.now()) == false;
  num? get comparisonPrice => isAutoDeal ? originalPrice ?? previousPrice : previousPrice ?? originalPrice;
  int get savingsPercent => price != null && (comparisonPrice ?? 0) > price! && price! > 0
      ? ((1 - price! / comparisonPrice!) * 100).round().clamp(0, 99).toInt() : 0;
  /// Today's price is the lowest of the last 30 days, and it really was higher before.
  bool get atThirtyDayLow => (price ?? 0) > 0 && low30 != null && high30 != null && price! <= low30! && high30! > price!;
  bool get hasObservedPriceDrop => price != null && price! > 0 && previousPrice != null && previousPrice! > price! && priceDroppedAt != null;
  final int? reviewsCount;
  final int? categoryId;
  final String? imageUrl;

  ExternalProduct({
    required this.id,
    required this.source,
    required this.title,
    required this.productUrl,
    this.currency = 'EGP',
    this.provider,
    this.price,
    this.originalPrice, this.dealExpiry, this.flashSale = false,
    this.previousPrice,
    this.low30,
    this.high30,
    this.trackedSince,
    this.priceDroppedAt,
    this.updatedAt,
    this.rating,
    this.reviewsCount,
    this.categoryId,
    this.imageUrl,
  });

  factory ExternalProduct.fromMap(Map<String, dynamic> m) => ExternalProduct(
        id: m['id'] as int,
        source: m['source'] as String,
        title: m['title'] as String,
        productUrl: m['product_url'] as String,
        currency: (m['currency'] as String?) ?? 'EGP',
        provider: m['provider'] as String?,
        price: m['price'] as num?,
        originalPrice: m['original_price'] as num?,
        flashSale: m['flash_sale'] == true,
        dealExpiry: DateTime.tryParse(m['expires_at'] as String? ?? ''),
        previousPrice: m['previous_price'] as num?,
        low30: m['low_30'] as num?,
        high30: m['high_30'] as num?,
        trackedSince: DateTime.tryParse(m['tracked_since'] as String? ?? ''),
        priceDroppedAt: DateTime.tryParse(m['price_dropped_at'] as String? ?? ''),
        updatedAt: DateTime.tryParse(m['updated_at'] as String? ?? ''),
        rating: m['rating'] as num?,
        reviewsCount: m['reviews_count'] as int?,
        categoryId: (m['category_id'] as num?)?.toInt(),
        imageUrl: m['image_url'] as String?,
      );
}

class CarMake {
  final int id;
  final String nameAr, nameEn;
  CarMake(this.id, this.nameAr, this.nameEn);
  factory CarMake.fromMap(Map<String, dynamic> m) =>
      CarMake(m['id'] as int, m['name_ar'] as String, m['name_en'] as String);
}

class CarModel {
  final int id, makeId;
  final String name;
  CarModel(this.id, this.makeId, this.name);
  factory CarModel.fromMap(Map<String, dynamic> m) =>
      CarModel(m['id'] as int, m['make_id'] as int, m['name'] as String);
}

class Profile {
  final String id;
  final String? name, phone, city, avatarUrl;
  final bool emailOptOut;
  final bool verified;
  final bool isAdmin;
  final bool isStoreFlag;
  final String? storeName, storeBio, storeSlug;
  final Map<String, String> storeLinks; // facebook / instagram / tiktok / telegram / youtube / website
  final String? storeAddress;
  final double? storeLat, storeLng;
  final DateTime? storeUntil, createdAt;
  final num? ratingAvg;
  final int ratingCount;
  final int followers;
  final bool hasPhone; // the number itself comes from Repo.sellerPhone
  final bool phoneVerified; // confirmed on WhatsApp
  final bool trusted; // own profile: ads publish without review
  Profile({
    required this.id,
    this.name,
    this.phone,
    this.hasPhone = false,
    this.phoneVerified = false,
    this.trusted = false,
    this.city,
    this.avatarUrl,
    this.emailOptOut = false,
    this.verified = false,
    this.isAdmin = false,
    this.isStoreFlag = false,
    this.storeName,
    this.storeBio,
    this.storeSlug,
    this.storeLinks = const {},
    this.storeAddress,
    this.storeLat,
    this.storeLng,
    this.storeUntil,
    this.createdAt,
    this.ratingAvg,
    this.ratingCount = 0,
    this.followers = 0,
  });

  /// An active store subscription.
  bool get isStore => isStoreFlag && (storeUntil == null || storeUntil!.isAfter(DateTime.now()));

  /// Store name for stores, otherwise the person's name.
  String get displayName => (isStore && (storeName ?? '').isNotEmpty) ? storeName! : (name ?? '—');

  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        name: m['name'] as String?,
        phone: m['phone'] as String?,
        hasPhone: (m['has_phone'] as bool?) ?? ((m['phone'] as String?)?.isNotEmpty ?? false),
        phoneVerified: (m['phone_verified'] as bool?) ?? false,
        trusted: (m['trusted'] as bool?) ?? false,
        city: m['city'] as String?,
        avatarUrl: m['avatar_url'] as String?,
        emailOptOut: (m['email_opt_out'] as bool?) ?? false,
        verified: (m['verified'] as bool?) ?? false,
        isAdmin: (m['is_admin'] as bool?) ?? false,
        isStoreFlag: (m['is_store'] as bool?) ?? false,
        storeName: m['store_name'] as String?,
        storeBio: m['store_bio'] as String?,
        storeSlug: m['store_slug'] as String?,
        storeLinks: ((m['store_links'] as Map?) ?? const {}).map((k, v) => MapEntry('$k', '$v')),
        storeAddress: m['store_address'] as String?,
        storeLat: (m['store_lat'] as num?)?.toDouble(),
        storeLng: (m['store_lng'] as num?)?.toDouble(),
        storeUntil: m['store_until'] == null ? null : DateTime.parse(m['store_until'] as String),
        createdAt: m['created_at'] == null ? null : DateTime.parse(m['created_at'] as String),
        ratingAvg: m['rating_avg'] as num?,
        ratingCount: (m['rating_count'] as int?) ?? 0,
        followers: (m['followers'] as int?) ?? 0,
      );
}

class SellerReview {
  final int id;
  final String reviewerId;
  final int rating;
  final String? comment, reviewerName;
  final DateTime createdAt;
  SellerReview(this.id, this.reviewerId, this.rating, this.comment, this.reviewerName, this.createdAt);
  factory SellerReview.fromMap(Map<String, dynamic> m) => SellerReview(
        m['id'] as int,
        m['reviewer_id'] as String,
        m['rating'] as int,
        m['comment'] as String?,
        (m['reviewer'] as Map<String, dynamic>?)?['name'] as String?,
        DateTime.parse(m['created_at'] as String),
      );
}

/// A saved search the user wants to be emailed about ("notify me").
class SavedSearch {
  final int id;
  final String? query, condition, governorate;
  final int? categoryId, makeId, modelId, year;
  final num? maxPrice;
  final DateTime createdAt;

  SavedSearch({
    required this.id,
    this.query,
    this.condition,
    this.governorate,
    this.categoryId,
    this.makeId,
    this.modelId,
    this.year,
    this.maxPrice,
    required this.createdAt,
  });

  factory SavedSearch.fromMap(Map<String, dynamic> m) => SavedSearch(
        id: m['id'] as int,
        query: m['query'] as String?,
        condition: m['condition'] as String?,
        governorate: m['governorate'] as String?,
        categoryId: m['category_id'] as int?,
        makeId: m['make_id'] as int?,
        modelId: m['model_id'] as int?,
        year: m['year'] as int?,
        maxPrice: m['max_price'] as num?,
        createdAt: DateTime.parse(m['created_at'] as String),
      );

  ListingFilter toFilter() => ListingFilter(
        query: query,
        condition: condition,
        governorate: governorate,
        categoryId: categoryId,
        makeId: makeId,
        modelId: modelId,
        year: year,
        maxPrice: maxPrice,
      );
}

class Listing {
  final int id;
  final String sellerId;
  final String title;
  final String? description;
  final int? categoryId, makeId, modelId, yearFrom, yearTo;
  final String condition; // 'new' | 'used'
  final num price;
  final num? oldPrice; // price before a discount
  final bool negotiable;
  final bool hidePhone; // contact only through the app (no WhatsApp / phone call)
  final String? videoUrl; // short clip (cars, real estate, phones)
  final int views;
  final String? removedReason;
  final String? governorate, area;
  final Map<String, dynamic> attrs; // extra details: rooms, area_m2, km, ...
  final String status; // 'active' | 'reserved' | 'sold' | 'removed' (by an admin)
  final DateTime createdAt;
  final DateTime? featuredUntil;
  final List<String> images;

  // Joined data
  final String? makeAr, makeEn, modelName, categoryAr, categoryEn;
  final Profile? seller;
  /// The seller confirmed their phone (shown as a badge on listing cards).
  final bool sellerPhoneVerified;

  Listing({
    required this.id,
    required this.sellerId,
    this.sellerPhoneVerified = false,
    required this.title,
    this.description,
    this.categoryId,
    this.makeId,
    this.modelId,
    this.yearFrom,
    this.yearTo,
    required this.condition,
    required this.price,
    this.oldPrice,
    this.negotiable = false,
    this.hidePhone = false,
    this.videoUrl,
    this.views = 0,
    this.removedReason,
    this.governorate,
    this.area,
    this.attrs = const {},
    required this.status,
    this.featuredUntil,
    required this.createdAt,
    required this.images,
    this.makeAr,
    this.makeEn,
    this.modelName,
    this.categoryAr,
    this.categoryEn,
    this.seller,
  });

  bool get isSold => status == 'sold';
  bool get isReserved => status == 'reserved';
  bool get isRemoved => status == 'removed';
  bool get isPending => status == 'pending';

  /// Discount percent when an old (higher) price is set.
  int? get discount =>
      (oldPrice != null && oldPrice! > price && oldPrice! > 0) ? ((oldPrice! - price) * 100 / oldPrice!).round() : null;
  bool get isFeatured => featuredUntil != null && featuredUntil!.isAfter(DateTime.now());
  String? get cover => images.isEmpty ? null : images.first;

  factory Listing.fromMap(Map<String, dynamic> m) {
    final imgs = (m['listing_images'] as List? ?? [])
        .cast<Map<String, dynamic>>()
        .toList()
      ..sort((a, b) => (a['sort_order'] as int).compareTo(b['sort_order'] as int));
    final make = m['car_makes'] as Map<String, dynamic>?;
    final model = m['car_models'] as Map<String, dynamic>?;
    final cat = m['categories'] as Map<String, dynamic>?;
    final seller = m['profiles'] as Map<String, dynamic>?;
    return Listing(
      id: m['id'] as int,
      sellerId: m['seller_id'] as String,
      title: m['title'] as String,
      description: m['description'] as String?,
      categoryId: m['category_id'] as int?,
      makeId: m['make_id'] as int?,
      modelId: m['model_id'] as int?,
      yearFrom: m['year_from'] as int?,
      yearTo: m['year_to'] as int?,
      condition: m['condition'] as String,
      price: m['price'] as num,
      oldPrice: m['old_price'] as num?,
      negotiable: (m['negotiable'] as bool?) ?? false,
      hidePhone: (m['hide_phone'] as bool?) ?? false,
      videoUrl: m['video_url'] as String?,
      views: (m['views'] as int?) ?? 0,
      removedReason: m['removed_reason'] as String?,
      governorate: m['governorate'] as String?,
      area: m['area'] as String?,
      attrs: (m['attrs'] as Map?)?.cast<String, dynamic>() ?? const {},
      status: m['status'] as String,
      featuredUntil: m['featured_until'] == null ? null : DateTime.parse(m['featured_until'] as String),
      createdAt: DateTime.parse(m['created_at'] as String),
      images: imgs.map((e) => e['url'] as String).toList(),
      makeAr: make?['name_ar'] as String?,
      makeEn: make?['name_en'] as String?,
      modelName: model?['name'] as String?,
      categoryAr: cat?['name_ar'] as String?,
      categoryEn: cat?['name_en'] as String?,
      seller: seller == null ? null : Profile.fromMap(seller),
      sellerPhoneVerified: ((m['owner'] as Map?)?['phone_verified'] as bool?) ?? (seller?['phone_verified'] as bool?) ?? false,
    );
  }
}

class ListingFilter {
  String? query;
  int? categoryId, makeId, modelId, year;
  String? condition, governorate, area;
  num? minPrice, maxPrice;
  bool verifiedOnly;
  // Real estate / car details (stored in listings.attrs)
  String? purpose, transmission, fuel; // sale|rent, automatic|manual
  String? brand; // clothes brand
  String? rideFrom, rideTo; // rides: part of the place names
  int? minRooms, minAreaM2, maxAreaM2, maxKm;
  String sort; // newest | price_asc | price_desc | rating

  ListingFilter({
    this.query,
    this.categoryId,
    this.makeId,
    this.modelId,
    this.year,
    this.condition,
    this.governorate,
    this.area,
    this.minPrice,
    this.maxPrice,
    this.verifiedOnly = false,
    this.sort = 'newest',
    this.purpose,
    this.brand,
    this.transmission,
    this.fuel,
    this.minRooms,
    this.minAreaM2,
    this.maxAreaM2,
    this.maxKm,
  });

  /// Clears the real-estate / car details (when the category changes).
  void clearDetails() {
    purpose = transmission = fuel = brand = null;
    minRooms = minAreaM2 = maxAreaM2 = maxKm = null;
  }

  ListingFilter copy() => ListingFilter(
        query: query,
        categoryId: categoryId,
        makeId: makeId,
        modelId: modelId,
        year: year,
        condition: condition,
        governorate: governorate,
        area: area,
        minPrice: minPrice,
        maxPrice: maxPrice,
        verifiedOnly: verifiedOnly,
        sort: sort,
        purpose: purpose,
        brand: brand,
        transmission: transmission,
        fuel: fuel,
        minRooms: minRooms,
        minAreaM2: minAreaM2,
        maxAreaM2: maxAreaM2,
        maxKm: maxKm,
      );

  int get activeCount =>
      [categoryId, makeId, modelId, year, condition, governorate, area, minPrice, maxPrice,
       purpose, brand, transmission, fuel, minRooms, minAreaM2, maxAreaM2, maxKm].where((e) => e != null).length +
      (verifiedOnly ? 1 : 0);
}

class Conversation {
  final int id, listingId;
  final String buyerId, sellerId;
  final DateTime lastMessageAt;
  final String? listingTitle, listingImage;
  final Profile? buyer, seller;

  Conversation({
    required this.id,
    required this.listingId,
    required this.buyerId,
    required this.sellerId,
    required this.lastMessageAt,
    this.listingTitle,
    this.listingImage,
    this.buyer,
    this.seller,
  });

  Profile? other(String me) => me == buyerId ? seller : buyer;

  factory Conversation.fromMap(Map<String, dynamic> m) {
    final l = m['listings'] as Map<String, dynamic>?;
    final imgs = (l?['listing_images'] as List? ?? []).cast<Map<String, dynamic>>();
    imgs.sort((a, b) => ((a['sort_order'] ?? 0) as int).compareTo((b['sort_order'] ?? 0) as int));
    return Conversation(
      id: m['id'] as int,
      listingId: m['listing_id'] as int,
      buyerId: m['buyer_id'] as String,
      sellerId: m['seller_id'] as String,
      lastMessageAt: DateTime.parse(m['last_message_at'] as String),
      listingTitle: l?['title'] as String?,
      listingImage: imgs.isEmpty ? null : imgs.first['url'] as String,
      buyer: m['buyer'] == null ? null : Profile.fromMap(m['buyer'] as Map<String, dynamic>),
      seller: m['seller'] == null ? null : Profile.fromMap(m['seller'] as Map<String, dynamic>),
    );
  }
}

class Message {
  final int id, conversationId;
  final String senderId, body;
  final String? imageUrl, audioUrl;
  final int? audioMs;
  final DateTime createdAt;
  final DateTime? readAt;
  /// "Make an offer": the price and 'pending' / 'accepted' / 'declined'.
  final num? offerPrice;
  final String? offerStatus;
  final String? videoUrl;
  Message(this.id, this.conversationId, this.senderId, this.body, this.createdAt,
      {this.imageUrl, this.audioUrl, this.audioMs, this.readAt, this.offerPrice, this.offerStatus, this.videoUrl});
  factory Message.fromMap(Map<String, dynamic> m) => Message(
        m['id'] as int,
        m['conversation_id'] as int,
        m['sender_id'] as String,
        m['body'] as String,
        DateTime.parse(m['created_at'] as String),
        imageUrl: m['image_url'] as String?,
        audioUrl: m['audio_url'] as String?,
        audioMs: (m['audio_ms'] as num?)?.toInt(),
        readAt: m['read_at'] == null ? null : DateTime.parse(m['read_at'] as String),
        offerPrice: m['offer_price'] as num?,
        offerStatus: m['offer_status'] as String?,
        videoUrl: m['video_url'] as String?,
      );
}

/// A job from job sites (Wuzzuf, LinkedIn, Bayt...), found through Google Jobs.
class ExternalJob {
  final String url, title;
  final String? company, location, via, posted, jobType, logo;
  ExternalJob(this.url, this.title, this.company, this.location, this.via, this.posted, this.jobType, this.logo);
  factory ExternalJob.fromMap(Map<String, dynamic> m) => ExternalJob(
        m['url'] as String,
        m['title'] as String,
        m['company'] as String?,
        m['location'] as String?,
        m['via'] as String?,
        m['posted'] as String?,
        m['job_type'] as String?,
        m['logo'] as String?,
      );
}

/// Seller page numbers: how often and how fast they answer chats.
class SellerStats {
  final int chats, sold;
  final int? replyRate, replyMinutes;
  SellerStats(this.chats, this.sold, this.replyRate, this.replyMinutes);
  factory SellerStats.fromMap(Map<String, dynamic> m) => SellerStats(
        (m['chats'] as num?)?.toInt() ?? 0,
        (m['sold'] as num?)?.toInt() ?? 0,
        (m['reply_rate'] as num?)?.toInt(),
        (m['reply_minutes'] as num?)?.toInt(),
      );
}

/// A car in the user's garage.
class UserCar {
  final int id, makeId;
  final int? modelId, year;
  UserCar(this.id, this.makeId, this.modelId, this.year);
  factory UserCar.fromMap(Map<String, dynamic> m) =>
      UserCar(m['id'] as int, m['make_id'] as int, m['model_id'] as int?, m['year'] as int?);
}

/// A home-page ad banner.
class HomeBanner {
  final int id;
  final String? title, linkValue;
  final String imageUrl, linkType;
  final bool active;
  final int sort, views, clicks;
  final DateTime? startsAt, endsAt;

  /// 'home', 'inner' (every inner page), 'everywhere', or 'section' (with [categoryId]).
  final String placement;
  final int? categoryId;
  HomeBanner(this.id, this.title, this.imageUrl, this.linkType, this.linkValue, this.active, this.sort, this.views,
      this.clicks, this.startsAt, this.endsAt, {this.placement = 'home', this.categoryId});
  factory HomeBanner.fromMap(Map<String, dynamic> m) => HomeBanner(
        m['id'] as int,
        m['title'] as String?,
        m['image_url'] as String,
        m['link_type'] as String,
        m['link_value'] as String?,
        (m['active'] as bool?) ?? true,
        (m['sort'] as int?) ?? 0,
        (m['views'] as int?) ?? 0,
        (m['clicks'] as int?) ?? 0,
        m['starts_at'] == null ? null : DateTime.parse(m['starts_at'] as String),
        m['ends_at'] == null ? null : DateTime.parse(m['ends_at'] as String),
        placement: (m['placement'] as String?) ?? 'home',
        categoryId: (m['category_id'] as num?)?.toInt(),
      );
}

/// What the AI suggests from a photo.
class AiSuggestion {
  final String title, description, condition;
  final int? categoryId, priceLow, priceHigh;
  AiSuggestion(this.title, this.description, this.condition, this.categoryId, this.priceLow, this.priceHigh);
}

/// A promo code (Amazon or another store) added by the admin.
class Coupon {
  final int id, copies, sort;
  final String store, title;
  final String? code, url;
  final bool active;
  final DateTime? expiresAt, verifiedAt;
  /// Explicitly reported eligible countries (empty = worldwide or unverified).
  final List<String> countries;
  /// 'coupon' or 'installment' (bank / pay-later offers).
  final String kind;
  bool get isInstallment => kind == 'installment';
  bool worksIn(String cc) {
    final market = cc.trim().toUpperCase();
    if (!countries.contains(market)) return false;
    final copy = '$store $title ${code ?? ""}';
    if (market != 'RU' && RegExp(r'[Ѐ-ӿ₽]').hasMatch(copy)) return false;
    final hints = <String, RegExp>{
      'US': RegExp(r'\b(USA|US)\b|United States'),
      'GB': RegExp(r'\bUK\b|United Kingdom'),
      'EG': RegExp(r'\bEgypt\b|مصر', caseSensitive: false),
      'SA': RegExp(r'\b(KSA|Saudi)\b|السعودية', caseSensitive: false),
      'AE': RegExp(r'\b(UAE|Emirates)\b|الإمارات', caseSensitive: false),
    };
    final matches = hints.entries.where((e) => e.value.hasMatch(title)).map((e) => e.key);
    return matches.isEmpty || matches.contains(market);
  }
  bool expiresSoon(DateTime now) => active && expiresAt != null && expiresAt!.isAfter(now) &&
      expiresAt!.isBefore(now.add(const Duration(days: 7)));
  Coupon(this.id, this.store, this.title, this.code, this.url, this.active, this.expiresAt, this.copies, this.sort,
      {this.verifiedAt, this.countries = const [], this.kind = 'coupon'});
  factory Coupon.fromMap(Map<String, dynamic> m) => Coupon(
        m['id'] as int,
        m['store'] as String,
        m['title'] as String,
        m['code'] as String?,
        m['url'] as String?,
        (m['active'] as bool?) ?? true,
        m['expires_at'] == null ? null : DateTime.parse(m['expires_at'] as String),
        (m['copies'] as int?) ?? 0,
        (m['sort'] as int?) ?? 0,
        verifiedAt: DateTime.tryParse(m['verified_at'] as String? ?? ''),
        countries: ((m['region'] as String?) ?? '').toUpperCase().split(',')
            .map((v) => v.trim()).where((v) => RegExp(r'^[A-Z]{2}$').hasMatch(v)).toSet().toList(),
        kind: (m['kind'] as String?) ?? 'coupon',
      );
}
