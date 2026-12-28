import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../data/repositories/contracts.dart' show SponsorSlot;
import '../../engine/retention/retention_rules.dart';
import '../../services/monetization/contracts.dart';
import '../../services/monetization/monetization_session.dart';
import '../../services/monetization/wallet_client.dart';
import '../profile/seasonal_title_badge.dart';
import '../shop/shop_art.dart';
import '../sponsors/sponsor_banner.dart';
import '../sponsors/sponsor_experience.dart';

const spinPrizes = [50, 75, 100, 150, -1, 250];
const spinWeights = [30, 25, 20, 12, 8, 5];
double spinCenter(int index) =>
    (spinWeights.take(index).fold<int>(0, (a, b) => a + b) +
        spinWeights[index] / 2) /
    100;
String prizeName(int prize) => prize == -1 ? '1 Flash Peek' : '$prize coins';

class DailyVaultScreen extends StatefulWidget {
  const DailyVaultScreen({
    super.key,
    this.sponsors,
    this.chapter = 1,
    this.initialPage = 0,
    required this.service,
    required this.assist,
  });
  final MonetizationSession? service;
  final bool assist;
  final SponsorExperience? sponsors;
  final int chapter, initialPage;
  @override
  State<DailyVaultScreen> createState() => _DailyVaultScreenState();
}

class _DailyVaultScreenState extends State<DailyVaultScreen> {
  late int page = widget.initialPage;
  RetentionStatus? status;
  String? owner;
  bool busy = false, loading = true;
  String note = '';
  double turns = 0;
  LeaderboardCategory category = LeaderboardCategory.weekly;
  List<Standing>? rows;
  TitleClock? titleClock;
  Timer? midnight;
  @override
  void initState() {
    super.initState();
    unawaited(load());
  }

  @override
  void dispose() {
    midnight?.cancel();
    super.dispose();
  }

  Future<void> load({bool animate = false, bool extra = false}) async {
    final service = widget.service,
        wallet = service?.wallet,
        uid = service?.uid;
    final previous = status;
    setState(() {
      loading = true;
      rows = null;
    });
    RetentionStatus? next;
    List<Standing>? scores;
    if (uid != null && wallet is RetentionGateway) {
      try {
        next = await (wallet as RetentionGateway).status(uid);
        titleClock = next.serverNow == null
            ? null
            : TitleClock(next.serverNow!);
        if (page == 3 && wallet is CompetitionGateway) {
          scores = await (wallet as CompetitionGateway).leaderboard(
            uid,
            category,
          );
        }
      } on Exception {
        /* Leave unavailable views empty. */
      }
    }
    if (!mounted) return;
    if (uid != service?.uid) {
      next = null;
      scores = null;
    }
    final snapshot = next;
    final outcome = extra ? snapshot?.extra : snapshot?.free;
    final index = spinPrizes.indexOf(outcome ?? 0);
    final spin =
        animate &&
        index >= 0 &&
        previous?.date == snapshot?.date &&
        (extra ? previous?.extra : previous?.free) == null;
    setState(() {
      owner = uid;
      if (!spin) turns = 0;
      status = snapshot;
      rows = scores;
      loading = false;
      if (spin) {
        turns = turns.ceil() + 4 - spinCenter(index);
        note = 'Opening the vault…';
      }
    });
    midnight?.cancel();
    final now = DateTime.now().toUtc();
    midnight = Timer(
      DateTime.utc(now.year, now.month, now.day + 1).difference(now) +
          const Duration(seconds: 1),
      () {
        if (mounted && !busy) unawaited(load());
      },
    );
    if (spin) {
      await Future<void>.delayed(const Duration(milliseconds: 2400));
      if (mounted) setState(() => note = 'Verified · ${prizeName(outcome!)}');
    }
  }

  Future<void> claim({bool spin = false, bool extra = false}) async {
    final service = widget.service;
    if (busy || loading || service == null || service.uid != owner) return;
    setState(() {
      busy = true;
      note = 'Waiting for verification…';
    });
    try {
      final result = extra
          ? await service.rewarded(RewardPlacement.dailySpin)
          : await service.action(
              spin ? WalletAction.freeSpin : WalletAction.dailyLogin,
            );
      if (!mounted) return;
      note = result;
      await load(animate: spin, extra: extra);
      if (!spin && status?.claimed == true) {
        note = 'Day ${status!.day} · Claimed';
      }
    } on Exception {
      note = 'Verification unavailable. Refresh to check.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final online = status != null && owner == widget.service?.uid;
    return PopScope(
      canPop: !busy,
      child: Scaffold(
        appBar: AppBar(
          backgroundColor: ink,
          title: const Text(
            'Daily Vault',
            style: TextStyle(
              fontFamily: 'serif',
              color: gold,
              fontWeight: FontWeight.bold,
            ),
          ),
          actions: [
            IconButton(
              tooltip: 'Refresh',
              onPressed: busy || loading
                  ? null
                  : () {
                      note = '';
                      unawaited(load());
                    },
              icon: const Icon(Icons.refresh),
            ),
          ],
        ),
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              radius: 1.1,
              center: Alignment.topCenter,
              colors: [Color(0xff623821), Color(0xff261622), Color(0xff110d19)],
            ),
          ),
          child: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 520),
                child: ListView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  children: [
                    NavigationBar(
                      height: 68,
                      backgroundColor: ink,
                      indicatorColor: bronze,
                      selectedIndex: page,
                      onDestinationSelected: busy || loading
                          ? null
                          : (index) {
                              setState(() {
                                page = index;
                                note = '';
                              });
                              unawaited(load());
                            },
                      destinations: const [
                        NavigationDestination(
                          icon: Icon(Icons.redeem),
                          label: 'Login',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.casino_outlined),
                          label: 'Spin',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.diamond_outlined),
                          label: 'Challenge',
                        ),
                        NavigationDestination(
                          icon: Icon(Icons.emoji_events_outlined),
                          label: 'Leagues',
                        ),
                      ],
                    ),
                    if (page == 2 && widget.sponsors != null)
                      SponsorBanner(
                        experience: widget.sponsors!,
                        slot: SponsorSlot.tournament,
                        chapter: widget.chapter,
                      ),
                    if (loading)
                      const LinearProgressIndicator(color: gold)
                    else if (!online)
                      const Text(
                        'Offline or service unavailable · Practice only',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: gold),
                      ),
                    if (note.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(8),
                        child: Text(
                          note,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: jade,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    switch (page) {
                      0 => login(),
                      1 => wheel(),
                      2 => challenge(online),
                      _ => leagues(online),
                    },
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget title(String text) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12),
    child: Text(
      text,
      textAlign: TextAlign.center,
      style: const TextStyle(
        fontFamily: 'serif',
        fontWeight: FontWeight.bold,
        fontSize: 26,
        color: gold,
      ),
    ),
  );
  Widget action(String text, VoidCallback? tap) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 10),
    child: FilledButton(
      style: FilledButton.styleFrom(
        backgroundColor: gold,
        foregroundColor: ink,
        minimumSize: const Size(120, 49),
      ),
      onPressed: busy || loading ? null : tap,
      child: Text(text, style: const TextStyle(fontWeight: FontWeight.bold)),
    ),
  );
  Widget panel(Widget child, {bool focus = false}) => AnimatedContainer(
    duration: const Duration(milliseconds: 300),
    padding: const EdgeInsets.all(8),
    decoration: BoxDecoration(
      border: Border.all(color: focus ? jade : bronze, width: 1.5),
      borderRadius: BorderRadius.circular(16),
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: focus
            ? const [Color(0xff18605d), Color(0xff102a37)]
            : const [Color(0xff543025), ink],
      ),
    ),
    child: child,
  );
  Widget login() {
    final day = status?.day ?? 0;
    final claimed = status?.claimed ?? false;
    Widget tile(int d) {
      final done = d < day || d == day && claimed;
      final today = d == day && !claimed;
      return panel(
        Flex(
          direction: d == 7 ? Axis.horizontal : Axis.vertical,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Treasure(
              d == 7
                  ? ShopProduct.starter
                  : d <= 2
                  ? ShopProduct.smallCoins
                  : d <= 4
                  ? ShopProduct.mediumCoins
                  : ShopProduct.largeCoins,
              d == 7 ? 90 : 54,
            ),
            Flexible(
              flex: d == 7 ? 1 : 0,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    d == 7 ? 'Day 7 · Grand Vault Chest' : 'Day $d',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: gold,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text(
                    d == 7
                        ? '600 coins · 2 Flash Peeks · 1 Wildcard'
                        : '${const [50, 75, 100, 125, 150, 200][d - 1]} coins',
                    textAlign: TextAlign.center,
                  ),
                  Text(
                    done
                        ? '✓ Claimed'
                        : today
                        ? 'Today'
                        : day == 0
                        ? '—'
                        : 'Upcoming',
                    style: TextStyle(
                      color: done || today ? jade : Colors.white54,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        focus: today,
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('Seven days of treasure'),
        for (int start in [1, 4])
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              children: [
                for (int d = start; d < start + 3; d++)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: tile(d),
                    ),
                  ),
              ],
            ),
          ),
        tile(7),
        action(
          claimed
              ? 'Claimed today'
              : day == 0
              ? 'Connect to claim'
              : 'Claim day $day',
          day == 0 || claimed ? null : () => claim(),
        ),
        const Text(
          'Resets at 00:00 UTC · Missing a day restarts the streak.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget wheel() {
    final free = status?.free, extra = status?.extra;
    final prize = extra ?? free;
    final index = spinPrizes.indexOf(prize ?? 0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('Daily Bonus Spin'),
        Center(
          child: SizedBox.square(
            dimension: math.min(310, MediaQuery.sizeOf(context).width - 38),
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Positioned.fill(
                  child: AnimatedRotation(
                    turns: turns != 0
                        ? turns
                        : index < 0
                        ? 0
                        : -spinCenter(index),
                    duration: Duration(milliseconds: busy ? 2350 : 0),
                    curve: Curves.easeOutCubic,
                    child: const RepaintBoundary(
                      child: CustomPaint(painter: _Wheel()),
                    ),
                  ),
                ),
                const Icon(
                  Icons.arrow_drop_down,
                  size: 52,
                  color: Colors.white,
                ),
              ],
            ),
          ),
        ),
        if (!busy && index >= 0)
          Text(
            'Last prize · ${prizeName(prize!)}',
            textAlign: TextAlign.center,
            style: const TextStyle(color: jade, fontSize: 18),
          ),
        action(
          free == null ? 'Free spin' : 'Free spin claimed',
          status != null && free == null ? () => claim(spin: true) : null,
        ),
        if (free != null)
          action(
            extra != null
                ? 'Bonus spin claimed'
                : widget.service?.supportsVerifiedAds == true
                ? 'Watch ad for one extra spin'
                : 'Extra spin · Ad unavailable',
            extra == null && widget.service?.supportsVerifiedAds == true
                ? () => claim(spin: true, extra: true)
                : null,
          ),
        const Text(
          'One free spin each day · Resets at 00:00 UTC',
          textAlign: TextAlign.center,
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 12,
          children: [
            for (int i = 0; i < 6; i++)
              Text(
                '${prizeName(spinPrizes[i])} · ${spinWeights[i]}%',
                style: const TextStyle(color: gold, fontSize: 12),
              ),
          ],
        ),
      ],
    );
  }

  Widget challenge(bool online) {
    final date = status?.date ?? DateTime.now().toUtc();
    final daily = DailyVault(date);
    final competitive =
        online &&
        !widget.assist &&
        status?.crown == null &&
        widget.service?.wallet is CompetitionGateway;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('Daily Vault Challenge'),
        panel(
          Column(
            children: [
              const Icon(Icons.workspace_premium, size: 74, color: gold),
              Text(
                status?.crown != null
                    ? 'Daily Crown · +${status!.crown} coins'
                    : 'Daily Crown',
                style: const TextStyle(
                  color: gold,
                  fontSize: 21,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text('${date.toIso8601String().substring(0, 10)} UTC'),
              const Divider(),
              Text(
                const [
                  'Chained vaults',
                  'Frost seals',
                  'Vault Tremor',
                ][daily.rotation],
                style: const TextStyle(color: jade, fontSize: 20),
              ),
              const Text('6 × 4   ·   26 moves   ·   2 minutes'),
              const SizedBox(height: 16),
              const Text(
                '★ 150    ★★ 225    ★★★ 300 coins',
                style: TextStyle(color: gold),
              ),
              Text(
                status?.crown != null
                    ? 'Completed today'
                    : online
                    ? 'Crown unclaimed'
                    : 'Completion unavailable',
              ),
            ],
          ),
          focus: competitive,
        ),
        action(
          competitive ? 'Start competitive run · QA' : 'Play unranked practice',
          () => Navigator.pop(context, competitive),
        ),
        Text(
          competitive
              ? 'Online · Server verifies your run before awarding a Crown.'
              : 'Practice only · No ranking or reward. Assist settings do not change this board.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }

  Widget leagues(bool online) {
    final tier = status?.tier;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        title('Vault Leagues'),
        const Text(
          'Isolated QA · Verified Daily Vault scores only',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            for (final pair in const {
              'Bronze': 0xffde9364,
              'Silver': 0xffd6dfea,
              'Gold': 0xffffcb57,
              'Sapphire': 0xff54adff,
              'Diamond': 0xff90fff6,
            }.entries)
              Expanded(
                child: Column(
                  children: [
                    Icon(
                      const {
                        'Bronze': Icons.shield_rounded,
                        'Silver': Icons.security,
                        'Gold': Icons.workspace_premium,
                        'Sapphire': Icons.hexagon_outlined,
                        'Diamond': Icons.diamond_rounded,
                      }[pair.key],
                      color: Color(pair.value),
                      size: pair.key.toLowerCase() == tier ? 50 : 35,
                    ),
                    FittedBox(
                      child: Text(
                        pair.key,
                        style: TextStyle(color: Color(pair.value)),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        title(
          tier == null
              ? 'No league confirmed'
              : '${tier[0].toUpperCase()}${tier.substring(1)} Vault',
        ),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 5,
          children: [
            for (final c in LeaderboardCategory.values)
              ChoiceChip(
                label: Text(
                  const ['Weekly', 'All-Time', 'Friends', 'My league'][c.index],
                ),
                selected: c == category,
                onSelected: loading
                    ? null
                    : (_) {
                        category = c;
                        unawaited(load());
                      },
              ),
          ],
        ),
        if (!loading)
          panel(
            Column(
              children: [
                if (!online || rows == null)
                  const Text('Rankings unavailable. Refresh to retry.')
                else if (rows!.isEmpty)
                  const Text('No verified scores yet.')
                else
                  for (final (i, row) in rows!.indexed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: Text(
                        '#${i + 1}',
                        style: const TextStyle(color: gold),
                      ),
                      title: Text(
                        row.player == status?.player
                            ? 'You'
                            : 'QA · ${row.player.substring(0, math.min(6, row.player.length))}',
                      ),
                      subtitle: titleClock == null
                          ? null
                          : TitleFlair(
                              clock: titleClock!,
                              awards: row.player == status?.player
                                  ? status!.titles
                                  : row.titles,
                              humor:
                                  widget
                                      .service
                                      ?.saves
                                      .transactions['titleHumor'] !=
                                  false,
                              compact: true,
                            ),
                      trailing: Text(
                        '${row.score}',
                        style: const TextStyle(color: jade),
                      ),
                    ),
              ],
            ),
          ),
      ],
    );
  }
}

class _Wheel extends CustomPainter {
  const _Wheel();
  @override
  bool shouldRepaint(_Wheel old) => false;
  @override
  void paint(Canvas c, Size s) {
    final center = s.center(Offset.zero), r = s.width / 2 - 8;
    final paint = Paint()..color = gold;
    c.drawCircle(center, r + 5, paint);
    double start = -math.pi / 2;
    for (int i = 0; i < 6; i++) {
      final angle = spinWeights[i] * math.pi / 50;
      paint.color = const [
        Color(0xff115653),
        Color(0xff843b22),
        Color(0xff244661),
        Color(0xff783552),
        Color(0xff148072),
        Color(0xffb55a18),
      ][i];
      c.drawArc(
        Rect.fromCircle(center: center, radius: r),
        start,
        angle,
        true,
        paint,
      );
      c.save();
      c.translate(center.dx, center.dy);
      c.rotate(start + angle / 2);
      final text = TextPainter(
        text: TextSpan(
          text: i == 4 ? 'Flash' : '${spinPrizes[i]}',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            color: Colors.white,
            fontSize: r * .12,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(c, Offset(r * .71 - text.width / 2, -text.height / 2));
      text.dispose();
      c.restore();
      start += angle;
    }
    c.drawCircle(center, r * .24, paint..color = gold);
    c.drawCircle(center, r * .19, paint..color = ink);
    for (int i = 0; i < 24; i++) {
      final a = i * math.pi / 12;
      c.drawCircle(
        center + Offset.fromDirection(a, r - 6),
        2.4,
        paint..color = gold,
      );
    }
    c.drawPath(
      Path()
        ..moveTo(center.dx, center.dy - 19)
        ..lineTo(center.dx + 12, center.dy)
        ..lineTo(center.dx, center.dy + 19)
        ..lineTo(center.dx - 12, center.dy)
        ..close(),
      paint..color = jade,
    );
  }
}
