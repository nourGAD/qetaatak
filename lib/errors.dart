import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'repo.dart';

/// Sends app crashes/errors to the database so the admin panel can show them.
class ErrorReports {
  ErrorReports._();
  static String _version = '';
  static int _sent = 0;
  static final _recent = <String>{};

  static Future<void> init() async {
    try {
      final info = await PackageInfo.fromPlatform();
      _version = '${info.version}+${info.buildNumber}';
    } catch (_) {}
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details);
      report(details.exception, details.stack);
    };
    PlatformDispatcher.instance.onError = (error, stack) {
      report(error, stack);
      return true;
    };
  }

  static void report(Object error, StackTrace? stack) {
    if (kDebugMode) return;
    final msg = error.toString();
    // Network hiccups aren't bugs; and never send the same error twice or flood the table.
    if (msg.contains('SocketException') || msg.contains('ClientException') || msg.contains('Failed host lookup')) return;
    // A second tap while the photo picker is already open: harmless.
    if (msg.contains('already_active')) return;
    if (_sent >= 20 || !_recent.add(msg)) return;
    _sent++;
    unawaited(db.from('app_errors').insert({
      'user_id': myId,
      'message': msg.length > 1000 ? msg.substring(0, 1000) : msg,
      'stack': stack?.toString().split('\n').take(25).join('\n'),
      'app_version': _version,
      'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
    }).then((_) {}, onError: (_) {}));
  }
}
