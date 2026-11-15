class Category {
  final int id;
  final int? parentId;
  final String nameAr, nameEn;
  final String? icon;
  final int sort;

  /// True for the vehicles branch: shows make / model / year fields.
  final bool vehicleFields;

  Category(this.id, this.nameAr, this.nameEn,
      {this.parentId, this.icon, this.sort = 100, this.vehicleFields = false});

  factory Category.fromMap(Map<String, dynamic> m) => Category(
        m['id'] as int,
        m['name_ar'] as String,
        m['name_en'] as String,
        parentId: m['parent_id'] as int?,
        icon: m['icon'] as String?,
        sort: (m['sort'] as int?) ?? 100,
        vehicleFields: (m['vehicle_fields'] as bool?) ?? false,
      );
}

class StoreSearchResult {
  final List<ExternalProduct> products;
  final bool limited; // daily outside-search limit reached
  final bool error;
  const StoreSearchResult(this.products, {this.limited = false, this.error = false});
}

/// A product found in an online store (noon, Jumia, ...). Opens the store's page.
class ExternalProduct {
  final int id;
  final String source, title, productUrl, currency;
  final num? price, rating;
  final int? reviewsCount;
  final String? imageUrl;

  ExternalProduct({
    required this.id,
    required this.source,
    required this.title,
    required this.productUrl,
    this.currency = 'EGP',
    this.price,
    this.rating,
    this.reviewsCount,
    this.imageUrl,
  });

  factory ExternalProduct.fromMap(Map<String, dynamic> m) => ExternalProduct(
        id: m['id'] as int,
        source: m['source'] as String,
        title: m['title'] as String,
        productUrl: m['product_url'] as String,
        currency: (m['currency'] as String?) ?? 'EGP',
        price: m['price'] as num?,
        rating: m['rating'] as num?,
        reviewsCount: m['reviews_count'] as int?,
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
  Profile({required this.id, this.name, this.phone, this.city, this.avatarUrl, this.emailOptOut = false, this.verified = false});
  factory Profile.fromMap(Map<String, dynamic> m) => Profile(
        id: m['id'] as String,
        name: m['name'] as String?,
        phone: m['phone'] as String?,
        city: m['city'] as String?,
        avatarUrl: m['avatar_url'] as String?,
        emailOptOut: (m['email_opt_out'] as bool?) ?? false,
        verified: (m['verified'] as bool?) ?? false,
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
  final String? governorate;
  final String status; // 'active' | 'sold'
  final DateTime createdAt;
  final DateTime? featuredUntil;
  final List<String> images;

  // Joined data
  final String? makeAr, makeEn, modelName, categoryAr, categoryEn;
  final Profile? seller;

  Listing({
    required this.id,
    required this.sellerId,
    required this.title,
    this.description,
    this.categoryId,
    this.makeId,
    this.modelId,
    this.yearFrom,
    this.yearTo,
    required this.condition,
    required this.price,
    this.governorate,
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
      governorate: m['governorate'] as String?,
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
    );
  }
}

class ListingFilter {
  String? query;
  int? categoryId, makeId, modelId, year;
  String? condition, governorate;
  num? minPrice, maxPrice;
  bool verifiedOnly;
  String sort; // newest | price_asc | price_desc | rating

  ListingFilter({
    this.query,
    this.categoryId,
    this.makeId,
    this.modelId,
    this.year,
    this.condition,
    this.governorate,
    this.minPrice,
    this.maxPrice,
    this.verifiedOnly = false,
    this.sort = 'newest',
  });

  ListingFilter copy() => ListingFilter(
        query: query,
        categoryId: categoryId,
        makeId: makeId,
        modelId: modelId,
        year: year,
        condition: condition,
        governorate: governorate,
        minPrice: minPrice,
        maxPrice: maxPrice,
        verifiedOnly: verifiedOnly,
        sort: sort,
      );

  int get activeCount =>
      [categoryId, makeId, modelId, year, condition, governorate, minPrice, maxPrice].where((e) => e != null).length +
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
  final DateTime createdAt;
  Message(this.id, this.conversationId, this.senderId, this.body, this.createdAt);
  factory Message.fromMap(Map<String, dynamic> m) => Message(
        m['id'] as int,
        m['conversation_id'] as int,
        m['sender_id'] as String,
        m['body'] as String,
        DateTime.parse(m['created_at'] as String),
      );
}
