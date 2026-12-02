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

  static Future<void> init() async {
    try {
      final prefs = await SharedPreferences.getInstance();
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
      });
    } catch (_) {}
  }
}
