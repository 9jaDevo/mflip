import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';

import '../../engine/adaptive/performance_history.dart';
import '../../engine/progression/session_progress.dart';
import '../cloud/cloud_sync_service.dart';
import '../models/mflip_save_data.dart';
import 'atomic_save_repository.dart';

/// Coordinates the local save with optional, opportunistic campaign sync.
final class SaveSession {
  SaveSession(this.repository, MFlipSave? initial, {DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      progress = initial?.restoreProgress() ?? SessionProgress(),
      createdAt = initial?.createdAt,
      displayName = initial?.displayName ?? 'VaultHunter',
      metadata = initial?.metadata ?? const SaveMetadata(),
      identity = initial?.identity,
      assist = initial?.assist ?? false,
      activeRun = initial?.run,
      lastSync = initial?.syncedAt,
      transactions = Map.of(initial?.transactions ?? {});

  final SaveRepository? repository;
  final SessionProgress progress;
  final DateTime Function() _clock;
  final DateTime? createdAt;
  final String displayName;
  final SaveMetadata metadata;
  DateTime? _firstWrite;
  PlayerIdentity? identity;
  bool assist;
  bool deletionPending = false;

  Future<void> pauseForDeletion() async {
    deletionPending = true;
    _syncRequested = false;
    // Bound by the existing auth/campaign request deadlines.
    await _sync;
    await repository?.flush();
  }

  Json? activeRun;
  final Json transactions;
  late final history = PerformanceHistory(
    transactions['adaptiveHistory'] as Json?,
  );
  DateTime? lastSync;
  CloudSyncService? cloud;
  VoidCallback? onCampaignChanged;
  final localError = ValueNotifier<bool>(false);
  Future<void>? _sync;
  bool _syncRequested = false;
  (int, int, int)? _lastUploaded;
  final _rng = Random.secure();

  String newRunId() => List.generate(
    4,
    (_) => _rng.nextInt(1 << 32).toRadixString(16).padLeft(8, '0'),
  ).join();

  static Future<SaveSession> open() async {
    SaveRepository? repository;
    try {
      repository = await AtomicSaveRepository.open();
      final initial = await repository.load();
      final session = SaveSession(repository, initial);
      session.deletionPending =
          await (repository as AtomicSaveRepository).deletionProof() != null;
      if (initial?.legacy == true && !session.deletionPending) {
        await session.persist();
      }
      return session;
    } on UnsupportedSaveVersion {
      return SaveSession(null, null)..localError.value = true;
    } on Exception {
      return SaveSession(repository, null)..localError.value = true;
    }
  }

  Future<void> persist() async {
    final target = repository;
    if (target == null || deletionPending) return;
    final now = _clock().toUtc();
    _firstWrite ??= now;
    final save = MFlipSave.capture(
      progress,
      createdAt: createdAt ?? _firstWrite!,
      writtenAt: now.isBefore(createdAt ?? _firstWrite!)
          ? createdAt ?? _firstWrite!
          : now,
      syncedAt: lastSync,
      identity: identity,
      assist: assist,
      run: activeRun,
      displayName: displayName,
      metadata: metadata,
      transactions: {
        ...transactions,
        if (history.length > 0) 'adaptiveHistory': history.toJson(),
      },
    );
    try {
      await target.write(save);
      localError.value = false;
    } on Exception {
      localError.value = true;
    }
  }

  void checkpoint(Json? value, {bool settled = false}) {
    activeRun = value;
    unawaited(persist());
    if (settled) unawaited(sync());
  }

  /// Calls made during an exchange request another pass only if progression
  /// changed. Merge into the live state so a delayed response cannot roll back
  /// gameplay, a chest claim, or the local active run.
  Future<void> sync({bool refresh = false}) {
    if (cloud == null || waitingForRecovery || deletionPending) {
      return Future.value();
    }
    _syncRequested = true;
    if (refresh) _lastUploaded = null;
    return _sync ??= _drain().whenComplete(() => _sync = null);
  }

  Future<void> _drain() async {
    while (_syncRequested) {
      _syncRequested = false;
      final service = cloud!;
      final started = progress.campaignStamp;
      if (started == _lastUploaded) continue;
      final local = CampaignData.capture(progress);
      try {
        final user = await service.auth.authenticate().timeout(
          const Duration(seconds: 15),
        );
        if (deletionPending ||
            user == null ||
            (identity != null && identity!.uid != user.uid)) {
          continue;
        }
        if (identity != user) {
          identity = user;
          await persist();
        }
        final merged = await service.repository.merge(user.uid, local);
        if (deletionPending) return;
        final before = progress.campaignStamp;
        merged.apply(progress);
        // Another settlement during this request still needs an upload.
        _lastUploaded = before == started ? progress.campaignStamp : null;
        lastSync = _clock().toUtc();
        await persist();
        if (before != progress.campaignStamp) {
          onCampaignChanged?.call();
        }
      } on Exception {
        // The next save, foreground transition, or retry can reconnect.
        return;
      }
    }
  }

  bool _recovering = false;
  bool get waitingForRecovery =>
      const bool.fromEnvironment('MFLIP_PLATFORM_RECOVERY_QA') &&
      identity == null &&
      transactions['platformRecoveryDeclined'] != true;

  Future<void> continueAsGuest() async {
    if (!waitingForRecovery || _recovering) return;
    transactions['platformRecoveryDeclined'] = true;
    await persist();
    await sync(refresh: true);
  }

  bool get canRecoverPlatformAccount =>
      waitingForRecovery &&
      !_recovering &&
      progress.stars(1) == 0 &&
      cloud?.auth is PlatformRecoveryAuth;

  Future<void> recoverPlatformAccount(String code) async {
    if (!canRecoverPlatformAccount) {
      throw StateError('Recovery requires an unused local account');
    }
    _recovering = true;
    try {
      identity = await (cloud!.auth as PlatformRecoveryAuth).recoverPlayGames(
        code,
      );
      await persist();
      await sync(refresh: true);
    } finally {
      _recovering = false;
    }
  }

  Future<PlayerIdentity> link(AccountLinkRequest request) async {
    final service = cloud;
    if (deletionPending || service == null || identity == null) {
      throw StateError('Cloud player has not been initialized');
    }
    final current = await service.auth.authenticate();
    if (current?.uid != identity!.uid) {
      throw StateError('Cloud player differs from local owner');
    }
    final linked = await service.auth.link(request);
    if (linked.uid != identity!.uid) {
      throw StateError('Account link changed local owner');
    }
    identity = linked;
    await persist();
    return linked;
  }
}
