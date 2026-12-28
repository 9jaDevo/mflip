enum SeasonalTitle {
  vaultMaster('mVault Master of the Week', 'goldCrown', 7),
  speedDemon('mSpeed Demon', 'cyanLightning', 7),
  comboKing('mCombo King', 'amberFlame', 7),
  clown('mClown of the League', 'purpleJester', 7),
  monthlySovereign('mMonthly Sovereign', 'platinumDiamond', 30);

  const SeasonalTitle(this.label, this.badgeStyle, this.days);
  final String label, badgeStyle;
  final int days;
}

final class SeasonalAward {
  SeasonalAward(this.title, DateTime awardedAt)
    : awardedAtUtc = awardedAt.toUtc();
  final SeasonalTitle title;
  final DateTime awardedAtUtc;
  DateTime get expiresAtUtc => awardedAtUtc.add(Duration(days: title.days));
  bool visibleAt(DateTime serverNow, {required bool humor}) =>
      !serverNow.isBefore(awardedAtUtc) &&
      serverNow.isBefore(expiresAtUtc) &&
      (title != SeasonalTitle.clown || humor);
}

/// Only the trusted rollup service creates awards or verified statistics.
abstract interface class SeasonalTitleRepository {
  Future<({DateTime serverNow, List<SeasonalAward> awards})> readOwnAwards();
}

enum VerifiedStat { weeklyScore, bossClears, maxCombo }

typedef VerifiedStatSubmission = ({
  String playerUid,
  String settlementId,
  VerifiedStat stat,
  int value,
});

abstract interface class TrustedPlatformStats {
  Future<void> submitVerifiedSettlement(VerifiedStatSubmission record);
}

List<SeasonalAward> parseSeasonalAwards(Object? source) {
  if (source is! List) return const [];
  final result = <SeasonalAward>[];
  for (final entry in source.whereType<Map<Object?, Object?>>()) {
    final kind = SeasonalTitle.values
        .where((value) => value.name == entry['id'])
        .firstOrNull;
    final milliseconds = entry['awardedAt'];
    if (kind == null ||
        milliseconds is! int ||
        milliseconds < 0 ||
        milliseconds > 4102444800000) {
      continue;
    }
    final award = SeasonalAward(
      kind,
      DateTime.fromMillisecondsSinceEpoch(milliseconds, isUtc: true),
    );
    if (entry['expiresAt'] == award.expiresAtUtc.millisecondsSinceEpoch) {
      result.add(award);
    }
  }
  return List.unmodifiable(result);
}
