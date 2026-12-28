/// Stable integer RNG shared by board shuffles and deterministic boss replays.
final class SeededRandom {
  SeededRandom(int seed) : _state = seed % _range + 1;
  static const _modulus = 2147483647;
  static const _range = _modulus - 1;
  SeededRandom.restore(this._state) {
    if (_state < 1 || _state > _range) {
      throw const FormatException('Invalid RNG state');
    }
  }
  int _state;
  int get state => _state;

  int nextInt(int bound) {
    final limit = _range - _range % bound;
    do {
      _state = _state * 48271 % _modulus;
    } while (_state - 1 >= limit);
    return (_state - 1) % bound;
  }
}
