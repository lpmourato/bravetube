import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const BraveTube());

/// Teal: stays clear of YouTube's red and of anything orange.
const _accent = Color(0xFF2DD4BF);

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

class Option {
  const Option(this.id, this.label);
  final String id, label;
}

/// One row of the gear menu: what it changes, what it is set to and what it can be set to.
class Section {
  Section(this.kind, this.current, this.options);

  factory Section.from(String kind, Map<String, dynamic> m) =>
      Section(kind, m['current'] as String, [
        for (final o in m['options'] as List)
          Option(o['id'] as String, o['label'] as String),
      ]);

  static const titles = {
    'quality': 'Quality',
    'speed': 'Speed',
    'captions': 'Captions',
  };
  static const icons = {
    'quality': Icons.high_quality_rounded,
    'speed': Icons.speed_rounded,
    'captions': Icons.closed_caption_rounded,
  };

  final String kind;
  String current;
  final List<Option> options;

  String get title => titles[kind] ?? kind;
  IconData get icon => icons[kind] ?? Icons.tune_rounded;
  int get index =>
      options.indexWhere((o) => o.id == current).clamp(0, options.length - 1);
  String get value => options
      .firstWhere((o) => o.id == current, orElse: () => options.first)
      .label;
}

/// Where the arrow keys are in the gear menu.
class MenuState {
  MenuState(this.sections);

  /// [json] is what controls.js `settings()` returns.
  factory MenuState.parse(String json) {
    final all = jsonDecode(json) as Map<String, dynamic>;
    return MenuState([
      for (final kind in Section.titles.keys)
        if (all[kind] case final Map<String, dynamic> m
            when (m['options'] as List).isNotEmpty)
          Section.from(kind, m),
    ]);
  }

  final List<Section> sections;
  Section? open; // the list being chosen from; null while on the main list
  int cursor = 0;

  int get length => (open?.options.length ?? sections.length);

  /// Moves the cursor. Returns the choice to apply when [key] was OK on a value, or null.
  /// [close] is set when Back should leave the menu.
  (Option, Section)? press(String key, void Function() close) {
    switch (key) {
      case 'up':
        cursor = (cursor - 1).clamp(0, length - 1);
      case 'down':
        cursor = (cursor + 1).clamp(0, length - 1);
      case 'ok' || 'right':
        if (open == null) {
          open = sections[cursor];
          cursor = open!.index;
        } else if (key == 'ok') {
          final section = open!, choice = section.options[cursor];
          section.current = choice.id;
          cursor = sections.indexOf(section);
          open = null;
          return (choice, section);
        }
      case 'left' || 'back':
        if (open == null) {
          close();
        } else {
          cursor = sections.indexOf(open!);
          open = null;
        }
    }
    return null;
  }
}

enum Screen { none, loading, error, bar, menu }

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
  MenuState? _menu;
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
    final args = call.arguments is Map
        ? call.arguments as Map<Object?, Object?>
        : const <Object?, Object?>{};
    switch (call.method) {
      case 'menu':
        final menu = MenuState.parse(args['sections'] as String);
        if (menu.sections.isEmpty) return;
        _timer?.cancel();
        setState(() {
          _id = args['id'] as int;
          _screen = Screen.menu;
          _menu = menu;
        });
        _idle();
      case 'key' when _screen == Screen.menu:
        setState(() {
          final choice = _menu!.press(call.arguments as String, _closeMenu);
          if (choice != null) {
            _channel.invokeMethod<void>('apply', {
              'kind': choice.$2.kind,
              'id': choice.$1.id,
            });
          }
        });
        if (_screen == Screen.menu) _idle();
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

  /// The menu closes by itself after a while without a key.
  void _idle() {
    _timer?.cancel();
    _timer = Timer(const Duration(seconds: 15), _closeMenu);
  }

  void _closeMenu() {
    _channel.invokeMethod<void>('closed');
    _hide();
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
            Screen.menu => SettingsMenu(_menu!),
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
                const RoundIcon(Icons.stop_rounded),
                const RoundIcon(Icons.replay_10_rounded),
                RoundIcon(
                  p.playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                  big: true,
                ),
                const RoundIcon(Icons.forward_10_rounded),
                const RoundIcon(Icons.settings_rounded),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A control of the bar. Its remote key is not written out: the icon says what it does.
class RoundIcon extends StatelessWidget {
  const RoundIcon(this.icon, {super.key, this.big = false});

  final IconData icon;
  final bool big;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: big ? 64 : 52,
      height: big ? 64 : 52,
      decoration: BoxDecoration(
        color: big ? _accent : Colors.white12,
        shape: BoxShape.circle,
      ),
      child: Icon(
        icon,
        size: big ? 40 : 30,
        color: big ? Colors.black : Colors.white,
      ),
    );
  }
}

/// The gear menu: a list on the right with the settings, then the values of the one chosen.
class SettingsMenu extends StatelessWidget {
  const SettingsMenu(this.menu, {super.key});

  final MenuState menu;

  @override
  Widget build(BuildContext context) {
    final open = menu.open;
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        width: 460,
        margin: const EdgeInsets.fromLTRB(0, 48, 48, 48),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: const Color(0xEB0B1215),
          borderRadius: BorderRadius.circular(16),
        ),
        child: ListView(
          shrinkWrap: true,
          children: [
            if (open != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 12),
                child: Row(
                  children: [
                    Icon(open.icon, color: _accent, size: 22),
                    const SizedBox(width: 10),
                    Text(
                      open.title,
                      style: const TextStyle(
                        fontSize: 18,
                        color: Colors.white70,
                      ),
                    ),
                  ],
                ),
              ),
            if (open == null)
              for (final (i, section) in menu.sections.indexed)
                MenuRow(
                  selected: i == menu.cursor,
                  icon: section.icon,
                  text: section.title,
                  trailing: section.value,
                )
            else
              for (final (i, option) in open.options.indexed)
                MenuRow(
                  selected: i == menu.cursor,
                  text: option.label,
                  checked: option.id == open.current,
                ),
          ],
        ),
      ),
    );
  }
}

class MenuRow extends StatelessWidget {
  const MenuRow({
    super.key,
    required this.selected,
    required this.text,
    this.icon,
    this.trailing,
    this.checked = false,
  });

  final bool selected, checked;
  final String text;
  final String? trailing;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final color = selected ? Colors.black : Colors.white;
    return Container(
      height: 56,
      margin: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
      padding: const EdgeInsets.symmetric(horizontal: 12),
      decoration: BoxDecoration(
        color: selected ? _accent : Colors.transparent,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 26),
            const SizedBox(width: 14),
          ],
          Expanded(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 20, color: color),
            ),
          ),
          // The value is capped, not shared out: "English (auto-generated)" is long.
          if (trailing != null)
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 250),
              child: Text(
                trailing!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 18,
                  color: selected ? Colors.black87 : Colors.white60,
                ),
              ),
            ),
          if (checked)
            Icon(
              Icons.check_rounded,
              color: selected ? Colors.black : _accent,
              size: 26,
            ),
        ],
      ),
    );
  }
}
