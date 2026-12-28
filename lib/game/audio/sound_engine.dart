import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:audioplayers/audioplayers.dart';

enum VaultSound { flip, match, mismatch, flash, warning, win, loss }

/// Original mono PCM effects. The fanfare has its own voice so the last match
/// still plays the correct combo note. Platform failures leave gameplay usable.
final class SoundEngine {
  static const comboScale = [523.25, 587.33, 659.25, 783.99, 880.0, 1046.50];
  static const _rate = 16000;
  static final _matches = [
    for (final hz in comboScale)
      _clip(
        .24,
        (t) => math.exp(-17 * t) * (_wave(hz, t) + .21 * _wave(hz * 3, t)),
      ),
  ];
  static final _sounds = {
    VaultSound.flip: _clip(
      .12,
      (t) => .46 * math.exp(-36 * t) * _wave(155 + 1400 * t, t),
    ),
    VaultSound.mismatch: _clip(
      .18,
      (t) => .65 * math.exp(-27 * t) * (_wave(111, t) + .24 * _wave(171, t)),
    ),
    VaultSound.flash: _clip(
      .42,
      (t) => .45 * math.sin(math.pi * t / .42) * _wave(240 + 710 * t, t),
    ),
    VaultSound.warning: _clip(.54, (t) {
      final strike = t % .18;
      return .57 *
          math.exp(-16 * strike) *
          (_wave(196, strike) + .25 * _wave(277, strike));
    }),
    VaultSound.win: _clip(.75, (t) {
      final index = (t / .16).floor().clamp(0, 3);
      final noteTime = t - index * .16;
      return math.exp(-12 * noteTime) *
          _wave([523.25, 659.25, 783.99, 1046.5][index], noteTime);
    }),
    VaultSound.loss: _clip(
      .4,
      (t) => .55 * math.exp(-8 * t) * _wave(390 - 220 * t, t),
    ),
  };

  AudioPlayer? _player;
  AudioPlayer? _fanfare;
  Future<void> _pending = Future.value();
  bool _disposed = false;
  bool _muted = false;
  bool _suspended = false;

  void setSuspended(bool value) {
    _suspended = value;
    if (value) {
      _request++;
      _queue(() async {
        await _player?.stop();
        await _fanfare?.stop();
      });
    }
  }

  int _request = 0;

  void prepare() {
    // Materialize synthesized samples before the first time-sensitive cue.
    _sounds.length;
    _matches.length;
  }

  void setMuted(bool value) {
    _muted = value;
    if (value) {
      _request++;
      _queue(() async {
        await _player?.stop();
        await _fanfare?.stop();
      });
    }
  }

  void play(VaultSound sound, {int combo = 1}) {
    if (_disposed || _muted || _suspended) return;
    if (sound == VaultSound.win || sound == VaultSound.warning) {
      _queue(() async {
        if (_disposed || _muted || _suspended) return;
        final fanfare = _fanfare ??= AudioPlayer();
        await fanfare.stop();
        if (_disposed || _muted || _suspended) return;
        await fanfare.play(
          BytesSource(_sounds[sound]!, mimeType: 'audio/wav'),
          volume: .55,
        );
      });
      return;
    }
    final request = ++_request;
    final bytes = sound == VaultSound.match
        ? _matches[(combo - 1).clamp(0, _matches.length - 1)]
        : _sounds[sound]!;
    _queue(() async {
      if (_disposed || _muted || _suspended || request != _request) return;
      final player = _player ??= AudioPlayer();
      await player.stop();
      if (_disposed || _muted || _suspended || request != _request) return;
      await player.play(BytesSource(bytes, mimeType: 'audio/wav'), volume: .55);
    });
  }

  void _queue(Future<void> Function() action) {
    _pending = _pending.then((_) async {
      try {
        await action();
      } on Object {
        /* optional output */
      }
    });
    unawaited(_pending);
  }

  Future<void> dispose() {
    if (_disposed) return _pending;
    _disposed = true;
    _queue(() async {
      await _player?.dispose();
      _player = null;
    });
    _queue(() async {
      await _fanfare?.dispose();
      _fanfare = null;
    });
    return _pending;
  }

  static double _wave(double frequency, double time) =>
      math.sin(time * frequency * math.pi * 2);

  static Uint8List _clip(double seconds, double Function(double) sample) {
    final frames = (seconds * _rate).round();
    final buffer = ByteData(44 + frames * 2);
    void tag(int start, String value) {
      for (var i = 0; i < value.length; i++) {
        buffer.setUint8(start + i, value.codeUnitAt(i));
      }
    }

    tag(0, 'RIFF');
    buffer.setUint32(4, 36 + frames * 2, Endian.little);
    tag(8, 'WAVE');
    tag(12, 'fmt ');
    buffer.setUint32(16, 16, Endian.little);
    buffer.setUint16(20, 1, Endian.little);
    buffer.setUint16(22, 1, Endian.little);
    buffer.setUint32(24, _rate, Endian.little);
    buffer.setUint32(28, _rate * 2, Endian.little);
    buffer.setUint16(32, 2, Endian.little);
    buffer.setUint16(34, 16, Endian.little);
    tag(36, 'data');
    buffer.setUint32(40, frames * 2, Endian.little);
    for (var i = 0; i < frames; i++) {
      final time = i / _rate;
      final fade = math.min(
        1.0,
        math.min(time / .006, (seconds - time) / .028),
      );
      final value = (sample(time) * fade * .65).clamp(-1.0, 1.0);
      buffer.setInt16(44 + i * 2, (value * 32767).round(), Endian.little);
    }
    return buffer.buffer.asUint8List();
  }
}
