import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'repo.dart';

/// Anonymous app usage for the admin dashboard: app opens, new installs and searches.
/// Uses a random id made on first start (no personal data).
class Analytics {
  Analytics._();
  static String? _device;

  /// The random id of this install ('' until [init] ran).
  static String get deviceId => _device ?? '';

  /// Website only: where the visitor came from (?utm_source=..., or a Facebook ad click).
  static String? _source() {
    if (!kIsWeb) return null;
    final q = Uri.base.queryParameters;
    final utm = q['utm_source'];
    if (utm != null && utm.isNotEmpty) return utm;
    if (q.containsKey('fbclid')) return 'facebook';
    return null;
  }

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      // Our own test robots (site checks, screenshots) set this so they aren't counted.
      if (prefs.getBool('no_track') == true) return;
      var id = prefs.getString('device_id');
      if (id == null || id.isEmpty) {
        final r = Random.secure();
        id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await prefs.setString('device_id', id);
      }
      _device = id;
      String version = '';
      try {
        final info = await PackageInfo.fromPlatform();
        version = info.version;
      } catch (_) {}
      await db.rpc('track_open', params: {
        'p_device': id,
        'p_platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        'p_version': version,
        'p_source': _source(),
      });
    } catch (_) {}
  }
}
