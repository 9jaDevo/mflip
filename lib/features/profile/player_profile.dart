import 'package:flutter/material.dart';

import '../../data/local/save_session.dart';
import '../../services/monetization/wallet_client.dart';
import '../../services/platform_games/platform_games.dart';
import '../desktop_panel.dart';
import 'achievement_tracker.dart';
import 'achievements.dart';
import 'achievements_screen.dart';
import 'seasonal_title_badge.dart';
import 'seasonal_titles.dart';
import 'vault_art.dart';

typedef ProfileSnapshot = ({RetentionStatus status, TitleClock clock});

String accountLabel(SaveSession save, PlatformGamingStatus status) {
  if (save.identity?.provider == 'playgames.google.com') {
    return 'Play Games linked';
  }
  if (save.waitingForRecovery) return 'Account recovery available';
  final local = save.identity == null ? 'Local player' : 'Guest player';
  return status == PlatformGamingStatus.signedIn
      ? '$local · Play Games unlinked'
      : local;
}

class PlayerProfile extends StatefulWidget {
  const PlayerProfile({
    super.key,
    this.onInvite,
    this.shareProfile,
    this.shareTitle,
    this.shareBadge,
    required this.save,
    required this.snapshot,
    required this.account,
    required this.manage,
    required this.refresh,
  });
  final VoidCallback? shareProfile;
  final ValueChanged<SeasonalAward>? shareTitle;
  final ValueChanged<VaultBadge>? shareBadge;
  final VoidCallback? onInvite;
  final SaveSession save;
  final ProfileSnapshot? Function() snapshot;
  final PlatformGamingStatus Function() account;
  final Future<void> Function() manage, refresh;
  @override
  State<PlayerProfile> createState() => _PlayerProfileState();
}

class _PlayerProfileState extends State<PlayerProfile> {
  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    await widget.refresh();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final save = widget.save, progress = save.progress;
    final tracker = AchievementTracker(save);
    final items = [...tracker.progress, ...tracker.legacyProgress];
    final snapshot = widget.snapshot();
    final tier = snapshot?.status.tier;
    final stars = List.generate(
      10,
      (i) => progress.stars((progress.currentChapter - 1) * 10 + i + 1),
    );
    final earned = items.where((p) => p.unlocked).toList();
    final hero = VaultPanel(
      child: Column(
        children: [
          Row(
            children: [
              const VaultArt.crest(size: 86),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      save.displayName,
                      style: const TextStyle(
                        fontFamily: 'serif',
                        color: sun,
                        fontWeight: FontWeight.bold,
                        fontSize: 23,
                      ),
                    ),
                    Text(
                      accountLabel(save, widget.account()),
                      style: const TextStyle(color: jade),
                    ),
                    if (tier != null && tier.isNotEmpty)
                      Text(
                        '${tier[0].toUpperCase()}${tier.substring(1)} Vault league',
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (snapshot != null)
            TitleFlair(
              clock: snapshot.clock,
              onShare: widget.shareTitle,
              awards: snapshot.status.titles,
              humor: save.transactions['titleHumor'] != false,
            ),
          if (widget.shareProfile != null)
            TextButton.icon(
              onPressed: widget.shareProfile,
              icon: const Icon(Icons.ios_share),
              label: const Text('Share profile'),
              style: TextButton.styleFrom(foregroundColor: jade),
            ),
          const Divider(height: 26, color: Colors.white24),
          Wrap(
            spacing: 18,
            runSpacing: 6,
            alignment: WrapAlignment.center,
            children: [
              Text(
                'Level ${progress.current}',
                style: const TextStyle(fontWeight: FontWeight.bold, color: sun),
              ),
              Text('${progress.clearedCount} cleared'),
              Text(
                '★ ${progress.lifetimeStars} lifetime · Chapter ${progress.currentChapter}',
                style: const TextStyle(color: sun),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              for (final n in stars)
                Expanded(
                  child: Container(
                    height: 6,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    color: n > 0 ? sun : Colors.white12,
                  ),
                ),
            ],
          ),
        ],
      ),
    );
    final gallery = VaultPanel(
      tint: jade,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ScoreBar(items),
          const SizedBox(height: 16),
          if (earned.isEmpty)
            const Text('Clear Level 1 to earn mFirst Flip.')
          else
            Wrap(
              alignment: WrapAlignment.spaceEvenly,
              spacing: 6,
              children: [
                for (final p in earned.reversed.take(4))
                  Semantics(
                    label: p.name,
                    child: Tooltip(
                      message: p.name,
                      child: VaultArt.badge(p, size: 58),
                    ),
                  ),
              ],
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: sun,
              foregroundColor: night,
              minimumSize: const Size(0, 48),
            ),
            onPressed: () => Navigator.push<void>(
              context,
              MaterialPageRoute(
                builder: (_) =>
                    AchievementsScreen(items, onShare: widget.shareBadge),
              ),
            ),
            icon: const Icon(Icons.workspace_premium_outlined),
            label: const Text(
              'Achievement gallery',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
        ],
      ),
    );
    return Scaffold(
      backgroundColor: night,
      appBar: AppBar(
        backgroundColor: night,
        title: const Text(
          'Player profile',
          style: TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.bold,
            color: sun,
          ),
        ),
      ),
      body: SafeArea(
        child: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1,
              colors: [Color(0xff472c24), night],
            ),
          ),
          child: Center(
            child: DesktopPanel(
              designWidth: 940,
              child: LayoutBuilder(
                builder: (context, b) => ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    if (b.maxWidth >= 690)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(child: hero),
                          const SizedBox(width: 14),
                          Expanded(child: gallery),
                        ],
                      )
                    else ...[
                      hero,
                      const SizedBox(height: 14),
                      gallery,
                    ],
                    const SizedBox(height: 14),
                    if (widget.onInvite != null)
                      ListTile(
                        onTap: widget.onInvite,
                        leading: const Icon(Icons.card_giftcard, color: jade),
                        title: const Text('Invite & Earn'),
                        trailing: const Icon(Icons.chevron_right, color: jade),
                      ),
                    ListTile(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      tileColor: Colors.white.withAlpha(12),
                      leading: const Icon(Icons.shield_outlined, color: sun),
                      title: const Text('Account & preferences'),
                      subtitle: Text(switch (widget.account()) {
                        PlatformGamingStatus.unavailable =>
                          'Play Games unavailable · Local play available',
                        PlatformGamingStatus.signedOut =>
                          'Play Games signed out',
                        PlatformGamingStatus.failed =>
                          'Sign-in failed · Try again',
                        PlatformGamingStatus.linked => 'Play Games linked',
                        PlatformGamingStatus.signedIn => 'Play Games signed in',
                      }),
                      trailing: const Icon(Icons.chevron_right, color: sun),
                      onTap: () async {
                        await widget.manage();
                        if (mounted) {
                          setState(() {});
                          await _refresh();
                        }
                      },
                    ),
                    if (snapshot == null)
                      const Padding(
                        padding: EdgeInsets.all(12),
                        child: Text(
                          'League and titles require a verified connection.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: Colors.white70),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
