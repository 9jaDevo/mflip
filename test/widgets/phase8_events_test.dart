import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/app.dart';
import 'package:mflip/features/events/event_route.dart';

void main() {
  test('recognizes only the three registered event URLs', () {
    for (final event in PromotionalEvent.values) {
      expect(PromotionalEvent.parse('mflip://event/${event.slug}'), event);
    }
    for (final input in [
      'https://event/chapter-launch',
      'mflip://other/chapter-launch',
      'mflip://event/chapter-launch?reward=100',
      'mflip://event/a/chapter-launch',
      'mflip://event:100/chapter-launch',
    ]) {
      expect(PromotionalEvent.parse(input), isNull);
    }
  });
  testWidgets(
    'cold and warm events are unavailable and dismiss back to gameplay',
    (tester) async {
      const channel = MethodChannel('mflip/events');
      String? pending = 'mflip://event/weekend-boss-rush';
      final messenger = tester.binding.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        final link = pending;
        pending = null;
        return link;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(const ProviderScope(child: MFlipApp()));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Weekend Boss Rush'), findsOneWidget);
      expect(find.text('This event is currently unavailable.'), findsOneWidget);
      Navigator.of(tester.element(find.text('Weekend Boss Rush'))).pop();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      pending = 'mflip://event/grand-championship';
      final reply = messenger.handlePlatformMessage(
        channel.name,
        const StandardMethodCodec().encodeMethodCall(
          const MethodCall('available'),
        ),
        (_) {},
      );
      await tester.pump();
      await reply;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 450));
      expect(find.text('Grand Championship'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
