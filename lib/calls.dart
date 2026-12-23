import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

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
  await Calls.showIncoming(m.data);
}

/// In-app voice calls: ringing (CallKit on Android, in-app screen on the web) and opening the call screen.
class Calls {
  Calls._();
  static bool _started = false;
  static String? activeCallId;
  static RealtimeChannel? _webRing;
  static final _shown = <String>{};

  static bool get _callkit => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  /// Call once at start-up (after Supabase is ready).
  static Future<void> init() async {
    if (_started) return;
    _started = true;
    if (_callkit) {
      FlutterCallkitIncoming.onEvent.listen((event) {
        if (event == null) return;
        final body = Map<String, dynamic>.from(event.body as Map? ?? const {});
        final id = '${body['id'] ?? ''}';
        if (id.isEmpty) return;
        switch (event.event) {
          case Event.actionCallAccept:
            _openIncoming(id, '${body['nameCaller'] ?? ''}', body['avatar'] as String?, autoAnswer: true);
          case Event.actionCallDecline:
            Repo.endCall(id, 'declined').catchError((_) {});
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
    db.auth.onAuthStateChange.listen((_) => _listenWeb());
    _listenWeb();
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
            if (_callkit) {
              // App open on Android: ring with the phone's call screen (falls back to ours).
              try {
                await showIncoming({'call_id': '${r['id']}', 'name': name, 'avatar': avatar ?? ''});
                return;
              } catch (_) {}
            }
            _openIncoming('${r['id']}', name, avatar);
          },
        )
        .subscribe();
  }

  /// Foreground push (Android): show the ringing screen too.
  static Future<void> showIncoming(Map<String, dynamic> data) async {
    final id = '${data['call_id'] ?? ''}';
    if (id.isEmpty || id == activeCallId || !_shown.add(id)) return;
    if (!_callkit) return;
    final avatar = '${data['avatar'] ?? ''}';
    await FlutterCallkitIncoming.showCallkitIncoming(CallKitParams(
      id: id,
      nameCaller: '${data['name'] ?? ''}'.isEmpty ? 'قطعتك' : '${data['name']}',
      appName: 'قطعتك',
      avatar: avatar.isEmpty ? null : avatar,
      handle: 'مكالمة صوتية من قطعتك',
      type: 0,
      duration: 40000,
      textAccept: 'رد',
      textDecline: 'رفض',
      missedCallNotification: NotificationParams(showNotification: false),
      android: AndroidParams(
        isCustomNotification: true,
        isShowLogo: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#E8590C',
        actionColor: '#2B8A3E',
        incomingCallNotificationChannelName: 'مكالمات قطعتك',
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

  static Future<void> endRinging(String id) async {
    if (_callkit) {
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
  static const _key = 'call_ready_asked';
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
      if (battery && notif && (!oem || last != 0)) return;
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
    if (_incoming) {
      setState(() => _st = _St.ringingIn);
      _watch();
      if (widget.autoAnswer) _answer();
    } else {
      _call();
    }
  }

  @override
  void dispose() {
    _cleanup();
    super.dispose();
  }

  Future<List<Map<String, dynamic>>> _iceServers() async {
    try {
      final r = await db.functions.invoke('call-ice');
      final list = (r.data as Map?)?['iceServers'] as List?;
      if (list != null && list.isNotEmpty) return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {}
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
        _clock ??= Timer.periodic(const Duration(seconds: 1), (_) {
          if (mounted) setState(() => _seconds++);
        });
        try {
          Helper.setSpeakerphoneOn(_speaker);
        } catch (_) {}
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

  Future<void> _answer() async {
    final id = _id;
    if (id == null || _st != _St.ringingIn) return;
    setState(() => _st = _St.connecting);
    await Calls.endRinging(id);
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
    try {
      Helper.setSpeakerphoneOn(_speaker);
    } catch (_) {}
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
