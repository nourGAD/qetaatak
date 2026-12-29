import 'dart:async';
import 'dart:convert';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'firebase_config.dart';
import 'l10n/strings.dart';
import 'push.dart';
import 'repo.dart';
import 'theme.dart';

/// Push arrived while the app is closed or in the background: ring with the phone's call screen.
@pragma('vm:entry-point')
Future<void> callBackgroundHandler(RemoteMessage m) async {
  if (m.data['type'] != 'call') return;
  // The background isolate starts without Firebase (the app has no google-services.json): set it up first.
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp(
        options: const FirebaseOptions(
          apiKey: FirebaseConfig.apiKey,
          appId: FirebaseConfig.appId,
          messagingSenderId: FirebaseConfig.messagingSenderId,
          projectId: FirebaseConfig.projectId,
        ),
      );
    }
  } catch (_) {}
  await Calls.ring(m.data, via: 'push_bg');
}

/// In-app voice calls: ringing (CallKit on Android, in-app screen on the web) and opening the call screen.
class Calls {
  Calls._();
  static bool _started = false;
  static String? activeCallId;
  static RealtimeChannel? _webRing;
  static Timer? _pollRing;
  static final _shown = <String>{};

  static bool get _callkit =>
      !kIsWeb && (defaultTargetPlatform == TargetPlatform.android || defaultTargetPlatform == TargetPlatform.iOS);
  static bool get _ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  /// iPhone: save the Apple VoIP token so calls ring while the app is closed.
  static Future<void> _registerVoip([String? token]) async {
    if (!_ios || myId == null) return;
    try {
      var t = token ?? '${await FlutterCallkitIncoming.getDevicePushTokenVoIP() ?? ''}';
      // Saved by the iOS side when PushKit gave the token before Flutter was ready.
      if (t.length < 32) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.reload();
        t = prefs.getString('voip_token') ?? '';
      }
      if (t.length >= 32) await Repo.registerVoip(t);
    } catch (_) {}
  }

  /// Call once at start-up (after Supabase is ready).
  static Future<void> init() async {
    if (_started) return;
    _started = true;
    if (_callkit) {
      FlutterCallkitIncoming.onEvent.listen((event) {
        if (event == null) return;
        final body = Map<String, dynamic>.from(event.body as Map? ?? const {});
        if (event.event == Event.actionDidUpdateDevicePushTokenVoip) {
          _registerVoip('${body['deviceTokenVoIP'] ?? ''}');
          return;
        }
        final id = '${body['id'] ?? ''}';
        if (id.isEmpty) return;
        switch (event.event) {
          case Event.actionCallAccept:
            _openIncoming(id, '${body['nameCaller'] ?? ''}', body['avatar'] as String?, autoAnswer: true);
          case Event.actionCallDecline:
            if (!_closedByUs.contains(id)) Repo.endCall(id, 'declined').catchError((_) {});
          case Event.actionCallEnded:
            // Hung up from the phone's own call screen (iPhone lock screen / green bar).
            if (!_closedByUs.contains(id)) Repo.endCall(id, 'ended').catchError((_) {});
          default:
            break;
        }
      });
      // Opened by tapping "answer" while the app was closed.
      try {
        final calls = await FlutterCallkitIncoming.activeCalls();
        if (calls is List) {
          for (final c in calls) {
            final m = Map<String, dynamic>.from(c as Map);
            final id = '${m['id'] ?? ''}';
            if (id.isNotEmpty && (m['isAccepted'] == true || m['accepted'] == true)) {
              _openIncoming(id, '${m['nameCaller'] ?? ''}', m['avatar'] as String?, autoAnswer: true);
            }
          }
        }
      } catch (_) {}
    }
    db.auth.onAuthStateChange.listen((e) {
      _listenWeb();
      if (e.event == AuthChangeEvent.signedIn) _registerVoip();
    });
    _listenWeb();
    _registerVoip();
    // Safety net while the app is open: if push AND realtime both miss a call (seen on real
    // phones with build 411), poll for a ringing call every few seconds and ring anyway.
    _pollRing?.cancel();
    _pollRing = Timer.periodic(const Duration(seconds: 3), (_) => _pollIncoming());
    // Receivers too: a little after start, check the phone can ring (notifications, lock-screen
    // call screen, battery, autostart). Asked at most once a week.
    if (_callkit) {
      Future<void>.delayed(const Duration(seconds: 8), () {
        final ctx = navigatorKey.currentContext;
        if (ctx != null && ctx.mounted && myId != null) CallReady.check(ctx);
      });
    }
  }

  /// Web (and any platform without CallKit): ring inside the app while it is open.
  static void _listenWeb() {
    _webRing?.unsubscribe();
    _webRing = null;
    final me = myId;
    if (me == null) return;
    _webRing = db
        .channel('ring-$me')
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'calls',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'callee_id', value: me),
          callback: (p) async {
            final r = p.newRecord;
            if (r['status'] != 'ringing' || activeCallId == '${r['id']}') return;
            String name = '';
            String? avatar;
            try {
              final who = await Repo.sellerProfile('${r['caller_id']}');
              name = who.displayName;
              avatar = who.avatarUrl;
            } catch (_) {}
            await ring({'call_id': '${r['id']}', 'name': name, 'avatar': avatar ?? ''}, via: 'realtime');
          },
        )
        .subscribe();
  }

  /// Logs a step of the call on the server (admin → App monitor). Works in the background isolate too:
  /// plain HTTP with the public key, no Supabase client needed.
  static Future<void> log(String callId, String stage, [String? detail]) async {
    if (callId.isEmpty) return;
    try {
      await http.post(
        Uri.parse('${AppConfig.supabaseUrl}/rest/v1/rpc/call_log'),
        headers: {'apikey': AppConfig.supabaseAnonKey, 'content-type': 'application/json'},
        body: jsonEncode({'p_call': callId, 'p_stage': stage, 'p_detail': detail}),
      ).timeout(const Duration(seconds: 8));
    } catch (_) {}
  }

  static bool get _appOpen {
    try {
      // null = no lifecycle event yet (seen on iPhone right after start); the navigator check keeps
      // background isolates (no screen) out.
      final st = WidgetsBinding.instance.lifecycleState;
      return (st == null || st == AppLifecycleState.resumed) && navigatorKey.currentState != null;
    } catch (_) {
      return false; // background isolate: no app on screen
    }
  }

  /// Poll fallback (app open): any ringing call for me created in the last 50 seconds rings here,
  /// even if the push and the realtime event never arrived.
  static Future<void> _pollIncoming() async {
    final me = myId;
    if (me == null || activeCallId != null || !_appOpen) return;
    try {
      final since = DateTime.now().toUtc().subtract(const Duration(seconds: 50)).toIso8601String();
      final rows = await db
          .from('calls')
          .select('id, caller_id')
          .eq('callee_id', me)
          .eq('status', 'ringing')
          .gte('created_at', since)
          .order('created_at', ascending: false)
          .limit(1);
      if (rows.isEmpty) return;
      final r = rows.first;
      final id = '${r['id']}';
      if (_shown.contains(id)) return;
      String name = '';
      String? avatar;
      try {
        final who = await Repo.sellerProfile('${r['caller_id']}');
        name = who.displayName;
        avatar = who.avatarUrl;
      } catch (_) {}
      await ring({'call_id': id, 'name': name, 'avatar': avatar ?? ''}, via: 'poll');
    } catch (_) {}
  }

  /// An incoming call reached this phone (push, foreground push or realtime).
  /// App open → our own ringing screen right away (sound + vibration). App closed / in background →
  /// the phone's call screen (CallKit), and our screen if that fails while the app is alive.
  static Future<void> ring(Map<String, dynamic> data, {required String via}) async {
    final id = '${data['call_id'] ?? ''}';
    if (id.isEmpty || id == activeCallId || !_shown.add(id)) return;
    final name = '${data['name'] ?? ''}';
    final avatar = '${data['avatar'] ?? ''}';
    final open = _appOpen;
    var info = '$via, ${open ? 'app open' : 'app closed'}';
    if (_callkit) {
      try {
        final fsi = await FlutterCallkitIncoming.canUseFullScreenIntent();
        if (fsi == false) info += ', full-screen not allowed';
      } catch (_) {}
    }
    // Ring first, log in parallel (logging waits on the network); wait for the logs at the end so the
    // background isolate doesn't stop before they are sent.
    final logs = <Future<void>>[log(id, 'delivered', info)];
    if (open || !_callkit) {
      _openIncoming(id, name, avatar.isEmpty ? null : avatar);
      logs.add(log(id, 'inapp_shown'));
    } else {
      try {
        await _showCallkit(id, name, avatar);
        // Android can suppress the full-screen call UI without throwing (for example when
        // full-screen notifications are not allowed). Confirm the system registered the call
        // before reporting it as shown; otherwise log the miss and use our ringing screen
        // when this isolate still has a navigator.
        await Future<void>.delayed(const Duration(milliseconds: 700));
        var registered = false;
        var verified = false;
        try {
          final calls = await FlutterCallkitIncoming.activeCalls();
          verified = calls is List;
          if (calls is List) {
            registered = calls.any((c) => c is Map && '${c['id'] ?? ''}' == id);
          }
        } catch (_) {}
        if (registered) {
          logs.add(log(id, 'callkit_shown'));
        } else if (verified) {
          logs.add(log(id, 'callkit_not_shown', info));
          if (navigatorKey.currentState != null) {
            _openIncoming(id, name, avatar.isEmpty ? null : avatar);
            logs.add(log(id, 'inapp_shown', 'fallback_not_shown'));
          }
        } else {
          logs.add(log(id, 'callkit_shown_unverified', info));
        }
      } catch (e) {
        logs.add(log(id, 'callkit_failed', '$e'));
        if (navigatorKey.currentState != null) {
          _openIncoming(id, name, avatar.isEmpty ? null : avatar);
          logs.add(log(id, 'inapp_shown', 'fallback'));
        }
      }
    }
    await Future.wait(logs);
  }

  /// Kept for the foreground push handler.
  static Future<void> showIncoming(Map<String, dynamic> data) => ring(data, via: 'push_fg');

  static Future<void> _showCallkit(String id, String name, String avatar) async {
    await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
      id: id,
      nameCaller: name.isEmpty ? 'قطعتك' : name,
      appName: 'قطعتك',
      avatar: avatar.isEmpty ? null : avatar,
      handle: 'مكالمة صوتية من قطعتك',
      type: 0,
      duration: 40000,
      textAccept: 'رد',
      textDecline: 'رفض',
      missedCallNotification: NotificationParams(showNotification: false),
      android: AndroidParams(
        // System-style notification: OEM skins (ColorOS, MIUI…) show it as a pop-up more reliably
        // than a custom-layout one.
        isCustomNotification: false,
        isShowLogo: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#E8590C',
        actionColor: '#2B8A3E',
        incomingCallNotificationChannelName: 'مكالمات قطعتك',
        isShowFullLockedScreen: true,
        isImportant: true,
      ),
    ));
  }

  static Future<void> _openIncoming(String id, String name, String? avatar, {bool autoAnswer = false}) async {
    if (activeCallId == id) return;
    for (var i = 0; i < 60 && navigatorKey.currentState == null; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    nav.push(MaterialPageRoute(
      builder: (_) => CallScreen(callId: id, name: name, avatar: avatar, autoAnswer: autoAnswer),
    ));
  }

  /// Start a call to [userId] (the seller of [listingId], or someone you chat with).
  static Future<void> start(BuildContext context, {required String userId, required String name, String? avatar, int? listingId}) async {
    if (activeCallId != null) return;
    await CallReady.check(context);
    if (!context.mounted) return;
    await Navigator.of(context).push(MaterialPageRoute(
      builder: (_) => CallScreen(calleeId: userId, name: name, avatar: avatar, listingId: listingId),
    ));
  }

  /// Calls whose phone ringing screen we closed ourselves (our own screen took over). On iPhone,
  /// closing CallKit reports "declined" back; that must not end the call.
  static final _closedByUs = <String>{};

  static Future<void> endRinging(String id) async {
    if (_callkit) {
      _closedByUs.add(id);
      try {
        await FlutterCallkitIncoming.endCall(id);
      } catch (_) {}
    }
  }
}

/// Makes sure calls can ring when the app is closed: notifications, running in the background,
/// and "Autostart" on Xiaomi / Oppo / Realme / Vivo / Huawei. Asked once a week until all is set.
class CallReady {
  CallReady._();
  static const _ch = MethodChannel('qetaatak/native');
  // v2: ask once again after the full-screen permission step was added, even if the older
  // readiness sheet was shown within the last week.
  static const _key = 'call_ready_asked_v4';
  static const _oems = ['xiaomi', 'redmi', 'poco', 'oppo', 'realme', 'oneplus', 'vivo', 'iqoo', 'huawei', 'honor', 'asus', 'infinix', 'tecno', 'itel'];

  static Future<void> check(BuildContext context, {bool force = false}) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android || myId == null) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final last = prefs.getInt(_key) ?? 0;
      final now = DateTime.now().millisecondsSinceEpoch;
      if (!force && now - last < const Duration(days: 7).inMilliseconds) return;
      final battery = await _ch.invokeMethod<bool>('batteryOk') ?? true;
      final maker = (await _ch.invokeMethod<String>('maker') ?? '').toLowerCase();
      final oem = _oems.any(maker.contains);
      final notif = (await FirebaseMessaging.instance.getNotificationSettings()).authorizationStatus == AuthorizationStatus.authorized;
      // Android 14+: the call screen over the lock screen needs "full-screen notifications" allowed.
      var fullScreen = true;
      try {
        fullScreen = (await FlutterCallkitIncoming.canUseFullScreenIntent()) != false;
      } catch (_) {}
      // The incoming-call channel itself (sound + pop-up) can be turned down by the phone (ColorOS does).
      var channel = true;
      try {
        channel = await _ch.invokeMethod<bool>('callChannelOk') ?? true;
      } catch (_) {}
      final colorOs = ['oppo', 'realme', 'oneplus'].any(maker.contains);
      if (battery && notif && fullScreen && channel && (!oem || last != 0)) return;
      await prefs.setInt(_key, now);
      if (!context.mounted) return;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('📞 ${ctx.tr('callReadyTitle')}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
              const SizedBox(height: 6),
              Text(ctx.tr('callReadyBody'), style: const TextStyle(height: 1.5)),
              const SizedBox(height: 12),
              if (!notif)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.notifications_active_outlined, color: AppColors.primary),
                  title: Text(ctx.tr('callReadyNotif')),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => FirebaseMessaging.instance.requestPermission(),
                ),
              if (!channel || colorOs)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.ring_volume, color: Color(0xFFC2255C)),
                  title: Text(ctx.tr('callReadyChannel')),
                  subtitle: Text(ctx.tr(colorOs ? 'callReadyChannelOppo' : 'callReadyChannelHint')),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => _ch.invokeMethod('openCallChannel').catchError((_) => null),
                ),
              if (!fullScreen)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.phone_in_talk, color: Color(0xFFE8590C)),
                  title: Text(ctx.tr('callReadyFullScreen')),
                  subtitle: Text(ctx.tr('callReadyFullScreenHint')),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => FlutterCallkitIncoming.requestFullIntentPermission().catchError((_) => null),
                ),
              if (!battery)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.battery_charging_full, color: Color(0xFF2B8A3E)),
                  title: Text(ctx.tr('callReadyBattery')),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => _ch.invokeMethod('requestBattery').catchError((_) => null),
                ),
              if (oem)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.autorenew, color: Color(0xFF1971C2)),
                  title: Text(ctx.tr('callReadyAutostart')),
                  subtitle: Text(ctx.tr('callReadyAutostartHint')),
                  trailing: const Icon(Icons.chevron_left),
                  onTap: () => _ch.invokeMethod('openAutostart').catchError((_) => null),
                ),
              const SizedBox(height: 8),
              TextButton(onPressed: () => Navigator.pop(ctx), child: Text(ctx.tr('done'))),
            ]),
          ),
        ),
      );
    } catch (_) {}
  }
}

/// The call itself: outgoing ([calleeId] set) or incoming ([callId] set).
class CallScreen extends StatefulWidget {
  final String? callId, calleeId;
  final String name;
  final String? avatar;
  final int? listingId;
  final bool autoAnswer;
  const CallScreen({super.key, this.callId, this.calleeId, required this.name, this.avatar, this.listingId, this.autoAnswer = false});
  @override
  State<CallScreen> createState() => _CallScreenState();
}

enum _St { preparing, calling, ringingIn, connecting, connected, ended }

class _CallScreenState extends State<CallScreen> {
  _St _st = _St.preparing;
  String _endKey = 'callEnded';
  String? _id;
  RTCPeerConnection? _pc;
  MediaStream? _local;
  RealtimeChannel? _ch;
  Timer? _poll, _ringTimeout, _clock;
  final _pendingIce = <Map<String, dynamic>>[];
  final _localIce = <Map<String, dynamic>>[];
  final _seenIce = <int>{};
  bool _remoteSet = false, _muted = false, _speaker = false, _closing = false, _rendererReady = false;
  final _renderer = RTCVideoRenderer();
  MediaStream? _remote;
  AudioPlayer? _ringer;
  Timer? _buzz;
  int _seconds = 0;

  bool get _incoming => widget.calleeId == null;

  @override
  void initState() {
    super.initState();
    _id = widget.callId;
    Calls.activeCallId = _id ?? 'outgoing';
    _renderer.initialize().then((_) {
      _rendererReady = true;
      if (_remote != null) _renderer.srcObject = _remote;
      if (mounted) setState(() {});
    }).catchError((_) {});
    unawaited(_iceServers()); // fetch relay servers now, not when answering
    if (_incoming) {
      setState(() => _st = _St.ringingIn);
      _watch();
      if (widget.autoAnswer) {
        _answer();
      } else {
        _startRinging();
      }
    } else {
      _call();
    }
  }

  @override
  void dispose() {
    _cleanup();
    super.dispose();
  }

  // Relay (TURN) servers, fetched once and kept 10 minutes; asked for while the phone is still ringing
  // so answering doesn't wait for them.
  static Future<List<Map<String, dynamic>>>? _ice;
  static DateTime _iceAt = DateTime(2000);

  static Future<List<Map<String, dynamic>>> _iceServers() {
    if (_ice == null || DateTime.now().difference(_iceAt) > const Duration(minutes: 10)) {
      _iceAt = DateTime.now();
      _ice = _fetchIce();
    }
    return _ice!;
  }

  static Future<List<Map<String, dynamic>>> _fetchIce() async {
    try {
      final r = await db.functions.invoke('call-ice').timeout(const Duration(seconds: 5));
      final list = (r.data as Map?)?['iceServers'] as List?;
      if (list != null && list.isNotEmpty) return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
    _iceAt = DateTime(2000); // try again next time
    return [
      {'urls': ['stun:stun.cloudflare.com:3478', 'stun:stun.l.google.com:19302']},
    ];
  }

  Future<void> _setupPeer() async {
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      // Phone-call audio mode (earpiece / speaker, echo cancelling); without it Android may play nothing.
      try {
        await Helper.setAndroidAudioConfiguration(AndroidAudioConfiguration.communication);
      } catch (_) {}
    }
    final pc = await createPeerConnection({'iceServers': await _iceServers(), 'sdpSemantics': 'unified-plan'});
    _pc = pc;
    _local = await navigator.mediaDevices.getUserMedia({
      'audio': {'echoCancellation': true, 'noiseSuppression': true, 'autoGainControl': true},
      'video': false,
    });
    for (final t in _local!.getTracks()) {
      t.enabled = true;
      await pc.addTrack(t, _local!);
    }
    // The other person's voice: keep the stream and play it (the web needs an element to play it).
    pc.onTrack = (e) {
      if (e.track.kind != 'audio') return;
      e.track.enabled = true;
      if (e.streams.isNotEmpty) {
        _remote = e.streams.first;
        if (_rendererReady) _renderer.srcObject = _remote;
      }
    };
    pc.onIceCandidate = (c) {
      if (c.candidate == null) return;
      final m = {'candidate': c.candidate, 'sdpMid': c.sdpMid, 'sdpMLineIndex': c.sdpMLineIndex};
      if (_id == null) {
        _localIce.add(m);
      } else {
        Repo.sendIce(_id!, m).catchError((_) {});
      }
    };
    pc.onConnectionState = (s) {
      if (!mounted) return;
      if (s == RTCPeerConnectionState.RTCPeerConnectionStateConnected && _st != _St.connected) {
        setState(() => _st = _St.connected);
        if (_id != null) Repo.callConnected(_id!).catchError((_) {});
        if (Calls._ios && _id != null) FlutterCallkitIncoming.setCallConnected(_id!).catchError((_) => null);
        _clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _seconds++);
        });
        if (!kIsWeb) Helper.setSpeakerphoneOn(_speaker).catchError((_) {});
      } else if (s == RTCPeerConnectionState.RTCPeerConnectionStateFailed) {
        _hangUp(key: 'callFailed');
      }
    };
  }

  Future<void> _call() async {
    try {
      await _setupPeer();
      final offer = await _pc!.createOffer({'offerToReceiveAudio': true});
      await _pc!.setLocalDescription(offer);
      final id = await Repo.startCall(widget.calleeId!, widget.listingId, {'sdp': offer.sdp, 'type': offer.type});
      _id = id;
      Calls.activeCallId = id;
      for (final m in _localIce) {
        Repo.sendIce(id, m).catchError((_) {});
      }
      _localIce.clear();
      if (!mounted) return;
      setState(() => _st = _St.calling);
      _watch();
      _ringTimeout = Timer(const Duration(seconds: 40), () {
        if (_st == _St.calling) {
          Repo.endCall(id, 'missed').catchError((_) {});
          _finish('callNoAnswer');
        }
      });
    } catch (e) {
      final t = '$e';
      _finish(t.contains('call_not_allowed')
          ? 'callNotAllowed'
          : t.contains('call_blocked')
              ? 'blockedCantSend'
              : t.contains('rate_limited')
                  ? 'rateLimited'
                  : t.toLowerCase().contains('permission') || t.contains('NotAllowed')
                      ? 'callMicDenied'
                      : 'callFailed');
    }
  }

  /// Our own ringing (app open): ringtone on loop + vibration every second, until answered / ended.
  void _startRinging() {
    if (kIsWeb) return;
    try {
      final p = AudioPlayer();
      _ringer = p;
      p.setAsset('assets/sounds/ring.wav').then((_) async {
        await p.setLoopMode(LoopMode.one);
        if (_st == _St.ringingIn && mounted) await p.play();
      }).catchError((_) {});
    } catch (_) {}
    HapticFeedback.vibrate();
    _buzz = Timer.periodic(const Duration(milliseconds: 1200), (_) {
      if (_st != _St.ringingIn) {
        _stopRinging();
        return;
      }
      HapticFeedback.vibrate();
    });
  }

  void _stopRinging() {
    _buzz?.cancel();
    _buzz = null;
    final p = _ringer;
    _ringer = null;
    if (p != null) p.stop().whenComplete(p.dispose).catchError((_) {});
  }

  Future<void> _answer() async {
    final id = _id;
    if (id == null || _st != _St.ringingIn) return;
    _stopRinging();
    setState(() => _st = _St.connecting);
    // iPhone, answered from the phone's call screen: that CallKit call IS the call now (audio, lock
    // screen, green bar) — closing it would hang up. It's closed when the call ends.
    if (!(Calls._ios && widget.autoAnswer)) await Calls.endRinging(id);
    try {
      final row = await Repo.callRow(id);
      if (row == null || row['status'] != 'ringing' || row['offer'] == null) {
        _finish('callEnded');
        return;
      }
      await _setupPeer();
      final offer = Map<String, dynamic>.from(row['offer'] as Map);
      await _pc!.setRemoteDescription(RTCSessionDescription(offer['sdp'] as String?, offer['type'] as String?));
      _remoteSet = true;
      await _flushIce();
      final answer = await _pc!.createAnswer({'offerToReceiveAudio': true});
      await _pc!.setLocalDescription(answer);
      await Repo.answerCall(id, {'sdp': answer.sdp, 'type': answer.type});
    } catch (e) {
      _finish('$e'.contains('call_over') ? 'callEnded' : 'callFailed');
    }
  }

  /// Listens for the other side: the answer, network candidates and hang-up (realtime + polling as backup).
  void _watch() {
    final id = _id;
    if (id == null) return;
    _ch = db
        .channel('call-$id')
        .onPostgresChanges(
          event: PostgresChangeEvent.update,
          schema: 'public',
          table: 'calls',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'id', value: id),
          callback: (p) => _onRow(p.newRecord),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.insert,
          schema: 'public',
          table: 'call_ice',
          filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'call_id', value: id),
          callback: (p) => _onIce(p.newRecord),
        )
        .subscribe();
    _poll = Timer.periodic(const Duration(milliseconds: 1500), (_) async {
      if (_closing) return;
      try {
        final row = await Repo.callRow(id);
        if (row != null) await _onRow(row);
        if (_st != _St.connected) {
          for (final r in await Repo.callIce(id)) {
            await _onIce(r);
          }
        }
      } catch (_) {}
    });
  }

  Future<void> _onRow(Map<String, dynamic> r) async {
    if (_closing) return;
    final s = r['status'];
    if (s == 'accepted' && !_incoming && !_remoteSet && r['answer'] != null) {
      _ringTimeout?.cancel();
      final a = Map<String, dynamic>.from(r['answer'] as Map);
      _remoteSet = true;
      if (mounted) setState(() => _st = _St.connecting);
      await _pc?.setRemoteDescription(RTCSessionDescription(a['sdp'] as String?, a['type'] as String?));
      await _flushIce();
    } else if (s == 'busy') {
      _finish('callBusy');
    } else if (s == 'declined') {
      _finish(_incoming ? 'callEnded' : 'callDeclined');
    } else if (s == 'missed') {
      _finish(_incoming ? 'callMissedShort' : 'callNoAnswer');
    } else if (s == 'ended') {
      _finish('callEnded');
    }
  }

  Future<void> _onIce(Map<String, dynamic> r) async {
    final rowId = (r['id'] as num?)?.toInt();
    if (rowId == null || !_seenIce.add(rowId) || r['sender_id'] == myId) return;
    final c = Map<String, dynamic>.from(r['candidate'] as Map);
    if (!_remoteSet || _pc == null) {
      _pendingIce.add(c);
      return;
    }
    await _addIce(c);
  }

  Future<void> _addIce(Map<String, dynamic> c) async {
    try {
      await _pc?.addCandidate(RTCIceCandidate(c['candidate'] as String?, c['sdpMid'] as String?, (c['sdpMLineIndex'] as num?)?.toInt()));
    } catch (_) {}
  }

  Future<void> _flushIce() async {
    final list = List<Map<String, dynamic>>.from(_pendingIce);
    _pendingIce.clear();
    for (final c in list) {
      await _addIce(c);
    }
  }

  Future<void> _hangUp({String key = 'callEnded'}) async {
    final id = _id;
    if (id != null) {
      await Repo.endCall(id, _incoming && _st == _St.ringingIn ? 'declined' : 'ended').catchError((_) {});
      await Calls.endRinging(id);
    }
    _finish(key);
  }

  void _finish(String key) {
    if (_closing) return;
    _closing = true;
    _cleanup();
    if (!mounted) return;
    setState(() {
      _st = _St.ended;
      _endKey = key;
    });
    Future<void>.delayed(const Duration(milliseconds: 1600), () {
      if (mounted) Navigator.of(context).maybePop();
    });
  }

  void _cleanup() {
    _stopRinging();
    _poll?.cancel();
    _ringTimeout?.cancel();
    _clock?.cancel();
    _ch?.unsubscribe();
    _ch = null;
    try {
      for (final t in _local?.getTracks() ?? <MediaStreamTrack>[]) {
        t.stop();
      }
      _local?.dispose();
      _pc?.close();
    } catch (_) {}
    _local = null;
    _pc = null;
    try {
      _renderer.srcObject = null;
      if (_rendererReady) _renderer.dispose();
    } catch (_) {}
    _rendererReady = false;
    _remote = null;
    if (_id != null) Calls.endRinging(_id!);
    if (Calls.activeCallId == (_id ?? 'outgoing')) Calls.activeCallId = null;
  }

  void _toggleMute() {
    setState(() => _muted = !_muted);
    for (final t in _local?.getAudioTracks() ?? <MediaStreamTrack>[]) {
      t.enabled = !_muted;
    }
  }

  void _toggleSpeaker() {
    setState(() => _speaker = !_speaker);
    if (!kIsWeb) Helper.setSpeakerphoneOn(_speaker).catchError((_) {});
  }

  String get _status => switch (_st) {
        _St.preparing => context.tr('callPreparing'),
        _St.calling => context.tr('callCalling'),
        _St.ringingIn => context.tr('callIncoming'),
        _St.connecting => context.tr('callConnecting'),
        _St.connected =>
          '${(_seconds ~/ 60).toString().padLeft(2, '0')}:${(_seconds % 60).toString().padLeft(2, '0')}',
        _St.ended => context.tr(_endKey),
      };

  Widget _round(IconData icon, Color bg, VoidCallback? onTap, {String? label, Color fg = Colors.white}) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Material(
            color: bg,
            shape: const CircleBorder(),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: Padding(padding: const EdgeInsets.all(18), child: Icon(icon, color: fg, size: 30)),
            ),
          ),
          if (label != null) ...[
            const SizedBox(height: 6),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          ],
        ],
      );

  @override
  Widget build(BuildContext context) {
    final live = _st != _St.ended;
    return PopScope(
      canPop: !live,
      child: Scaffold(
        backgroundColor: const Color(0xFF1B2333),
        body: SafeArea(
          child: Column(children: [
            // Plays the other person's audio (needed on the web; invisible).
            if (_rendererReady) SizedBox(width: 1, height: 1, child: RTCVideoView(_renderer)),
            const SizedBox(height: 59),
            CircleAvatar(
              radius: 56,
              backgroundColor: AppColors.primary.withValues(alpha: 0.25),
              backgroundImage: (widget.avatar ?? '').isEmpty ? null : NetworkImage(widget.avatar!),
              child: (widget.avatar ?? '').isEmpty ? const Icon(Icons.person, size: 56, color: Colors.white) : null,
            ),
            const SizedBox(height: 18),
            Text(widget.name.isEmpty ? context.tr('user') : widget.name,
                style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(_status, style: const TextStyle(color: Colors.white70, fontSize: 16)),
            const SizedBox(height: 6),
            Text('🔒 ${context.tr('callPrivate')}', style: const TextStyle(color: Colors.white38, fontSize: 12)),
            const Spacer(),
            if (_st == _St.ringingIn)
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _round(Icons.call_end, Colors.red, () => _hangUp(), label: context.tr('decline')),
                _round(Icons.call, const Color(0xFF2B8A3E), _answer, label: context.tr('callAnswer')),
              ])
            else if (live)
              Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
                _round(_muted ? Icons.mic_off : Icons.mic, _muted ? Colors.white : Colors.white24, _toggleMute,
                    label: context.tr('callMute'), fg: _muted ? Colors.black87 : Colors.white),
                _round(Icons.call_end, Colors.red, () => _hangUp()),
                _round(_speaker ? Icons.volume_up : Icons.volume_down, _speaker ? Colors.white : Colors.white24, _toggleSpeaker,
                    label: context.tr('callSpeaker'), fg: _speaker ? Colors.black87 : Colors.white),
              ]),
            const SizedBox(height: 60),
          ]),
        ),
      ),
    );
  }
}
