import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/features/challenge/share_challenge.dart';
import 'package:mflip/features/invite/invite_screen.dart';
import 'package:mflip/features/profile/player_profile.dart';
import 'package:mflip/features/saga_map/saga_map_screen.dart';
import 'package:mflip/services/platform_games/platform_games.dart';
import 'package:mflip/services/telemetry.dart';

Json sample({int verified = 0, int pending = 0}) => {
  'code': 'M7K9P2',
  'pending': pending,
  'verified': verified,
  'coins': verified * 250,
  'flashes': verified,
  'created': false,
};

void main() {
  testWidgets('new players can open invitations from the map and profile', (
    tester,
  ) async {
    final save = SaveSession(null, null);
    final levels = LevelConfig.decodeList(
      File('assets/levels/levels_1_to_20.json').readAsStringSync(),
    );
    var opened = 0;
    void invite() => opened++;
    for (final screen in [
      SagaMapScreen(progress: save.progress, levels: levels, onInvite: invite),
      PlayerProfile(
        save: save,
        snapshot: () => null,
        account: () => PlatformGamingStatus.unavailable,
        manage: () async {},
        refresh: () async {},
        onInvite: invite,
      ),
    ]) {
      await tester.pumpWidget(MaterialApp(home: screen));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.ensureVisible(find.text('Invite & Earn'));
      await tester.tap(find.text('Invite & Earn'));
      await tester.pump(const Duration(milliseconds: 300));
    }
    expect(opened, 2);
  });

  test('closed consent schema omits invite and account identifiers', () async {
    final events = <String>[];
    final telemetry = Telemetry(
      (event, data) async => events.add('$event $data'),
    );
    telemetry.referral(ReferralAction.screen);
    expect(events, isEmpty);
    telemetry.consent = true;
    for (final action in ReferralAction.values) {
      telemetry.referral(action);
    }
    expect(events.length, 6);
    expect(
      events.last,
      'referral_share_initiated {schema_version: 1, channel: copy}',
    );
    expect(TelemetryEvent.values.length, 16);
    expect(
      () => InviteSummary({...sample(), 'code': 'O0I1AA'}),
      throwsFormatException,
    );
    final link = InviteSummary(sample()).url;
    expect(shareUri(false, link, 'Invite').queryParameters['url'], link);
    expect(
      shareUri(true, link, 'Invite').queryParameters['text'],
      'Invite $link',
    );
  });
  testWidgets(
    'loading, error, offline, unavailable and empty never imply installs',
    (tester) async {
      final pending = Completer<Json>();
      Future<void> show(Future<Json> Function()? load) async {
        await tester.pumpWidget(
          MaterialApp(
            home: InviteScreen(key: UniqueKey(), load: load, submit: null),
          ),
        );
        await tester.pump();
      }

      await show(() => pending.future);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      pending.completeError(const SocketException('offline'));
      await tester.pumpAndSettle();
      expect(find.textContaining('offline'), findsOneWidget);
      await show(null);
      expect(find.textContaining('unavailable'), findsOneWidget);
      await show(() async => {});
      expect(find.textContaining('Could not load'), findsOneWidget);
      await show(() async => sample());
      await tester.pumpAndSettle();
      expect(find.textContaining('No verified installs'), findsOneWidget);
    },
  );
  testWidgets(
    'phone, landscape, tablet and desktop show server totals and save a code only',
    (tester) async {
      addTearDown(() => tester.binding.setSurfaceSize(null));
      String? saved;
      for (final size in const [
        Size(320, 640),
        Size(740, 360),
        Size(800, 1024),
        Size(1440, 900),
        Size(2560, 1440),
      ]) {
        await tester.binding.setSurfaceSize(size);
        await tester.pumpWidget(
          MaterialApp(
            home: InviteScreen(
              key: UniqueKey(),
              load: () async => sample(pending: 1, verified: 5),
              submit: (s) async {
                saved = s;
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        await tester.scrollUntilVisible(
          find.text('Enter invite code'),
          250,
          scrollable: find.byType(Scrollable).first,
        );
        expect(find.text('1250 Vault Coins  ·  5 Flash Peeks'), findsOneWidget);
        expect(tester.takeException(), isNull);
      }
      await tester.tap(find.text('Enter invite code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '1234abcdef12');
      await tester.tap(find.text('Save code'));
      await tester.pumpAndSettle();
      expect(saved, '1234ABCDEF12');
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Enter invite code'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'm7k9p2');
      await tester.tap(find.text('Save code'));
      await tester.pumpAndSettle();
      expect(saved, 'M7K9P2');
      expect(find.textContaining('No reward has been issued'), findsOneWidget);
    },
  );
  testWidgets(
    'native and copy share only the canonical link after user input',
    (tester) async {
      const channel = MethodChannel('mflip/invite');
      final messenger = tester.binding.defaultBinaryMessenger;
      Object? shared, copied;
      messenger.setMockMethodCallHandler(channel, (call) async {
        shared = call.arguments;
        return true;
      });
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') copied = call.arguments;
        return null;
      });
      await tester.pumpWidget(
        MaterialApp(
          home: InviteScreen(load: () async => sample(), submit: null),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        InviteSummary(sample()).url,
        'https://play.mflipgame.com/r/M7K9P2',
      );
      expect(shared, isNull);
      expect(copied, isNull);
      await tester.tap(find.byTooltip('Copy Code'));
      await tester.pumpAndSettle();
      expect(copied, {'text': 'M7K9P2'});
      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Invite Friends'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Copy Link'));
      await tester.pumpAndSettle();
      final link = InviteSummary(sample()).url;
      expect(shared, endsWith(link));
      expect(copied, {'text': link});
    },
  );
}
