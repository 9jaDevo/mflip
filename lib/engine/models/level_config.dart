import 'dart:convert';

import 'board_model.dart';
import 'vault_slot.dart';

/// Descriptive metadata for future boss turns.
final class BossConfig {
  const BossConfig({
    required this.id,
    required this.name,
    required this.swapSlots,
    required this.swapEveryMoves,
    required this.telegraphMs,
  });

  factory BossConfig.fromJson(Map<String, Object?> json) => BossConfig(
    id: _read<String>(json, 'id'),
    name: _read<String>(json, 'name'),
    swapSlots: _positive(json, 'swapSlots'),
    swapEveryMoves: _positive(json, 'swapEveryMoves'),
    telegraphMs: _positive(json, 'telegraphMs'),
  );

  final String id;
  final String name;
  final int swapSlots;
  final int swapEveryMoves;
  final int telegraphMs;

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'swapSlots': swapSlots,
    'swapEveryMoves': swapEveryMoves,
    'telegraphMs': telegraphMs,
  };
}

enum RunMode { campaign, daily, practice, challenge }

enum Assistance { none, peek, moves, full }

final class LevelConfig {
  static const maxId = 2147483647;
  final RunMode mode;
  final int rules, activeSlots;
  final int? canonicalSeed;
  final Assistance assistance;
  bool get isCampaign => mode == RunMode.campaign;
  bool get daily => mode == RunMode.daily;
  LevelConfig variant({
    RunMode? mode,
    Assistance? assistance,
    int? moves,
    double? peekSec,
    int? timerSec,
  }) => LevelConfig.fromJson({
    ...toJson(),
    'mode': (mode ?? this.mode).name,
    'assistance': (assistance ?? this.assistance).name,
    'moves': moves ?? this.moves,
    'peekSec': peekSec ?? this.peekSec,
    'timerSec': timerSec ?? this.timerSec,
  });
  LevelConfig({
    required this.levelId,
    required this.chapter,
    required this.rows,
    required this.cols,
    required this.moves,
    required this.timerSec,
    this.peekSec = 3,
    this.rules = 1,
    this.canonicalSeed,
    int? activeSlots,
    this.mode = RunMode.campaign,
    this.assistance = Assistance.none,
    this.targetScore2Star,
    this.targetScore3Star,
    this.boss,
    this.tremor = false,
    Map<int, SlotModifier> modifiers = const {},
  }) : activeSlots = activeSlots ?? rows * cols,
       modifiers = Map.unmodifiable(modifiers) {
    BoardModel.validateDimensions(rows, cols);
    BoardModel.validateCount(rows, cols, this.activeSlots);
    if (levelId <= 0 ||
        levelId > maxId ||
        (rules != 1 && rules != 2) ||
        chapter <= 0 ||
        moves <= 0 ||
        timerSec <= 0 ||
        !peekSec.isFinite ||
        peekSec <= 0 ||
        (targetScore2Star ?? 0) < 0 ||
        (targetScore3Star ?? 0) < 0) {
      throw ArgumentError('Invalid level configuration.');
    }
    if (modifiers.keys.any((id) => id < 0 || id >= this.activeSlots)) {
      throw ArgumentError.value(
        modifiers,
        'modifiers',
        'Slot ID outside board',
      );
    }
  }

  factory LevelConfig.fromJson(Map<String, Object?> json) {
    final bossJson = _read<Map<String, Object?>?>(json, 'boss');
    final boss = bossJson == null ? null : BossConfig.fromJson(bossJson);
    if (_read<bool>(json, 'isBoss') != (boss != null) ||
        _read<String?>(json, 'bossId') != boss?.id) {
      throw const FormatException(
        'Boss metadata does not match isBoss and bossId.',
      );
    }
    final modifiers = <int, SlotModifier>{};
    final rawModifiers = _read<Map<String, Object?>>(json, 'modifiers');
    for (final entry in rawModifiers.entries) {
      final id = int.tryParse(entry.key);
      final value = entry.value;
      if (id == null ||
          value is! String ||
          !SlotModifier.values.any((modifier) => modifier.name == value)) {
        throw const FormatException('Invalid slot modifier.');
      }
      modifiers[id] = SlotModifier.values.byName(value);
    }
    return LevelConfig(
      levelId: _positive(json, 'levelId'),
      rules: json['rules'] as int? ?? 1,
      activeSlots: json['activeSlots'] as int?,
      canonicalSeed: json['canonicalSeed'] as int?,
      mode: RunMode.values.byName(json['mode'] as String? ?? 'campaign'),
      assistance: Assistance.values.byName(
        json['assistance'] as String? ?? 'none',
      ),
      chapter: _positive(json, 'chapter'),
      rows: _positive(json, 'rows'),
      cols: _positive(json, 'cols'),
      moves: _positive(json, 'moves'),
      timerSec: _positive(json, 'timerSec'),
      peekSec: _read<num>(json, 'peekSec').toDouble(),
      targetScore2Star: _read<int?>(json, 'targetScore2Star'),
      targetScore3Star: _read<int?>(json, 'targetScore3Star'),
      boss: boss,
      tremor: json.containsKey('tremor') ? _read<bool>(json, 'tremor') : false,
      modifiers: modifiers,
    );
  }

  final int levelId;
  final int chapter;
  final int rows;
  final int cols;
  final int moves;
  final int timerSec;
  final double peekSec;

  /// Guide schema fields. Blueprint v3.0 stars use moves and combo.
  final int? targetScore2Star;
  final int? targetScore3Star;
  final BossConfig? boss;
  final bool tremor;
  final Map<int, SlotModifier> modifiers;

  bool get isBoss => boss != null;
  String? get bossId => boss?.id;

  Map<String, Object?> toJson() => {
    'levelId': levelId,
    if (rules != 1) 'rules': rules,
    if (canonicalSeed != null) 'canonicalSeed': canonicalSeed,
    if (activeSlots != rows * cols) 'activeSlots': activeSlots,
    if (mode != RunMode.campaign) 'mode': mode.name,
    if (assistance != Assistance.none) 'assistance': assistance.name,
    'chapter': chapter,
    'rows': rows,
    'cols': cols,
    'moves': moves,
    'timerSec': timerSec,
    'peekSec': peekSec,
    'targetScore2Star': targetScore2Star,
    'targetScore3Star': targetScore3Star,
    'isBoss': isBoss,
    'bossId': bossId,
    'boss': boss?.toJson(),
    if (tremor) 'tremor': true,
    'modifiers': {
      for (final entry in modifiers.entries) '${entry.key}': entry.value.name,
    },
  };

  static List<LevelConfig> decodeList(String source) {
    final Object? decoded = jsonDecode(source);
    if (decoded is! List<Object?>) {
      throw const FormatException('Expected a list of levels.');
    }
    final ids = <int>{};
    return List.unmodifiable(
      decoded.map((value) {
        if (value is! Map<String, Object?>) {
          throw const FormatException('Expected a level object.');
        }
        final level = LevelConfig.fromJson(value);
        if (!ids.add(level.levelId)) {
          throw FormatException('Duplicate level ID ${level.levelId}.');
        }
        return level;
      }),
    );
  }
}

T _read<T>(Map<String, Object?> json, String key) {
  final value = json[key];
  if (value is! T) throw FormatException('Invalid level field: $key.');
  return value;
}

int _positive(Map<String, Object?> json, String key) {
  final value = _read<int>(json, key);
  if (value <= 0) throw FormatException('Expected a positive value for $key.');
  return value;
}
