import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const BraveTube());

/// Teal: stays clear of YouTube's red and of anything orange.
const _accent = Color(0xFF2DD4BF);

enum Screen { none, loading, error }

/// Draws the loading and error screens over the page. Remote keys are handled in MainActivity.kt.
class BraveTube extends StatefulWidget {
  const BraveTube({super.key});

  @override
  State<BraveTube> createState() => _BraveTubeState();
}

class _BraveTubeState extends State<BraveTube> {
  static const _channel = MethodChannel('bravetube');
  static const _fade = Duration(milliseconds: 200);

  Screen _screen = Screen.loading;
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
    final args = call.arguments as Map<Object?, Object?>;
    _id = args['id'] as int;
    switch (call.method) {
      case 'loading' || 'error':
        _timer?.cancel();
        setState(() => _screen = Screen.values.byName(call.method));
      case 'loaded':
        _timer?.cancel();
        setState(() => _screen = Screen.none);
        _timer = Timer(_fade, () => _channel.invokeMethod<void>('hidden', _id));
    }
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
