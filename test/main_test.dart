import 'package:bravetube/main.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('loading screen goes away when the page has loaded', (
    tester,
  ) async {
    final messenger = tester.binding.defaultBinaryMessenger;
    const channel = MethodChannel('bravetube');
    final hidden = <Object?>[];
    messenger.setMockMethodCallHandler(
      channel,
      (call) async => hidden.add(call.arguments),
    );
    Future<void> send(String method) async {
      await messenger.handlePlatformMessage(
        'bravetube',
        channel.codec.encodeMethodCall(MethodCall(method, {'id': 3})),
        (_) {},
      );
      await tester.pump(const Duration(milliseconds: 250));
    }

    await tester.pumpWidget(const BraveTube());
    expect(find.text('Starting…'), findsOneWidget);
    await send('error');
    expect(find.text('Can’t reach YouTube'), findsOneWidget);
    await send('loaded');
    expect(find.byType(MessageScreen), findsNothing);
    await tester.pump(const Duration(milliseconds: 300));
    expect(hidden, [3]);
  });
}
