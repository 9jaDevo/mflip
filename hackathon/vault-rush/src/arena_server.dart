import 'dart:convert';
import 'dart:js_interop';

import 'arena_round.dart';

@JS('vaultRushArenaEngine')
external set arenaEngine(JSFunction run);

void main() {
  ArenaRound? round;
  arenaEngine = ((JSNumber elapsed, JSNumber value, JSString action) {
    final time = elapsed.toDartInt;
    switch (action.toDart) {
      case 'start':
        round = ArenaRound(value.toDartInt);
      case 'pick':
        round!.pick(time, value.toDartInt);
      case 'read':
        round!.advance(time);
      case 'dispose':
        round = null;
        return ''.toJS;
      default:
        throw ArgumentError('Unknown Arena operation');
    }
    return jsonEncode(round!.snapshot()).toJS;
  }).toJS;
}
