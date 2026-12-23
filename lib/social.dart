import 'dart:typed_data';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'repo.dart';

/// A community section (the admin can add more, with a picture).
class SocialSection {
  final String key, ar, en, emoji;
  final String? image;
  final bool adminOnly;
  const SocialSection(this.key, this.ar, this.en, this.emoji, {this.image, this.adminOnly = false});
  factory SocialSection.fromMap(Map<String, dynamic> m) => SocialSection(
        m['key'] as String,
        m['name_ar'] as String,
        m['name_en'] as String,
        (m['emoji'] as String?) ?? '💬',
        image: m['image_url'] as String?,
        adminOnly: m['admin_only'] == true,
      );
}

/// Community sections (built-in list until the database answers).
List<SocialSection> socialSections = const [
  SocialSection('qetaatak', 'مزايا وأخبار قطعتك', 'Qetaatak news & features', '📣', adminOnly: true),
  SocialSection('health', 'صحة وطب', 'Health', '🩺'),
  SocialSection('fitness', 'رياضة ولياقة', 'Sports & fitness', '💪'),
  SocialSection('cars', 'عربيات', 'Cars', '🚗'),
  SocialSection('food', 'أكل وطبخ', 'Food & cooking', '🍲'),
  SocialSection('tech', 'تقنية وموبايلات', 'Tech & phones', '📱'),
  SocialSection('home', 'بيت وديكور', 'Home & decor', '🏠'),
  SocialSection('pets', 'حيوانات أليفة', 'Pets', '🐾'),
  SocialSection('work', 'شغل ونصايح', 'Work & careers', '💼'),
  SocialSection('travel', 'سفر وخروجات', 'Travel & outings', '✈️'),
  SocialSection('general', 'دردشة عامة', 'General', '💬'),
];

/// Marketplace section shown under a community section ("ads for this section").
const socialSectionCategory = {
  'health': 'Clinics & Pharmacies',
  'fitness': 'Sports & Fitness',
  'cars': 'Vehicles',
  'pets': 'Pets',
  'tech': 'Mobiles & Electronics',
  'work': 'Jobs',
};

class Post {
  final int id;
  final String userId, section, body;
  /// English text of team posts (shown to English users).
  final String? bodyEn;
  final List<String> images;
  final String? videoUrl, linkUrl;
  int likeCount, commentCount;
  bool liked;
  final DateTime createdAt;
  final String? authorName, authorAvatar;
  final bool authorVerified;
  /// Written by the team as "قطعتك".
  final bool asBrand;
  Post({
    required this.id,
    required this.userId,
    required this.section,
    required this.body,
    this.bodyEn,
    required this.images,
    required this.createdAt,
    this.videoUrl,
    this.linkUrl,
    this.likeCount = 0,
    this.commentCount = 0,
    this.liked = false,
    this.authorName,
    this.authorAvatar,
    this.authorVerified = false,
    this.asBrand = false,
  });

  factory Post.fromMap(Map<String, dynamic> m) {
    final a = m['author'] as Map<String, dynamic>?;
    return Post(
      id: (m['id'] as num).toInt(),
      userId: m['user_id'] as String,
      section: m['section'] as String,
      body: (m['body'] as String?) ?? '',
      bodyEn: m['body_en'] as String?,
      images: List<String>.from((m['images'] as List?) ?? const []),
      videoUrl: m['video_url'] as String?,
      linkUrl: m['link_url'] as String?,
      likeCount: (m['like_count'] as num?)?.toInt() ?? 0,
      commentCount: (m['comment_count'] as num?)?.toInt() ?? 0,
      createdAt: DateTime.parse(m['created_at'] as String),
      authorName: (a?['store_name'] as String?)?.isNotEmpty == true && a?['is_store'] == true
          ? a!['store_name'] as String
          : a?['name'] as String?,
      authorAvatar: a?['avatar_url'] as String?,
      authorVerified: (a?['verified'] as bool? ?? false) || (a?['phone_verified'] as bool? ?? false),
      asBrand: m['as_brand'] == true,
    );
  }
}

class PostComment {
  final int id, postId;
  final String userId, body;
  final DateTime createdAt;
  final String? authorName, authorAvatar;
  final bool asBrand;
  PostComment(this.id, this.postId, this.userId, this.body, this.createdAt, this.authorName, this.authorAvatar, {this.asBrand = false});
  factory PostComment.fromMap(Map<String, dynamic> m) {
    final a = m['author'] as Map<String, dynamic>?;
    return PostComment((m['id'] as num).toInt(), (m['post_id'] as num).toInt(), m['user_id'] as String,
        m['body'] as String, DateTime.parse(m['created_at'] as String), a?['name'] as String?, a?['avatar_url'] as String?,
        asBrand: m['as_brand'] == true);
  }
}

/// Data access for the community.
class Social {
  Social._();

  /// Loads the sections from the database (keeps the built-in list if that fails).
  static Future<void> loadSections() async {
    try {
      final rows = await db.from('social_sections').select().eq('active', true).order('sort');
      final list = List<Map<String, dynamic>>.from(rows).map(SocialSection.fromMap).toList();
      if (list.isNotEmpty) socialSections = list;
    } catch (_) {}
  }

  static Future<void> saveSection({
    required String key,
    required String nameAr,
    required String nameEn,
    required String emoji,
    String? image,
    bool adminOnly = false,
    int sort = 50,
  }) =>
      db.rpc('admin_save_section', params: {
        'p_key': key,
        'p_name_ar': nameAr,
        'p_name_en': nameEn,
        'p_emoji': emoji,
        'p_image': image,
        'p_admin_only': adminOnly,
        'p_sort': sort,
      });

  static Future<void> hideSection(String key) => db.rpc('admin_hide_section', params: {'p_key': key});

  /// Features shown in "مزايا قطعتك" (newest-added ones are announced to everyone).
  static Future<List<Map<String, dynamic>>> features() async => List<Map<String, dynamic>>.from(
      await db.from('app_features').select('id, emoji, title_ar, title_en, body_ar, body_en, created_at').order('sort'));

  static Future<void> addFeature(String emoji, String titleAr, String titleEn, String bodyAr, String bodyEn) =>
      db.rpc('admin_add_feature', params: {
        'p_emoji': emoji,
        'p_title_ar': titleAr,
        'p_title_en': titleEn,
        'p_body_ar': bodyAr,
        'p_body_en': bodyEn,
      });

  /// Admins can post and comment as "قطعتك".
  static bool isAdmin = false;
  static Future<void> refreshAdmin() async {
    if (myId == null) {
      isAdmin = false;
      return;
    }
    try {
      isAdmin = (await Repo.myProfile())?.isAdmin ?? false;
    } catch (_) {}
  }
  static const _author = 'author:profiles!posts_user_id_fkey(name, avatar_url, verified, phone_verified, is_store, store_name)';
  static const _select = 'id, user_id, section, body, images, video_url, link_url, like_count, comment_count, created_at, as_brand, body_en, $_author';

  /// Newest posts (optionally one section / one person), older than [before] for the next page.
  static Future<List<Post>> feed({String? section, String? userId, bool following = false, DateTime? before, int limit = 15}) async {
    var q = db.from('posts').select(_select).eq('status', 'active');
    if (following) {
      if (myId == null) return [];
      final ids = List<String>.from((await db.rpc('my_following_ids')) as List? ?? const []);
      if (ids.isEmpty) return [];
      q = q.inFilter('user_id', ids);
    }
    if (section != null) q = q.eq('section', section);
    if (userId != null) q = q.eq('user_id', userId);
    if (before != null) q = q.lt('created_at', before.toUtc().toIso8601String());
    final rows = List<Map<String, dynamic>>.from(await q.order('created_at', ascending: false).limit(limit));
    final posts = rows.map(Post.fromMap).toList();
    if (myId != null && posts.isNotEmpty) {
      final liked = await db.from('post_likes').select('post_id').eq('user_id', myId!).inFilter('post_id', posts.map((p) => p.id).toList());
      final ids = {for (final r in liked) (r['post_id'] as num).toInt()};
      for (final p in posts) {
        p.liked = ids.contains(p.id);
      }
    }
    return posts;
  }

  static Future<Post?> post(int id) async {
    final r = await db.from('posts').select(_select).eq('id', id).maybeSingle();
    if (r == null) return null;
    final p = Post.fromMap(r);
    if (myId != null) {
      p.liked = (await db.from('post_likes').select('post_id').eq('post_id', id).eq('user_id', myId!).maybeSingle()) != null;
    }
    return p;
  }

  static Future<void> setLike(int postId, bool like) async {
    if (like) {
      await db.from('post_likes').upsert({'post_id': postId, 'user_id': myId}, ignoreDuplicates: true);
    } else {
      await db.from('post_likes').delete().eq('post_id', postId).eq('user_id', myId!);
    }
  }

  static Future<List<PostComment>> comments(int postId) async => List<Map<String, dynamic>>.from(await db
          .from('post_comments')
          .select('id, post_id, user_id, body, created_at, as_brand, author:profiles!post_comments_user_id_fkey(name, avatar_url)')
          .eq('post_id', postId)
          .eq('status', 'active')
          .order('created_at')
          .limit(300))
      .map(PostComment.fromMap)
      .toList();

  static Future<void> addComment(int postId, String body, {bool asBrand = false}) =>
      db.from('post_comments').insert({'post_id': postId, 'body': body.trim(), if (asBrand) 'as_brand': true});

  static Future<void> removeComment(int id) => db.rpc('remove_post_comment', params: {'p_id': id});

  static Future<void> removePost(int id) => db.rpc('remove_post', params: {'p_id': id});

  static Future<void> report(int postId, String reason) =>
      db.from('post_reports').upsert({'post_id': postId, 'reason': reason}, ignoreDuplicates: true);

  /// Uploads a photo or clip to social-media/<me>/…
  static Future<String> upload(Uint8List bytes, String contentType, String ext) async {
    final path = '${myId!}/${DateTime.now().millisecondsSinceEpoch}_${bytes.length % 100000}.$ext';
    await db.storage.from('social-media').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: contentType));
    return db.storage.from('social-media').getPublicUrl(path);
  }

  static Future<void> createPost({
    required String section,
    required String body,
    List<String> images = const [],
    String? videoUrl,
    String? linkUrl,
    bool asBrand = false,
  }) =>
      db.from('posts').insert({
        if (asBrand) 'as_brand': true,
        'section': section,
        'body': body.trim(),
        'images': images,
        'video_url': videoUrl,
        'link_url': linkUrl,
      });

  /// First https link in a text (for YouTube / TikTok / Facebook previews).
  static String? firstLink(String text) => RegExp(r'https://[^\s]+').firstMatch(text)?.group(0);

  /// YouTube video id from a link, for the thumbnail.
  static String? youtubeId(String? url) {
    if (url == null) return null;
    final m = RegExp(r'(?:youtu\.be/|youtube\.com/(?:watch\?v=|shorts/|embed/|live/))([\w-]{11})').firstMatch(url);
    return m?.group(1);
  }
}
