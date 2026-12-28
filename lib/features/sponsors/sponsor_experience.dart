import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../../data/repositories/contracts.dart';
import '../../services/telemetry.dart';

typedef SponsorDelivery = ({SponsorPlacement placement, ui.Image image});

/// Delivery authority is short-lived. Artwork is cached independently for up to
/// six hours, so campaigns can be revoked without refetching verified bytes.
final class SponsorExperience extends ChangeNotifier {
  SponsorExperience(
    this.repository, {
    this.contests,
    this.profiles,
    this.close,
    this.telemetry,
    this.onError,
  });
  final SponsorRepository repository;
  final ContestRepository? contests;
  final ProfileRepository? profiles;
  final VoidCallback? close;
  Timer? _expiry;

  void _scheduleExpiry() {
    _expiry?.cancel();
    final now = serverTime;
    if (_disposed || now == null || _active.isEmpty) return;
    var wait = const Duration(minutes: 2) - _elapsed.elapsed;
    for (final d in _active.values) {
      final remaining = d.placement.ends.difference(now);
      if (remaining < wait) wait = remaining;
    }
    _expiry = Timer(wait, () {
      _active.removeWhere((slot, _) => active(slot) == null);
      notifyListeners();
      _scheduleExpiry();
    });
  }

  final Telemetry? telemetry;
  final void Function()? onError;
  final _elapsed = Stopwatch();
  DateTime? _serverNow;
  final _cache = <String, ({ui.Image image, DateTime expires})>{};
  final _active = <SponsorSlot, SponsorDelivery>{};
  final _recorded = <(String, bool, int)>{};
  Timer? _timer;
  bool _refreshing = false, _disposed = false;

  DateTime? get serverTime => _serverNow?.add(_elapsed.elapsed);
  SponsorDelivery? active(SponsorSlot slot) {
    final value = _active[slot], now = serverTime;
    return value != null &&
            now != null &&
            _elapsed.elapsed < const Duration(minutes: 2) &&
            value.placement.activeAt(now)
        ? value
        : null;
  }

  void start() {
    unawaited(refresh());
    _timer ??= Timer.periodic(
      const Duration(seconds: 60),
      (_) => unawaited(refresh()),
    );
  }

  Future<void> refresh() async {
    if (_refreshing || _disposed) return;
    _refreshing = true;
    try {
      final snapshot = await repository.placements();
      if (_disposed) return;
      // An empty or changed snapshot withdraws the previous authorization
      // immediately, even if downloading the next creative takes time.
      final live = snapshot.placements
          .where((p) => p.activeAt(snapshot.serverNow))
          .take(9)
          .toList();
      final ids = live.map((p) => p.id).toSet();
      _active.removeWhere((_, d) => !ids.contains(d.placement.id));
      for (final id in _cache.keys.toList()) {
        final entry = _cache[id]!;
        if (!ids.contains(id) || !entry.expires.isAfter(snapshot.serverNow)) {
          _active.removeWhere((_, d) => d.placement.id == id);
          _cache.remove(id)?.image.dispose();
        }
      }
      _serverNow = snapshot.serverNow;
      _elapsed
        ..reset()
        ..start();
      notifyListeners();
      final deliveries = <SponsorSlot, SponsorDelivery>{};
      for (final p in live) {
        if (deliveries.containsKey(p.slot)) continue;
        try {
          final cached = _cache[p.id];
          final image = cached?.image ?? await _decode(p.id);
          if (_disposed) {
            if (cached == null) image.dispose();
            return;
          }
          _cache[p.id] =
              cached ??
              (
                image: image,
                expires: snapshot.serverNow.add(const Duration(hours: 6)),
              );
          deliveries[p.slot] = (placement: p, image: image);
        } on Object {
          onError?.call();
        }
      }
      if (_disposed) return;
      _active
        ..clear()
        ..addAll(deliveries);
      _scheduleExpiry();
      notifyListeners();
    } on Object {
      if (!_disposed) {
        _active.clear();
        notifyListeners();
        onError?.call();
      }
    } finally {
      _refreshing = false;
    }
  }

  Future<ui.Image> _decode(String id) async {
    final bytes = await repository.creative(id);
    if (bytes.length > 36000) throw const FormatException('Creative too large');
    final codec = await ui.instantiateImageCodec(Uint8List.fromList(bytes));
    try {
      final image = (await codec.getNextFrame()).image;
      if (codec.frameCount != 1 ||
          image.width > 640 ||
          image.height > 360 ||
          image.width < 32 ||
          image.height < 32) {
        image.dispose();
        throw const FormatException('Invalid creative geometry');
      }
      return image;
    } finally {
      codec.dispose();
    }
  }

  bool visible(SponsorDelivery d) =>
      active(d.placement.slot)?.placement.id == d.placement.id;

  void report(SponsorDelivery d, int chapter, {bool click = false}) {
    if (telemetry?.consent != true ||
        !visible(d) ||
        click && d.placement.destination == null) {
      return;
    }
    final date = serverTime!.millisecondsSinceEpoch ~/ 86400000;
    if (!_recorded.add((d.placement.id, click, date))) return;
    if (_recorded.length > 128) _recorded.remove(_recorded.first);
    telemetry!.emit(
      click ? TelemetryEvent.sponsor_click : TelemetryEvent.sponsor_impression,
      {
        'sponsor_id': d.placement.id,
        'slot_type': d.placement.slot.name,
        'chapter_id': chapter,
      },
      occurrence: '${d.placement.id}:$date',
    );
    unawaited(_report(d.placement.id, click));
  }

  Future<void> _report(String id, bool click) async {
    try {
      await repository.record(
        id,
        click: click,
        consent: telemetry?.consent == true,
      );
    } on Object {
      // Reporting can fail without affecting the placement or gameplay.
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _timer?.cancel();
    _expiry?.cancel();
    close?.call();
    _active.clear();
    for (final asset in _cache.values) {
      asset.image.dispose();
    }
    _cache.clear();
    super.dispose();
  }
}
