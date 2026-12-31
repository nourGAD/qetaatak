import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:share_plus/share_plus.dart';

import 'l10n/strings.dart';
import 'widgets.dart';

/// Public website; links open the listing in the app's web version.
const siteUrl = 'https://qetaatak.com';

String listingLink(int id) => '$siteUrl/l/$id';

/// A community post: qetaatak.com/p/<id> (opens the app, or the website with a preview).
String postLink(int id) => '$siteUrl/p/$id';

/// Post id from /p/<id> or ?post=<id>.
int? postIdFromUri(Uri uri) {
  final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (seg.length >= 2 && seg[0] == 'p') return int.tryParse(seg[1]);
  return int.tryParse(uri.queryParameters['post'] ?? '');
}
String sellerLink(String id) => '$siteUrl/s/$id';

/// Icon for a store's social link kind.
IconData storeLinkIcon(String kind) => switch (kind) {
      'facebook' => Icons.facebook,
      'instagram' => Icons.camera_alt_outlined,
      'tiktok' => Icons.music_note,
      'telegram' => Icons.send,
      'youtube' => Icons.ondemand_video,
      _ => Icons.language,
    };

/// A store's own address, when it picked one.
String storeLink(String slug) => '$siteUrl/store/$slug';

/// A section's own link, e.g. /c/12-mobiles-tablets.
String categoryLink(int id, String nameEn) {
  final slug = nameEn.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-').replaceAll(RegExp(r'^-+|-+$'), '');
  return '$siteUrl/c/$id${slug.isEmpty ? '' : '-$slug'}';
}

/// Opens the phone's share sheet (WhatsApp, Facebook, ...). Falls back to copying the link.
Future<void> shareLink(BuildContext context, String link, String title) async {
  final text = '$title\n$link';
  try {
    await Share.share(text, subject: title);
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: link));
    if (context.mounted) showSnack(context, context.tr('linkCopied'));
  }
}

/// Shares a listing WITH its photo, so WhatsApp shows the picture, title, price and the link.
/// Falls back to text only (website, no photo, slow network).
Future<void> shareWithPhoto(BuildContext context, {required String text, required String link, String? photoUrl}) async {
  if (!kIsWeb && photoUrl != null) {
    try {
      final res = await http.get(Uri.parse(photoUrl)).timeout(const Duration(seconds: 8));
      if (res.statusCode == 200 && res.bodyBytes.isNotEmpty) {
        await Share.shareXFiles(
          [XFile.fromData(res.bodyBytes, mimeType: 'image/jpeg', name: 'qetaatak.jpg')],
          text: '$text\n$link',
        );
        return;
      }
    } catch (_) {}
  }
  if (context.mounted) await shareLink(context, link, text);
}

/// Reads /l/<id> or /s/<id> from a web address (used when the website opens a shared link).
({int? listingId, String? sellerId, int? categoryId, String? storeSlug}) parseDeepLink(Uri uri) {
  final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (seg.length >= 2 && seg[0] == 'l') return (listingId: int.tryParse(seg[1]), sellerId: null, categoryId: null, storeSlug: null);
  if (seg.length >= 2 && seg[0] == 's' && seg[1].length == 36) return (listingId: null, sellerId: seg[1], categoryId: null, storeSlug: null);
  if (seg.length >= 2 && seg[0] == 'c') {
    return (listingId: null, sellerId: null, categoryId: int.tryParse(seg[1].split('-').first), storeSlug: null);
  }
  if (seg.length >= 2 && seg[0] == 'store' && RegExp(r'^[a-z0-9-]{3,30}$').hasMatch(seg[1].toLowerCase())) {
    return (listingId: null, sellerId: null, categoryId: null, storeSlug: seg[1].toLowerCase());
  }
  return (listingId: null, sellerId: null, categoryId: null, storeSlug: null);
}
