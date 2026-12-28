import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/features/settings/account_preferences.dart';
import 'package:mflip/services/account_lifecycle.dart';
import 'package:mflip/services/device_platform.dart';

void main() {
  testWidgets('deletion requires two separate confirmations', (tester) async {
    final saves = SaveSession(null, null);
    await tester.pumpWidget(
      MaterialApp(
        home: AccountPreferences(
          account: AccountLifecycle(saves, DevicePlatform.android),
          gamesCode: () async => null,
          onReset: () => fail('Unexpected reset'),
        ),
      ),
    );
    expect(find.text('Privacy Policy'), findsOneWidget);
    expect(find.text('Terms of Service'), findsOneWidget);
    await tester.tap(find.text('Delete account'));
    await tester.pumpAndSettle();
    expect(find.text('Delete permanently'), findsNothing);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.text('Confirm permanent deletion'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(saves.deletionPending, isFalse);
    expect(find.text('Delete account'), findsOneWidget);
  });
}
