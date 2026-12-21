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
import '../../game/components/boss_hud.dart';
import '../../game/mflip_game.dart';
import '../../game/themes/stage_theme.dart';
import '../../services/monetization/contracts.dart';
import '../../services/monetization/monetization_session.dart';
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
    progress: widget.progress,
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
    widget.monetization?.applyContinue = (attempt) {
      final run = _game.run;
      if (run == null || run.runId != attempt) return false;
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
      _game.onCheckpoint = (data, settled) {
        if (widget.encounterFixture == null &&
            !(kDebugMode &&
                const int.fromEnvironment('MFLIP_BOSS_LEVEL') != 0)) {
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
            if (!_game.progress.unlocked(id)) {
              throw const FormatException('Saved level locked');
            }
            _restore = GameStateMachine.restore(levels[id - 1], saved);
            widget.monetization?.abandonContinue();
            _levelIndex = id - 1;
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
    if (widget.saves != null) {
      WidgetsBinding.instance.removeObserver(this);
      widget.saves!.onCampaignChanged = null;
    }
    widget.monetization?.applyContinue = null;
    _game.onCheckpoint = null;
    _game.onChanged = null;
    super.dispose();
  }

  void _start() {
    if (!_game.isReady || !_settingsReady || _levels.isEmpty) return;
    setState(() {
      _preparing = false;
      widget.monetization?.abandonContinue();
      final fixtureMode =
          widget.encounterFixture != null ||
          (kDebugMode && const int.fromEnvironment('MFLIP_BOSS_LEVEL') != 0);
      _game.startRun(
        _levels[_levelIndex],
        assist: _assist,
        seed: fixtureMode ? 41 : null,
        runId: widget.saves?.newRunId() ?? '',
      );
    });
  }

  Future<void> _map() async {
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
    if (completed) _preparedAfterL1 = true;
    await widget.monetization?.ads.prepare(completedLevelOne: completed);
  }

  Future<void> _recoverTransactions() async {
    final service = widget.monetization;
    if (service == null) return;
    await service.refresh();
    await service.recoverAction();
    await service.recoverReward();
    if (mounted) _refresh();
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
    if (service == null || run == null || _rewardBusy || _startingTransition) {
      return;
    }
    setState(() => _rewardBusy = true);
    try {
      final status = await service.rewarded(
        placement,
        attempt: run.runId,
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
                                            'Choose a vault',
                                          GamePhase.awaitingSecondPick =>
                                            'Find its twin',
                                          _ => ' ',
                                        },
                                        style: const TextStyle(
                                          color: cryptQuiet,
                                          fontSize: 12,
                                        ),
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
    final more = _levelIndex + 1 < _levels.length;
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
          won ? 'Vault cleared' : 'The vault is sealed',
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
        else if (won && !more && _game.run?.level.chapter == 1)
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
              if (!won && _game.run?.canContinue == true)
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
            OutlinedButton(
              onPressed: _rewardBusy ? null : _start,
              child: const Text('Retry'),
            ),
            if (_levels.length > 1) _mapButton,
            _shopButton,
            if (won && more)
              FilledButton(onPressed: _next, child: const Text('Next Level')),
            if (!won)
              TextButton(
                onPressed: () => setState(() => _preparing = true),
                child: const Text('Run options'),
              ),
          ],
        ),
      ],
    );
  }
}
