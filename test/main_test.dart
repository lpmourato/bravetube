import 'package:bravetube/main.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('clock', () {
    expect(clock(0), '0:00');
    expect(clock(65.9), '1:05');
    expect(clock(10918), '3:01:58');
  });

  testWidgets('bar follows playback, hides itself and tells the activity', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1920, 1080);
    tester.view.devicePixelRatio = 2; // the TV reports 320 dpi
    addTearDown(tester.view.reset);
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('bravetube');
    final hidden = <Object?>[];
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => hidden.add(call.arguments),
    );
    Future<void> send(String method, Map<String, Object> args) async {
      await messenger.handlePlatformMessage(
        'bravetube',
        channel.codec.encodeMethodCall(MethodCall(method, args)),
        (_) {},
      );
      await tester.pump(const Duration(milliseconds: 250));
    }

    const video = {
      'bare': true,
      'playing': true,
      'position': 30,
      'duration': 120.5,
      'title': 'Cats',
      'blocked': 7,
    };
    await tester.pumpWidget(const BraveTube());
    expect(find.text('Starting…'), findsOneWidget);

    await send('bar', {...video, 'id': 1});
    expect(find.text('Cats'), findsOneWidget);
    expect(find.text('7 ads blocked'), findsOneWidget);
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    expect(find.byIcon(Icons.settings_rounded), findsOneWidget);
    expect(find.textContaining('Pause'), findsNothing); // icons only

    await send('state', {...video, 'playing': false});
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.pump(const Duration(seconds: 30)); // stays while paused
    expect(find.byType(ControlBar), findsOneWidget);
    await send('state', video);

    // a key press restarts the countdown
    await tester.pump(const Duration(seconds: 3));
    await send('bar', {...video, 'id': 2});
    await tester.pump(const Duration(seconds: 3));
    expect(find.byType(ControlBar), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ControlBar), findsNothing);
    expect(hidden, [2]);

    // YouTube's own menu opened
    await send('bar', {...video, 'id': 3});
    await send('state', {...video, 'bare': false});
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(ControlBar), findsNothing);
    expect(hidden, [2, 3]);
  });

  test('menu: parse, move, choose, leave', () {
    final menu = MenuState.parse(
      '{"quality":{"current":"auto","options":[{"id":"auto","label":"Auto"},{"id":"hd720","label":"720p"},{"id":"large","label":"480p"}]},'
      '"speed":{"current":"1","options":[{"id":"1","label":"Normal"},{"id":"2","label":"2×"}]},'
      '"captions":{"current":"off","options":[]}}',
    );
    var closed = 0;
    expect(menu.sections.map((s) => s.kind), [
      'quality',
      'speed',
    ]); // no captions to choose from: no row
    expect(menu.press('down', () => closed++), isNull);
    expect(menu.cursor, 1);
    menu.press('down', () => closed++);
    expect(menu.cursor, 1); // stops at the last row

    menu.press('up', () => closed++);
    menu.press('ok', () => closed++); // into Quality, on the current value
    expect(menu.open?.kind, 'quality');
    expect(menu.cursor, 0);
    menu.press('down', () => closed++);
    menu.press('down', () => closed++);
    final choice = menu.press('ok', () => closed++)!;
    expect((choice.$1.id, choice.$2.kind), ('large', 'quality'));
    expect(menu.open, isNull);
    expect(menu.sections.first.value, '480p');
    expect(menu.cursor, 0); // back on Quality

    menu.press('right', () => closed++);
    menu.press('left', () => closed++); // out of the list, not out of the menu
    expect(closed, 0);
    menu.press('back', () => closed++);
    expect(closed, 1);
  });

  testWidgets(
    'menu opens on the activity\'s call, takes keys and reports the choice',
    (tester) async {
      tester.view.physicalSize = const Size(1920, 1080);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      final messenger = tester.binding.defaultBinaryMessenger;
      const channel = MethodChannel('bravetube');
      final calls = <String>[];
      messenger.setMockMethodCallHandler(
        channel,
        (call) async => calls.add('${call.method} ${call.arguments}'),
      );
      Future<void> send(String method, Object args) async {
        await messenger.handlePlatformMessage(
          'bravetube',
          channel.codec.encodeMethodCall(MethodCall(method, args)),
          (_) {},
        );
        await tester.pump(const Duration(milliseconds: 250));
      }

      await tester.pumpWidget(const BraveTube());
      await send('menu', {
        'id': 1,
        'sections':
            '{"speed":{"current":"1","options":[{"id":"1","label":"Normal"},{"id":"2","label":"2×"}]}}',
      });
      expect(find.text('Speed'), findsOneWidget);
      expect(find.text('Normal'), findsOneWidget);
      await send('state', {'bare': false}); // page news does not close it
      expect(find.text('Speed'), findsOneWidget);

      await send('key', 'ok');
      await send('key', 'down');
      await send('key', 'ok');
      expect(calls, contains('apply {kind: speed, id: 2}'));
      expect(
        find.text('2×'),
        findsOneWidget,
      ); // main list again, with the new value

      await send('key', 'back');
      expect(calls, contains('closed null'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.byType(SettingsMenu), findsNothing);
    },
  );
}
