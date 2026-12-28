import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/data/cloud/cloud_sync_service.dart';
import 'package:mflip/data/local/save_session.dart';
import 'package:mflip/data/models/mflip_save_data.dart';
import 'package:mflip/features/profile/achievement_tracker.dart';
import 'package:mflip/features/profile/achievements.dart';
import 'package:mflip/features/profile/seasonal_titles.dart';
import 'package:mflip/services/platform_games/platform_games.dart';

class _Auth implements PlayerAuth {
  bool reject = false;
  @override
  Future<PlayerIdentity> authenticate() async =>
      (uid: 'owner', provider: 'anonymous');
  @override
  Future<PlayerIdentity> link(AccountLinkRequest request) async {
    if (reject) throw StateError('Credential already in use');
    return (uid: 'owner', provider: 'playgames.google.com');
  }
}

class _Campaign implements CampaignCloudRepository {
  @override
  Future<CampaignData> merge(String uid, CampaignData local) async => local;
}

class _Platform implements GamingPlatform {
  @override
  Future<bool?> authenticate({bool interactive = false}) async => true;
  @override
  Future<String?> serverCode() async => 'isolated-mock-code';
  @override
  Future<bool> showAchievements() async => false;
}

void main() {
  const checks = {
    'm_first_flip': AchievementEvidence(clears: {1}),
    'm_warmup': AchievementEvidence(pairs: 25),
    'm_triple_chain': AchievementEvidence(combo: 5),
    'm_flash_spark': AchievementEvidence(flash: true),
    'm_mimic_slayer': AchievementEvidence(clears: {5}),
    'm_golden_touch': AchievementEvidence(perfect: {3, 4, 5}),
    'm_key_hunter': AchievementEvidence(chest: true),
    'm_flex_starter': AchievementEvidence(shared: true),
    'm_daily_return': AchievementEvidence(login: 2),
    'm_chain_breaker': AchievementEvidence(chains: 10),
    'm_frostbite': AchievementEvidence(frost: 15),
    'm_streak_keeper': AchievementEvidence(heat: 3),
    'm_boss_slayer': AchievementEvidence(clears: {10}),
    'm_cobalt_crusher': AchievementEvidence(clears: {15}),
    'm_week_warrior': AchievementEvidence(login: 7),
    'm_relic_hoarder': AchievementEvidence(earned: 5000),
    'm_league_climber': AchievementEvidence(promoted: true),
    'm_warden_bane': AchievementEvidence(clears: {20}),
    'm_chain_legend': AchievementEvidence(combo: 6),
    'm_chapter_perfection': AchievementEvidence(
      perfect: {1, 2, 3, 4, 5, 6, 7, 8, 9, 10},
    ),
    'm_rush_champion': AchievementEvidence(rush: true),
    'm_vault_tycoon': AchievementEvidence(earned: 25000),
    'm_top_contender': AchievementEvidence(placement: 10),
    'm_flip_champion': AchievementEvidence(
      perfect: {
        1,
        2,
        3,
        4,
        5,
        6,
        7,
        8,
        9,
        10,
        11,
        12,
        13,
        14,
        15,
        16,
        17,
        18,
        19,
        20,
      },
    ),
    'm_no_crutches': AchievementEvidence(sentinelWithoutBoosters: true),
    'm_flawless_vault': AchievementEvidence(flawless: true),
    'm_one_second_clutch': AchievementEvidence(clutch: true),
    'm_unshakable': AchievementEvidence(unshakable: true),
  };
  for (final entry in checks.entries) {
    test(entry.key, () {
      expect(entry.value.qualified.map((item) => item.id), contains(entry.key));
      expect(
        const AchievementEvidence().qualified.map((item) => item.id),
        isNot(contains(entry.key)),
      );
    });
  }
  test('catalog hides four Platinum entries and sums unique points', () {
    expect(Achievement.values.map((a) => a.id).toSet(), checks.keys.toSet());
    expect(Achievement.values.where((a) => a.firstHour), hasLength(5));
    expect(
      Achievement.values.where((a) => a.hidden).map((a) => a.displayName({})),
      everyElement('m???'),
    );
    expect(vaultGamerscore({...checks.keys, 'unknown-id'}), 1090);
  });
  test(
    'duplicate processing and offline unlock synchronization preserve points',
    () async {
      final save = SaveSession(null, null);
      final tracker = AchievementTracker(save);
      tracker.brandedShareCompleted();
      tracker.brandedShareCompleted();
      expect(vaultGamerscore(save.progress.achievements), 10);
      final record = MFlipSave.capture(
        save.progress,
        createdAt: DateTime.utc(2026),
        writtenAt: DateTime.utc(2026),
        transactions: save.transactions,
      );
      final restored = SaveSession(null, MFlipSave.decode(record.encode()))
        ..cloud = CloudSyncService(_Auth(), _Campaign());
      await restored.sync();
      expect(vaultGamerscore(restored.progress.achievements), 10);
    },
  );
  test(
    'collision keeps UID and local balance, successful link preserves both',
    () async {
      final auth = _Auth()..reject = true;
      final save = SaveSession(null, null)
        ..identity = (uid: 'owner', provider: 'anonymous')
        ..cloud = CloudSyncService(auth, _Campaign());
      final account = PlatformAccount(save, _Platform());
      expect(await account.link(), PlatformGamingStatus.failed);
      expect(save.identity?.uid, 'owner');
      auth.reject = false;
      expect(await account.link(), PlatformGamingStatus.linked);
      expect(save.identity?.uid, 'owner');
      expect(save.progress.coins, 500);
    },
  );
  test('all seasonal titles expire at their boundary and humor is opt-out', () {
    final now = DateTime.utc(2026);
    for (final title in SeasonalTitle.values) {
      final award = SeasonalAward(title, now);
      expect(award.visibleAt(now, humor: false), title != SeasonalTitle.clown);
      expect(award.visibleAt(now, humor: true), isTrue);
      expect(award.visibleAt(award.expiresAtUtc, humor: true), isFalse);
    }
  });
}
