import 'package:bravetube/main.dart';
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
    expect(find.textContaining('Pause'), findsOneWidget);

    await send('state', {...video, 'playing': false});
    expect(find.textContaining('Play'), findsOneWidget);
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
}
