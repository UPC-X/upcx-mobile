import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:just_audio/just_audio.dart';
import 'package:path_provider/path_provider.dart';
import 'package:record/record.dart';

import '../../core/l10n/locale_controller.dart';
import '../../core/theme/upcx_theme.dart';

/// Mirrors the API: a voice note lasts from half a second to two minutes.
const minVoiceNote = Duration(milliseconds: 500);
const maxVoiceNote = Duration(minutes: 2);

/// "0:07", "1:42".
String voiceClock(Duration value) {
  final seconds = value.inSeconds;
  return '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';
}

/// Records one voice note into a temporary file.
abstract class VoiceRecorder {
  /// False when the microphone is not allowed.
  Future<bool> start();

  /// The recorded file, or null when nothing was recorded.
  Future<String?> stop();
  Future<void> cancel();
  Future<void> dispose();
}

/// AAC in MP4, mono and light: about 6 KB per second of speech.
class _MicrophoneRecorder implements VoiceRecorder {
  final _recorder = AudioRecorder();

  @override
  Future<bool> start() async {
    if (!await _recorder.hasPermission()) return false;
    final folder = await getTemporaryDirectory();
    await _recorder.start(
      const RecordConfig(
        encoder: AudioEncoder.aacLc,
        bitRate: 48000,
        sampleRate: 44100,
        numChannels: 1,
      ),
      path:
          '${folder.path}/upcx-voice-${DateTime.now().microsecondsSinceEpoch}.m4a',
    );
    return true;
  }

  @override
  Future<String?> stop() => _recorder.stop();

  @override
  Future<void> cancel() => _recorder.cancel();

  @override
  Future<void> dispose() => _recorder.dispose();
}

/// The recorder the chat uses; tests replace it.
VoiceRecorder Function() createVoiceRecorder = _MicrophoneRecorder.new;

/// Takes the place of the composer while recording: discard on the left, the
/// running time in the middle, send on the right. Two minutes send by
/// themselves.
class VoiceRecordingBar extends StatefulWidget {
  const VoiceRecordingBar({
    super.key,
    required this.onSend,
    required this.onClose,
    required this.onDenied,
  });

  final void Function(String path, Duration length) onSend;
  final VoidCallback onClose;
  final VoidCallback onDenied;

  @override
  State<VoiceRecordingBar> createState() => _VoiceRecordingBarState();
}

class _VoiceRecordingBarState extends State<VoiceRecordingBar> {
  final VoiceRecorder _recorder = createVoiceRecorder();
  final _watch = Stopwatch();
  Timer? _tick;
  bool _started = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    unawaited(_start());
  }

  Future<void> _start() async {
    final allowed = await _recorder.start().catchError((_) => false);
    if (!mounted) return;
    if (!allowed) {
      _done = true;
      widget.onDenied();
      return;
    }
    _watch.start();
    _tick = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!mounted) return;
      if (_watch.elapsed >= maxVoiceNote) {
        unawaited(_send());
      } else {
        setState(() {});
      }
    });
    setState(() => _started = true);
  }

  Future<void> _send() async {
    if (_done) return;
    _done = true;
    _tick?.cancel();
    _watch.stop();
    final length = _watch.elapsed > maxVoiceNote
        ? maxVoiceNote
        : _watch.elapsed;
    final path = await _recorder.stop().catchError((_) => null);
    if (!mounted) return;
    if (path == null || length < minVoiceNote) {
      if (path != null) {
        unawaited(File(path).delete().catchError((_) => File(path)));
      }
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: UiText('Mantén la grabación al menos un segundo.'),
        ),
      );
      widget.onClose();
      return;
    }
    widget.onSend(path, length);
  }

  Future<void> _discard() async {
    if (_done) return;
    _done = true;
    _tick?.cancel();
    await _recorder.cancel().catchError((_) {});
    widget.onClose();
  }

  @override
  void dispose() {
    _tick?.cancel();
    if (!_done) unawaited(_recorder.cancel().catchError((_) {}));
    unawaited(_recorder.dispose().catchError((_) {}));
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          child: Row(
            children: [
              IconButton(
                tooltip: translate('Descartar nota de voz'),
                onPressed: _discard,
                icon: const Icon(Icons.delete_outline),
              ),
              Icon(
                Icons.fiber_manual_record,
                size: 12,
                color: _started ? upcxGranate : upcxMuted,
              ),
              const SizedBox(width: 8),
              Text(
                voiceClock(_watch.elapsed),
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: UiText(
                  _started ? 'Grabando' : 'Preparando el micrófono',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: upcxMuted),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(width: 8),
      SizedBox(
        width: 48,
        height: 48,
        child: FilledButton(
          style: FilledButton.styleFrom(
            minimumSize: const Size(48, 48),
            padding: EdgeInsets.zero,
            shape: const CircleBorder(),
          ),
          onPressed: _started ? _send : null,
          child: Icon(
            Icons.send,
            size: 20,
            semanticLabel: translate('Enviar nota de voz'),
          ),
        ),
      ),
    ],
  );
}

/// Plays a voice note of the thread. The audio is private, so it is fetched
/// with the session headers into a temporary file the first time it plays.
class VoiceNotePlayer extends StatefulWidget {
  const VoiceNotePlayer({
    super.key,
    required this.messageId,
    required this.url,
    required this.headers,
    required this.length,
    required this.onDark,
  });

  final String messageId;
  final String? url;
  final Map<String, String> headers;
  final Duration? length;
  final bool onDark;

  @override
  State<VoiceNotePlayer> createState() => _VoiceNotePlayerState();
}

class _VoiceNotePlayerState extends State<VoiceNotePlayer> {
  AudioPlayer? _player;
  final _subscriptions = <StreamSubscription<Object?>>[];
  Duration _position = Duration.zero;
  bool _playing = false;
  bool _loading = false;

  Future<String> _file() async {
    final folder = await getTemporaryDirectory();
    final cached = File('${folder.path}/upcx-voice-${widget.messageId}');
    if (await cached.exists() && await cached.length() > 0) return cached.path;
    final response = await http.get(
      Uri.parse(widget.url!),
      headers: widget.headers,
    );
    if (response.statusCode != 200) {
      throw HttpException('voice ${response.statusCode}');
    }
    await cached.writeAsBytes(response.bodyBytes, flush: true);
    return cached.path;
  }

  Future<void> _toggle() async {
    final player = _player;
    if (player != null) {
      return _playing ? player.pause() : player.play();
    }
    setState(() => _loading = true);
    try {
      final created = AudioPlayer();
      await created.setFilePath(await _file());
      _subscriptions
        ..add(
          created.positionStream.listen((value) {
            if (mounted) setState(() => _position = value);
          }),
        )
        ..add(
          created.playerStateStream.listen((state) {
            if (!mounted) return;
            if (state.processingState == ProcessingState.completed) {
              unawaited(created.pause());
              unawaited(created.seek(Duration.zero));
            }
            setState(
              () => _playing =
                  state.playing &&
                  state.processingState != ProcessingState.completed,
            );
          }),
        );
      _player = created;
      if (mounted) setState(() => _loading = false);
      unawaited(created.play());
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: UiText('No se pudo reproducir la nota de voz.'),
        ),
      );
    }
  }

  @override
  void dispose() {
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    unawaited(_player?.dispose());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ink = widget.onDark ? Colors.white : upcxInk;
    final total = widget.length ?? Duration.zero;
    final progress = total.inMilliseconds == 0
        ? 0.0
        : (_position.inMilliseconds / total.inMilliseconds).clamp(0.0, 1.0);
    final shown = _playing || _position > Duration.zero ? _position : total;
    return SizedBox(
      width: 220,
      child: Row(
        children: [
          SizedBox(
            width: 40,
            height: 40,
            child: _loading
                ? Padding(
                    padding: const EdgeInsets.all(10),
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: ink,
                    ),
                  )
                : IconButton(
                    padding: EdgeInsets.zero,
                    tooltip: translate(
                      _playing
                          ? 'Pausar nota de voz'
                          : 'Reproducir nota de voz',
                    ),
                    onPressed: widget.url == null ? null : _toggle,
                    icon: Icon(
                      _playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                      color: ink,
                      size: 30,
                    ),
                  ),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 4,
                color: ink,
                backgroundColor: ink.withValues(alpha: 0.25),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text(
            voiceClock(shown),
            style: TextStyle(
              color: ink,
              fontSize: 12,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
