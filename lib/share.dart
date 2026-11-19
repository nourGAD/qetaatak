import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import 'l10n/strings.dart';
import 'widgets.dart';

/// Public website; links open the listing in the app's web version.
const siteUrl = 'https://qatatak.web.app';

String listingLink(int id) => '$siteUrl/l/$id';
String sellerLink(String id) => '$siteUrl/s/$id';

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

/// Reads /l/<id> or /s/<id> from a web address (used when the website opens a shared link).
({int? listingId, String? sellerId}) parseDeepLink(Uri uri) {
  final seg = uri.pathSegments.where((s) => s.isNotEmpty).toList();
  if (seg.length >= 2 && seg[0] == 'l') return (listingId: int.tryParse(seg[1]), sellerId: null);
  if (seg.length >= 2 && seg[0] == 's' && seg[1].length == 36) return (listingId: null, sellerId: seg[1]);
  return (listingId: null, sellerId: null);
}
