import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const BraveTube());

const _accent = Color(0xFFFF5A1F);

/// What MainActivity.kt last reported about the page.
class Playback {
  Playback([Map<Object?, Object?> m = const {}])
    : playing = m['playing'] == true,
      position = (m['position'] as num? ?? 0).toDouble(),
      duration = (m['duration'] as num? ?? 0).toDouble(),
      title = m['title'] as String? ?? '',
      blocked = (m['blocked'] as num? ?? 0).toInt(),
      bare = m['bare'] == true;

  final bool playing;
  final double position, duration;
  final String title;
  final int blocked;

  /// A video is on screen with none of YouTube's own menus over it.
  final bool bare;
}

enum Screen { none, loading, error, bar }

String clock(double seconds) {
  final s = seconds.floor();
  String two(int n) => n.toString().padLeft(2, '0');
  return s >= 3600
      ? '${s ~/ 3600}:${two(s ~/ 60 % 60)}:${two(s % 60)}'
      : '${s ~/ 60}:${two(s % 60)}';
}

/// Draws over the video. It only displays: remote keys are handled in MainActivity.kt.
class BraveTube extends StatefulWidget {
  const BraveTube({super.key});

  @override
  State<BraveTube> createState() => _BraveTubeState();
}

class _BraveTubeState extends State<BraveTube> {
  static const _channel = MethodChannel('bravetube');
  static const _fade = Duration(milliseconds: 200);

  Screen _screen = Screen.loading;
  Playback _playback = Playback();
  int _id = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler(_onCall);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _onCall(MethodCall call) async {
    final args = call.arguments as Map<Object?, Object?>? ?? const {};
    switch (call.method) {
      case 'loading' || 'error' || 'bar':
        _timer?.cancel();
        setState(() {
          _id = args['id'] as int;
          _screen = Screen.values.byName(call.method);
          // Right after a key press these are from before it; 'state' follows within milliseconds.
          _playback = Playback(args);
        });
        _hideLater();
      case 'loaded':
        _id = args['id'] as int;
        _hide();
      case 'state' when _screen == Screen.bar:
        final wasPlaying = _playback.playing;
        setState(() => _playback = Playback(args));
        if (_playback.playing != wasPlaying) _hideLater();
        // YouTube opened its own menu, or the video was closed: get out of the way.
        if (!_playback.bare) _hide();
    }
  }

  /// The bar stays up for as long as the video is paused.
  void _hideLater() {
    _timer?.cancel();
    if (_screen == Screen.bar && _playback.playing) {
      _timer = Timer(const Duration(seconds: 4), _hide);
    }
  }

  void _hide() {
    _timer?.cancel();
    setState(() => _screen = Screen.none);
    final id = _id;
    _timer = Timer(_fade, () => _channel.invokeMethod<void>('hidden', id));
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: ThemeData.dark(),
      home: Material(
        type: MaterialType.transparency,
        child: AnimatedSwitcher(
          duration: _fade,
          child: switch (_screen) {
            Screen.none => const SizedBox.expand(),
            Screen.loading => const MessageScreen('Starting…', busy: true),
            Screen.error => const MessageScreen(
              'Can’t reach YouTube',
              hint:
                  'Check the TV’s internet connection.\nOK to try again  ·  Back to exit',
            ),
            Screen.bar => ControlBar(_playback),
          },
        ),
      ),
    );
  }
}

class MessageScreen extends StatelessWidget {
  const MessageScreen(this.text, {super.key, this.hint, this.busy = false});

  final String text;
  final String? hint;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Colors.black,
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.shield, color: _accent, size: 72),
            const SizedBox(height: 20),
            Text(text, style: const TextStyle(fontSize: 26)),
            if (hint case final hint?)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  hint,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 16,
                    color: Colors.white70,
                    height: 1.6,
                  ),
                ),
              ),
            if (busy)
              const Padding(
                padding: EdgeInsets.only(top: 28),
                child: SizedBox(
                  width: 160,
                  child: LinearProgressIndicator(color: _accent),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class ControlBar extends StatelessWidget {
  const ControlBar(this.playback, {super.key});

  final Playback playback;

  @override
  Widget build(BuildContext context) {
    final p = playback;
    return Align(
      alignment: Alignment.bottomCenter,
      child: Container(
        // TVs can cut off the edges of the picture: keep 5% free on every side.
        padding: const EdgeInsets.fromLTRB(48, 56, 48, 28),
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Colors.transparent, Color(0xF2000000)],
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    p.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(width: 24),
                const Icon(Icons.shield, color: _accent, size: 18),
                const SizedBox(width: 6),
                Text(
                  '${p.blocked} ads blocked',
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                minHeight: 6,
                value: p.duration > 0
                    ? (p.position / p.duration).clamp(0, 1)
                    : 0,
                color: _accent,
                backgroundColor: Colors.white24,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(clock(p.position), style: const TextStyle(fontSize: 14)),
                // A live stream has no length.
                Text(
                  p.duration > 0 ? clock(p.duration) : 'Live',
                  style: const TextStyle(fontSize: 14),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                const KeyHint('Back', Icons.stop_rounded, 'Stop'),
                const KeyHint('Left', Icons.replay_10_rounded, '−10 s'),
                KeyHint(
                  'OK',
                  p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  p.playing ? 'Pause' : 'Play',
                  big: true,
                ),
                const KeyHint('Right', Icons.forward_10_rounded, '+10 s'),
                const KeyHint('Down', Icons.tune_rounded, 'YouTube menu'),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A control and the remote key that triggers it.
class KeyHint extends StatelessWidget {
  const KeyHint(
    this.remoteKey,
    this.icon,
    this.label, {
    super.key,
    this.big = false,
  });

  final String remoteKey, label;
  final IconData icon;
  final bool big;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 130,
      child: Column(
        children: [
          Container(
            width: big ? 60 : 48,
            height: big ? 60 : 48,
            decoration: BoxDecoration(
              color: big ? Colors.white : Colors.white12,
              shape: BoxShape.circle,
            ),
            child: Icon(
              icon,
              size: big ? 38 : 28,
              color: big ? Colors.black : Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$remoteKey  ',
                  style: const TextStyle(
                    color: _accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(text: label),
              ],
            ),
            maxLines: 1,
            style: const TextStyle(fontSize: 13),
          ),
        ],
      ),
    );
  }
}
