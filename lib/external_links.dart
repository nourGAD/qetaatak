import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/strings.dart';
import 'widgets.dart';

Uri? safeExternalUri(String value) {
  final uri = Uri.tryParse(value);
  if (uri == null || uri.scheme != 'https' || uri.host.isEmpty ||
      uri.userInfo.isNotEmpty || uri.hasPort ||
      !RegExp(r'^[a-zA-Z0-9-]+(?:\.[a-zA-Z0-9-]+)+$').hasMatch(uri.host) ||
      RegExp(r'^\d+\.').hasMatch(uri.host) ||
      RegExp(r'\.(local|internal|localhost)$').hasMatch(uri.host)) {
    return null;
  }
  return uri;
}

Future<void> openExternalLink(BuildContext context, String value, {VoidCallback? onOpened}) async {
  final uri = safeExternalUri(value);
  try {
    if (uri != null && await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      onOpened?.call();
      return;
    }
  } catch (_) {
    // Unsupported or unavailable link.
  }
  if (context.mounted) showSnack(context, context.tr('externalLinkFailed'));
}
