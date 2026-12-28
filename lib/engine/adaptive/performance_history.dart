import '../fsm/game_state_machine.dart';
import '../models/level_config.dart';

/// Device-local statistics only. Store fixed-point fractions in thousandths.
final class PerformanceHistory {
  final _attempts = <Map<String, Object?>>[];
  int _rating = 500, _bias = 0, _cooldown = 0, _level = 0, _losses = 0;
  int get bias => _bias;
  int get length => _attempts.length;
  int failures(int id) => _level == id ? _losses : 0;
  Assistance offer(int id) => switch (failures(id)) {
    >= 5 => Assistance.full,
    4 => Assistance.moves,
    3 => Assistance.peek,
    _ => Assistance.none,
  };
  static LevelConfig assist(LevelConfig base, Assistance choice) =>
      base.variant(
        assistance: choice,
        moves: choice == Assistance.moves
            ? (base.moves * 6 + 4) ~/ 5
            : base.moves,
        peekSec: choice == Assistance.peek ? base.peekSec + 1.5 : base.peekSec,
      );
  PerformanceHistory([Map<String, Object?>? data]) {
    if (data == null) return;
    _rating = data['rating'] as int;
    _bias = data['bias'] as int;
    _cooldown = data['cooldown'] as int;
    _level = data['level'] as int;
    _losses = data['losses'] as int;
    _attempts.addAll(
      (data['attempts'] as List).take(20).cast<Map<String, Object?>>(),
    );
  }
  Map<String, Object?> toJson() => {
    'rating': _rating,
    'bias': _bias,
    'cooldown': _cooldown,
    'level': _level,
    'losses': _losses,
    'attempts': _attempts.toList(),
  };
  void finish(GameStateMachine run, {required bool won}) {
    if (!run.level.isCampaign ||
        run.runId.isEmpty ||
        _attempts.any((e) => e['id'] == run.runId)) {
      return;
    }
    final id = run.level.levelId;
    _losses = won ? 0 : failures(id) + 1;
    _level = id;
    final pairs = run.board.pairsMatched - (run.receivedHeatPair ? 1 : 0);
    final accuracy = pairs * 1000 ~/ (pairs + run.misses).clamp(1, 10000);
    final moves = (run.movesRemaining * 1000 ~/ run.startingMoves).clamp(
      0,
      1000,
    );
    final time = run.timeRemaining?.inSeconds;
    final speed = time == null
        ? 0
        : (time * 1000 ~/ run.level.timerSec).clamp(0, 1000);
    _attempts.add({
      'id': run.runId,
      'level': id,
      'won': won,
      'accuracy': accuracy,
      'moves': run.movesRemaining,
      'seconds': time,
      'durationMs': run.activeElapsed.inMilliseconds,
      'boosters': run.boosterUses,
      'assisted': run.assisted,
    });
    if (_attempts.length > 20) _attempts.removeAt(0);
    final sample = won
        ? ((accuracy * 2 + moves + speed) ~/ 4 - run.boosterUses * 40).clamp(
            0,
            run.assisted ? 500 : 1000,
          )
        : 0;
    _rating = (_rating * 3 + sample) ~/ 4;
    if (_cooldown > 0) {
      _cooldown--;
      return;
    }
    final next = _rating < 320
        ? -1
        : _rating > 680
        ? 1
        : 0;
    if (next != _bias) {
      _bias = next;
      _cooldown = 3;
    }
  }
}
