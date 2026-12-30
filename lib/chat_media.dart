import 'dart:async';
import 'dart:typed_data';

import 'package:cross_file/cross_file.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import 'l10n/strings.dart';
import 'repo.dart';
import 'widgets.dart';

/// A recorded voice note, ready to upload.
class VoiceNote {
  final Uint8List bytes;
  final String contentType, ext;
  final int ms;
  const VoiceNote(this.bytes, this.contentType, this.ext, this.ms);
}

String _clock(int ms) {
  final s = (ms / 1000).round();
  return '${s ~/ 60}:${(s % 60).toString().padLeft(2, '0')}';
}

/// Mic button: tap to record (up to a minute), tap again to send, ✕ to cancel.
/// [left] says how many voice notes are left today; [onDone] uploads and sends.
class VoiceRecorderButton extends StatefulWidget {
  final Future<int> Function() left;
  final Future<void> Function(VoiceNote note) onDone;
  final bool enabled;
  const VoiceRecorderButton({super.key, required this.left, required this.onDone, this.enabled = true});
  @override
  State<VoiceRecorderButton> createState() => _VoiceRecorderButtonState();
}

class _VoiceRecorderButtonState extends State<VoiceRecorderButton> {
  static const _max = Duration(seconds: 60);
  final _rec = AudioRecorder();
  final _watch = Stopwatch();
  Timer? _tick;
  bool _recording = false, _busy = false;
  String _type = 'audio/mp4', _ext = 'm4a';

  @override
  void dispose() {
    _tick?.cancel();
    _rec.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      if (await widget.left() <= 0) {
        if (mounted) showSnack(context, context.tr('voiceLimit'));
        return;
      }
      if (!await _rec.hasPermission()) {
        if (mounted) showSnack(context, context.tr('micPermission'));
        return;
      }
      var encoder = AudioEncoder.aacLc;
      _type = 'audio/mp4';
      _ext = 'm4a';
      if (kIsWeb && !await _rec.isEncoderSupported(AudioEncoder.aacLc)) {
        encoder = AudioEncoder.opus;
        _type = 'audio/webm';
        _ext = 'webm';
      }
      final path = kIsWeb ? '' : '${(await getTemporaryDirectory()).path}/voice_${DateTime.now().millisecondsSinceEpoch}.$_ext';
      await _rec.start(RecordConfig(encoder: encoder, bitRate: 48000, sampleRate: 22050, numChannels: 1), path: path);
      _watch
        ..reset()
        ..start();
      _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
        if (!mounted) return;
        if (_watch.elapsed >= _max) {
          _stop(send: true);
        } else {
          setState(() {});
        }
      });
      if (mounted) setState(() => _recording = true);
    } catch (e) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stop({required bool send}) async {
    if (!_recording) return;
    _tick?.cancel();
    _watch.stop();
    final ms = _watch.elapsedMilliseconds;
    setState(() {
      _recording = false;
      _busy = send;
    });
    try {
      final path = await _rec.stop();
      if (!send || path == null || ms < 700) return;
      final bytes = await XFile(path).readAsBytes();
      await widget.onDone(VoiceNote(bytes, _type, _ext, ms));
    } catch (_) {
      if (mounted) showSnack(context, context.tr('error'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_recording) {
      return Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(
          tooltip: context.tr('cancel'),
          onPressed: () => _stop(send: false),
          icon: const Icon(Icons.close),
        ),
        Text(_clock(_watch.elapsedMilliseconds), style: const TextStyle(color: Colors.red, fontWeight: FontWeight.w700)),
        IconButton(
          tooltip: context.tr('sendVoice'),
          onPressed: () => _stop(send: true),
          icon: const Icon(Icons.stop_circle, color: Colors.red),
        ),
      ]);
    }
    return IconButton(
      tooltip: context.tr('recordVoice'),
      onPressed: widget.enabled && !_busy ? _start : null,
      icon: _busy
          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          : const Icon(Icons.mic_none),
    );
  }
}

/// Play / pause a voice note inside a chat bubble.
class VoiceBubble extends StatefulWidget {
  final String url;
  final int? ms;
  final Color color;
  const VoiceBubble({super.key, required this.url, this.ms, required this.color});
  @override
  State<VoiceBubble> createState() => _VoiceBubbleState();
}

class _VoiceBubbleState extends State<VoiceBubble> {
  AudioPlayer? _player;
  bool _loading = false;

  @override
  void dispose() {
    _player?.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    final p = _player ??= AudioPlayer();
    try {
      if (p.playing) {
        await p.pause();
        return;
      }
      if (p.audioSource == null) {
        setState(() => _loading = true);
        final url = await Repo.chatMediaUrl(widget.url);
        if (url == null) throw 'no url';
        try {
          await p.setUrl(url);
        } catch (_) {
          // The link may have expired in a long session: get a fresh one and try once more.
          final fresh = await Repo.chatMediaUrl(widget.url, refresh: true);
          if (fresh == null) rethrow;
          await p.setUrl(fresh);
        }
        if (mounted) setState(() => _loading = false);
      }
      if (p.processingState == ProcessingState.completed) await p.seek(Duration.zero);
      await p.play();
    } catch (_) {
      if (mounted) {
        setState(() => _loading = false);
        showSnack(context, context.tr('error'));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = _player;
    return SizedBox(
      width: 190,
      child: StreamBuilder<PlayerState>(
        stream: p?.playerStateStream,
        builder: (context, s) {
          final playing = s.data?.playing == true && s.data?.processingState != ProcessingState.completed;
          return Row(children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: _toggle,
              icon: _loading
                  ? SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2, color: widget.color))
                  : Icon(playing ? Icons.pause_circle_filled : Icons.play_circle_fill, color: widget.color, size: 34),
            ),
            Expanded(
              child: StreamBuilder<Duration>(
                stream: p?.positionStream,
                builder: (context, pos) {
                  final total = p?.duration?.inMilliseconds ?? widget.ms ?? 0;
                  final at = pos.data?.inMilliseconds ?? 0;
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                    LinearProgressIndicator(
                      value: total > 0 ? (at / total).clamp(0, 1).toDouble() : 0,
                      color: widget.color,
                      backgroundColor: widget.color.withValues(alpha: 0.25),
                    ),
                    const SizedBox(height: 4),
                    Text('🎤 ${_clock(playing || at > 0 ? at : total)}', style: TextStyle(fontSize: 12, color: widget.color)),
                  ]);
                },
              ),
            ),
          ]);
        },
      ),
    );
  }
}


/// A chat / Support photo from the private bucket (opened with a signed link).
class ChatImage extends StatelessWidget {
  final String value;
  final BoxFit fit;
  const ChatImage(this.value, {super.key, this.fit = BoxFit.cover});
  @override
  Widget build(BuildContext context) => FutureBuilder<String?>(
        future: Repo.chatMediaUrl(value),
        builder: (context, s) => s.connectionState != ConnectionState.done
            ? const Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2)))
            : NetImage(s.data, fit: fit),
      );
}
