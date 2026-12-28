import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../../engine/models/level_config.dart';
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
    Set<int> perfectLevels = const {},
    Map<String, int> legacyStats = const {},
    this.recentClear,
    required this.highest,
    Map<int, LevelRecord> standardV2 = const {},
    Map<int, LevelRecord> assistedV2 = const {},
    required Map<int, LevelRecord> ranked,
    required Map<int, LevelRecord> unranked,
    required Set<int> claims,
    required Set<String> achievements,
  }) : perfectLevels = Set.unmodifiable(perfectLevels),
       legacyStats = Map.unmodifiable(legacyStats),
       standardV2 = Map.unmodifiable(standardV2),
       assistedV2 = Map.unmodifiable(assistedV2),
       ranked = Map.unmodifiable(ranked),
       unranked = Map.unmodifiable(unranked),
       claims = Set.unmodifiable(claims),
       achievements = Set.unmodifiable(achievements);

  factory CampaignData.capture(SessionProgress p) => CampaignData(
    highest: p.current,
    standardV2: p.standardV2,
    assistedV2: p.assistedV2,
    ranked: p.ranked,
    unranked: p.unranked,
    claims: p.claimedChests,
    achievements: p.achievements,
    perfectLevels: p.perfectLevels,
    legacyStats: p.legacyStats,
    recentClear: p.recentClear,
  );

  factory CampaignData.fromJson(Json json) {
    final v2 = json['campaignVersion'] == 2;
    final highest = readInt(
      json['highestUnlockedLevel'],
      1,
      v2 ? LevelConfig.maxId : 20,
    );
    final modern = <int, LevelRecord>{}, modernAssist = <int, LevelRecord>{};
    final ranked = <int, LevelRecord>{}, unranked = <int, LevelRecord>{};
    LevelRecord record(Json value) {
      final timeSeconds = value['bestTimeSec'];
      final time =
          value['bestTimeMicros'] ??
          (timeSeconds is num &&
                  timeSeconds >= 0 &&
                  timeSeconds <= (v2 ? 600 : 145)
              ? (timeSeconds * 1000000).round()
              : null);
      final ranked = value['ranked'] as bool;
      return (
        ranked: ranked,
        stars: readInt(value['stars'], 1, 3),
        bestScore: readInt(value['bestScore'], 0, 100000),
        bestTimeMicros: time == null
            ? null
            : readInt(time, 0, v2 ? 600000000 : 145000000),
      );
    }

    void parse(
      Object? input,
      Map<int, LevelRecord> ranked,
      Map<int, LevelRecord> unranked,
      int bound,
    ) {
      for (final entry in readObject(input).entries) {
        final level = readInt(int.tryParse(entry.key), 1, bound);
        if (entry.key != level.toString()) {
          throw const FormatException('Invalid level ID');
        }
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
    }

    parse(json['levels'], ranked, unranked, highest.clamp(1, 20));
    if (v2) parse(json['generated'], modern, modernAssist, highest);
    if (!v2) {
      for (var id = 1; id < highest; id++) {
        if (!ranked.containsKey(id) && !unranked.containsKey(id)) {
          throw const FormatException('Missing prerequisite clear');
        }
      }
    }
    return CampaignData(
      highest:
          highest == 20 && (ranked.containsKey(20) || unranked.containsKey(20))
          ? 21
          : highest,
      standardV2: modern,
      assistedV2: modernAssist,
      ranked: ranked,
      unranked: unranked,
      claims: {
        for (final id in json['claimedMilestoneChests'] as List<Object?>)
          if (id is int &&
              SessionProgress.reward(id) != null &&
              (ranked.containsKey(id) ||
                  unranked.containsKey(id) ||
                  modern.containsKey(id) ||
                  modernAssist.containsKey(id)))
            id
          else
            throw const FormatException('Invalid claimed chest'),
      },
      perfectLevels: {
        for (final id in (json['perfectLevels'] as List? ?? const []).take(100))
          readInt(id, 1, LevelConfig.maxId),
      },
      legacyStats: {
        for (final e in readObject(
          json['legacyStats'] ?? <String, Object?>{},
        ).entries.take(15))
          e.key: readInt(e.value, 0, 9007199254740991),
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

  final int? recentClear;
  final Set<int> perfectLevels;
  final Map<String, int> legacyStats;
  final int highest;
  final Map<int, LevelRecord> ranked, unranked, standardV2, assistedV2;
  final Set<int> claims;
  final Set<String> achievements;
  void apply(SessionProgress p) => p.mergeCampaign(
    perfectLevels: perfectLevels,
    legacyStats: legacyStats,
    standardV2: standardV2,
    assistedV2: assistedV2,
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

  Iterable<int> get ids => {
    ...ranked.keys,
    ...unranked.keys,
    ...standardV2.keys,
    ...assistedV2.keys,
  };
  CampaignData chapter(int n) {
    final start = (n - 1) * 10 + 1;
    Map<int, LevelRecord> page(Map<int, LevelRecord> map) => {
      for (int i = start; i < start + 10; i++)
        if (map.containsKey(i)) i: map[i]!,
    };
    return CampaignData(
      highest: highest,
      perfectLevels: perfectLevels
          .where((id) => id >= start && id < start + 10)
          .toSet(),
      ranked: page(ranked),
      unranked: page(unranked),
      standardV2: page(standardV2),
      assistedV2: page(assistedV2),
      claims: {
        for (int i = start; i < start + 10; i++)
          if (claims.contains(i)) i,
      },
      achievements: achievements,
    );
  }

  Json toJson({bool versioned = true}) {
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
      if (versioned) ...{
        if (perfectLevels.isNotEmpty)
          'perfectLevels': perfectLevels.toList()..sort(),
        if (legacyStats.isNotEmpty) 'legacyStats': legacyStats,
        'campaignVersion': 2,
        'generated': {
          for (final id in {...standardV2.keys, ...assistedV2.keys})
            '$id': {
              ...record(standardV2[id] ?? assistedV2[id]!),
              if (standardV2.containsKey(id) && assistedV2.containsKey(id))
                'unrankedResult': record(assistedV2[id]!),
            },
        },
      },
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

// Share immutable history between move checkpoints. Never cache live
// inventory, balances, Heat, active runs or transaction state.
final class _History {
  _History(SessionProgress p)
    : stamp = p.historyStamp,
      campaign = CampaignData.capture(p),
      receipts = p.settledRewards.toList()..sort();
  _History.loaded(this.campaign, this.receipts, String raw, String hash)
    : stamp = (-1, 0, 0) {
    _content = raw;
    _digest = hash;
  }
  final (int, int, int) stamp;
  final CampaignData campaign;
  final List<String> receipts;
  bool get dense =>
      campaign.standardV2.length + campaign.assistedV2.length >= 100;
  late final Json data = campaign.toJson();
  String? _content, _digest;
  String get content =>
      _content ??= canonicalJson({'campaign': data, 'receipts': receipts});
  String get digest =>
      _digest ??= sha256.convert(utf8.encode(content)).toString();
}

final class MFlipSave {
  static final _cache = Expando<_History>();
  _History? _history;
  Json? _patch;
  Json? _recoveredPatch;
  int get frontier => _patch?['highestUnlockedLevel'] as int? ?? _base.highest;

  static Json _changes(SessionProgress p) {
    final ids = p.changedLevels;
    Map<int, LevelRecord> changed(bool modern, bool ranked) => {
      for (final id in ids)
        if (p.recordAt(id, modern: modern, ranked: ranked)
            case final LevelRecord value)
          id: value,
    };
    return {
      ...CampaignData(
        highest: p.current,
        standardV2: changed(true, true),
        assistedV2: changed(true, false),
        ranked: changed(false, true),
        unranked: changed(false, false),
        claims: {
          for (final id in ids)
            if (p.chest(id) == ChestState.claimed) id,
        },
        achievements: p.achievements,
        perfectLevels: p.perfectLevels,
        legacyStats: p.legacyStats,
        recentClear: p.recentClear,
      ).toJson(),
      'receipts': p.receiptChanges,
    };
  }

  // Only expand on recovery or explicit standalone export. The on-disk
  // root authenticates the base digest and complete overlay together.
  static Json _expandPatch(Json root, Json patch) {
    final base = readObject(root['progression']);
    final economy = readObject(root['economy']);
    final receipts = (economy['settledRewardIds'] as List)
        .cast<String>()
        .toSet();
    for (final e in readObject(patch['receipts']).entries) {
      if (e.value as bool) {
        receipts.add(e.key);
      } else {
        receipts.remove(e.key);
      }
    }
    final claims = {
      for (final src in [base, patch])
        ...(src['claimedMilestoneChests'] as List).cast<int>(),
    };
    return {
      ...root,
      'progression': <String, Object?>{
        ...base,
        'highestUnlockedLevel': patch['highestUnlockedLevel'],
        if (patch.containsKey('perfectLevels'))
          'perfectLevels': patch['perfectLevels'],
        if (patch.containsKey('legacyStats'))
          'legacyStats': patch['legacyStats'],
        'unlockedAchievements': patch['unlockedAchievements'],
        'claimedMilestoneChests': claims.toList()..sort(),
        for (final key in ['levels', 'generated'])
          key: <String, Object?>{
            ...readObject(base[key]),
            ...readObject(patch[key]),
          },
      },
      'economy': <String, Object?>{
        ...economy,
        'settledRewardIds': receipts.toList()..sort(),
      },
    };
  }

  // Repository supplies the native isolate runner. The transferable save
  // model itself stays usable without platform I/O.
  Future<void> prepareBase(
    Future<(String, String)> Function((String, String) Function()) run,
  ) async {
    final h = _history;
    if (h == null || !h.dense || h._digest != null) return;
    final result = await run(() => (h.content, h.digest));
    h._content = result.$1;
    h._digest = result.$2;
  }

  (String, String)? get denseHistory {
    final h = _history;
    if (h == null ||
        h.campaign.standardV2.length + h.campaign.assistedV2.length < 100) {
      return null;
    }
    return (h.digest, h.content);
  }

  String encodeRoot(String digest) => _signed({
    ..._json,
    'historyPage': digest,
    'historyChanges': ?(_patch ?? _recoveredPatch),
    'progression': {
      'currentChapter': readObject(_json['progression'])['currentChapter'],
      'winStreakCount': readObject(_json['progression'])['winStreakCount'],
    },
    'economy': Map.of(readObject(_json['economy']))..remove('settledRewardIds'),
  });

  MFlipSave._(this._json, this._base);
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
    var history = _cache[p];
    if (history == null ||
        p.needsHistoryBase ||
        (!history.dense && history.stamp != p.historyStamp)) {
      _cache[p] = history = _History(p);
      p.beginHistoryBase();
    }
    final patch = history.dense && history.stamp != p.historyStamp
        ? _changes(p)
        : null;
    final campaign = history.campaign;
    return MFlipSave._({
        'schemaVersion': 2,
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
          ...history.data,
          'currentChapter': p.currentChapter,
          'winStreakCount': p.winStreakCount,
        },
        'economy': {
          'vaultCoins': p.coins,
          'vaultKeys': p.vaultKeys,
          'lastKeyRegenUtc': p.keyRegenSince?.toIso8601String(),
          'unlimitedKeysUntilUtc': p.unlimitedKeysUntilUtc?.toIso8601String(),
          'hasRemovedForcedAds': false,
          'vaultPassActiveUntilUtc': null,
          'settledRewardIds': history.receipts,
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
      }, campaign)
      .._history = history
      .._patch = patch;
  }

  factory MFlipSave.decode(String source, {String? history}) {
    var json = readObject(jsonDecode(source));
    final meta = readObject(json['syncMeta']);
    final checksum = meta.remove('checksumSha256');
    if (checksum != _checksum(json)) {
      throw const FormatException('Save checksum mismatch');
    }
    _History? loaded;
    Json? recovered;
    if (json.containsKey('historyPage')) {
      final hash = json['historyPage'];
      if (history == null ||
          sha256.convert(utf8.encode(history)).toString() !=
              json.remove('historyPage')) {
        throw const FormatException('Invalid history page');
      }
      final page = readObject(jsonDecode(history));
      readObject(json['progression']).addAll(readObject(page['campaign']));
      readObject(json['economy'])['settledRewardIds'] = page['receipts'];
      loaded = _History.loaded(
        CampaignData.fromJson(readObject(page['campaign'])),
        (page['receipts'] as List).cast<String>(),
        history,
        hash! as String,
      );
      final patch = json.remove('historyChanges');
      recovered = patch as Json?;
      if (patch != null) json = _expandPatch(json, readObject(patch));
    }
    if (json['schemaVersion'] != 1 && json['schemaVersion'] != 2) {
      throw const UnsupportedSaveVersion();
    }
    if ((json['schemaVersion'] == 2) !=
        (readObject(json['progression'])['campaignVersion'] == 2)) {
      throw const FormatException('Invalid campaign schema');
    }
    final save = MFlipSave._(
      json,
      CampaignData.fromJson(readObject(json['progression'])),
    );
    save._history = loaded;
    save._recoveredPatch = recovered;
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

  bool get legacy => _json['schemaVersion'] == 1;
  final Json _json;
  final CampaignData _base;
  CampaignData get campaign => _patch == null
      ? _base
      : CampaignData.fromJson(
          readObject(_expandPatch(_json, _patch!)['progression']),
        );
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
  String encode() =>
      _signed(_patch == null ? _json : _expandPatch(_json, _patch!));
  static String _signed(Json root) => canonicalJson({
    ...root,
    'syncMeta': {
      ...readObject(root['syncMeta']),
      'checksumSha256': _checksum(root),
    },
  });

  SessionProgress restoreProgress() {
    if (_patch != null) return MFlipSave.decode(encode()).restoreProgress();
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
    final history = _history;
    if (history != null && history.dense) {
      _cache[p] = history;
      final patch = _recoveredPatch;
      p.beginHistoryBase(
        levels: patch == null ? const [] : CampaignData.fromJson(patch).ids,
        receipts: patch == null ? const [] : readObject(patch['receipts']).keys,
      );
    }
    return p;
  }
}
