import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/data/repositories/contracts.dart';
import 'package:mflip/data/repositories/http_services.dart';
import 'package:mflip/data/repositories/memory.dart';
import 'package:mflip/engine/progression/session_progress.dart';

import '../../tool/check_engine_boundary.dart';

void main() {
  test(
    'owner-scoped campaign, identity linking and title opt-out are testable without SDKs',
    () async {
      final auth = MemoryIdentity((uid: 'a', provider: 'anonymous'));
      expect(
        (await auth.link(
          const AccountLinkRequest(AccountProvider.apple, 'fixture'),
        )).uid,
        'a',
      );
      final repository = MemoryCampaignRepository();
      final a = CampaignData(
        highest: 4,
        ranked: {},
        unranked: {},
        claims: {},
        achievements: {},
      );
      final b = CampaignData.capture(SessionProgress());
      await repository.merge('a', a);
      expect((await repository.merge('a', b)).highest, 4);
      expect((await repository.merge('b', b)).highest, 1);
      var now = DateTime.utc(2027);
      final services = MemoryServices(() => now)
        ..awards = [SeasonalAward(SeasonalTitle.clown, now)];
      expect((await services.profile()).titles, hasLength(1));
      expect((await services.setHumorousTitles(false)).titles, isEmpty);
      now = now.add(const Duration(days: 8));
      expect((await services.setHumorousTitles(true)).titles, isEmpty);
    },
  );

  test(
    'public sponsor and contest contracts expire and require verified entry',
    () async {
      var now = DateTime.utc(2027);
      final p = SponsorPlacement(
        id: 'fixture',
        slot: SponsorSlot.mystery,
        business: 'Library',
        message: 'Read together',
        starts: now,
        ends: now.add(const Duration(minutes: 5)),
      );
      final services = MemoryServices(() => now)
        ..inventory = [p]
        ..scheduled = [
          (id: p.id, title: p.business, starts: p.starts, ends: p.ends),
        ];
      await services.record(p.id, click: false, consent: false);
      await services.record(p.id, click: true, consent: true);
      expect(services.metricCount, 0);
      await services.record(p.id, click: false, consent: true);
      await services.record(p.id, click: false, consent: true);
      expect(services.metricCount, 1);
      await services.join(p.id);
      await expectLater(
        services.submitVerifiedDaily(p.id),
        throwsA(isA<AccountFailure>()),
      );
      services.verified.add(p.id);
      await services.submitVerifiedDaily(p.id);
      now = p.ends;
      expect((await services.placements()).placements, isEmpty);
      expect(await services.contests(), isEmpty);
      services.available = false;
      await expectLater(services.placements(), throwsA(isA<AccountFailure>()));
    },
  );

  test(
    'browser or native adapter limits cleartext to explicitly isolated loopback',
    () {
      expect(
        HttpServices.configuredOrigin('http://127.0.0.1:9000', emulator: false),
        isNull,
      );
      expect(
        HttpServices.configuredOrigin('http://127.0.0.1:9000', emulator: true),
        isNotNull,
      );
      expect(
        HttpServices.configuredOrigin(
          'https://a:b@example.com',
          emulator: false,
        ),
        isNull,
      );
    },
  );

  test(
    'syntax-aware boundary rejects backend SDK directives in presentation',
    () {
      const sample =
          "export 'local.dart' if (dart.library.io) 'package:firebase_auth/firebase_auth.dart';";
      expect(
        findViolationsInSource('lib/features/sample.dart', sample),
        hasLength(1),
      );
      expect(
        findViolationsInSource('lib/data/repositories/sample.dart', sample),
        hasLength(1),
      );
    },
  );
}
