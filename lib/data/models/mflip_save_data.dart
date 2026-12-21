import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../engine/progression/session_progress.dart';

typedef Json = Map<String, Object?>;
typedef PlayerIdentity = ({String uid, String provider});
typedef ActiveTitle = ({String id, String label, DateTime expiresAtUtc});

/// Reserved fields round-trip locally until their owning features are added.
final class SaveMetadata {
  const SaveMetadata({
    this.gamerscore = 0,
    this.title,
    this.lastKeyRegen,
    this.dailyStreak = 0,
    this.lastDailyClaim,
    this.lastDailyChallenge,
  });
  final int gamerscore, dailyStreak;
  final ActiveTitle? title;
  final DateTime? lastKeyRegen, lastDailyClaim, lastDailyChallenge;
}

final class UnsupportedSaveVersion implements Exception {
  const UnsupportedSaveVersion();
}

String canonicalJson(Object? value) => jsonEncode(_ordered(value));

Object? _ordered(Object? value) => switch (value) {
  Map<String, Object?>() => {
    for (final key in value.keys.toList()..sort()) key: _ordered(value[key]),
  },
  List<Object?>() => value.map(_ordered).toList(),
  _ => value,
};

Json readObject(Object? value) {
  if (value is! Json) throw const FormatException('Expected an object');
  return value;
}

int readInt(Object? value, int min, int max) {
  if (value is! int || value < min || value > max) {
    throw const FormatException('Invalid integer');
  }
  return value;
}

DateTime? readUtc(Object? value) =>
    value == null ? null : DateTime.parse(value as String).toUtc();

final class CampaignData {
  CampaignData({
    required this.highest,
    required Map<int, LevelRecord> ranked,
    required Map<int, LevelRecord> unranked,
    required Set<int> claims,
    required Set<String> achievements,
  }) : ranked = Map.unmodifiable(ranked),
       unranked = Map.unmodifiable(unranked),
       claims = Set.unmodifiable(claims),
       achievements = Set.unmodifiable(achievements);

  factory CampaignData.capture(SessionProgress p) => CampaignData(
    highest: p.current,
    ranked: p.ranked,
    unranked: p.unranked,
    claims: p.claimedChests,
    achievements: p.achievements,
  );

  factory CampaignData.fromJson(Json json) {
    final highest = readInt(json['highestUnlockedLevel'], 1, 20);
    final ranked = <int, LevelRecord>{}, unranked = <int, LevelRecord>{};
    LevelRecord record(Json value) {
      final timeSeconds = value['bestTimeSec'];
      final time =
          value['bestTimeMicros'] ??
          (timeSeconds is num && timeSeconds >= 0 && timeSeconds <= 145
              ? (timeSeconds * 1000000).round()
              : null);
      final ranked = value['ranked'] as bool;
      return (
        ranked: ranked,
        stars: readInt(value['stars'], 1, 3),
        bestScore: readInt(value['bestScore'], 0, 100000),
        bestTimeMicros: time == null ? null : readInt(time, 0, 145000000),
      );
    }

    for (final entry in readObject(json['levels']).entries) {
      final level = readInt(int.tryParse(entry.key), 1, highest);
      final main = readObject(entry.value);
      final primary = record(main);
      (primary.ranked ? ranked : unranked)[level] = primary;
      if (main['unrankedResult'] case final Json assist) {
        final result = record(assist);
        if (!primary.ranked || result.ranked) {
          throw const FormatException('Invalid Assist record');
        }
        unranked[level] = result;
      }
    }
    for (var id = 1; id < highest; id++) {
      if (!ranked.containsKey(id) && !unranked.containsKey(id)) {
        throw const FormatException('Missing prerequisite clear');
      }
    }
    return CampaignData(
      highest: highest,
      ranked: ranked,
      unranked: unranked,
      claims: {
        for (final id in json['claimedMilestoneChests'] as List<Object?>)
          if (id is int &&
              SessionProgress.reward(id) != null &&
              (ranked.containsKey(id) || unranked.containsKey(id)))
            id
          else
            throw const FormatException('Invalid claimed chest'),
      },
      achievements: {
        for (final id in json['unlockedAchievements'] as List<Object?>)
          if (id is String && RegExp(r'^[A-Za-z0-9_]{1,80}$').hasMatch(id))
            id
          else
            throw const FormatException('Invalid achievement'),
      },
    );
  }

  final int highest;
  final Map<int, LevelRecord> ranked, unranked;
  final Set<int> claims;
  final Set<String> achievements;
  void apply(SessionProgress p) => p.mergeCampaign(
    highest: highest,
    ranked: ranked,
    unranked: unranked,
    claims: claims,
    achievements: achievements,
  );

  CampaignData merge(CampaignData other) {
    final progress = SessionProgress();
    apply(progress);
    other.apply(progress);
    return CampaignData.capture(progress);
  }

  Json toJson() {
    Json record(LevelRecord r) => {
      'stars': r.stars,
      'bestScore': r.bestScore,
      'ranked': r.ranked,
      'bestTimeMicros': r.bestTimeMicros,
      'bestTimeSec': r.bestTimeMicros == null
          ? null
          : r.bestTimeMicros! / 1000000,
    };
    return {
      'highestUnlockedLevel': highest,
      'levels': {
        for (final id in {...ranked.keys, ...unranked.keys})
          '$id': {
            ...record(ranked[id] ?? unranked[id]!),
            if (ranked.containsKey(id) && unranked.containsKey(id))
              'unrankedResult': record(unranked[id]!),
          },
      },
      'claimedMilestoneChests': claims.toList()..sort(),
      'unlockedAchievements': achievements.toList()..sort(),
    };
  }
}

final class MFlipSave {
  MFlipSave._(this._json, this.campaign);
  factory MFlipSave.capture(
    SessionProgress p, {
    required DateTime createdAt,
    required DateTime writtenAt,
    DateTime? syncedAt,
    PlayerIdentity? identity,
    bool assist = false,
    Json? run,
    String displayName = 'VaultHunter',
    SaveMetadata metadata = const SaveMetadata(),
    Json? transactions,
  }) {
    final campaign = CampaignData.capture(p);
    return MFlipSave._({
      'schemaVersion': 1,
      'playerProfile': {
        'uid': identity?.uid,
        'authProvider': identity?.provider ?? 'local',
        'displayName': displayName,
        'createdAtUtc': createdAt.toUtc().toIso8601String(),
        'assistModeEnabled': assist,
        'vaultGamerscore': metadata.gamerscore,
        'activeTitle': switch (metadata.title) {
          final ActiveTitle title => {
            'id': title.id,
            'label': title.label,
            'expiresAtUtc': title.expiresAtUtc.toIso8601String(),
          },
          null => null,
        },
      },
      'progression': {
        ...campaign.toJson(),
        'currentChapter': p.current <= 10 ? 1 : 2,
        'winStreakCount': p.winStreakCount,
      },
      'economy': {
        'vaultCoins': p.coins,
        'vaultKeys': p.vaultKeys,
        'lastKeyRegenUtc': p.keyRegenSince?.toIso8601String(),
        'unlimitedKeysUntilUtc': p.unlimitedKeysUntilUtc?.toIso8601String(),
        'hasRemovedForcedAds': false,
        'vaultPassActiveUntilUtc': null,
        'settledRewardIds': p.settledRewards.toList()..sort(),
      },
      'boosters': {
        'flashPeek': p.boosterCount(Booster.flash),
        'relicMagnet': p.boosterCount(Booster.magnet),
        'extraMoves': p.boosterCount(Booster.extraMoves),
        'bossShield': p.boosterCount(Booster.bossShield),
        'wildcard': p.boosterCount(Booster.wildcard),
      },
      'dailyState': {
        'streakDay': metadata.dailyStreak,
        'lastClaimDateUtc': metadata.lastDailyClaim?.toIso8601String(),
        'dailyChallengeCompletedDateUtc': metadata.lastDailyChallenge
            ?.toIso8601String(),
      },
      'activeRunSnapshot': run,
      'transactionState': ?transactions,
      'syncMeta': {
        'lastLocalWriteUtc': writtenAt.toUtc().toIso8601String(),
        'lastCloudSyncUtc': syncedAt?.toIso8601String(),
      },
    }, campaign);
  }

  factory MFlipSave.decode(String source) {
    final json = readObject(jsonDecode(source));
    final meta = readObject(json['syncMeta']);
    final checksum = meta.remove('checksumSha256');
    if (checksum != _checksum(json)) {
      throw const FormatException('Save checksum mismatch');
    }
    if (json['schemaVersion'] != 1) throw const UnsupportedSaveVersion();
    final save = MFlipSave._(
      json,
      CampaignData.fromJson(readObject(json['progression'])),
    );
    save.restoreProgress();
    if (save.createdAt.isAfter(save.writtenAt)) {
      throw const FormatException('Invalid save timestamps');
    }
    save.syncedAt;
    save.identity;
    save.assist;
    save.displayName;
    save.run;
    save.metadata;
    save.transactions;
    return save;
  }

  SaveMetadata get metadata {
    final title = _profile['activeTitle'];
    final daily = readObject(_json['dailyState']);
    return SaveMetadata(
      gamerscore: readInt(_profile['vaultGamerscore'], 0, 1 << 31),
      title: title is Json
          ? (
              id: title['id'] as String,
              label: title['label'] as String,
              expiresAtUtc: readUtc(title['expiresAtUtc'])!,
            )
          : null,
      lastKeyRegen: readUtc(readObject(_json['economy'])['lastKeyRegenUtc']),
      dailyStreak: readInt(daily['streakDay'], 0, 7),
      lastDailyClaim: readUtc(daily['lastClaimDateUtc']),
      lastDailyChallenge: readUtc(daily['dailyChallengeCompletedDateUtc']),
    );
  }

  final Json _json;
  final CampaignData campaign;
  Json get _profile => readObject(_json['playerProfile']);
  Json get _meta => readObject(_json['syncMeta']);
  DateTime get createdAt => readUtc(_profile['createdAtUtc'])!;
  DateTime get writtenAt => readUtc(_meta['lastLocalWriteUtc'])!;
  DateTime? get syncedAt => readUtc(_meta['lastCloudSyncUtc']);
  String get displayName => _profile['displayName'] as String;
  bool get assist => _profile['assistModeEnabled'] as bool;
  Json? get transactions => _json['transactionState'] as Json?;
  Json? get run => _json['activeRunSnapshot'] as Json?;
  PlayerIdentity? get identity => _profile['uid'] == null
      ? null
      : (
          uid: _profile['uid'] as String,
          provider: _profile['authProvider'] as String,
        );
  static String _checksum(Json json) =>
      sha256.convert(utf8.encode(canonicalJson(json))).toString();
  String encode() => canonicalJson({
    ..._json,
    'syncMeta': {..._meta, 'checksumSha256': _checksum(_json)},
  });

  SessionProgress restoreProgress() {
    final economy = readObject(_json['economy']),
        boosters = readObject(_json['boosters']);
    final p = SessionProgress();
    campaign.apply(p);
    p.keyRegenSince = readUtc(economy['lastKeyRegenUtc']);
    p.restoreLocal(
      coins: readInt(economy['vaultCoins'], 0, 1 << 40),
      keys: readInt(economy['vaultKeys'], 0, 7),
      streak: readInt(
        readObject(_json['progression'])['winStreakCount'],
        0,
        1 << 31,
      ),
      boosters: {
        Booster.magnet: readInt(boosters['relicMagnet'] ?? 0, 0, 1 << 31),
        Booster.extraMoves: readInt(boosters['extraMoves'] ?? 0, 0, 1 << 31),
        Booster.flash: readInt(boosters['flashPeek'], 0, 1 << 31),
        Booster.bossShield: readInt(boosters['bossShield'], 0, 1 << 31),
        Booster.wildcard: readInt(boosters['wildcard'], 0, 1 << 31),
      },
      keysUntil: readUtc(economy['unlimitedKeysUntilUtc']),
      rewardIds: (economy['settledRewardIds'] as List<Object?>)
          .cast<String>()
          .toSet(),
    );
    return p;
  }
}
