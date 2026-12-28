import 'dart:async';
import 'dart:ui' show PointerDeviceKind;

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/local/feedback_preferences.dart';
import '../../data/local/save_session.dart';
import '../../data/repositories/contracts.dart' show SponsorSlot;
import '../../engine/adaptive/performance_history.dart';
import '../../engine/campaign/level_generator.dart';
import '../../engine/fsm/game_state_machine.dart';
import '../../engine/models/game_events.dart';
import '../../engine/models/level_config.dart';
import '../../engine/models/vault_slot.dart';
import '../../engine/progression/session_progress.dart';
import '../../engine/retention/retention_rules.dart' show DailyVault;
import '../../game/components/boss_hud.dart';
import '../../game/mflip_game.dart';
import '../../game/themes/stage_theme.dart';
import '../../services/account_lifecycle.dart';
import '../../services/device_platform.dart';
import '../../services/monetization/contracts.dart';
import '../../services/monetization/monetization_session.dart';
import '../../services/monetization/wallet_client.dart';
import '../../services/notifications/native_reminders.dart';
import '../../services/platform_games/platform_games.dart';
import '../../services/telemetry.dart';
import '../challenge/share_challenge.dart';
import '../home/home_screen.dart';
import '../invite/invite_screen.dart';
import '../profile/achievement_tracker.dart';
import '../profile/achievements.dart';
import '../profile/achievements_screen.dart';
import '../profile/player_profile.dart';
import '../profile/seasonal_title_badge.dart';
import '../profile/seasonal_titles.dart';
import '../retention/daily_vault_screen.dart';
import '../retention/vault_status.dart';
import '../saga_map/saga_map_screen.dart';
import '../settings/account_preferences.dart';
import '../settings/monetization_qa_panel.dart';
import '../share/preview.dart';
import '../share/share_card.dart';
import '../shop/shop_screen.dart';
import '../sponsors/sponsor_experience.dart';
import 'boss_encounter_fixture.dart';
import 'gameplay_hud.dart';

enum StageAspect {
  portrait(9 / 16),
  widescreen(16 / 9);

  const StageAspect(this.ratio);
  final double ratio;

  static StageAspect forSize(Size size) =>
      size.width >= size.height ? widescreen : portrait;
}

class GameplayScreen extends StatefulWidget {
  const GameplayScreen({
    super.key,
    this.sponsors,
    this.encounterFixture,
    this.device = DevicePlatform.other,
    this.onGameReadyForInstrumentation,
    this.progress,
    this.saves,
    this.monetization,
    this.routeObserver,
    this.onAccountReset,
  });
  final SponsorExperience? sponsors;
  final SaveSession? saves;
  final VoidCallback? onAccountReset;
  final DevicePlatform device;
  final ValueChanged<MFlipGame>? onGameReadyForInstrumentation;
  final RouteObserver<ModalRoute<dynamic>>? routeObserver;
  final MonetizationSession? monetization;
  final SessionProgress? progress;
  final LevelConfig? encounterFixture;

  static const Key stageKey = ValueKey<String>('gameplay-stage');

  @override
  State<GameplayScreen> createState() => _GameplayScreenState();
}

class _GameplayScreenState extends State<GameplayScreen>
    with WidgetsBindingObserver, RouteAware {
  static const _levelAsset = 'assets/levels/levels_1_to_20.json';
  late final _game = MFlipGame(
    progress: widget.saves?.progress ?? widget.progress,
    useLocalEconomy: widget.saves != null,
  );
  final _prefs = FeedbackPreferences();
  List<LevelConfig> _levels = const [];
  int _levelIndex = 0;
  final _generator = LevelGenerator();
  LevelConfig get _selected =>
      _levels.length == 1 ? _levels.first : _generator.resolve(_levelIndex + 1);
  bool _practice = false, _autoPair = true;
  Assistance _aid = Assistance.none;
  final _sessionHistory = PerformanceHistory();
  PerformanceHistory get _history => widget.saves?.history ?? _sessionHistory;
  void _resetOptions() {
    _practice = false;
    _aid = Assistance.none;
    _autoPair = true;
    _useShield = false;
    _useWildcard = false;
  }

  String? _reportedLid;
  bool _preparing = true;
  bool _assist = false;
  bool _muted = false;
  bool _haptics = true;
  bool _settingsReady = false;
  bool _useWildcard = false, _useShield = false;
  DailyVault? _daily;
  DailyCrown? _verifiedCrown;
  bool get _competitive =>
      _daily != null &&
      widget.saves?.transactions['dailyTicket'] == _game.run?.runId;
  void _walletChanged() {
    if (!mounted || !_retention) return;
    _syncKeys();
    _refresh();
  }

  bool get _retention =>
      widget.saves != null &&
      widget.encounterFixture == null &&
      !(kDebugMode && const int.fromEnvironment('MFLIP_BOSS_LEVEL') != 0);
  Timer? _keyRefresh;
  final _reminders = NativeReminders();
  late final _achievements = widget.saves == null
      ? null
      : AchievementTracker(widget.saves!);
  bool _home = false;
  bool get _hasRun =>
      _restore != null ||
      (!_preparing && _game.result == null && _game.run != null);

  void _goHome() {
    if (_startingTransition || _rewardBusy) return;
    setState(() => _home = true);
    _updateSuspension();
  }

  void _runOptions() {
    if (_hasRun || _levels.isEmpty || !_settingsReady || !_game.isReady) return;
    _finishFailure();
    setState(() {
      _resetOptions();
      _levelIndex = _game.progress.current - 1;
      _assist = widget.saves!.assist;
      _daily = null;
      _game.prepareLevel(_selected);
      _preparing = true;
      _home = false;
    });
  }

  void _playHome() {
    if (_hasRun) {
      setState(() => _home = false);
      _updateSuspension();
      _refresh();
      return;
    }
    _resetOptions();
    _levelIndex = _game.progress.current - 1;
    _assist = widget.saves!.assist;
    _start();
  }

  void _navigate(int index) {
    if (!mounted || !_home || _levels.isEmpty) return;
    switch (index) {
      case 1:
        unawaited(_map());
      case 2:
        unawaited(_dailyControls(page: 2));
      case 3:
        unawaited(_profile());
    }
  }

  Widget _primary(BuildContext route, int index, Widget child) {
    if (!_home) return child;
    return VaultNavigation(
      index: index,
      child: child,
      select: (next) async {
        if (next == index ||
            ModalRoute.of(route)?.popDisposition ==
                RoutePopDisposition.doNotPop) {
          return;
        }
        Navigator.of(route).pop();
        WidgetsBinding.instance.addPostFrameCallback((_) => _navigate(next));
      },
    );
  }

  bool _canReplaceRun() {
    if (!_home || !_hasRun) return true;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Resume your saved game first. Finish it or leave the attempt in Settings.',
        ),
      ),
    );
    return false;
  }

  bool _intro = false;
  Timer? _introTimer;
  bool get _heatShield => !_assist && _game.progress.winStreakCount == 3;
  DateTime? _expiry() {
    final dates = [
      _game.progress.unlimitedKeysUntilUtc,
      _verifiedExpiry('unlimited'),
    ].whereType<DateTime>().toList()..sort();
    return dates.lastOrNull;
  }

  Widget _status({bool map = false}) => VaultStatus(
    _game.progress,
    expiry: _expiry,
    compact: map,
    loginLabel: _home && !map,
    daily: () => _dailyControls(map: map),
    refill: _refillKeys,
  );
  DateTime? _verifiedExpiry(String name) {
    final service = widget.monetization;
    final record =
        widget.saves?.transactions['vaultKeyEntitlements']
            as Map<String, Object?>?;
    if (service?.uid == null || record?['uid'] != service?.uid) return null;
    return DateTime.tryParse(record?[name] as String? ?? '');
  }

  bool get _unlimited =>
      _game.progress.unlimitedAt(DateTime.now()) ||
      (_verifiedExpiry('unlimited')?.isAfter(DateTime.now()) ?? false);

  void _syncKeys() {
    final now = DateTime.now().toUtc();
    final service = widget.monetization;
    final entitlements = service?.authoritative.value?.entitlements;
    if (service?.uid != null && entitlements != null) {
      widget.saves?.transactions['vaultKeyEntitlements'] = {
        'uid': service!.uid,
        'pass': entitlements.vaultPassUntil?.toIso8601String(),
        'unlimited': entitlements.unlimitedKeysUntil?.toIso8601String(),
      };
    }
    final pass = _verifiedExpiry('pass')?.isAfter(now) ?? false;
    _game.progress.regenerateKeys(now, pass ? 7 : 5);
    unawaited(_reminders.sync(_game.progress));
  }

  void _finishFailure() {
    final run = _game.run;
    if (run == null || _game.result?.loss == null) return;
    if (run.practice) {
      widget.saves?.checkpoint(null);
      return;
    }
    _history.finish(run, won: false);
    if (!_retention) return;
    _syncKeys();
    _game.progress.finishEnergy(
      run.runId,
      DateTime.now(),
      won: false,
      unlimited: _unlimited,
    );
    unawaited(_reminders.sync(_game.progress));
    widget.saves!.checkpoint(null, settled: true);
  }

  bool _abandon() {
    _finishFailure();
    final run = _game.run;
    if (!_retention || run == null || _game.result != null) return false;
    if (run.practice) {
      widget.saves?.checkpoint(null);
      return true;
    }
    _syncKeys();
    _game.progress.finishEnergy(
      run.runId,
      DateTime.now(),
      won: false,
      unlimited: _unlimited,
    );
    unawaited(_reminders.sync(_game.progress));
    widget.saves!.checkpoint(null, settled: true);
    return true;
  }

  bool _loadFailed = false;
  bool _refreshQueued = false;
  GameStateMachine? _restore;
  bool _restoreInvalid = false;
  bool _suspended = false;
  bool _paused = false;
  bool _mouse = false;
  bool _backgrounded = false, _covered = false;
  final _platform = const NativeGamingPlatform();
  PlatformGamingStatus _gamingStatus = PlatformGamingStatus.unavailable;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final route = ModalRoute.of(context);
    if (route != null) widget.routeObserver?.subscribe(this, route);
  }

  @override
  void didPushNext() {
    _covered = true;
    _updateSuspension();
  }

  @override
  void didPopNext() {
    _covered = false;
    _updateSuspension();
    _refresh();
  }

  void _updateSuspension() {
    final suspended =
        _backgrounded || _covered || _paused || (_home && _hasRun);
    if (suspended == _suspended) return;
    _suspended = suspended;
    _game.sound.setSuspended(suspended);
    if (suspended) {
      _game.pauseEngine();
      _game.saveForSuspension();
    } else {
      _game.resumeEngine();
    }
  }

  Future<void> _silentPlatformSignIn() async {
    final save = widget.saves;
    if (save == null) return;
    final status = await PlatformAccount(save, _platform).status();
    if (mounted) setState(() => _gamingStatus = status);
  }

  final _notices = <VaultBadge>[];

  void _invite() {
    final client = _challengeClient;
    final uid = widget.saves?.identity?.uid;
    Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (_) => InviteScreen(
          load: client == null || uid == null
              ? null
              : () => client.invites(uid),
          submit: client == null || uid == null
              ? null
              : (code) => client.submitInvite(uid, code),
        ),
      ),
    );
  }

  bool _openingCard = false;
  Future<void> _card({
    VaultBadge? badge,
    SeasonalAward? award,
    RunResult? result,
  }) async {
    final save = widget.saves;
    if (_openingCard || save == null || save.deletionPending) return;
    final uid = save.identity?.uid;
    final run = result == null ? null : _game.run;
    final issued = Stopwatch()..start();
    final snapshot = uid != null && uid == _verifiedProfileOwner
        ? _verifiedProfile
        : null;
    bool visible(SeasonalAward a) =>
        snapshot != null &&
        a.visibleAt(
          snapshot.clock.now,
          humor: save.transactions['titleHumor'] != false,
        );
    final active = award ?? snapshot?.status.titles.where(visible).firstOrNull;
    String? url;
    bool valid() =>
        mounted &&
        (url == null || issued.elapsed < const Duration(days: 7)) &&
        identical(widget.saves, save) &&
        !save.deletionPending &&
        save.identity?.uid == uid &&
        (active == null || visible(active)) &&
        (badge == null || badge.unlocked(save.progress.achievements));
    if (!valid()) return;
    _openingCard = true;
    try {
      final kind = badge != null
          ? CardKind.achievement
          : award != null
          ? CardKind.title
          : run == null
          ? CardKind.profile
          : run.boss != null
          ? CardKind.boss
          : CardKind.record;
      if (run != null && result != null && run.ranked && uid != null) {
        final client = _challengeClient;
        if (client != null) {
          try {
            final value = await issueChallenge(
              client,
              uid,
              run,
              result.pairPoints,
              publicAlias(null),
            ).timeout(const Duration(seconds: 8));
            if (canonicalChallenge(value)) url = value;
          } on Object {
            /* Image-only sharing stays available offline. */
          }
        }
      }
      if (!mounted ||
          !valid() ||
          (run != null &&
              (ModalRoute.of(context)?.isCurrent != true ||
                  !identical(_game.run, run) ||
                  _game.result == null))) {
        return;
      }
      final card = ShareCard(
        kind: kind,
        level: run?.level.levelId ?? save.progress.current,
        chapter: run?.level.chapter ?? save.progress.currentChapter,
        earned: save.progress.achievements,
        boss: run?.boss,
        achievement: badge,
        title: active?.title,
        score: result?.total,
        stars: result?.stars,
        combo: run?.maxCombo,
        assisted: run != null && !run.ranked,
        url: url,
      );
      final occurrence = DateTime.now().microsecondsSinceEpoch.toString();
      await Navigator.push<void>(
        context,
        MaterialPageRoute(
          builder: (_) => CardPreview(
            card: card,
            valid: valid,
            generated: () => MobileTelemetry.events
                .emit(TelemetryEvent.share_card_generated, {
                  'trigger_screen': kind.name,
                  if (active != null) 'active_title': active.title.name,
                }, occurrence: occurrence),
            handoff: () async {
              if (!valid() ||
                  Achievement.flexStarter.unlocked(
                    save.progress.achievements,
                  )) {
                return;
              }
              _achievements?.brandedShareCompleted();
              await save.persist();
            },
          ),
        ),
      );
    } finally {
      _openingCard = false;
    }
  }

  Future<void> _profile() async {
    final save = widget.saves;
    if (save == null) return;
    await Navigator.push<void>(
      context,
      MaterialPageRoute(
        builder: (route) => _primary(
          route,
          3,
          PlayerProfile(
            shareProfile: () => _card(),
            shareBadge: (a) => _card(badge: a),
            shareTitle: (a) => _card(award: a),
            onInvite: _invite,
            save: save,
            account: () => _gamingStatus,
            manage: _platformSettings,
            refresh: _refreshVerifiedAchievements,
            snapshot: () => save.identity?.uid == _verifiedProfileOwner
                ? _verifiedProfile
                : null,
          ),
        ),
      ),
    );
  }

  Future<void> _platformSettings() async {
    final save = widget.saves;
    if (save == null) return;
    final account = PlatformAccount(save, _platform);
    String describe(PlatformGamingStatus status) => switch (status) {
      PlatformGamingStatus.unavailable =>
        'Play Games unavailable. You can keep playing locally.',
      PlatformGamingStatus.signedOut => 'Signed out of Play Games',
      PlatformGamingStatus.signedIn => 'Signed in to Play Games',
      PlatformGamingStatus.linked => 'Play Games account linked',
      PlatformGamingStatus.failed =>
        'Could not verify this account. Check your connection and Play Games profile.',
    };
    await showDialog<void>(
      context: context,
      builder: (dialogContext) {
        var busy = false;
        var message = describe(_gamingStatus);
        return StatefulBuilder(
          builder: (context, update) {
            Future<void> perform(Future<String> Function() action) async {
              update(() => busy = true);
              try {
                message = await action();
              } on Exception {
                message = 'Platform operation unavailable';
              }
              if (context.mounted) update(() => busy = false);
            }

            return AlertDialog(
              title: const Text('Account & preferences'),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (busy)
                      const LinearProgressIndicator()
                    else
                      Text(message),
                    if (save.waitingForRecovery)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => perform(() async {
                                await save.continueAsGuest();
                                return 'Guest session';
                              }),
                        child: const Text('Continue as guest'),
                      ),
                    if (save.canRecoverPlatformAccount)
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => perform(
                                () async => describe(await account.recover()),
                              ),
                        child: const Text('Recover Play Games account'),
                      ),
                    if (save.progress.stars(1) > 0) ...[
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => perform(
                                () async => describe(
                                  await account.status(interactive: true),
                                ),
                              ),
                        child: const Text('Sign in to Play Games'),
                      ),
                      if (save.identity != null &&
                          save.identity?.provider != 'playgames.google.com')
                        TextButton(
                          onPressed: busy
                              ? null
                              : () => perform(
                                  () async => describe(await account.link()),
                                ),
                          child: const Text('Link this mFlip account'),
                        ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => perform(
                                () async =>
                                    '${await PlatformAchievementSync(save, _platform).flush()} achievements synced',
                              ),
                        child: const Text('Sync achievements'),
                      ),
                      TextButton(
                        onPressed: busy
                            ? null
                            : () => perform(
                                () async => await _platform.showAchievements()
                                    ? 'Play Games'
                                    : 'Play Games unavailable',
                              ),
                        child: const Text('Play Games achievements'),
                      ),
                    ],
                    SwitchListTile(
                      title: const Text('Humorous seasonal title'),
                      value: save.transactions['titleHumor'] != false,
                      onChanged: busy
                          ? null
                          : (value) {
                              update(
                                () => save.transactions['titleHumor'] = value,
                              );
                              unawaited(save.persist());
                              unawaited(_saveTitlePreference(value));
                            },
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: busy ? null : () => Navigator.pop(dialogContext),
                  child: const Text('Done'),
                ),
              ],
            );
          },
        );
      },
    );
    if (mounted) {
      unawaited(widget.monetization?.refresh());
      await _silentPlatformSignIn();
    }
  }

  bool _startingTransition = false;
  bool _preparedAfterL1 = false;
  bool _rewardBusy = false;
  Future<void> _saveQueue = Future.value();

  @override
  void initState() {
    super.initState();
    FocusManager.instance.addEarlyKeyEventHandler(_desktopKey);
    final sponsors = widget.sponsors;
    if (sponsors != null) {
      sponsors.addListener(_refresh);
      _game.lidEmblem = () {
        final d = sponsors.active(SponsorSlot.mystery);
        if (d == null || _preparing || _game.result != null || _suspended) {
          return null;
        }
        if (_reportedLid != d.placement.id) {
          _reportedLid = d.placement.id;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted &&
                !_suspended &&
                !_preparing &&
                _game.result == null &&
                ModalRoute.of(context)?.isCurrent == true &&
                sponsors.visible(d)) {
              sponsors.report(d, _selected.chapter);
            } else {
              _reportedLid = null;
            }
          });
        }
        return d.image;
      };
    }
    _game.haptics.hardwareAllowed = widget.device != DevicePlatform.pc;
    _intro =
        _retention &&
        !_game.progress.tutorialStarted &&
        _game.progress.current == 1 &&
        widget.saves!.activeRun == null;
    _home = _retention && !_intro;
    if (_intro) {
      _game.showingIntro = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _introTimer = Timer(const Duration(milliseconds: 1500), () {
          if (mounted) {
            setState(() {
              _intro = false;
              _game.showingIntro = false;
            });
          }
        });
      });
    }
    widget.monetization?.authoritative.addListener(_walletChanged);
    _game.onChanged = _refresh;
    if (_retention) {
      _achievements?.evaluate();
      _achievements?.evaluateLegacy();
      _achievements?.onLegacy = (badge) {
        _notices.add(badge);
        _refresh();
      };
      _achievements?.onUnlock = (a) {
        _notices.add(a);
        final created = widget.saves?.createdAt;
        MobileTelemetry.events.emit(TelemetryEvent.achievement_unlocked, {
          'achievement_id': a.name,
          'rarity': a.rarity.name,
          'minutes_since_install': created == null
              ? 0
              : DateTime.now().difference(created).inMinutes.clamp(0, 1000000),
        }, occurrence: a.name);
        _refresh();
      };
    }
    _game.onAchievementEvent = (run, event, earned) {
      _achievements?.game(run, event, earned);
      _trackRun(run, event);
    };
    _game.onReconciled = (count) {
      final run = _game.run;
      if (count > 0 && run != null) {
        MobileTelemetry.events.emit(
          TelemetryEvent.app_error_reconcile,
          {'level_id': run.level.levelId, 'mismatch_count': count},
          occurrence: '${run.runId}:${run.movesRemaining}:${run.phase.name}',
        );
      }
    };
    widget.monetization?.onCampaignCoinsEarned = _achievements?.campaignReward;
    widget.monetization?.applyKey = (id) {
      if (!_retention) return false;
      _syncKeys();
      final result = _game.progress.grantLocalItem(id, keys: 1);
      unawaited(_reminders.sync(_game.progress));
      _refresh();
      return result;
    };
    widget.monetization?.applyContinue = (attempt) {
      final run = _game.run;
      if (run == null ||
          run.runId != attempt ||
          _game.progress.settledRewards.contains('key-result:$attempt')) {
        return false;
      }
      return run.continued || _game.continueFromVerifiedReward();
    };
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_prepareAds());
        unawaited(_silentPlatformSignIn());
      }
    });
    final saves = widget.saves;
    if (saves != null) {
      WidgetsBinding.instance.addObserver(this);
      _assist = saves.assist;
      saves.onCampaignChanged = () {
        final count = saves.progress.achievements.length;
        _achievements?.evaluateLegacy(announce: !_home && _game.result != null);
        if (saves.progress.achievements.length != count) {
          unawaited(saves.persist());
        }
        _refresh();
      };
      if (_retention) {
        _syncKeys();
        unawaited(
          _reminders.load().then((_) {
            if (mounted) {
              _refresh();
              return _reminders.sync(_game.progress);
            }
          }),
        );
        _keyRefresh = Timer.periodic(const Duration(minutes: 1), (_) {
          // Allow the OS to deliver inexact alarms while the app is backgrounded.
          if (_suspended) return;
          final keys = _game.progress.vaultKeys;
          _syncKeys();
          if (keys != _game.progress.vaultKeys) {
            unawaited(saves.persist());
            _refresh();
          }
        });
      }
      _game.onCheckpoint = (data, settled) {
        if (widget.encounterFixture == null &&
            !(kDebugMode &&
                const int.fromEnvironment('MFLIP_BOSS_LEVEL') != 0)) {
          final run = _game.run;
          if (run?.practice == true) {
            saves.checkpoint(settled ? null : data);
            return;
          }
          if (settled && _game.result?.loss == null && run != null) {
            _history.finish(run, won: true);
            if (run.level.daily &&
                !run.assistMode &&
                saves.transactions['dailyTicket'] == run.runId) {
              saves.transactions['dailySubmission'] = {
                'id': run.runId,
                'taps': run.dailyTaps,
                'uid': widget.monetization?.uid,
              };
              unawaited(_submitDaily());
            }
            _syncKeys();
            _game.progress.finishEnergy(
              run.runId,
              DateTime.now(),
              won: true,
              boss: run.level.isBoss,
            );
          } else if (settled &&
              _game.result?.loss != null &&
              (run?.canContinue != true ||
                  run?.level.daily == true ||
                  (run?.level.levelId ?? 0) < Booster.extraMoves.unlock)) {
            _finishFailure();
            return;
          }
          if (settled) unawaited(_reminders.sync(_game.progress));
          saves.checkpoint(data, settled: settled);
          if (settled && !_preparedAfterL1 && saves.progress.stars(1) > 0) {
            unawaited(_prepareAds());
          }
        }
      };
    }
    widget.onGameReadyForInstrumentation?.call(_game);
    unawaited(_loadLevels());
    unawaited(_loadPreferences());
  }

  Future<void> _loadPreferences() async {
    final settings = await _prefs.load();
    if (!mounted) return;
    setState(() {
      _muted = settings.muted;
      _haptics = settings.haptics;
      _game.sound.setMuted(_muted);
      _game.haptics.enabled = _haptics;
      _settingsReady = true;
    });
    _refresh();
  }

  Future<void> _loadLevels() async {
    try {
      final fixture =
          widget.encounterFixture ??
          (kDebugMode
              ? bossEncounterFixture(
                  const int.fromEnvironment('MFLIP_BOSS_LEVEL'),
                )
              : null);
      final levels = fixture == null
          ? LevelConfig.decodeList(await rootBundle.loadString(_levelAsset))
          : [fixture];
      if (levels.isEmpty) throw const FormatException('Empty level list');
      if (!mounted) return;
      setState(() {
        _levels = levels;
        _levelIndex = fixture == null ? _game.progress.current - 1 : 0;
        final saved = widget.saves?.deletionPending == true
            ? null
            : widget.saves?.activeRun;
        if (fixture == null && saved != null) {
          try {
            final id = saved['levelId'] as int;
            if (saved['mode'] == 'daily' ||
                (saved['mode'] == null && id == 100)) {
              final seed = saved['seed'] as int;
              _daily = DailyVault(
                DateTime.utc(seed ~/ 10000, seed ~/ 100 % 100, seed % 100),
              );
              _restore = GameStateMachine.restore(_daily!.level, saved);
            } else {
              if (!_game.progress.unlocked(id)) {
                throw const FormatException('Saved level locked');
              }
              final config = saved['config'];
              final original = config is Map<String, Object?>
                  ? LevelConfig.fromJson(config)
                  : levels[id - 1];
              if (original.rules == 2 &&
                  original.canonicalSeed !=
                      _generator.resolve(id).canonicalSeed) {
                throw const FormatException('Wrong campaign seed');
              }
              _practice = original.mode == RunMode.practice;
              _autoPair = saved['autoPair'] != false;
              _aid = original.assistance == Assistance.full
                  ? Assistance.none
                  : original.assistance;
              _assist = saved['assist'] == true;
              _restore = GameStateMachine.restore(original, saved);
              _levelIndex = id - 1;
            }
          } on Object {
            _restoreInvalid = true;
            widget.saves!.transactions['unrestoredRun'] = saved;
            widget.saves!.checkpoint(null);
          }
        }
        _game.prepareLevel(_selected);
        _loadFailed = false;
      });
      _refresh();
    } on Object {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  Future<void> _saveTitlePreference(bool enabled) async {
    try {
      await widget.sponsors?.profiles?.setHumorousTitles(enabled);
    } on Object {
      // The local preference still masks humorous titles offline.
    }
  }

  void _refresh() {
    if (_refreshQueued || !mounted) return;
    _refreshQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshQueued = false;
      if (mounted) {
        if (!_home &&
            _restore != null &&
            !_suspended &&
            _game.isReady &&
            _settingsReady) {
          final restored = _restore!;
          _restore = null;
          setState(() {
            _preparing = false;
            _game.startRun(
              restored.level,
              assist: restored.assistMode,
              restored: restored,
            );
          });
          unawaited(widget.monetization?.recoverReward());
        } else if (_retention &&
            !_home &&
            widget.saves?.deletionPending != true &&
            !_suspended &&
            _game.isReady &&
            _settingsReady &&
            _levels.isNotEmpty &&
            _game.progress.current == 1 &&
            !_game.progress.tutorialStarted &&
            !_restoreInvalid) {
          _start();
        } else {
          setState(() {});
        }
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final saves = widget.saves!;
    if (state == AppLifecycleState.resumed) {
      _backgrounded = false;
      _updateSuspension();
      if (_retention) _syncKeys();
      unawaited(saves.sync(refresh: true));
      unawaited(_recoverTransactions());
      unawaited(_prepareAds());
      _refresh();
    } else if (state != AppLifecycleState.detached || !_suspended) {
      _backgrounded = true;
      _updateSuspension();
      unawaited(_reminders.sync(_game.progress));
      unawaited(saves.repository?.flush());
    }
  }

  @override
  void dispose() {
    widget.sponsors?.removeListener(_refresh);
    _game.lidEmblem = null;
    FocusManager.instance.removeEarlyKeyEventHandler(_desktopKey);
    widget.monetization?.authoritative.removeListener(_walletChanged);
    widget.routeObserver?.unsubscribe(this);
    _keyRefresh?.cancel();
    _introTimer?.cancel();
    if (widget.saves != null) {
      WidgetsBinding.instance.removeObserver(this);
      widget.saves!.onCampaignChanged = null;
    }
    widget.monetization?.applyContinue = null;
    widget.monetization?.applyKey = null;
    widget.monetization?.onCampaignCoinsEarned = null;
    _game.onCheckpoint = null;
    _achievements?.onLegacy = null;
    _achievements?.onUnlock = null;
    _game.onAchievementEvent = null;
    _game.onChanged = null;
    super.dispose();
  }

  void _start({DailyVault? daily, String? ticket}) {
    if (widget.saves?.deletionPending == true) {
      unawaited(_accountPreferences());
      return;
    }
    if (!_game.isReady ||
        !_settingsReady ||
        _levels.isEmpty ||
        (_startingTransition && ticket == null)) {
      return;
    }
    _finishFailure();
    if (daily != null) _resetOptions();
    if (_retention && !_practice) {
      _syncKeys();
      if (_game.progress.vaultKeys == 0 && !_unlimited) {
        _refillKeys();
        return;
      }
    }
    _verifiedCrown = null;
    _home = false;
    _daily = daily;
    setState(() {
      _preparing = false;
      widget.monetization?.abandonContinue();
      final fixtureMode =
          widget.encounterFixture != null ||
          (kDebugMode && const int.fromEnvironment('MFLIP_BOSS_LEVEL') != 0);
      final level =
          daily?.level ??
          (_practice
              ? _generator.generate(
                  _levelIndex + 1,
                  practiceBias: _history.bias,
                )
              : PerformanceHistory.assist(
                  _selected,
                  _assist ? Assistance.full : _aid,
                ));
      final attempt = ticket ?? widget.saves?.newRunId() ?? '';
      if (ticket != null) widget.saves!.transactions['dailyTicket'] = ticket;
      final tutorial =
          _retention &&
          level.isCampaign &&
          level.levelId == 1 &&
          !_game.progress.tutorialStarted;
      if (tutorial) _game.progress.markTutorialStarted();
      final heat = _retention && level.isCampaign
          ? _game.progress.beginAttempt(level.levelId, attempt)
          : 0;
      _game.startRun(
        level,
        assist: level.isCampaign && _assist,
        autoPair: _autoPair,
        seed:
            daily?.seed ??
            level.canonicalSeed ??
            (fixtureMode || tutorial ? 41 : null),
        runId: attempt,
        heat: heat,
        tutorial: tutorial,
        useShield:
            _retention &&
            daily == null &&
            _useShield &&
            level.isBoss &&
            (level.levelId >= Booster.bossShield.unlock ||
                (_heatShield && heat == 3)),
        useWildcard:
            _useWildcard &&
            daily == null &&
            level.levelId >= Booster.wildcard.unlock,
      );
      _useWildcard = false;
      _useShield = false;
    });
  }

  void _trackRun(GameStateMachine run, GameEvent event) {
    if (run.runId.isEmpty) return;
    final platform = widget.device.name;
    final kind = switch (event) {
      LevelInitialized() => TelemetryEvent.level_start,
      LevelWon() => TelemetryEvent.level_complete,
      LevelLost() => TelemetryEvent.level_fail,
      _ => null,
    };
    if (kind != null) {
      MobileTelemetry.events.emit(kind, <String, Object>{
        'platform': platform,
        'level_id': run.level.levelId,
        if (event is LevelWon) 'stars': event.stars,
        if (event is LevelWon || event is LevelLost)
          'moves_left': run.movesRemaining,
        if (event is LevelLost) 'fail_reason': event.reason.name,
      }, occurrence: run.runId);
    }
    final step = switch (event) {
      InitialPeekEnded() => 0,
      PairMatched() when run.board.pairsMatched == 1 => 1,
      LevelWon() => 2,
      _ => null,
    };
    if (run.tutorial && step != null) {
      MobileTelemetry.events.emit(TelemetryEvent.ftue_step_complete, {
        'step_index': step,
        'elapsed_sec': (run.elapsedTime?.inMilliseconds ?? 0) / 1000,
        'platform': platform,
      }, occurrence: '${run.runId}:$step');
    }
  }

  void _useBooster(Booster booster) {
    final free = booster == Booster.bossShield && _game.run?.freeShield == true;
    final before = _game.coins;
    final run = _game.run;
    if (_game.activateBooster(booster, free: free)) {
      if (run != null) {
        MobileTelemetry.events.emit(
          TelemetryEvent.booster_used,
          {
            'booster_type': booster.name,
            'source': before > _game.coins
                ? 'local_coins'
                : 'inventory_or_free',
          },
          occurrence: '${run.runId}:${run.boosterUses}:${booster.name}',
        );
      }
    } else if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Booster unavailable')));
    }
  }

  Future<void> _refillKeys() async {
    final amount = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: cryptInk,
        scrollable: true,
        shape: RoundedRectangleBorder(
          side: const BorderSide(color: cryptGold),
          borderRadius: BorderRadius.circular(22),
        ),
        icon: const Icon(Icons.key_rounded, color: cryptGold, size: 46),
        title: const Text(
          'Refill Vault Keys',
          style: TextStyle(fontFamily: 'serif', color: cryptGold),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Wait for a key'),
          ),
        ],
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'One key every 25 minutes · Wins never use keys.\n${_game.progress.coins} local coins',
              textAlign: TextAlign.center,
            ),
            FilledButton(
              onPressed: _game.progress.coins < 150
                  ? null
                  : () => Navigator.pop(context, 1),
              child: const Text('One Key · 150 local coins'),
            ),
            TextButton(
              onPressed: _game.progress.coins < 500
                  ? null
                  : () => Navigator.pop(context, 5),
              child: const Text('Full refill · 500 local coins'),
            ),
            if (widget.monetization?.authoritative.value != null) ...[
              TextButton(
                onPressed: () => Navigator.pop(context, 150),
                child: const Text('One Key · 150 paid or reward coins'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 500),
                child: const Text('Full refill · 500 paid or reward coins'),
              ),
            ],
            if (widget.monetization?.supportsVerifiedAds == true)
              TextButton(
                onPressed: () => Navigator.pop(context, -1),
                child: const Text('Watch ad for one Key'),
              )
            else
              const Text('Rewarded key · Ad unavailable'),
          ],
        ),
      ),
    );
    if (!mounted || amount == null) return;
    _syncKeys();
    if (_unlimited || _game.progress.vaultKeys > 0) return;
    if (amount == -1) {
      await _reward(RewardPlacement.vaultKey);
    } else if (amount >= 150) {
      final feedback = await widget.monetization?.action(
        amount == 150 ? WalletAction.takeKey : WalletAction.takeFullKeys,
      );
      _syncKeys();
      if (mounted && feedback != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(feedback)));
      }
      _refresh();
    } else if (_game.progress.refillLocalKeys(amount, DateTime.now())) {
      unawaited(_reminders.sync(_game.progress));
      await widget.saves!.persist();
      _refresh();
    }
  }

  Future<void> _transferBooster() async {
    const actions = {
      Booster.flash: WalletAction.takeFlash,
      Booster.magnet: WalletAction.takeMagnet,
      Booster.bossShield: WalletAction.takeShield,
      Booster.wildcard: WalletAction.takeWildcard,
      Booster.extraMoves: WalletAction.takeExtraMoves,
    };
    final level = _selected.levelId;
    final booster = await showDialog<Booster>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Transfer to this device'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final item in Booster.values.where(
                (item) => item.unlock <= level,
              ))
                TextButton(
                  onPressed: () => Navigator.pop(context, item),
                  child: Text(
                    item == Booster.flash
                        ? 'Flash Peek · inventory only'
                        : '${item.label} · inventory or ${item.coins} paid/reward coins',
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    if (!mounted || booster == null) return;
    final result = await widget.monetization!.action(actions[booster]!);
    if (mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(result)));
    }
  }

  Future<void> _dailyControls({bool map = false, int page = 0}) async {
    final competitive = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (route) => _primary(
          route,
          2,
          DailyVaultScreen(
            initialPage: page,
            service: widget.monetization,
            assist: _assist,
            sponsors: widget.sponsors,
            chapter: _selected.chapter,
          ),
        ),
      ),
    );
    if (!mounted) return;
    unawaited(_refreshVerifiedAchievements());
    if (competitive == null) return;
    if (map) Navigator.of(context).pop();
    if (!_canReplaceRun()) return;
    _syncKeys();
    if (!_unlimited && _game.progress.vaultKeys == 0) {
      await _refillKeys();
      return;
    }
    final gateway = widget.monetization?.wallet, uid = widget.monetization?.uid;
    if (competitive &&
        gateway is CompetitionGateway &&
        uid != null &&
        !_assist) {
      try {
        _startingTransition = true;
        final ticket = await (gateway as CompetitionGateway).startDaily(uid);
        if (mounted && widget.monetization?.uid == uid) {
          _start(
            daily: DailyVault(DateTime.parse('${ticket.date}T00:00:00Z')),
            ticket: ticket.id,
          );
        }
      } on Exception {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'Could not start competitive run. Refresh Daily Vault.',
              ),
            ),
          );
        }
      } finally {
        _startingTransition = false;
      }
    } else if (!competitive) {
      _start(daily: DailyVault(DateTime.now()));
    }
  }

  Future<void> _submitDaily() async {
    final saves = widget.saves;
    final gateway = widget.monetization?.wallet;
    final uid = widget.monetization?.uid;
    final pending =
        saves?.transactions['dailySubmission'] as Map<String, Object?>?;
    if (pending == null ||
        uid == null ||
        pending['uid'] != uid ||
        gateway is! CompetitionGateway) {
      return;
    }
    try {
      await saves!.persist();
      final crown = await (gateway as CompetitionGateway).submitDaily(
        uid,
        pending['id'] as String,
        (pending['taps'] as List).cast<int>(),
      );
      if (widget.monetization?.uid != uid ||
          !identical(saves.transactions['dailySubmission'], pending)) {
        return;
      }
      if (mounted && _game.run?.runId == pending['id']) {
        setState(() => _verifiedCrown = crown);
      }
      saves.transactions.remove('dailySubmission');
      saves.transactions['dailyCrown'] = crown.date;
      await saves.persist();
      unawaited(saves.sync(refresh: true));
      await widget.monetization?.refresh();
      unawaited(_refreshVerifiedAchievements());
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Daily Crown · +${crown.coins} reward coins')),
        );
      }
    } on WalletRequestException catch (error) {
      if (error.status == 400 &&
          identical(saves!.transactions['dailySubmission'], pending)) {
        saves.transactions.remove('dailySubmission');
        await saves.persist();
      }
    } on Exception {
      // Keep the same submission for a later foreground sync.
    }
  }

  Future<void> _confirmAbandon() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave this attempt?'),
        content: const Text(
          'Leaving ends your Vault Heat and uses one Key unless Unlimited Keys is active.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Keep playing'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave attempt'),
          ),
        ],
      ),
    );
    if (mounted && confirm == true && _abandon()) {
      setState(() {
        _daily = null;
        _game.prepareLevel(_selected, abandoned: true);
        _updateSuspension();
        _preparing = true;
      });
    }
  }

  Future<void> _map() async {
    _finishFailure();
    if ((!_home && !await _naturalTransition(LevelTransition.map)) ||
        !mounted) {
      return;
    }
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (route) => _primary(
          route,
          1,
          SagaMapScreen(
            sponsors: widget.sponsors,
            onInvite: _invite,
            onShop: _shop,
            onProfile: widget.saves == null ? null : _profile,
            status: _retention ? _status(map: true) : null,
            onChestAward: _achievements?.campaignReward,
            progress: _game.progress,
            levels: _levels,
            onClaim: widget.saves == null
                ? null
                : () async {
                    await widget.saves!.persist();
                    unawaited(widget.saves!.sync());
                  },
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (id != null && !_canReplaceRun()) return;
    setState(() {
      if (id != null && _game.progress.unlocked(id)) {
        _home = false;
        _assist = widget.saves?.assist ?? _assist;
        _resetOptions();
        _levelIndex = id - 1;
        _daily = null;
        _game.prepareLevel(_selected);
        _preparing = true;
      }
    });
  }

  void _shop({bool restore = false}) {
    if (_startingTransition ||
        _rewardBusy ||
        (!_home && !_preparing && _game.result == null)) {
      return;
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => ShopScreen(
          coins: _game.progress.coins,
          service: widget.monetization,
          restoreOnOpen: restore,
        ),
      ),
    );
  }

  Widget get _shopButton => TextButton.icon(
    onPressed: _rewardBusy ? null : _shop,
    icon: const Icon(Icons.storefront),
    label: const Text('Vault Shop'),
  );

  Widget get _mapButton => TextButton.icon(
    onPressed: _map,
    icon: const Icon(Icons.map_outlined),
    label: const Text('Saga Map'),
  );

  Future<void> _next() async {
    if (_levelIndex + 1 >= LevelConfig.maxId || _levels.length == 1) return;
    if (!await _naturalTransition(LevelTransition.next) || !mounted) return;
    setState(() {
      _resetOptions();
      _levelIndex++;
      _game.prepareLevel(_selected);
      _preparing = true;
    });
  }

  Future<void> _prepareAds() async {
    final completed = _game.progress.stars(1) > 0;
    if (!completed) return;
    if (completed) _preparedAfterL1 = true;
    await widget.monetization?.ads.prepare(completedLevelOne: completed);
  }

  ProfileSnapshot? _verifiedProfile;
  String? _verifiedProfileOwner;

  Future<void> _refreshVerifiedAchievements() async {
    final uid = widget.monetization?.uid;
    final gateway = widget.monetization?.wallet;
    if (uid == null || gateway is! RetentionGateway) return;
    try {
      final status = await (gateway as RetentionGateway).status(uid);
      if (!mounted || widget.monetization?.uid != uid) return;
      _verifiedProfile = status.serverNow == null
          ? null
          : (status: status, clock: TitleClock(status.serverNow!));
      _verifiedProfileOwner = uid;

      _achievements?.confirmedActivity(
        login: status.bestLoginStreak,
        earned: status.earnedCoins,
        promoted: status.promoted,
        placement: status.placement,
      );
      await widget.saves?.persist();
      await widget.saves?.sync();
    } on Exception {
      // Retain local unlocks and retry on the next foreground refresh.
    }
  }

  Future<void> _recoverTransactions() async {
    final service = widget.monetization;
    if (service == null) return;
    await service.refresh();
    await service.recoverAction();
    await service.recoverReward();
    await _submitDaily();
    await _refreshVerifiedAchievements();
    if (mounted) {
      if (_retention) {
        _syncKeys();
        await widget.saves!.persist();
      }
      _refresh();
    }
  }

  Future<bool> _naturalTransition(LevelTransition transition) async {
    if (_startingTransition || _rewardBusy) return false;
    final game = _game.run;
    final result = _game.result;
    final service = widget.monetization;
    if (_preparing ||
        game == null ||
        game.practice ||
        result == null ||
        service == null) {
      return true;
    }
    _startingTransition = true;
    try {
      await service.naturalTransition(
        game.level.levelId,
        transition,
        () =>
            mounted &&
            identical(_game.run, game) &&
            identical(_game.result, result) &&
            !_preparing,
      );
      return mounted &&
          identical(_game.run, game) &&
          identical(_game.result, result) &&
          !_preparing;
    } finally {
      _startingTransition = false;
    }
  }

  Future<void> _reward(RewardPlacement placement) async {
    final service = widget.monetization, run = _game.run;
    if (service == null ||
        (run == null &&
            placement != RewardPlacement.vaultKey &&
            placement != RewardPlacement.dailySpin) ||
        _rewardBusy ||
        _startingTransition) {
      return;
    }
    setState(() => _rewardBusy = true);
    try {
      final status = await service.rewarded(
        placement,
        attempt: placement == RewardPlacement.vaultKey
            ? 'campaign'
            : run?.runId,
        originalCoins: _game.doubleEligibleCoins,
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(status)));
      }
    } finally {
      if (mounted) setState(() => _rewardBusy = false);
    }
  }

  bool get _canFlashShortcut {
    final run = _game.run;
    return !_preparing &&
        !_practice &&
        _game.result == null &&
        _daily == null &&
        run != null &&
        !run.isInputLocked &&
        (!_retention ||
            (run.level.levelId >= Booster.flash.unlock && !run.tutorial)) &&
        (_game.flashPrice == null || _game.coins >= _game.flashPrice!);
  }

  KeyEventResult _desktopKey(KeyEvent event) {
    if (_home ||
        _suspended ||
        _intro ||
        ModalRoute.of(context)?.isCurrent != true ||
        FocusManager.instance.primaryFocus?.context
                ?.findAncestorWidgetOfExactType<EditableText>() !=
            null) {
      return KeyEventResult.ignored;
    }
    final key = event.logicalKey;
    if (key != LogicalKeyboardKey.escape &&
        key != LogicalKeyboardKey.space &&
        key != LogicalKeyboardKey.keyF &&
        key != LogicalKeyboardKey.digit1 &&
        key != LogicalKeyboardKey.digit2 &&
        key != LogicalKeyboardKey.digit3 &&
        key != LogicalKeyboardKey.digit4) {
      return KeyEventResult.ignored;
    }
    // Consume repeats before they can activate a focused button or spend.
    if (event is! KeyDownEvent) return KeyEventResult.handled;
    final run = _game.run;
    if (key == LogicalKeyboardKey.escape) {
      if (!_preparing && run != null && _game.result == null) {
        unawaited(_pauseDesktop());
      } else if (Navigator.canPop(context)) {
        unawaited(Navigator.maybePop(context));
      } else if (_settingsReady) {
        _settings();
      }
    } else if (key == LogicalKeyboardKey.digit4) {
      // Wildcard uses the same pre-run equipment control as touch.
      if (_preparing &&
          !_practice &&
          _retention &&
          _levels.isNotEmpty &&
          _selected.levelId >= Booster.wildcard.unlock) {
        setState(() => _useWildcard = !_useWildcard);
      }
    } else if (key == LogicalKeyboardKey.digit2 ||
        key == LogicalKeyboardKey.digit3) {
      if (!_preparing &&
          !_practice &&
          !_rewardBusy &&
          _daily == null &&
          run != null &&
          !run.tutorial &&
          !run.isInputLocked &&
          _game.result == null) {
        final booster = key == LogicalKeyboardKey.digit2
            ? Booster.magnet
            : Booster.bossShield;
        _useBooster(booster);
      }
    } else if (_canFlashShortcut) {
      _game.flash();
    }
    return KeyEventResult.handled;
  }

  Future<void> _pauseDesktop() async {
    _paused = true;
    _updateSuspension();
    try {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Paused'),
          actions: [
            if (_retention) ..._exitActions(context),
            FilledButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Resume'),
            ),
          ],
        ),
      );
    } finally {
      if (mounted) {
        _paused = false;
        _updateSuspension();
      }
    }
  }

  Future<void> _accountPreferences() async {
    final save = widget.saves, reset = widget.onAccountReset;
    if (save == null || reset == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AccountPreferences(
          account: AccountLifecycle(save, widget.device),
          gamesCode: _platform.serverCode,
          openAdPrivacy: widget.monetization?.ads.privacySettings,
          onReset: () {
            unawaited(
              _reminders
                  .replaceRetentionReminders([])
                  .catchError((Object _) {}),
            );
            reset();
          },
        ),
      ),
    );
  }

  List<Widget> _exitActions(BuildContext dialog) => [
    for (final map in [false, true])
      TextButton(
        onPressed: () {
          Navigator.pop(dialog);
          _goHome();
          if (map && _home) unawaited(_map());
        },
        child: Text(map ? 'Saga Map' : 'Home'),
      ),
  ];

  void _settings() {
    unawaited(
      showDialog<void>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, updateDialog) => AlertDialog(
            backgroundColor: const Color(0xFF352330),
            title: const Text('Feedback settings'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Mute sound'),
                    value: _muted,
                    onChanged: (value) {
                      updateDialog(() => _muted = value);
                      _game.sound.setMuted(value);
                      _saveQueue = _saveQueue.then(
                        (_) => _prefs.setMuted(value),
                      );
                      unawaited(_saveQueue);
                    },
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Haptics'),
                    value: _haptics,
                    onChanged: (value) {
                      updateDialog(() => _haptics = value);
                      _game.haptics.enabled = value;
                      _saveQueue = _saveQueue.then(
                        (_) => _prefs.setHaptics(value),
                      );
                      unawaited(_saveQueue);
                    },
                  ),
                  if (_retention &&
                      _game.progress.current >= 3 &&
                      _reminders.ready) ...[
                    for (final key in [true, false])
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: Text(
                          key ? 'Vault Keys Full' : 'Daily streak reminder',
                        ),
                        subtitle: Text(
                          key ? 'When your keys refill' : '19:00 local time',
                        ),
                        value: key ? _reminders.keys : _reminders.streak,
                        onChanged: (value) async {
                          final ok = await _reminders.change(
                            _game.progress,
                            key: key,
                            value: value,
                          );
                          if (!context.mounted) return;
                          updateDialog(() {});
                          if (!ok) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'Notifications unavailable. Check system permissions.',
                                ),
                              ),
                            );
                          }
                        },
                      ),
                  ],
                  if (_retention && !_home) ..._exitActions(context),
                  if (_retention && !_preparing && _game.result == null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        unawaited(_confirmAbandon());
                      },
                      child: const Text('Leave attempt'),
                    ),
                  if (widget.saves case final save?
                      when save.progress.stars(1) > 0 ||
                          save.waitingForRecovery)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        unawaited(_profile());
                      },
                      child: const Text('Player profile'),
                    ),
                  if (widget.saves != null && widget.onAccountReset != null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        unawaited(_accountPreferences());
                      },
                      child: const Text('Account & Preferences'),
                    ),
                  if (_home || _preparing || _game.result != null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        _shop(restore: true);
                      },
                      child: const Text('Restore Purchases'),
                    ),
                  if (widget.monetization
                      case final MonetizationSession service) ...[
                    TextButton(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(context);
                        final opened = await service.ads.privacySettings();
                        if (!opened && mounted) {
                          messenger.showSnackBar(
                            const SnackBar(
                              content: Text(
                                'No privacy options currently available',
                              ),
                            ),
                          );
                        }
                      },
                      child: const Text('Privacy Settings'),
                    ),
                    TextButton(
                      onPressed: () => showDialog<void>(
                        context: context,
                        builder: (_) => MonetizationQaPanel(service: service),
                      ),
                      child: const Text('Monetization QA'),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final level = _levels.isEmpty ? 1 : _selected.levelId;
    final run = _game.run;
    final result = _preparing ? null : _game.result;
    final phase = run?.phase;
    final canFlash =
        !_practice &&
        !_preparing &&
        _daily == null &&
        (!_retention || (run?.level.levelId ?? 0) >= Booster.flash.unlock) &&
        result == null &&
        run?.isInputLocked == false &&
        (_game.flashPrice == null || _game.coins >= _game.flashPrice!);

    final scaffold = Scaffold(
      backgroundColor: const Color(0xFF0D0912),
      body: Stack(
        fit: StackFit.expand,
        children: [
          SafeArea(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final side =
                    constraints.maxWidth >= 520 &&
                    constraints.maxWidth >= constraints.maxHeight * 1.35;
                final desktop =
                    side &&
                    constraints.maxWidth >= 780 &&
                    (widget.device == DevicePlatform.pc || _mouse);
                final railWidth = (constraints.maxHeight * (16 / 9) * .13)
                    .clamp(164.0, 292.0);
                return Center(
                  child: AspectRatio(
                    key: GameplayScreen.stageKey,
                    aspectRatio: StageAspect.forSize(constraints.biggest).ratio,
                    child: ColoredBox(
                      color: _game.stageTheme.ink,
                      child: Flex(
                        direction: side ? Axis.horizontal : Axis.vertical,
                        children: [
                          if (desktop)
                            _DesktopRail(
                              key: const ValueKey('desktop-left-hud'),
                              width: railWidth,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (!_preparing && run?.boss != null)
                                    BossHud(run: run!, theme: _game.stageTheme),
                                  if (!_preparing) DesktopCombo(_game),
                                  const Padding(
                                    padding: EdgeInsets.all(8),
                                    child: Text(
                                      'Esc · Pause',
                                      style: TextStyle(color: cryptQuiet),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (!desktop)
                            GameplayHud(
                              side: side,
                              game: _game,
                              level: level,
                              showRun: !_preparing,
                              openSettings: _settingsReady ? _settings : null,
                            ),
                          Expanded(
                            child: Column(
                              children: [
                                if (!_preparing &&
                                    result == null &&
                                    run != null &&
                                    run.level.isCampaign &&
                                    !run.level.isBoss)
                                  if (widget.sponsors?.active(
                                        SponsorSlot.mystery,
                                      )
                                      case final delivery?)
                                    Text(
                                      'Sponsored · ${delivery.placement.business}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Color(0xfff2d598),
                                        fontSize: 12,
                                      ),
                                    ),
                                if (!desktop &&
                                    !_preparing &&
                                    run?.boss != null)
                                  BossHud(run: run!, theme: _game.stageTheme),
                                Expanded(
                                  child: Stack(
                                    fit: StackFit.expand,
                                    children: [
                                      MouseRegion(
                                        onExit: _game.endBoardHover,
                                        child: GameWidget<MFlipGame>(
                                          game: _game,
                                        ),
                                      ),
                                      if (_preparing)
                                        _panel(
                                          context,
                                          child: _preparePanel(level),
                                        )
                                      else if (result != null)
                                        _panel(
                                          context,
                                          child: _resultPanel(result),
                                        ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (desktop)
                            _DesktopRail(
                              key: const ValueKey('desktop-right-hud'),
                              width: railWidth,
                              child: Column(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  GameplayHud(
                                    game: _game,
                                    side: false,
                                    desktop: true,
                                    level: level,
                                    showRun: !_preparing,
                                    openSettings: _settingsReady
                                        ? _settings
                                        : null,
                                  ),
                                  if (_retention)
                                    Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: Text(
                                        'Vault Heat · ${_game.progress.winStreakCount}/3',
                                        style: const TextStyle(
                                          color: cryptGold,
                                        ),
                                      ),
                                    ),
                                  if (!_preparing &&
                                      result == null &&
                                      run != null &&
                                      _daily == null &&
                                      !run.tutorial)
                                    BoosterBar(
                                      _game,
                                      (b) => b == Booster.flash
                                          ? _game.flash()
                                          : _useBooster(b),
                                      side: true,
                                    ),
                                  Padding(
                                    padding: const EdgeInsets.all(8),
                                    child: Text(
                                      _preparing
                                          ? '4 · Equip Wildcard'
                                          : 'Space / F / 1 · Flash\n2 · Magnet   3 · Shield',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        color: cryptQuiet,
                                        fontSize: 12,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          if (!desktop && !_preparing && result == null)
                            SizedBox(
                              width: side ? 136 : null,
                              child: Center(
                                child: SingleChildScrollView(
                                  child: Padding(
                                    padding: EdgeInsets.fromLTRB(
                                      side ? 4 : 12,
                                      3,
                                      side ? 4 : 12,
                                      8,
                                    ),
                                    child: Wrap(
                                      spacing: 10,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      alignment: WrapAlignment.center,
                                      children: [
                                        if (run?.assisted ?? false)
                                          const AssistBadge()
                                        else
                                          Text(
                                            switch (phase) {
                                              GamePhase.initialPeek =>
                                                'Study the relics',
                                              GamePhase.flashActive =>
                                                'Flash preview',
                                              GamePhase.awaitingFirstPick =>
                                                run?.tutorialTarget == null
                                                    ? 'Choose a vault'
                                                    : 'Tap vault ${run!.tutorialTarget! + 1}',
                                              GamePhase.awaitingSecondPick =>
                                                run?.tutorialTarget == null
                                                    ? 'Find its twin'
                                                    : 'Tap its twin, vault ${run!.tutorialTarget! + 1}',
                                              _ => ' ',
                                            },
                                            style: const TextStyle(
                                              color: cryptQuiet,
                                              fontSize: 12,
                                            ),
                                          ),
                                        if (_retention && run != null) ...[
                                          if (run.practice)
                                            const Text(
                                              'Adaptive practice · Unranked',
                                              style: TextStyle(
                                                color: cryptGold,
                                              ),
                                            )
                                          else if (_daily != null)
                                            Text(
                                              widget.saves?.transactions['dailyTicket'] ==
                                                      run.runId
                                                  ? 'Competitive · QA'
                                                  : 'Practice · Unranked',
                                              style: const TextStyle(
                                                color: cryptGold,
                                              ),
                                            )
                                          else if (!run.tutorial)
                                            BoosterBar(
                                              _game,
                                              (b) => b == Booster.flash
                                                  ? _game.flash()
                                                  : _useBooster(b),
                                              side: side,
                                            ),
                                        ] else
                                          OutlinedButton.icon(
                                            key: const ValueKey('flash-peek'),
                                            onPressed: canFlash
                                                ? _game.flash
                                                : null,
                                            style: OutlinedButton.styleFrom(
                                              foregroundColor: const Color(
                                                0xffacefdc,
                                              ),
                                              backgroundColor: canFlash
                                                  ? const Color(0xff183638)
                                                  : Colors.transparent,
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 9,
                                                  ),
                                              side: canFlash
                                                  ? const BorderSide(
                                                      color: Color(0xff64b7a3),
                                                    )
                                                  : null,
                                            ),
                                            icon: const Icon(
                                              Icons.bolt_rounded,
                                              size: 18,
                                            ),
                                            label: Text(
                                              switch (_game.flashPrice) {
                                                null => 'Flash Peek',
                                                0 => 'Flash Peek · Free',
                                                final price =>
                                                  'Flash Peek · $price',
                                              },
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
          if (!_intro && !_suspended && (_preparing || result != null))
            SafeArea(
              child: Align(
                alignment: Alignment.topCenter,
                child: UnlockNotice(_notices, onShare: (a) => _card(badge: a)),
              ),
            ),
          if (_intro)
            const Positioned.fill(
              child: ColoredBox(
                color: cryptInk,
                child: Center(child: _Intro()),
              ),
            ),
        ],
      ),
    );
    return Listener(
      onPointerHover: (event) {
        if (!_mouse && event.kind == PointerDeviceKind.mouse) {
          setState(() => _mouse = true);
        }
      },
      child: PopScope(
        canPop: !_retention || _home,
        onPopInvokedWithResult: (didPop, _) {
          if (didPop || _home || _suspended) return;
          if (_hasRun) {
            unawaited(_pauseDesktop());
          } else {
            _goHome();
          }
        },
        child: Stack(
          fit: StackFit.expand,
          children: [
            ExcludeFocus(
              excluding: _home,
              child: ExcludeSemantics(
                excluding: _home,
                child: IgnorePointer(ignoring: _home, child: scaffold),
              ),
            ),
            if (_home)
              Scaffold(
                body: VaultNavigation(
                  index: 0,
                  select: _navigate,
                  child: VaultHome(
                    progress: _game.progress,
                    level: _hasRun ? _levelIndex + 1 : _game.progress.current,
                    daily: _hasRun && _daily != null,
                    resume: _hasRun,
                    options: _runOptions,
                    status: _status(),
                    play:
                        _settingsReady &&
                            _game.isReady &&
                            _levels.isNotEmpty &&
                            !_startingTransition &&
                            !_rewardBusy
                        ? _playHome
                        : null,
                    settings: _settings,
                    shop: _shop,
                    invite: _invite,
                    events: (page) => _dailyControls(page: page),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _panel(BuildContext context, {required Widget child}) =>
      Positioned.fill(
        child: ColoredBox(
          color: const Color(0x70140819),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 408),
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(14),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 15,
                  ),
                  decoration: BoxDecoration(
                    border: Border.all(color: const Color(0xFF926042)),
                    borderRadius: BorderRadius.circular(20),
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [Color(0xFF422833), Color(0xFF241827)],
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x900C0710),
                        blurRadius: 22,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      );

  String _hint(int level) {
    if (_levels.isEmpty) return 'Match every relic pair';
    final config = _practice
        ? _generator.generate(level, practiceBias: _history.bias)
        : _selected;
    final modifiers = config.modifiers.values;
    if (config.tremor) return 'Vault Tremor • two vaults swap halfway';
    if (modifiers.contains(SlotModifier.golden)) {
      return level <= 20 && !_practice
          ? 'Gold pair • +75 coins and +2 moves'
          : 'Golden pair • +2 moves';
    }
    if (modifiers.contains(SlotModifier.chained)) {
      return modifiers.contains(SlotModifier.frost)
          ? 'Match beside chains and tap ice to crack it'
          : 'Match beside a chain to break it';
    }
    if (modifiers.contains(SlotModifier.frost)) {
      return 'Tap ice once to crack it, again to reveal';
    }
    return 'Match every relic pair';
  }

  String _cost(Booster b) {
    final owned = _game.progress.boosterCount(b);
    return owned > 0 ? '$owned owned' : '${b.coins} local coins';
  }

  Widget _preparePanel(int level) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.wb_sunny_outlined, color: cryptGold, size: 29),
      const SizedBox(height: 5),
      Text(
        StageTheme.forChapter(_levels.isEmpty ? 1 : _selected.chapter).title,
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontFamily: 'serif',
          fontSize: 32,
          height: 1,
          color: cryptText,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        'Level $level · ${(_levels.isEmpty ? null : _selected.boss?.name) ?? _hint(level)}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: cryptQuiet, fontSize: 12),
      ),
      const SizedBox(height: 8),
      if (!_practice)
        SwitchListTile(
          key: const ValueKey('assist-toggle'),
          value: _assist,
          onChanged: (value) {
            setState(() {
              _assist = value;
              _aid = Assistance.none;
            });
            final saves = widget.saves;
            if (saves != null) {
              saves.assist = value;
              unawaited(saves.persist());
            }
          },
          contentPadding: EdgeInsets.zero,
          dense: true,
          title: const Text('Assist Mode', style: TextStyle(color: cryptText)),
          subtitle: const Text(
            'Longer peek, extra moves, no timer',
            style: TextStyle(color: cryptQuiet, fontSize: 11),
          ),
        ),
      if (_assist && !_practice) const AssistBadge(),
      if (level > 1 && _levels.length > 1) ...[
        if (!_practice && !_assist && _game.progress.winStreakCount >= 2)
          CheckboxListTile(
            dense: true,
            contentPadding: EdgeInsets.zero,
            title: const Text('Heat · Match one pair automatically'),
            subtitle: const Text(
              'Turn off to build your entire combo. Keep your Heat tier.',
            ),
            value: _autoPair,
            onChanged: (on) => setState(() => _autoPair = on ?? true),
          ),
        if (!_practice && !_assist && _history.failures(level) >= 2)
          Text(
            _history.offer(level) == Assistance.full
                ? 'Try free Assist Mode above, or retry standard.'
                : 'Tip · Remember one pair at a time. Start at an edge.',
            style: const TextStyle(color: cryptGold),
          ),
        if (!_practice && !_assist && _history.failures(level) >= 3)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            children: [
              for (final choice in [
                Assistance.none,
                Assistance.peek,
                if (_history.failures(level) >= 4) Assistance.moves,
              ])
                ChoiceChip(
                  selected: _aid == choice,
                  label: Text(switch (choice) {
                    Assistance.peek => '+1.5s peek',
                    Assistance.moves => '+20% moves',
                    _ => 'Standard',
                  }),
                  onSelected: (_) => setState(() => _aid = choice),
                ),
            ],
          ),
        if (!_practice && !_assist && _aid != Assistance.none)
          const AssistBadge(),
        SwitchListTile(
          key: const ValueKey('adaptive-practice'),
          contentPadding: EdgeInsets.zero,
          dense: true,
          value: _practice,
          title: const Text(
            'Adaptive practice',
            style: TextStyle(color: cryptGold),
          ),
          subtitle: Text(
            _practice
                ? 'Free · ${_generator.generate(level, practiceBias: _history.bias).activeSlots} vaults · Unranked · No rewards'
                : 'Practice for free with difficulty tuned on this device.',
          ),
          onChanged: (v) => setState(() {
            _practice = v;
            _useShield = false;
            _useWildcard = false;
          }),
        ),
      ],
      if (!_practice &&
          _assist &&
          _retention &&
          _game.progress.winStreakCount > 0)
        const Text(
          'Heat bonuses are inactive in Assist Mode.',
          textAlign: TextAlign.center,
        ),
      if (_restoreInvalid)
        const Text(
          'The suspended run could not be restored. Campaign progress is available.',
        ),
      if (widget.saves case final SaveSession saves)
        ValueListenableBuilder<bool>(
          valueListenable: saves.localError,
          builder: (context, error, _) => error
              ? const Text(
                  'Local save unavailable. Progress may not survive closing the app.',
                )
              : const SizedBox.shrink(),
        ),
      if (_retention && !_practice) ...[
        _status(),
        if (level >= Booster.wildcard.unlock)
          CheckboxListTile(
            title: Text('Wildcard · ${_cost(Booster.wildcard)}'),
            value: _useWildcard,
            onChanged: (value) => setState(() => _useWildcard = value ?? false),
          ),
        if (_levels.isNotEmpty &&
            _selected.isBoss &&
            (level >= Booster.bossShield.unlock || _heatShield))
          CheckboxListTile(
            title: Text(
              'Boss Shield · ${_heatShield ? 'Free' : _cost(Booster.bossShield)}',
            ),
            value: _useShield,
            onChanged: (value) => setState(() => _useShield = value ?? false),
          ),

        if (widget.monetization?.authoritative.value != null && level >= 3)
          TextButton(
            onPressed: _transferBooster,
            child: const Text('Verified booster inventory'),
          ),
      ],
      const SizedBox(height: 8),
      if (_loadFailed)
        OutlinedButton(
          onPressed: _loadLevels,
          child: const Text('Reload levels'),
        )
      else
        FilledButton(
          key: const ValueKey('start-run'),
          onPressed: _game.isReady && _settingsReady && _levels.isNotEmpty
              ? _start
              : null,
          style: FilledButton.styleFrom(
            backgroundColor: cryptGold,
            foregroundColor: cryptInk,
          ),
          child: Text(_practice ? 'Start practice' : 'Enter the crypt'),
        ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [if (_levels.length > 1) _mapButton, _shopButton],
      ),
    ],
  );

  FirebaseWalletClient? get _challengeClient {
    const url = String.fromEnvironment('MFLIP_CHALLENGE_URL');
    final endpoint = FirebaseWalletClient.qaEndpoint(url);
    if (endpoint != null && (endpoint.scheme == 'https' || kDebugMode)) {
      return FirebaseWalletClient(endpoint);
    }
    final gateway = widget.monetization?.wallet;
    return gateway is FirebaseWalletClient ? gateway : null;
  }

  Widget _resultPanel(RunResult result) {
    final won = result.loss == null;
    final more =
        !_practice &&
        _daily == null &&
        _levels.length > 1 &&
        _levelIndex + 1 < LevelConfig.maxId;
    return Column(
      key: const ValueKey('level-result'),
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_practice)
          const Text(
            'Practice · No progression or rewards',
            style: TextStyle(color: cryptGold),
          )
        else if (_game.run?.assisted == true)
          const AssistBadge(),
        if (won)
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < 3; i++)
                TweenAnimationBuilder<double>(
                  tween: Tween(begin: i < result.stars ? 0.0 : 1.0, end: 1.0),
                  duration: const Duration(milliseconds: 450),
                  curve: Interval(
                    i * .2,
                    .6 + i * .2,
                    curve: Curves.easeOutBack,
                  ),
                  builder: (context, scale, child) =>
                      Transform.scale(scale: scale, child: child),
                  child: Icon(
                    i < result.stars
                        ? Icons.star_rounded
                        : Icons.star_outline_rounded,
                    color: i < result.stars
                        ? const Color(0xffffd465)
                        : cryptQuiet,
                    size: i == 1 ? 53 : 42,
                  ),
                ),
            ],
          )
        else
          const Icon(Icons.lock_outline, color: cryptGold),
        Text(
          won
              ? (_daily == null ? 'Vault cleared' : 'Daily Vault cleared')
              : 'The vault is sealed',
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: cryptText,
            fontFamily: 'serif',
            fontSize: 24,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (!won)
          Text(
            result.loss == LossReason.timeExpired
                ? 'Time ran out'
                : 'No moves remaining',
            style: const TextStyle(color: cryptQuiet),
          ),
        if (!won && !_practice && _retention && _daily == null)
          const Text(
            'A loss resets Vault Heat. Continuing keeps this attempt, but does not restore Heat.',
            textAlign: TextAlign.center,
            style: TextStyle(color: cryptGold, fontSize: 12),
          ),
        if (won && _game.run?.level.levelId == 10 && _game.cobaltUnlocked)
          const Text(
            'Cobalt Catacombs unlocked',
            style: TextStyle(color: Color(0xff91dbff)),
          )
        else if (_daily == null &&
            won &&
            !more &&
            _game.run?.level.chapter == 1)
          const Text(
            'Sunlit Crypt complete',
            style: TextStyle(color: cryptQuiet),
          ),
        const SizedBox(height: 5),
        Text(
          _competitive && won
              ? 'Local · ${result.total} points'
              : '${result.total} points',
          style: const TextStyle(
            color: cryptGold,
            fontSize: 28,
            fontWeight: FontWeight.w800,
          ),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 9,
          runSpacing: 2,
          children: [
            Text('Pairs ${result.pairPoints}'),
            if (won) ...[
              Text('Moves +${result.moveBonus}'),
              if (_game.run?.assistMode != true)
                Text('Time +${result.timeBonus}'),
            ],
          ],
        ),
        if (won && _daily != null)
          Text(
            !_competitive
                ? 'Practice · No ranking or rewards'
                : _verifiedCrown == null
                ? 'Check Daily Vault for Crown verification'
                : 'Verified · ${_verifiedCrown!.score} points · +${_verifiedCrown!.coins} coins',
            textAlign: TextAlign.center,
          ),
        if (won && !_practice && _daily == null)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Chip(
              side: BorderSide.none,
              backgroundColor: const Color(0xff542f21),
              avatar: const Icon(
                Icons.monetization_on_rounded,
                color: cryptGold,
                size: 20,
              ),
              label: Text(
                'Coins +${result.coins}',
                style: const TextStyle(
                  color: cryptGold,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (won &&
                _daily == null &&
                !_practice &&
                widget.saves != null &&
                (_game.run!.level.isBoss ||
                    (_game.run!.ranked && _game.newHighScore)))
              OutlinedButton.icon(
                onPressed: () => _card(result: result),
                icon: const Icon(Icons.ios_share),
                label: const Text('Share card'),
              ),
            if (won &&
                _daily == null &&
                _game.run!.ranked &&
                (_game.newHighScore || _game.run!.level.isBoss))
              ShareChallenge(
                key: ObjectKey(_game.run!),
                run: _game.run!,
                points: result.pairPoints,
                name: publicAlias(null),
                uid: widget.saves?.identity?.uid,
                client: _challengeClient,
              ),
            if (widget.monetization?.supportsVerifiedAds == true &&
                !_rewardBusy) ...[
              if (!won &&
                  !_practice &&
                  _game.run?.canContinue == true &&
                  _daily == null &&
                  (!_retention ||
                      (_game.run?.level.levelId ?? 0) >=
                          Booster.extraMoves.unlock) &&
                  !_game.progress.settledRewards.contains(
                    'key-result:${_game.run?.runId}',
                  ))
                OutlinedButton(
                  onPressed: () => _reward(RewardPlacement.continueRun),
                  child: const Text('Watch ad to continue'),
                ),
              if (won &&
                  _game.doubleEligibleCoins > 0 &&
                  !_game.progress.settledRewards.contains(
                    'double:${_game.run?.runId ?? ''}',
                  ))
                OutlinedButton(
                  onPressed: () => _reward(RewardPlacement.doubleClear),
                  child: const Text('Watch ad to double clear coins'),
                ),
            ],
            if (_retention &&
                !won &&
                !_practice &&
                _game.run?.canContinue == true &&
                _daily == null &&
                !_game.progress.settledRewards.contains(
                  'key-result:${_game.run?.runId}',
                ) &&
                _game.run!.level.levelId >= Booster.extraMoves.unlock)
              TextButton(
                onPressed: () => _useBooster(Booster.extraMoves),
                child: Text('Extra Moves · ${_cost(Booster.extraMoves)}'),
              ),
            OutlinedButton(
              onPressed: _rewardBusy ? null : () => _start(daily: _daily),
              child: Text(_daily == null ? 'Retry' : 'Retry as practice'),
            ),
            if (_retention && _game.run?.tutorial != true)
              TextButton(onPressed: _goHome, child: const Text('Home')),
            if (_levels.length > 1) _mapButton,
            _shopButton,
            if (_retention && won && _game.run?.tutorial == true)
              FilledButton(
                onPressed: _goHome,
                child: const Text('Continue to Home'),
              )
            else if (won && more)
              FilledButton(onPressed: _next, child: const Text('Next Level')),
            if (!won &&
                !_practice &&
                _daily == null &&
                _history.failures(_levelIndex + 1) >= 1)
              const Text(
                'Free tips and assistance in Run options',
                style: TextStyle(color: cryptGold),
              ),
            if (!won || _practice || _game.run?.assisted == true)
              TextButton(
                onPressed: () {
                  _finishFailure();
                  setState(() => _preparing = true);
                },
                child: const Text('Run options'),
              ),
          ],
        ),
      ],
    );
  }
}

class _Intro extends StatelessWidget {
  const _Intro();
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(begin: .75, end: 1),
    duration: const Duration(milliseconds: 900),
    curve: Curves.easeOutBack,
    builder: (_, scale, child) => Transform.scale(scale: scale, child: child),
    child: const Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.flare_rounded, color: cryptGold, size: 66),
        Text.rich(
          TextSpan(
            text: 'm',
            style: TextStyle(
              color: Color(0xff74ead5),
              fontFamily: 'serif',
              fontWeight: FontWeight.bold,
              fontSize: 62,
            ),
            children: [
              TextSpan(
                text: 'Flip',
                style: TextStyle(color: cryptGold),
              ),
            ],
          ),
        ),
        Text(
          '◆   S U N L I T   C R Y P T   ◆',
          style: TextStyle(color: cryptQuiet, fontSize: 12),
        ),
      ],
    ),
  );
}

class _DesktopRail extends StatelessWidget {
  const _DesktopRail({super.key, required this.width, required this.child});

  final double width;
  final Widget child;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: width,
    child: Center(
      child: SingleChildScrollView(
        child: SizedBox(
          width: width,
          child: FittedBox(
            fit: BoxFit.fitWidth,
            child: SizedBox(width: width >= 280 ? 158 : 164, child: child),
          ),
        ),
      ),
    ),
  );
}
