import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../data/models/mflip_save_data.dart';
import '../../services/monetization/wallet_client.dart';
import '../../services/telemetry.dart';
import '../challenge/share_challenge.dart';
import '../desktop_panel.dart';
import '../profile/achievements_screen.dart';
import '../profile/vault_art.dart';

const milestones = {
  5: 'Profile recognition',
  10: 'Reward bundle',
  25: 'Exclusive vault skin',
  50: 'Ambassador badge',
  100: 'Exclusive cosmetic',
};

bool isInviteAlias(String code) =>
    RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(code);

class InviteSummary {
  InviteSummary(Json data)
    : code = data['code'] as String,
      created = data['created'] as bool,
      pending = data['pending'] as int,
      verified = data['verified'] as int,
      coins = data['coins'] as int,
      flashes = data['flashes'] as int {
    if (!isInviteAlias(code) ||
        [pending, verified, coins, flashes].any((v) => v < 0)) {
      throw const FormatException();
    }
  }
  final String code;
  final bool created;
  final int pending, verified, coins, flashes;
  String get url => 'https://play.mflipgame.com/r/$code';
}

class InviteScreen extends StatefulWidget {
  const InviteScreen({super.key, required this.load, required this.submit});
  final Future<Json> Function()? load;
  final Future<void> Function(String)? submit;
  @override
  State<InviteScreen> createState() => _InviteScreenState();
}

class _InviteScreenState extends State<InviteScreen> {
  InviteSummary? summary;
  String? error;
  bool busy = false;
  static const unavailable =
      'Invites are unavailable. Connect your account to an enabled invite service.';
  static const offline =
      'You’re offline or the service is unreachable. Reconnect and try again.';
  static const heading = TextStyle(
    fontFamily: 'serif',
    fontWeight: FontWeight.bold,
    color: sun,
    fontSize: 23,
  );

  @override
  void initState() {
    super.initState();
    MobileTelemetry.events.referral(ReferralAction.screen);
    refresh();
  }

  Future<void> refresh() async {
    setState(() {
      summary = null;
      error = null;
    });
    final load = widget.load;
    if (load == null) {
      error = unavailable;
      return;
    }
    try {
      final row = InviteSummary(
        await load().timeout(const Duration(seconds: 15)),
      );
      if (!mounted) return;
      summary = row;
      if (row.created) MobileTelemetry.events.referral(ReferralAction.created);
    } on Object catch (e) {
      error = switch (e) {
        SocketException() || TimeoutException() => offline,
        WalletRequestException(status: 401 || 404 || 410) => unavailable,
        WalletRequestException(status: 429) =>
          'Daily request limit reached. Try again tomorrow.',
        _ => 'Could not load your invitation. Please try again.',
      };
    }
    if (mounted) setState(() {});
  }

  void notice(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> copyCode() async {
    if (busy) return;
    try {
      await Clipboard.setData(ClipboardData(text: summary!.code));
      notice('Invite code copied');
    } on Object {
      notice('Select the code to copy it manually.');
    }
  }

  Future<void> share(ReferralAction action) async {
    if (busy) return;
    final row = summary!;
    setState(() => busy = true);
    const copy = 'Join me in mFlip! Try the vaults in your browser.';
    MobileTelemetry.events.referral(action);
    try {
      if (action == ReferralAction.copy) {
        await Clipboard.setData(ClipboardData(text: row.url));
        notice('Invite link copied');
        return;
      }
      final opened = action == ReferralAction.native
          ? await const MethodChannel(
              'mflip/invite',
            ).invokeMethod<bool>('share', '$copy ${row.url}')
          : await launchUrl(
              shareUri(action == ReferralAction.whatsapp, row.url, copy),
              mode: LaunchMode.externalApplication,
            );
      if (opened != true) {
        notice('Sharing unavailable. Select the link to copy it.');
      }
    } on Object {
      notice('Sharing unavailable. Select the link to copy it.');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> enterCode() async {
    String code = '';
    final value = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Enter invite code'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'We’ll save the code for verification. Only the first eligible referral counts.',
            ),
            TextField(
              autofocus: true,
              maxLength: 12,
              buildCounter:
                  (
                    _, {
                    required currentLength,
                    required isFocused,
                    required maxLength,
                  }) => null,
              autocorrect: false,
              enableSuggestions: false,
              textCapitalization: TextCapitalization.characters,
              decoration: const InputDecoration(
                labelText: 'Invite code',
                helperText: '6 characters or a previous 12-character code',
                helperMaxLines: 2,
              ),
              onChanged: (v) => code = v.trim().toUpperCase(),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, code),
            child: const Text('Save code'),
          ),
        ],
      ),
    );
    if (!mounted || value == null) return;
    if (!isInviteAlias(value) && !RegExp(r'^[0-9A-F]{12}$').hasMatch(value)) {
      notice('Check your 6-character or previous 12-character code.');
      return;
    }
    setState(() => busy = true);
    try {
      await widget.submit!(value);
      notice('Code saved for verification. No reward has been issued.');
    } on Object {
      notice(
        'Code unavailable or connection lost. Check your code and eligibility.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Widget invite(InviteSummary row) => VaultPanel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Center(child: VaultArt.crest(size: 84)),
        const Text(
          'A gift for both of you',
          style: heading,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 8),
        const Wrap(
          alignment: WrapAlignment.center,
          spacing: 6,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Icon(Icons.monetization_on, color: sun),
            Text(
              '250 Vault Coins',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            Icon(Icons.bolt, color: jade),
            Text('1 Flash Peek', style: TextStyle(fontWeight: FontWeight.bold)),
          ],
        ),
        const Divider(height: 30, color: Colors.white24),
        const Text(
          'YOUR INVITE CODE',
          textAlign: TextAlign.center,
          style: TextStyle(color: jade, letterSpacing: 2, fontSize: 12),
        ),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const SizedBox(width: 48),
            Flexible(
              child: SelectableText(
                row.code,
                textAlign: TextAlign.center,
                style: heading.copyWith(fontSize: 30, letterSpacing: 3),
              ),
            ),
            IconButton(
              tooltip: 'Copy Code',
              onPressed: busy ? null : copyCode,
              icon: const Icon(Icons.copy_rounded, color: jade, size: 20),
            ),
          ],
        ),
        const SizedBox(height: 10),
        SelectableText(
          row.url,
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white70, fontSize: 14),
        ),
        const SizedBox(height: 14),
        FilledButton.icon(
          style: FilledButton.styleFrom(
            backgroundColor: jade,
            foregroundColor: night,
            minimumSize: const Size(48, 50),
          ),
          onPressed: busy ? null : () => share(ReferralAction.native),
          icon: const Icon(Icons.ios_share),
          label: const Text('Invite Friends'),
        ),
        Wrap(
          alignment: WrapAlignment.center,
          children: [
            for (final entry in const {
              ReferralAction.whatsapp: 'WhatsApp',
              ReferralAction.x: 'Share on X',
              ReferralAction.copy: 'Copy Link',
            }.entries)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: sun),
                onPressed: busy ? null : () => share(entry.key),
                child: Text(entry.value),
              ),
          ],
        ),
        const Text(
          'Complete Level 1 within 30 days of first install.',
          textAlign: TextAlign.center,
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
      ],
    ),
  );

  Widget metric(int value, String label, Color color) => Expanded(
    child: Column(
      children: [
        Text('$value', style: heading.copyWith(color: color, fontSize: 30)),
        Text(label, textAlign: TextAlign.center),
      ],
    ),
  );

  Widget progress(InviteSummary row) => VaultPanel(
    tint: jade,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('Referral progress', style: heading),
        const SizedBox(height: 10),
        Row(
          children: [
            metric(row.pending, 'Pending', sun),
            metric(row.verified, 'Verified', jade),
          ],
        ),
        const SizedBox(height: 12),
        Text(
          row.pending > 0
              ? 'Pending installs are awaiting verified Level 1 completion or settlement.'
              : row.verified == 0
              ? 'No verified installs yet. Shared links and clicks don’t count.'
              : 'All verified referrals have settled.',
          style: const TextStyle(color: Colors.white70),
        ),
        const Divider(height: 24, color: Colors.white24),
        const Text(
          'Earned from inviting',
          style: TextStyle(color: jade, fontWeight: FontWeight.bold),
        ),
        Text(
          '${row.coins} Vault Coins  ·  ${row.flashes} Flash Peek${row.flashes == 1 ? "" : "s"}',
        ),
        const SizedBox(height: 12),
        Builder(
          builder: (_) {
            final next = milestones.keys
                .where((v) => v > row.verified)
                .firstOrNull;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  next == null
                      ? 'All milestones reached'
                      : '${row.verified} / $next  ·  ${milestones[next]}',
                  style: const TextStyle(color: sun),
                ),
                const SizedBox(height: 8),
                LinearProgressIndicator(
                  value: next == null ? 1 : row.verified / next,
                  color: jade,
                  backgroundColor: Colors.white12,
                ),
              ],
            );
          },
        ),
        ExpansionTile(
          tilePadding: EdgeInsets.zero,
          title: const Text('Proposed milestones'),
          subtitle: const Text('No milestone rewards are active.'),
          children: [
            for (final m in milestones.entries)
              ListTile(
                leading: Icon(
                  row.verified >= m.key
                      ? Icons.check_circle
                      : Icons.lock_outline,
                  color: sun,
                ),
                title: Text('${m.key} · ${m.value}'),
              ),
          ],
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final row = summary;
    final loading = row == null && error == null;
    return Scaffold(
      backgroundColor: night,
      appBar: AppBar(
        backgroundColor: night,
        title: const Text('Invite & Earn', style: heading),
        centerTitle: true,
        actions: [
          IconButton(
            tooltip: 'Refresh invites',
            onPressed: loading || busy ? null : refresh,
            icon: const Icon(Icons.refresh, color: jade),
          ),
        ],
      ),
      body: SafeArea(
        child: Container(
          decoration: const BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.topCenter,
              radius: 1,
              colors: [Color(0xff493021), night],
            ),
          ),
          child: Center(
            child: DesktopPanel(
              designWidth: 960,
              child: LayoutBuilder(
                builder: (context, b) {
                  final wide = b.maxWidth >= 780;
                  final details = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (row != null) progress(row),
                      const SizedBox(height: 14),
                      VaultPanel(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text('How it works', style: heading),
                            const SizedBox(height: 8),
                            const Text(
                              'Invite a new player. You each earn 250 Vault Coins and 1 Flash Peek once we verify their first install and Level 1 clear in the app within 30 days of installation.',
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Only the first eligible invite counts. Self-invites, reinstalls and browser practice don’t qualify.',
                              style: TextStyle(color: Colors.white70),
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Preview · Live rewards are off',
                              style: TextStyle(color: jade),
                            ),
                            if (widget.submit != null && row != null)
                              TextButton(
                                onPressed: busy ? null : enterCode,
                                child: const Text('Enter invite code'),
                              ),
                          ],
                        ),
                      ),
                    ],
                  );
                  return ListView(
                    padding: const EdgeInsets.all(14),
                    children: [
                      if (loading)
                        const Padding(
                          padding: EdgeInsets.all(44),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (row == null) ...[
                        VaultPanel(
                          child: Column(
                            children: [
                              const VaultArt.crest(size: 90),
                              Text(error!, textAlign: TextAlign.center),
                              TextButton(
                                onPressed: refresh,
                                child: const Text('Try again'),
                              ),
                            ],
                          ),
                        ),
                        details,
                      ] else if (wide)
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(child: invite(row)),
                            const SizedBox(width: 16),
                            Expanded(child: details),
                          ],
                        )
                      else ...[
                        invite(row),
                        const SizedBox(height: 14),
                        details,
                      ],
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}
