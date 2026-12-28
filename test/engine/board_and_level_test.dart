import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mflip/engine/models/board_model.dart';
import 'package:mflip/engine/models/level_config.dart';
import 'package:mflip/engine/models/relic_type.dart';
import 'package:mflip/engine/models/vault_slot.dart';

void main() {
  List<RelicType> layout(int seed) => BoardModel.seeded(
    rows: 4,
    cols: 6,
    seed: seed,
  ).slots.map((slot) => slot.relicId).toList();

  test('seeded layouts repeat and different seeds change the order', () {
    expect(layout(41), layout(41));
    expect(layout(41), isNot(layout(42)));
    expect(layout(-17), layout(-17));
  });

  test('seed 41 has a fixed Level 1 replay layout', () {
    final board = BoardModel.seeded(rows: 2, cols: 3, seed: 41);
    expect(board.slots.map((slot) => slot.relicId), [
      RelicType.scarab,
      RelicType.scarab,
      RelicType.hourglass,
      RelicType.crown,
      RelicType.crown,
      RelicType.hourglass,
    ]);
  });

  test('every relic occurs exactly twice, with stable row-major slot IDs', () {
    final board = BoardModel.seeded(rows: 4, cols: 6, seed: 7);
    expect(board.totalPairs, 12);
    expect(board.pairsMatched, 0);
    expect(
      board.slots.map((slot) => slot.slotId),
      List<int>.generate(24, (i) => i),
    );
    for (final relic in RelicType.values) {
      expect(board.slots.where((slot) => slot.relicId == relic), hasLength(2));
    }
    expect(
      board.slots.every((slot) => slot.state == SlotState.faceDown),
      isTrue,
    );
    expect(() => board.slots.clear(), throwsUnsupportedError);
  });

  test('board operations preserve slot identity and atomic pair counts', () {
    final board = BoardModel.seeded(
      rows: 2,
      cols: 2,
      seed: 9,
      modifiers: {0: SlotModifier.golden},
    );
    final mate = board.slots
        .skip(1)
        .firstWhere((slot) => slot.relicId == board.slots.first.relicId);
    final picked = board.reveal(0).reveal(mate.slotId);
    expect(picked.pairsMatched, 0);
    final matched = picked.matchRevealedPair();
    expect(matched.pairsMatched, 1);
    expect(matched.hideRevealed().pairsMatched, 1);
    expect(matched.slots.first.modifier, SlotModifier.golden);
    expect(board.slots.first.state, SlotState.faceDown);
    expect(picked.slots.first.state, SlotState.faceUpTemp);
    expect(matched.slots.first.state, SlotState.matched);
    expect(
      matched.slots.map((slot) => (slot.slotId, slot.relicId)),
      board.slots.map((slot) => (slot.slotId, slot.relicId)),
    );
    expect(() => picked.reveal(0), throwsStateError);
    expect(
      () => picked.reveal(
        board.slots.firstWhere((slot) => slot.relicId != mate.relicId).slotId,
      ),
      throwsStateError,
    );
    expect(() => matched.reveal(0), throwsStateError);
  });

  test(
    'invalid dimensions, bad indices and non-matching pair operations fail',
    () {
      for (final (rows, cols) in [(0, 2), (3, 3), (5, 6)]) {
        expect(
          () => BoardModel.seeded(rows: rows, cols: cols, seed: 0),
          throwsArgumentError,
        );
      }
      final board = BoardModel.seeded(rows: 2, cols: 2, seed: 2);
      final other = board.slots.firstWhere(
        (slot) => slot.relicId != board.slots.first.relicId,
      );
      expect(() => board.reveal(-1), throwsStateError);
      expect(
        () => board.reveal(0).reveal(other.slotId).matchRevealedPair(),
        throwsStateError,
      );
    },
  );

  test('packaged levels match the Blueprint and round-trip through JSON', () {
    final source = File('assets/levels/levels_1_to_5.json').readAsStringSync();
    final levels = LevelConfig.decodeList(source);
    expect(
      levels.map(
        (level) => (
          level.levelId,
          level.chapter,
          level.cols,
          level.rows,
          level.moves,
          level.timerSec,
          level.peekSec,
        ),
      ),
      [
        (1, 1, 3, 2, 10, 45, 3.0),
        (2, 1, 4, 2, 12, 60, 3.0),
        (3, 1, 4, 3, 16, 75, 3.0),
        (4, 1, 4, 4, 22, 90, 3.0),
        (5, 1, 4, 4, 22, 95, 3.0),
      ],
    );
    expect(levels.where((level) => level.isBoss), [levels.last]);
    final boss = levels.last.boss!;
    expect(
      (boss.name, boss.swapSlots, boss.swapEveryMoves, boss.telegraphMs),
      ('Vault Mimic I', 2, 4, 1500),
    );
    for (final level in levels) {
      final roundTrip = LevelConfig.decodeList(
        jsonEncode([level.toJson()]),
      ).single;
      expect(roundTrip.toJson(), level.toJson());
    }
    expect(
      () => LevelConfig.decodeList(jsonEncode([levels.first, levels.first])),
      throwsFormatException,
    );
  });

  test('invalid level JSON and conflicting boss metadata are rejected', () {
    final level = LevelConfig(
      levelId: 1,
      chapter: 1,
      rows: 1,
      cols: 2,
      moves: 1,
      timerSec: 1,
    );
    expect(() => LevelConfig.decodeList('{}'), throwsFormatException);
    expect(
      () => LevelConfig.fromJson({...level.toJson(), 'isBoss': true}),
      throwsFormatException,
    );
    expect(
      () => LevelConfig.fromJson({...level.toJson(), 'moves': '1'}),
      throwsFormatException,
    );
    expect(
      () => LevelConfig.fromJson({
        ...level.toJson(),
        'modifiers': {'0': 'mystery'},
      }),
      throwsFormatException,
    );
  });
}
