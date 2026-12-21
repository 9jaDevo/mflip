import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../data/local/feedback_preferences.dart';
import '../../data/local/save_session.dart';
import '../../engine/fsm/game_state_machine.dart';
import '../../engine/models/game_events.dart';
import '../../engine/models/level_config.dart';
import '../../engine/progression/session_progress.dart';
import '../../engine/retention/retention_rules.dart' show DailyVault;
import '../../game/components/boss_hud.dart';
import '../../game/mflip_game.dart';
import '../../game/themes/stage_theme.dart';
import '../../services/monetization/contracts.dart';
import '../../services/monetization/monetization_session.dart';
import '../../services/monetization/wallet_client.dart';
import '../saga_map/saga_map_screen.dart';
import '../settings/monetization_qa_panel.dart';
import '../shop/shop_screen.dart';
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
    this.encounterFixture,
    this.progress,
    this.saves,
    this.monetization,
  });
  final SaveSession? saves;
  final MonetizationSession? monetization;
  final SessionProgress? progress;
  final LevelConfig? encounterFixture;

  static const Key stageKey = ValueKey<String>('gameplay-stage');

  @override
  State<GameplayScreen> createState() => _GameplayScreenState();
}

class _GameplayScreenState extends State<GameplayScreen>
    with WidgetsBindingObserver {
  static const _levelAsset = 'assets/levels/levels_1_to_20.json';
  late final _game = MFlipGame(
    progress: widget.saves?.progress ?? widget.progress,
    useLocalEconomy: widget.saves != null,
  );
  final _prefs = FeedbackPreferences();
  List<LevelConfig> _levels = const [];
  int _levelIndex = 0;
  bool _preparing = true;
  bool _assist = false;
  bool _muted = false;
  bool _haptics = true;
  bool _settingsReady = false;
  bool _useWildcard = false, _useShield = false;
  DailyVault? _daily;
  bool get _retention =>
      widget.saves != null &&
      widget.encounterFixture == null &&
      !(kDebugMode && const int.fromEnvironment('MFLIP_BOSS_LEVEL') != 0);
  Timer? _keyRefresh;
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
  }

  void _finishFailure() {
    final run = _game.run;
    if (!_retention || run == null || _game.result?.loss == null) return;
    _syncKeys();
    _game.progress.finishEnergy(
      run.runId,
      DateTime.now(),
      won: false,
      unlimited: _unlimited,
    );
    widget.saves!.checkpoint(null, settled: true);
  }

  bool _abandon() {
    _finishFailure();
    final run = _game.run;
    if (!_retention || run == null || _game.result != null) return false;
    _syncKeys();
    _game.progress.finishEnergy(
      run.runId,
      DateTime.now(),
      won: false,
      unlimited: _unlimited,
    );
    widget.saves!.checkpoint(null, settled: true);
    return true;
  }

  bool _loadFailed = false;
  bool _refreshQueued = false;
  GameStateMachine? _restore;
  bool _restoreInvalid = false;
  bool _suspended = false;
  bool _startingTransition = false;
  bool _preparedAfterL1 = false;
  bool _rewardBusy = false;
  Future<void> _saveQueue = Future.value();

  @override
  void initState() {
    super.initState();
    _game.onChanged = _refresh;
    widget.monetization?.applyKey = (id) {
      if (!_retention) return false;
      _syncKeys();
      final result = _game.progress.grantLocalItem(id, keys: 1);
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
      if (mounted) unawaited(_prepareAds());
    });
    final saves = widget.saves;
    if (saves != null) {
      WidgetsBinding.instance.addObserver(this);
      _assist = saves.assist;
      saves.onCampaignChanged = _refresh;
      if (_retention) {
        _syncKeys();
        _keyRefresh = Timer.periodic(const Duration(minutes: 1), (_) {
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
          if (settled && _game.result?.loss == null && run != null) {
            if (run.level.levelId == 100 &&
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
                  run?.level.levelId == 100 ||
                  (run?.level.levelId ?? 0) < Booster.extraMoves.unlock)) {
            _finishFailure();
            return;
          }
          saves.checkpoint(data, settled: settled);
          if (settled && !_preparedAfterL1 && saves.progress.stars(1) > 0) {
            unawaited(_prepareAds());
          }
        }
      };
    }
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
        final saved = widget.saves?.activeRun;
        if (fixture == null && saved != null) {
          try {
            final id = saved['levelId'] as int;
            if (id == 100) {
              final seed = saved['seed'] as int;
              _daily = DailyVault(
                DateTime.utc(seed ~/ 10000, seed ~/ 100 % 100, seed % 100),
              );
              _restore = GameStateMachine.restore(_daily!.level, saved);
            } else {
              if (!_game.progress.unlocked(id)) {
                throw const FormatException('Saved level locked');
              }
              _restore = GameStateMachine.restore(levels[id - 1], saved);
              _levelIndex = id - 1;
            }
          } on Object {
            _restoreInvalid = true;
            widget.saves!.checkpoint(null);
          }
        }
        _game.prepareLevel(_levels[_levelIndex]);
        _loadFailed = false;
      });
      _refresh();
    } on Object {
      if (mounted) setState(() => _loadFailed = true);
    }
  }

  void _refresh() {
    if (_refreshQueued || !mounted) return;
    _refreshQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _refreshQueued = false;
      if (mounted) {
        if (_restore != null &&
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
      _suspended = false;
      _game.resumeEngine();
      unawaited(saves.sync(refresh: true));
      unawaited(_recoverTransactions());
      unawaited(_prepareAds());
      _refresh();
    } else if (state != AppLifecycleState.detached || !_suspended) {
      _suspended = true;
      _game.pauseEngine();
      _game.saveForSuspension();
      unawaited(saves.repository?.flush());
    }
  }

  @override
  void dispose() {
    _keyRefresh?.cancel();
    if (widget.saves != null) {
      WidgetsBinding.instance.removeObserver(this);
      widget.saves!.onCampaignChanged = null;
    }
    widget.monetization?.applyContinue = null;
    widget.monetization?.applyKey = null;
    _game.onCheckpoint = null;
    _game.onChanged = null;
    super.dispose();
  }

  void _start({DailyVault? daily, String? ticket}) {
    if (!_game.isReady || !_settingsReady || _levels.isEmpty) return;
    _finishFailure();
    if (_retention) {
      _syncKeys();
      if (_game.progress.vaultKeys == 0 && !_unlimited) {
        _refillKeys();
        return;
      }
    }
    _daily = daily;
    setState(() {
      _preparing = false;
      widget.monetization?.abandonContinue();
      final fixtureMode =
          widget.encounterFixture != null ||
          (kDebugMode && const int.fromEnvironment('MFLIP_BOSS_LEVEL') != 0);
      final level = daily?.level ?? _levels[_levelIndex];
      final attempt = ticket ?? widget.saves?.newRunId() ?? '';
      if (ticket != null) widget.saves!.transactions['dailyTicket'] = ticket;
      final tutorial =
          _retention && level.levelId == 1 && !_game.progress.tutorialStarted;
      if (tutorial) _game.progress.markTutorialStarted();
      final heat = _retention && daily == null
          ? _game.progress.beginAttempt(level.levelId, attempt)
          : 0;
      _game.startRun(
        level,
        assist: daily != null ? false : _assist,
        seed: daily?.seed ?? (fixtureMode || tutorial ? 41 : null),
        runId: attempt,
        heat: heat,
        tutorial: tutorial,
        useShield:
            _retention &&
            daily == null &&
            _useShield &&
            level.isBoss &&
            (level.levelId >= Booster.bossShield.unlock || heat == 3),
        useWildcard:
            _useWildcard &&
            daily == null &&
            level.levelId >= Booster.wildcard.unlock,
      );
    });
  }

  void _useBooster(Booster booster) {
    final free = booster == Booster.bossShield && _game.run?.freeShield == true;
    if (!_game.activateBooster(booster, free: free) && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Booster unavailable')));
    }
  }

  Future<void> _refillKeys() async {
    final amount = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Refill Vault Keys'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context, 1),
              child: const Text('One Key · 150 local coins'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 5),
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
              ),
          ],
        ),
      ),
    );
    if (!mounted || amount == null) return;
    if (amount == -1) {
      await _reward(RewardPlacement.vaultKey);
    } else if (amount >= 150) {
      await widget.monetization?.action(
        amount == 150 ? WalletAction.takeKey : WalletAction.takeFullKeys,
      );
      _refresh();
    } else if (_game.progress.refillLocalKeys(amount, DateTime.now())) {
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
    final level = _levels[_levelIndex].levelId;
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

  Future<void> _dailyControls() async {
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Daily Vault'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'challenge'),
              child: const Text('Play Daily Challenge'),
            ),
            if (widget.monetization?.wallet != null) ...[
              TextButton(
                onPressed: () => Navigator.pop(context, 'login'),
                child: const Text('Claim daily login reward'),
              ),
              TextButton(
                onPressed: () => Navigator.pop(context, 'spin'),
                child: const Text('Free daily spin'),
              ),
              if (widget.monetization?.supportsVerifiedAds == true)
                TextButton(
                  onPressed: () => Navigator.pop(context, 'adSpin'),
                  child: const Text('Watch ad for an extra spin'),
                ),
              if (widget.monetization?.wallet is CompetitionGateway)
                TextButton(
                  onPressed: () => Navigator.pop(context, 'leaders'),
                  child: const Text('QA leaderboards'),
                ),
            ],
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'adSpin') {
      await _reward(RewardPlacement.dailySpin);
    } else if (choice == 'leaders') {
      await _showLeaderboard();
    } else if (choice == 'challenge') {
      final gateway = widget.monetization?.wallet,
          uid = widget.monetization?.uid;
      final local = DailyVault(DateTime.now());
      if (gateway is CompetitionGateway && uid != null && !_assist) {
        try {
          final ticket = await (gateway as CompetitionGateway).startDaily(uid);
          if (mounted && widget.monetization?.uid == uid) {
            _start(
              daily: DailyVault(DateTime.parse('${ticket.date}T00:00:00Z')),
              ticket: ticket.id,
            );
            return;
          }
        } on Exception {
          // An offline daily run is practice.
        }
      }
      if (mounted) _start(daily: local);
    } else {
      final result = await widget.monetization!.action(
        choice == 'login' ? WalletAction.dailyLogin : WalletAction.freeSpin,
      );
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(result)));
      }
    }
  }

  Future<void> _showLeaderboard() async {
    final owner = widget.monetization?.uid,
        gateway = widget.monetization?.wallet;
    if (owner == null || gateway is! CompetitionGateway) return;
    final category = await showDialog<LeaderboardCategory>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('QA leaderboard'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final pair in const {
              LeaderboardCategory.weekly: 'Weekly',
              LeaderboardCategory.allTime: 'All-Time',
              LeaderboardCategory.friends: 'Friends',
              LeaderboardCategory.cohort: 'My league',
            }.entries)
              TextButton(
                onPressed: () => Navigator.pop(context, pair.key),
                child: Text(pair.value),
              ),
          ],
        ),
      ),
    );
    if (!mounted || category == null) return;
    try {
      final scores = await (gateway as CompetitionGateway).leaderboard(
        owner,
        category,
      );
      if (!mounted || owner != widget.monetization?.uid) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Verified QA scores'),
          content: SizedBox(
            width: 320,
            child: ListView(
              shrinkWrap: true,
              children: [
                if (scores.isEmpty) const Text('No scores yet'),
                for (final row in scores)
                  ListTile(
                    title: Text(row.player),
                    trailing: Text(row.score.toString()),
                  ),
              ],
            ),
          ),
        ),
      );
    } on Exception {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('QA leaderboard unavailable')),
        );
      }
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
      saves.transactions.remove('dailySubmission');
      saves.transactions['dailyCrown'] = crown.date;
      await saves.persist();
      await widget.monetization?.refresh();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Daily Crown · +${crown.coins} reward coins')),
        );
      }
    } on WalletRequestException catch (error) {
      if (error.status == 400) {
        saves!.transactions.remove('dailySubmission');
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
        _game.prepareLevel(_levels[_levelIndex], abandoned: true);
        _preparing = true;
      });
    }
  }

  Future<void> _map() async {
    _finishFailure();
    if (!await _naturalTransition(LevelTransition.map) || !mounted) return;
    final id = await Navigator.of(context).push<int>(
      MaterialPageRoute(
        builder: (_) => SagaMapScreen(
          onShop: _shop,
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
    );
    if (!mounted) return;
    setState(() {
      if (id != null && _game.progress.unlocked(id)) {
        _levelIndex = id - 1;
        _daily = null;
        _game.prepareLevel(_levels[_levelIndex]);
        _preparing = true;
      }
    });
  }

  void _shop({bool restore = false}) {
    if (_startingTransition ||
        _rewardBusy ||
        (!_preparing && _game.result == null)) {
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
    if (_levelIndex + 1 >= _levels.length) return;
    if (!await _naturalTransition(LevelTransition.next) || !mounted) return;
    setState(() {
      _levelIndex++;
      _game.prepareLevel(_levels[_levelIndex]);
      _preparing = true;
    });
  }

  Future<void> _prepareAds() async {
    final completed = _game.progress.stars(1) > 0;
    if (!completed) return;
    if (completed) _preparedAfterL1 = true;
    await widget.monetization?.ads.prepare(completedLevelOne: completed);
  }

  Future<void> _recoverTransactions() async {
    final service = widget.monetization;
    if (service == null) return;
    await service.refresh();
    await service.recoverAction();
    await service.recoverReward();
    await _submitDaily();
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
    if (_preparing || game == null || result == null || service == null) {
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
                  if (_retention && !_preparing && _game.result == null)
                    TextButton(
                      onPressed: () {
                        Navigator.pop(context);
                        unawaited(_confirmAbandon());
                      },
                      child: const Text('Leave attempt'),
                    ),
                  if (_preparing || _game.result != null)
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
    final level = _levels.isEmpty ? 1 : _levels[_levelIndex].levelId;
    final run = _game.run;
    final result = _preparing ? null : _game.result;
    final phase = run?.phase;
    final canFlash =
        !_preparing &&
        _daily == null &&
        (!_retention || (run?.level.levelId ?? 0) >= Booster.flash.unlock) &&
        result == null &&
        run?.isInputLocked == false &&
        (_game.flashPrice == null || _game.coins >= _game.flashPrice!);

    return Scaffold(
      backgroundColor: const Color(0xFF0D0912),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final side =
                constraints.maxWidth >= 520 &&
                constraints.maxWidth >= constraints.maxHeight * 1.35;
            return Center(
              child: AspectRatio(
                key: GameplayScreen.stageKey,
                aspectRatio: StageAspect.forSize(constraints.biggest).ratio,
                child: ColoredBox(
                  color: _game.stageTheme.ink,
                  child: Flex(
                    direction: side ? Axis.horizontal : Axis.vertical,
                    children: [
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
                            if (!_preparing && run?.boss != null)
                              BossHud(run: run!, theme: _game.stageTheme),
                            Expanded(
                              child: Stack(
                                fit: StackFit.expand,
                                children: [
                                  GameWidget<MFlipGame>(game: _game),
                                  if (_preparing)
                                    _panel(context, child: _preparePanel(level))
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
                      if (!_preparing && result == null)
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
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  alignment: WrapAlignment.center,
                                  children: [
                                    if (run?.assistMode ?? false)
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
                                    if (_retention &&
                                        run != null &&
                                        (run.level.levelId >=
                                            Booster.magnet.unlock))
                                      TextButton(
                                        onPressed:
                                            _daily == null && run.canMagnet
                                            ? () => _useBooster(Booster.magnet)
                                            : null,
                                        child: const Text('Magnet'),
                                      ),
                                    if (_retention &&
                                        run != null &&
                                        (run.level.levelId >=
                                                Booster.bossShield.unlock ||
                                            run.freeShield))
                                      TextButton(
                                        onPressed: run.canShield
                                            ? () => _useBooster(
                                                Booster.bossShield,
                                              )
                                            : null,
                                        child: const Text('Shield'),
                                      ),
                                    OutlinedButton.icon(
                                      key: const ValueKey('flash-peek'),
                                      onPressed: canFlash ? _game.flash : null,
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(
                                          0xffacefdc,
                                        ),
                                        backgroundColor: canFlash
                                            ? const Color(0xff183638)
                                            : Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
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
                                      label: Text(switch (_game.flashPrice) {
                                        null => 'Flash Peek',
                                        0 => 'Flash Peek · Free',
                                        final price => 'Flash Peek · $price',
                                      }),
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

  String _hint(int level) => switch (level) {
    6 => 'Match beside a chain to break it',
    7 => 'Gold pair • +75 coins and +2 moves',
    8 => 'Tap ice once to crack it, again to reveal',
    9 => 'Vault Tremor • two vaults swap halfway',
    11 ||
    12 ||
    13 ||
    14 ||
    16 ||
    17 ||
    18 ||
    19 => 'Match beside chains and tap ice to crack it',
    _ => 'Match every relic pair',
  };

  Widget _preparePanel(int level) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      const Icon(Icons.wb_sunny_outlined, color: cryptGold, size: 29),
      const SizedBox(height: 5),
      Text(
        StageTheme.forChapter(
          _levels.isEmpty ? 1 : _levels[_levelIndex].chapter,
        ).title,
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
        'Level $level · ${(_levels.isEmpty ? null : _levels[_levelIndex].boss?.name) ?? _hint(level)}',
        textAlign: TextAlign.center,
        style: const TextStyle(color: cryptQuiet, fontSize: 12),
      ),
      const SizedBox(height: 8),
      SwitchListTile(
        key: const ValueKey('assist-toggle'),
        value: _assist,
        onChanged: (value) {
          setState(() => _assist = value);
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
      if (_assist) const AssistBadge(),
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
      if (_retention) ...[
        Text(
          _unlimited
              ? 'Unlimited Keys · Vault Heat ${_game.progress.winStreakCount}'
              : 'Vault Keys ${_game.progress.vaultKeys}/${_game.progress.keyCapacity} · Vault Heat ${_game.progress.winStreakCount}',
        ),
        if (level >= Booster.wildcard.unlock)
          CheckboxListTile(
            title: const Text('Use Wildcard on this attempt'),
            value: _useWildcard,
            onChanged: (value) => setState(() => _useWildcard = value ?? false),
          ),
        if (_levels.isNotEmpty &&
            _levels[_levelIndex].isBoss &&
            (level >= Booster.bossShield.unlock ||
                _game.progress.winStreakCount == 3))
          CheckboxListTile(
            title: const Text('Use Boss Shield at start'),
            value: _useShield,
            onChanged: (value) => setState(() => _useShield = value ?? false),
          ),
        TextButton(onPressed: _dailyControls, child: const Text('Daily Vault')),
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
          child: const Text('Enter the crypt'),
        ),
      Wrap(
        alignment: WrapAlignment.center,
        children: [if (_levels.length > 1) _mapButton, _shopButton],
      ),
    ],
  );

  Widget _resultPanel(RunResult result) {
    final won = result.loss == null;
    final more = _daily == null && _levelIndex + 1 < _levels.length;
    return Column(
      key: const ValueKey('level-result'),
      mainAxisSize: MainAxisSize.min,
      children: [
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
          '${result.total} points',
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
        if (won)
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
            if (widget.monetization?.supportsVerifiedAds == true &&
                !_rewardBusy) ...[
              if (!won &&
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
                _game.run?.canContinue == true &&
                _daily == null &&
                !_game.progress.settledRewards.contains(
                  'key-result:${_game.run?.runId}',
                ) &&
                _game.run!.level.levelId >= Booster.extraMoves.unlock)
              TextButton(
                onPressed: () => _useBooster(Booster.extraMoves),
                child: const Text('Extra Moves'),
              ),
            OutlinedButton(
              onPressed: _rewardBusy ? null : () => _start(daily: _daily),
              child: const Text('Retry'),
            ),
            if (_levels.length > 1) _mapButton,
            _shopButton,
            if (won && more)
              FilledButton(onPressed: _next, child: const Text('Next Level')),
            if (!won)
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
