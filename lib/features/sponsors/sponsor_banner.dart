import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/repositories/contracts.dart';
import '../../engine/boss/boss_definition.dart';
import '../../game/components/boss_hud.dart';
import 'boss_trial.dart';
import 'sponsor_experience.dart';

class SponsorBanner extends StatelessWidget {
  const SponsorBanner({
    super.key,
    required this.experience,
    required this.slot,
    required this.chapter,
    this.openDaily,
  });
  static bool _onScreen(BuildContext context) {
    final box = context.findRenderObject();
    if (box is! RenderBox ||
        !box.attached ||
        !box.hasSize ||
        box.size.isEmpty) {
      return false;
    }
    final bounds = box.localToGlobal(Offset.zero) & box.size;
    return (Offset.zero & MediaQuery.sizeOf(context)).overlaps(bounds);
  }

  final SponsorExperience experience;
  final SponsorSlot slot;
  final int chapter;
  final Future<void> Function()? openDaily;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: experience,
    builder: (context, _) {
      final d = experience.active(slot);
      if (d == null) return const SizedBox.shrink();
      final item = d.placement;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (context.mounted &&
            ModalRoute.of(context)?.isCurrent != false &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            TickerMode.of(context) &&
            _onScreen(context) &&
            experience.visible(d)) {
          experience.report(d, chapter);
        }
      });
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Material(
          color: const Color(0xff123536),
          borderRadius: BorderRadius.circular(12),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            child: Row(
              children: [
                SizedBox(
                  width: 38,
                  height: 38,
                  child: RawImage(image: d.image, fit: BoxFit.contain),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Sponsored',
                        style: TextStyle(
                          fontSize: 11,
                          color: Color(0xffffd58c),
                        ),
                      ),
                      Text(
                        slot == SponsorSlot.tournament
                            ? '${item.business} Vault Cup'
                            : item.business,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        item.message,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
                if (slot == SponsorSlot.tournament &&
                    experience.contests != null)
                  IconButton(
                    tooltip: 'View sponsored tournament',
                    icon: const Icon(Icons.emoji_events_outlined),
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => _Tournament(
                          experience: experience,
                          delivery: d,
                          openDaily: openDaily,
                        ),
                      ),
                    ),
                  ),
                if (item.destination != null)
                  IconButton(
                    tooltip: 'Open sponsor website',
                    icon: const Icon(Icons.open_in_new),
                    onPressed: () async {
                      if (!experience.visible(d)) return;
                      try {
                        final opened = await launchUrl(
                          item.destination!,
                          mode: LaunchMode.externalApplication,
                        );
                        if (opened) experience.report(d, chapter, click: true);
                      } on Exception {
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('Unable to open this website.'),
                            ),
                          );
                        }
                      }
                    },
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class _Tournament extends StatefulWidget {
  const _Tournament({
    required this.experience,
    required this.delivery,
    this.openDaily,
  });
  final SponsorExperience experience;
  final SponsorDelivery delivery;
  final Future<void> Function()? openDaily;
  @override
  State<_Tournament> createState() => _TournamentState();
}

class _TournamentState extends State<_Tournament> {
  bool _busy = false, _joined = false;
  bool _boss = false;
  String? _message;
  List<Standing> _rows = const [];
  String get _id => widget.delivery.placement.id;

  Future<void> _load(Future<void> Function(ContestRepository)? action) async {
    if (_busy) return;
    final service = widget.experience.contests!;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      final available = await service.contests();
      if (!available.any((c) => c.id == _id)) throw StateError('Unavailable');
      _boss =
          service is BossReplayRepository &&
          (service as BossReplayRepository).isBoss(_id);
      await action?.call(service);
      final rows = await service.contestStandings(_id);
      if (mounted) setState(() => _rows = rows);
    } on Object {
      if (mounted) {
        setState(
          () => _message = _boss
              ? 'Could not load your entry or standings. Try again.'
              : 'A verified Daily Vault result is required to submit.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _load(null);
    });
  }

  static const _gold = Color(0xffffd68c);
  static const _jade = Color(0xff8ce6d2);
  static const _ink = Color(0xff15101a);
  static const _quiet = Color(0xffd9c2ad);

  TextStyle _heading(double size) => TextStyle(
    fontFamily: 'serif',
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: _gold,
  );

  Widget _card(Widget child, {Color color = const Color(0xff231a28)}) =>
      Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xff654a40)),
        ),
        child: child,
      );

  Future<void> _play() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BossTrial(
          api: widget.experience.contests! as BossReplayRepository,
          id: _id,
        ),
      ),
    );
    if (mounted) await _load(null);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.experience,
    builder: (context, _) {
      final delivery = widget.experience.active(SponsorSlot.tournament);
      final live = delivery?.placement.id == _id;
      final placement = widget.delivery.placement;
      return Scaffold(
        backgroundColor: _ink,
        appBar: AppBar(
          foregroundColor: _gold,
          backgroundColor: _ink,
          title: Text('Vault Cup', style: _heading(24)),
        ),
        body: !live
            ? const Center(child: Text('Campaign unavailable'))
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 640),
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
                    children: [
                      Row(
                        children: [
                          RawImage(
                            image: delivery?.image,
                            width: 38,
                            height: 38,
                            fit: BoxFit.contain,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Sponsored',
                                  style: TextStyle(color: _jade, fontSize: 12),
                                ),
                                Text(
                                  '${placement.business} Vault Cup',
                                  style: _heading(23),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      _card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (_boss) ...[
                              Center(
                                child: Container(
                                  height: 96,
                                  width: 96,
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: const Color(0xff162629),
                                    border: Border.all(
                                      color: const Color(0xffa88153),
                                    ),
                                  ),
                                  child: const CustomPaint(
                                    painter: BossPortrait(
                                      BossDefinition.runicSentinel,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 10),
                              const Text(
                                'FEATURED GUARDIAN',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: _jade,
                                  fontSize: 11,
                                  letterSpacing: 1.4,
                                ),
                              ),
                              Text(
                                'Runic Sentinel',
                                textAlign: TextAlign.center,
                                style: _heading(30),
                              ),
                              const SizedBox(height: 5),
                              const Text(
                                'One ranked boss encounter. The server verifies your picks and time. Boosters and assists are disabled.',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: _quiet),
                              ),
                            ] else if (!_busy) ...[
                              Text('Ranked Daily Vault', style: _heading(24)),
                              const SizedBox(height: 5),
                              const Text(
                                'Join before playing and return with a verified Daily Vault result.',
                                style: TextStyle(color: _quiet),
                              ),
                            ] else
                              const LinearProgressIndicator(color: _jade),
                          ],
                        ),
                        color: const Color(0xff302332),
                      ),
                      const SizedBox(height: 12),
                      _card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text('Tournament entry', style: _heading(20)),
                            Text(
                              _joined
                                  ? 'Entry confirmed'
                                  : 'Join to enter the rankings',
                              style: TextStyle(color: _joined ? _jade : _quiet),
                            ),
                            if (_message case final message?)
                              Padding(
                                padding: const EdgeInsets.only(top: 8),
                                child: Text(
                                  message,
                                  style: const TextStyle(color: _gold),
                                ),
                              ),
                            const SizedBox(height: 10),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: _gold,
                                foregroundColor: _ink,
                                minimumSize: const Size(0, 44),
                              ),
                              onPressed: _busy
                                  ? null
                                  : _joined && _boss
                                  ? _play
                                  : () => _load((api) async {
                                      await api.join(_id);
                                      _joined = true;
                                    }),
                              child: Text(
                                _joined && _boss
                                    ? 'Play Runic Sentinel'
                                    : _joined
                                    ? 'Recheck entry'
                                    : 'Join tournament',
                              ),
                            ),
                            if (!_boss && _joined) ...[
                              if (widget.openDaily != null)
                                TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: _jade,
                                  ),
                                  onPressed: _busy
                                      ? null
                                      : () async {
                                          Navigator.of(context).pop();
                                          await widget.openDaily!();
                                        },
                                  child: const Text('Open Daily Vault'),
                                ),
                              TextButton(
                                style: TextButton.styleFrom(
                                  foregroundColor: _jade,
                                ),
                                onPressed: _busy
                                    ? null
                                    : () => _load(
                                        (api) => api.submitVerifiedDaily(_id),
                                      ),
                                child: const Text('Submit verified result'),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      _card(
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('Verified standings', style: _heading(20)),
                            if (_rows.isEmpty)
                              const Padding(
                                padding: EdgeInsets.only(top: 8),
                                child: Text(
                                  'No verified runs yet.',
                                  style: TextStyle(color: _quiet),
                                ),
                              ),
                            for (final (i, row) in _rows.indexed)
                              ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: Text(
                                  '#${i + 1}',
                                  style: const TextStyle(
                                    color: _jade,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                title: Text(
                                  'Player ${row.player}',
                                  style: const TextStyle(color: _quiet),
                                ),
                                trailing: Text(
                                  '${row.score} pts',
                                  style: _heading(17),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
      );
    },
  );
}
