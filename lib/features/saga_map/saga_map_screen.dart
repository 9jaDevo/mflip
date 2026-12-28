import 'package:flutter/material.dart';

import '../../data/repositories/contracts.dart' show SponsorSlot;
import '../../engine/models/level_config.dart';
import '../../engine/progression/session_progress.dart';
import '../../game/themes/stage_theme.dart';
import '../desktop_panel.dart';
import '../sponsors/sponsor_banner.dart';
import '../sponsors/sponsor_experience.dart';
import 'chapter_art.dart';

const _gold = Color(0xffffda83);
const _ink = Color(0xff191323);

class SagaMapScreen extends StatefulWidget {
  const SagaMapScreen({
    super.key,
    this.sponsors,
    required this.progress,
    required this.levels,
    this.onClaim,
    this.onInvite,
    this.onShop,
    this.onProfile,
    this.onChestAward,
    this.status,
  });
  final Widget? status;
  final VoidCallback? onShop, onProfile, onInvite;
  final ValueChanged<int>? onChestAward;
  final SessionProgress progress;
  final List<LevelConfig> levels;
  final Future<void> Function()? onClaim;
  final SponsorExperience? sponsors;

  @override
  State<SagaMapScreen> createState() => _SagaMapScreenState();
}

class _SagaMapScreenState extends State<SagaMapScreen> {
  SessionProgress get progress => widget.progress;
  final _scroll = ScrollController();
  late int chapter;
  void _change(int next, {bool locate = false}) {
    setState(() => chapter = next);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scroll.hasClients) return;
      if (locate) {
        _locate(false);
      } else {
        _scroll.jumpTo(0);
      }
    });
  }

  @override
  void initState() {
    super.initState();
    chapter = progress.currentChapter;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _locate(false);
    });
  }

  void _locate(bool animate) {
    if (!_scroll.hasClients) return;
    final pos = _scroll.position;
    final index = progress.current - 1;
    final desired = nodeY(index % 10) - pos.viewportDimension * .48;
    // Don't leave only a slice of the chapter title on initial positioning.
    final offset =
        (desired < 96 && nodeY(index % 10) + 54 <= pos.viewportDimension
                ? 0.0
                : desired)
            .clamp(0.0, pos.maxScrollExtent);
    if (animate) {
      _scroll.animateTo(
        offset,
        duration: const Duration(milliseconds: 440),
        curve: Curves.easeOut,
      );
    } else {
      _scroll.jumpTo(offset);
    }
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _claim(int id) async {
    final reward = progress.claim(id, DateTime.now());
    if (reward == null) return;
    widget.onChestAward?.call(reward.coins);
    setState(() {});
    await widget.onClaim?.call();
    if (!mounted) return;
    final booster = reward.booster?.label;
    await showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: _ink,
        icon: const Icon(Icons.auto_awesome, color: _gold, size: 42),
        title: const Text('Milestone chest'),
        content: Text(
          booster == null
              ? '+${reward.coins} Vault Coins'
              : '+${reward.coins} Vault Coins\n+1 $booster\n${reward.unlimitedKeys.inMinutes} min Unlimited Vault Keys',
          textAlign: TextAlign.center,
          style: const TextStyle(height: 1.7, color: _gold),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stars = List.generate(
      10,
      (i) => progress.stars((chapter - 1) * 10 + i + 1),
    ).fold<int>(0, (a, b) => a + b);
    return Scaffold(
      backgroundColor: _ink,
      body: SafeArea(
        child: Center(
          child: DesktopPanel(
            designWidth: 660,
            child: Column(
              children: [
                Row(
                  children: [
                    const BackButton(),
                    Expanded(
                      child: Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 10,
                        children: [
                          const Text(
                            'Saga Map',
                            style: TextStyle(
                              fontFamily: 'serif',
                              fontWeight: FontWeight.bold,
                              fontSize: 23,
                              color: _gold,
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.star_rounded,
                                  color: _gold,
                                  size: 21,
                                ),
                                Text('$stars/30'),
                                const SizedBox(width: 10),
                                const Icon(
                                  Icons.monetization_on_rounded,
                                  color: _gold,
                                  size: 19,
                                ),
                                Text(' ${progress.coins}'),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.onProfile != null)
                      IconButton(
                        onPressed: widget.onProfile,
                        tooltip: 'Player profile',
                        icon: const Icon(Icons.person_outline, color: _gold),
                      ),
                    if (widget.onShop != null)
                      IconButton(
                        onPressed: widget.onShop,
                        tooltip: 'Vault Shop',
                        icon: const Icon(Icons.storefront, color: _gold),
                      ),
                    IconButton(
                      onPressed: () =>
                          _change(progress.currentChapter, locate: true),
                      tooltip: 'Current level',
                      icon: const Icon(Icons.my_location, color: _gold),
                    ),
                  ],
                ),
                if (widget.onInvite != null)
                  TextButton.icon(
                    onPressed: widget.onInvite,
                    style: TextButton.styleFrom(
                      foregroundColor: const Color(0xff83f2d3),
                    ),
                    icon: const Icon(Icons.card_giftcard),
                    label: const Text('Invite & Earn'),
                  ),
                if (widget.status != null) widget.status!,
                if (widget.sponsors != null &&
                    MediaQuery.sizeOf(context).height >= 480)
                  SponsorBanner(
                    experience: widget.sponsors!,
                    slot: SponsorSlot.theme,
                    chapter: chapter,
                  ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Previous chapter',
                      onPressed: chapter > 1
                          ? () => _change(chapter - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Column(
                          children: [
                            Text(
                              'Chapter $chapter   ·   Level ${progress.current}',
                              style: const TextStyle(
                                color: _gold,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              '${progress.clearedCount} cleared   ·   ${progress.lifetimeStars} lifetime stars',
                              style: const TextStyle(color: Color(0xff83f2d3)),
                            ),
                          ],
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next chapter',
                      onPressed:
                          chapter < progress.currentChapter &&
                              chapter * 10 < LevelConfig.maxId
                          ? () => _change(chapter + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
                Expanded(
                  child: Scrollbar(
                    controller: _scroll,
                    child: SingleChildScrollView(
                      controller: _scroll,
                      child: Column(
                        children: [
                          _chapter(chapter),
                          if (progress.currentChapter <= 2 && chapter == 1)
                            _chapter(2),
                          if (progress.currentChapter <= 2)
                            for (final (id, title, color, icon) in const [
                              (
                                3,
                                'Obsidian Foundry',
                                Color(0xff893e2e),
                                Icons.local_fire_department,
                              ),
                              (
                                4,
                                'Astral Treasury',
                                Color(0xff56347a),
                                Icons.nights_stay,
                              ),
                            ])
                              Container(
                                height: 112,
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    colors: [color, _ink],
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    const SizedBox(width: 20),
                                    Icon(icon, size: 44, color: _gold),
                                    const SizedBox(width: 14),
                                    Expanded(
                                      child: Column(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'CHAPTER 0$id    •    LOCKED',
                                            style: const TextStyle(
                                              letterSpacing: 2,
                                              fontSize: 11,
                                              color: _gold,
                                            ),
                                          ),
                                          Text(
                                            title,
                                            style: const TextStyle(
                                              fontFamily: 'serif',
                                              fontSize: 21,
                                              fontWeight: FontWeight.bold,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.lock),
                                    const SizedBox(width: 22),
                                  ],
                                ),
                              ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _chapter(int ch) => SizedBox(
    height: chapterHeight,
    child: LayoutBuilder(
      builder: (context, box) {
        final width = box.maxWidth;
        final start = (ch - 1) * 10;
        final theme = StageTheme.forChapter(ch);
        return Stack(
          children: [
            Positioned.fill(
              child: RepaintBoundary(
                child: CustomPaint(
                  painter: ChapterArt(
                    ch.isEven ? 2 : 1,
                    progress.current - start,
                  ),
                ),
              ),
            ),
            Positioned(
              top: 25,
              left: 8,
              right: 8,
              child: Column(
                children: [
                  Text(
                    '◆   CHAPTER ${ch.toString().padLeft(2, '0')}   ◆',
                    style: TextStyle(
                      color: theme.accent,
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                      letterSpacing: 3,
                    ),
                  ),
                  FittedBox(
                    child: Text(
                      switch (ch) {
                        3 => 'Obsidian Foundry',
                        4 => 'Astral Treasury',
                        _ => theme.title,
                      },
                      style: const TextStyle(
                        color: Color(0xfffff5db),
                        fontFamily: 'serif',
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                        shadows: [Shadow(offset: Offset(0, 2), color: _ink)],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            for (var i = 0; i < 10 && start + i < LevelConfig.maxId; i++) ...[
              Positioned(
                left: nodeX(i) * width - 46,
                top: nodeY(i) - 52,
                child: _node(start + i + 1),
              ),
              if (SessionProgress.reward(start + i + 1) != null)
                Positioned(
                  left:
                      nodeX(i) * width -
                      32 +
                      (nodeX(i) > .5 ? -1 : 1) * width * .305,
                  top: nodeY(i) - 31,
                  child: _chest(start + i + 1),
                ),
            ],
          ],
        );
      },
    ),
  );

  Widget _number(int id) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      '$id',
      key: ValueKey('label-$id'),
      maxLines: 1,
      style: TextStyle(
        fontSize: id >= 10000 ? 18 : 25,
        fontWeight: FontWeight.w900,
        color: Colors.white,
      ),
    ),
  );

  Widget _node(int id) {
    final unlocked = progress.unlocked(id), stars = progress.stars(id);
    final current = id == progress.current && stars == 0;
    final boss = id % 5 == 0 && widget.levels.length >= 20
        ? widget.levels[(id - 1) % 20].boss
        : null;
    final status = stars > 0
        ? 'Completed'
        : current
        ? 'Current'
        : 'Locked';
    final rim = boss != null
        ? const Color(0xffff936d)
        : unlocked
        ? _gold
        : const Color(0xffada4a0);
    final fill = !unlocked
        ? const Color(0xff41374b)
        : current
        ? const Color(0xff157567)
        : const Color(0xff994925);
    return Semantics(
      label: 'Level $id, $status, $stars stars ${boss?.name ?? ""}',
      button: true,
      enabled: unlocked,
      excludeSemantics: true,
      onTap: unlocked ? () => Navigator.pop(context, id) : null,
      child: GestureDetector(
        key: ValueKey('node-$id'),
        behavior: HitTestBehavior.opaque,
        onTap: unlocked ? () => Navigator.pop(context, id) : null,
        child: SizedBox(
          width: 92,
          height: 104,
          child: Stack(
            alignment: Alignment.center,
            children: [
              if (current) const _Pulse(),
              Container(
                width: 66,
                height: 66,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: rim, width: 3),
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color.lerp(fill, Colors.white, .16)!,
                      fill,
                      Color.lerp(fill, Colors.black, .34)!,
                    ],
                  ),
                  boxShadow: const [
                    BoxShadow(offset: Offset(0, 5), color: Color(0xff321e29)),
                    BoxShadow(offset: Offset(0, 8), color: Color(0x66231621)),
                  ],
                ),
                padding: const EdgeInsets.all(3),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(color: rim.withValues(alpha: .65)),
                  ),
                  child: id < 1000000 ? Center(child: _number(id)) : null,
                ),
              ),
              if (id >= 1000000)
                Container(
                  width: 90,
                  height: 23,
                  padding: const EdgeInsets.symmetric(horizontal: 3),
                  decoration: BoxDecoration(
                    color: _ink,
                    borderRadius: BorderRadius.circular(9),
                    border: Border.all(color: rim),
                  ),
                  child: _number(id),
                ),
              if (boss != null)
                const Positioned(
                  top: 0,
                  child: CustomPaint(size: Size(35, 26), painter: CrownArt()),
                ),
              if (!unlocked)
                const Positioned(
                  right: 1,
                  top: 13,
                  child: CircleAvatar(
                    radius: 11,
                    backgroundColor: _ink,
                    child: Icon(Icons.lock, size: 14, color: Colors.white),
                  ),
                ),
              if (current)
                Positioned(
                  left: 0,
                  top: id >= 1000000 ? 7 : null,
                  child: const Icon(
                    Icons.arrow_right_rounded,
                    size: 36,
                    color: _gold,
                  ),
                ),
              Positioned(
                bottom: 4,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 1,
                  ),
                  decoration: BoxDecoration(
                    color: _ink,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    children: [
                      for (var s = 0; s < 3; s++)
                        Icon(
                          s < stars
                              ? Icons.star_rounded
                              : Icons.star_outline_rounded,
                          size: 19,
                          color: s < stars ? _gold : const Color(0xffa99cab),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _chest(int id) {
    final state = progress.chest(id);
    final ready = state == ChestState.ready;
    return Tooltip(
      message: 'Level $id chest • ${state.name}',
      child: TextButton(
        key: ValueKey('chest-$id'),
        style: TextButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(64, 64),
        ),
        onPressed: ready ? () => _claim(id) : null,
        child: Column(
          children: [
            CustomPaint(size: const Size(50, 38), painter: ChestArt(state)),
            DecoratedBox(
              decoration: BoxDecoration(
                color: _ink,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  switch (state) {
                    ChestState.ready => 'CLAIM',
                    ChestState.claimed => 'CLAIMED',
                    ChestState.locked => 'LOCKED',
                  },
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: ready ? _gold : Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1250),
  )..repeat();
  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: ScaleTransition(
      scale: Tween(begin: .76, end: 1.0).animate(_controller),
      child: FadeTransition(
        opacity: ReverseAnimation(_controller),
        child: Container(
          width: 90,
          height: 90,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: const Color(0xff87ffe4), width: 4),
          ),
        ),
      ),
    ),
  );
}
