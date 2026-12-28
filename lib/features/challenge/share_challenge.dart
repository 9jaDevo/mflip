import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../engine/fsm/game_state_machine.dart';

import '../../services/monetization/wallet_client.dart';

Uri shareUri(bool whatsapp, String link, String copy) => whatsapp
    ? Uri.https('wa.me', '/', {'text': '$copy $link'})
    : Uri.https('twitter.com', '/intent/tweet', {'text': copy, 'url': link});

Future<String> issueChallenge(
  FirebaseWalletClient client,
  String uid,
  GameStateMachine run,
  int points,
  String name,
) => client.createChallenge(uid, {
  'level': run.level.levelId,
  'seed': run.seed,
  'points': points,
  'combo': run.maxCombo,
  'misses': run.misses,
  'name': name,
  'version': run.level.rules,
});

class ShareChallenge extends StatefulWidget {
  const ShareChallenge({
    super.key,
    required this.run,
    required this.points,
    required this.name,
    required this.uid,
    required this.client,
  });
  final GameStateMachine run;
  final int points;
  final String name;
  final String? uid;
  final FirebaseWalletClient? client;
  @override
  State<ShareChallenge> createState() => _ShareChallengeState();
}

class _ShareChallengeState extends State<ShareChallenge> {
  bool busy = false;
  String? link;
  @override
  void didUpdateWidget(ShareChallenge oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.uid != widget.uid) link = null;
  }

  Future<void> share() async {
    if (busy) return;
    final client = widget.client;
    final uid = widget.uid;
    if (client == null || uid == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Challenge sharing needs a connected account and challenge service.',
          ),
        ),
      );
      return;
    }
    setState(() => busy = true);
    try {
      final run = widget.run;
      final url =
          link ??
          await issueChallenge(client, uid, run, widget.points, widget.name);
      if (!mounted || widget.uid != uid) return;
      link = url;
      final copy =
          'I cleared ${run.level.boss?.name ?? "Level ${run.level.levelId}"} in mFlip with ${widget.points} match points and a ${run.maxCombo}-pair chain. Can you clear my board in 60 seconds?';
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Challenge Friends'),
          scrollable: true,
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(copy),
              const SizedBox(height: 12),
              SelectableText(url),
              const SizedBox(height: 10),
              const Text(
                'Your display name and unverified match points are visible to anyone with the link for 7 days.',
              ),
            ],
          ),
          actions: [
            for (final whatsapp in [false, true])
              TextButton(
                onPressed: () async {
                  try {
                    if (await launchUrl(
                      shareUri(whatsapp, url, copy),
                      mode: LaunchMode.externalApplication,
                    )) {
                      return;
                    }
                  } on Object {
                    /* fallback below */
                  }
                  if (context.mounted) {
                    await showDialog<void>(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: const Text('Share unavailable'),
                        content: SelectableText(url),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Back'),
                          ),
                        ],
                      ),
                    );
                  }
                },
                child: Text(whatsapp ? 'WhatsApp' : 'Share on X'),
              ),
            FilledButton(
              onPressed: () async {
                try {
                  await Clipboard.setData(ClipboardData(text: url));
                } on Object {
                  return;
                }
                if (context.mounted) Navigator.pop(context);
              },
              child: const Text('Copy link'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      );
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not create challenge. Please try again.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => FilledButton.icon(
    style: FilledButton.styleFrom(
      backgroundColor: const Color(0xff76ebcd),
      foregroundColor: const Color(0xff102520),
    ),
    onPressed: busy ? null : share,
    icon: const Icon(Icons.share_rounded),
    label: Text(busy ? 'Creating link…' : 'Challenge Friends'),
  );
}
