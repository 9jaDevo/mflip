import 'dart:async';
import 'package:flutter/material.dart';

import '../desktop_panel.dart';
import 'achievements.dart';
import 'vault_art.dart';

class VaultPanel extends StatelessWidget {
  const VaultPanel({super.key, required this.child, this.tint = sun});
  final Widget child;
  final Color tint;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(20),
      border: Border.all(color: tint.withAlpha(86)),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          Color.alphaBlend(tint.withAlpha(38), night),
          const Color(0xff211a2c),
          night,
        ],
      ),
    ),
    child: child,
  );
}

class ScoreBar extends StatelessWidget {
  const ScoreBar(this.items, {super.key});
  final List<AchievementProgress> items;
  @override
  Widget build(BuildContext context) {
    final ids = {
      for (final p in items)
        if (p.unlocked) p.achievement.id,
    };
    final score = vaultGamerscore(ids);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'VAULT GAMERSCORE',
          style: TextStyle(
            letterSpacing: 2,
            color: sun,
            fontWeight: FontWeight.bold,
            fontSize: 12,
          ),
        ),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 14,
          children: [
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(
                    text: '$score',
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      color: sun,
                      fontSize: 29,
                    ),
                  ),
                  const TextSpan(text: ' / 2,165'),
                ],
              ),
            ),
            Text(
              '${ids.length} / 52 earned',
              style: const TextStyle(color: jade),
            ),
          ],
        ),
        const SizedBox(height: 5),
        LinearProgressIndicator(
          value: score / 2165,
          minHeight: 6,
          color: jade,
          backgroundColor: Colors.white12,
          borderRadius: BorderRadius.circular(4),
        ),
      ],
    );
  }
}

class AchievementsScreen extends StatefulWidget {
  const AchievementsScreen(this.items, {super.key, this.onShare});
  final ValueChanged<VaultBadge>? onShare;
  final List<AchievementProgress> items;
  @override
  State<AchievementsScreen> createState() => _AchievementsScreenState();
}

class _AchievementsScreenState extends State<AchievementsScreen> {
  bool legacy = false;
  AchievementRarity rarity = AchievementRarity.bronze;
  @override
  Widget build(BuildContext context) {
    final group = widget.items
        .where(
          (p) =>
              p.achievement.rarity == rarity &&
              (p.achievement is Legacy) == legacy,
        )
        .toList();
    final upcoming = group.where((p) => !p.unlocked && p.target > 1).toList()
      ..sort((a, b) => (b.current * a.target).compareTo(a.current * b.target));
    return Scaffold(
      backgroundColor: night,
      appBar: AppBar(
        backgroundColor: night,
        title: const Text(
          'Achievements',
          style: TextStyle(
            color: sun,
            fontFamily: 'serif',
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: DesktopPanel(
            designWidth: 910,
            child: ListView(
              key: ValueKey((rarity, legacy)),
              padding: const EdgeInsets.fromLTRB(14, 4, 14, 30),
              children: [
                ScoreBar(widget.items),
                if (widget.items.any((p) => p.achievement is Legacy)) ...[
                  const SizedBox(height: 14),
                  SegmentedButton<bool>(
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      selectedBackgroundColor: sun,
                      selectedForegroundColor: night,
                      foregroundColor: sun,
                      side: BorderSide(color: sun.withAlpha(120)),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: false,
                        label: Text('Core'),
                        icon: Icon(Icons.shield_outlined),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text('Legacy'),
                        icon: Icon(Icons.workspace_premium_outlined),
                      ),
                    ],
                    selected: {legacy},
                    onSelectionChanged: (v) =>
                        setState(() => legacy = v.single),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final tier in AchievementRarity.values)
                      ChoiceChip(
                        showCheckmark: false,
                        labelPadding: const EdgeInsets.symmetric(horizontal: 3),
                        padding: const EdgeInsets.symmetric(horizontal: 7),
                        selected: tier == rarity,
                        selectedColor: tier.metal,
                        backgroundColor: night,
                        side: BorderSide(color: tier.metal.withAlpha(145)),
                        label: Text(
                          tier.label,
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: tier == rarity ? night : tier.metal,
                          ),
                        ),
                        onSelected: (_) => setState(() => rarity = tier),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  child: Text(
                    '${group.where((p) => p.unlocked).length} of ${group.length} earned   •   ${rarity.points} points each',
                    style: TextStyle(color: rarity.metal),
                  ),
                ),
                if (legacy && upcoming.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(
                      'Next milestone · ${upcoming.first.name}   ${upcoming.first.current} / ${upcoming.first.target}',
                      style: const TextStyle(
                        color: jade,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                LayoutBuilder(
                  builder: (context, box) {
                    final width = box.maxWidth >= 630
                        ? (box.maxWidth - 12) / 2
                        : box.maxWidth;
                    return Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        for (final p in group)
                          SizedBox(
                            width: width,
                            child: VaultPanel(
                              tint: p.unlocked
                                  ? rarity.metal
                                  : const Color(0xff918ba4),
                              child: Row(
                                children: [
                                  IconButton(
                                    tooltip: 'Inspect ${p.name}',
                                    onPressed: () => showDialog<void>(
                                      context: context,
                                      builder: (context) => AlertDialog(
                                        backgroundColor: night,
                                        content: Column(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            VaultArt.badge(p, size: 154),
                                            Text(
                                              p.name,
                                              textAlign: TextAlign.center,
                                              style: TextStyle(
                                                fontFamily: 'serif',
                                                fontWeight: FontWeight.bold,
                                                fontSize: 24,
                                                color: rarity.metal,
                                              ),
                                            ),
                                            Text(
                                              '${rarity.label} · ${rarity.points} points',
                                              style: const TextStyle(
                                                color: jade,
                                              ),
                                            ),
                                            const SizedBox(height: 12),
                                            Text(
                                              p.description ??
                                                  'Hidden until earned',
                                              textAlign: TextAlign.center,
                                            ),
                                            Text(
                                              p.unlocked
                                                  ? 'Earned'
                                                  : '${p.current} / ${p.target}',
                                              style: const TextStyle(
                                                color: sun,
                                              ),
                                            ),
                                            if (p.earnedDate case final date?)
                                              Text(
                                                MaterialLocalizations.of(
                                                  context,
                                                ).formatMediumDate(date),
                                              ),
                                          ],
                                        ),
                                        actions: [
                                          TextButton(
                                            onPressed: () =>
                                                Navigator.pop(context),
                                            child: const Text('Close'),
                                          ),
                                        ],
                                      ),
                                    ),
                                    icon: VaultArt.badge(
                                      p,
                                      size: width < 310 ? 55 : 74,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          p.name,
                                          style: TextStyle(
                                            color: p.unlocked
                                                ? rarity.metal
                                                : Colors.white,
                                            fontWeight: FontWeight.w800,
                                            fontSize: 17,
                                          ),
                                        ),
                                        if (p.description != null)
                                          Text(
                                            p.description!,
                                            style: const TextStyle(
                                              color: Colors.white70,
                                            ),
                                          ),
                                        const SizedBox(height: 5),
                                        if (!p.unlocked && p.target > 1) ...[
                                          LinearProgressIndicator(
                                            value: p.current / p.target,
                                            color: rarity.metal,
                                            backgroundColor: Colors.white12,
                                          ),
                                          const SizedBox(height: 4),
                                        ],
                                        Text(
                                          p.unlocked
                                              ? '✓  Earned  ·  +${rarity.points}'
                                              : p.target > 1
                                              ? '${p.current} / ${p.target}  ·  Locked'
                                              : p.description == null
                                              ? 'Hidden  ·  Locked'
                                              : 'Locked',
                                          style: TextStyle(
                                            color: p.unlocked
                                                ? jade
                                                : Colors.white70,
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        if (p.unlocked &&
                                            widget.onShare != null)
                                          TextButton.icon(
                                            onPressed: () =>
                                                widget.onShare!(p.achievement),
                                            icon: const Icon(
                                              Icons.ios_share,
                                              size: 17,
                                            ),
                                            label: const Text('Share badge'),
                                            style: TextButton.styleFrom(
                                              foregroundColor: jade,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Only fresh local unlock events enter this queue. Never replay the save.
class UnlockNotice extends StatefulWidget {
  const UnlockNotice(this.pending, {super.key, this.onShare});
  final ValueChanged<VaultBadge>? onShare;
  final List<VaultBadge> pending;
  @override
  State<UnlockNotice> createState() => _UnlockNoticeState();
}

class _UnlockNoticeState extends State<UnlockNotice> {
  Timer? timer;
  VaultBadge? item;
  @override
  void initState() {
    super.initState();
    _next();
  }

  @override
  void didUpdateWidget(UnlockNotice old) {
    super.didUpdateWidget(old);
    if (item == null) _next();
  }

  void _next() {
    item = widget.pending.isEmpty ? null : widget.pending.removeAt(0);
    if (item != null) {
      timer = Timer(const Duration(seconds: 4), () => setState(_next));
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final a = item;
    if (a == null) return const SizedBox.shrink();
    return IgnorePointer(
      ignoring: widget.onShare == null,
      child: Semantics(
        liveRegion: true,
        child: TweenAnimationBuilder<double>(
          key: ValueKey(a),
          duration: const Duration(milliseconds: 250),
          tween: Tween(begin: 0, end: 1),
          builder: (context, v, child) => Opacity(opacity: v, child: child),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 370),
            child: VaultPanel(
              tint: a.rarity.metal,
              child: Row(
                children: [
                  VaultArt.badge(
                    AchievementProgress(
                      a,
                      unlocked: true,
                      current: 1,
                      target: 1,
                    ),
                    size: 60,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'ACHIEVEMENT UNLOCKED',
                          style: TextStyle(
                            color: jade,
                            fontSize: 11,
                            letterSpacing: 1,
                          ),
                        ),
                        Text(
                          a.label,
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: a.rarity.metal,
                          ),
                        ),
                        Text(
                          '${a.rarity.label} · +${a.rarity.points} Vault Gamerscore',
                        ),
                      ],
                    ),
                  ),
                  if (widget.onShare != null)
                    IconButton(
                      tooltip: 'Share badge',
                      color: jade,
                      onPressed: () => widget.onShare!(a),
                      icon: const Icon(Icons.ios_share),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
