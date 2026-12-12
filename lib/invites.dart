import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'repo.dart';

/// Small bridge to the Android side (MainActivity): Play Store install referrer and Facebook app events.
class NativeBridge {
  static const _ch = MethodChannel('qetaatak/native');
  static bool get _android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static Future<String?> installReferrer() async {
    if (!_android) return null;
    try {
      return await _ch.invokeMethod<String>('installReferrer').timeout(const Duration(seconds: 8));
    } catch (_) {
      return null;
    }
  }

  /// Facebook app event (does nothing on the website or when the Meta SDK isn't in the build).
  static Future<void> fbEvent(String name, [Map<String, Object?> params = const {}]) async {
    if (!_android) return;
    try {
      await _ch.invokeMethod('fbEvent', {'name': name, 'params': params.map((k, v) => MapEntry(k, v?.toString()))});
    } catch (_) {}
  }
}

/// Invite links: https://qatatak.web.app/i/<CODE>.
/// The code is kept on the phone (from the link, or from the Play Store referrer after installing)
/// and applied to the account automatically after sign-up.
class Invites {
  static const _key = 'pending_invite';
  static const _referrerChecked = 'referrer_checked';

  static String link(String code) => 'https://qatatak.web.app/i/$code';

  static final _codeRe = RegExp(r'^[A-Z0-9]{6}$');

  static String? _clean(String? c) {
    final v = (c ?? '').trim().toUpperCase();
    return _codeRe.hasMatch(v) ? v : null;
  }

  /// An opened link: /i/CODE or ?invite=CODE.
  static Future<void> capture(Uri uri) async {
    String? code;
    final seg = uri.pathSegments;
    if (seg.length >= 2 && seg[0] == 'i') code = _clean(seg[1]);
    code ??= _clean(uri.queryParameters['invite']);
    if (code != null) await _save(code);
  }

  static Future<void> _save(String code) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_key, code);
  }

  /// First start after installing from an invite link: Play passes utm_content=<CODE>.
  static Future<void> checkReferrer() async {
    final p = await SharedPreferences.getInstance();
    if (p.getBool(_referrerChecked) == true) return;
    final ref = await NativeBridge.installReferrer();
    await p.setBool(_referrerChecked, true);
    if (ref == null || ref.isEmpty) return;
    try {
      final q = Uri.splitQueryString(ref);
      final code = _clean(q['utm_content']);
      if (q['utm_source'] == 'invite' && code != null) await _save(code);
    } catch (_) {}
  }

  /// Logged in: use the kept code once. Returns the inviter's name when it worked.
  static Future<String?> applyPending() async {
    if (myId == null) return null;
    final p = await SharedPreferences.getInstance();
    final code = p.getString(_key);
    if (code == null) return null;
    try {
      final name = await Repo.applyInviteCode(code);
      await p.remove(_key);
      return name;
    } catch (e) {
      final m = '$e';
      // Wrong code, own code, already used, old account: forget it. Network errors: try again next time.
      if (m.contains('bad_code') || m.contains('own_code') || m.contains('already') || m.contains('too_late')) {
        await p.remove(_key);
      }
      return null;
    }
  }
}
