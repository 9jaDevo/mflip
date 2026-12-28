import 'package:flutter/material.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/account_lifecycle.dart';
import '../../services/telemetry.dart';

class AccountPreferences extends StatefulWidget {
  const AccountPreferences({
    super.key,
    required this.account,
    required this.gamesCode,
    required this.onReset,
    this.openAdPrivacy,
  });
  final AccountLifecycle account;
  final Future<String?> Function() gamesCode;
  final VoidCallback onReset;
  final Future<bool> Function()? openAdPrivacy;

  @override
  State<AccountPreferences> createState() => _AccountPreferencesState();
}

class _AccountPreferencesState extends State<AccountPreferences> {
  bool _busy = false;
  String? _status;
  bool get _crashes => MobileTelemetry.crashesEnabled;

  Future<void> _perform(Future<void> Function() work, String fallback) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _status = null;
    });
    try {
      await work();
    } on SignInWithAppleAuthorizationException catch (error) {
      if (mounted) {
        setState(
          () => _status = error.code == AuthorizationErrorCode.canceled
              ? 'Apple sign-in cancelled.'
              : fallback,
        );
      }
    } on Object catch (error) {
      if (mounted) {
        setState(
          () => _status = switch (AccountLifecycle.failureCode(error)) {
            'credential-already-in-use' ||
            'account-exists-with-different-credential' =>
              'This sign-in belongs to another account. Your account is unchanged.',
            'network-request-failed' =>
              'Connect to the internet and try again.',
            _ => fallback,
          },
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _confirm(String title, String details, String action) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(details),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: Text(action),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _delete() async {
    if (!widget.account.saves.deletionPending) {
      if (!await _confirm(
        'Delete mFlip account?',
        'This permanently removes your account, campaign progress, achievements and local save. Your remaining coins, items and account entitlements will no longer be available. Manage active subscriptions separately in your store. Some transaction records may be kept for fraud prevention or legal obligations.',
        'Continue',
      )) {
        return;
      }
      if (!mounted ||
          !await _confirm(
            'Confirm permanent deletion',
            'The account cannot be restored. Sign in again with your linked provider if asked.',
            'Delete permanently',
          )) {
        return;
      }
    }
    if (!mounted) return;
    await _perform(
      () async {
        await widget.account.delete(gamesCode: widget.gamesCode);
        if (mounted) widget.onReset();
      },
      'Deletion could not be confirmed. Check your connection and retry here.',
    );
  }

  Widget _document(String title, String url) {
    final uri = Uri.tryParse(url);
    final ready =
        uri != null &&
        uri.scheme == 'https' &&
        uri.host.isNotEmpty &&
        uri.userInfo.isEmpty;
    return ListTile(
      title: Text(title),
      subtitle: ready ? null : const Text('Publication pending'),
      enabled: ready && !_busy,
      onTap: ready
          ? () => _perform(() async {
              if (!await launchUrl(uri, mode: LaunchMode.externalApplication)) {
                throw StateError('Link unavailable');
              }
            }, 'Link unavailable.')
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy,
    child: Scaffold(
      appBar: AppBar(title: const Text('Account & Preferences')),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                _document(
                  'Privacy Policy',
                  const String.fromEnvironment('MFLIP_PRIVACY_URL'),
                ),
                _document(
                  'Terms of Service',
                  const String.fromEnvironment('MFLIP_TERMS_URL'),
                ),
                ListTile(
                  title: const Text('Advertising privacy'),
                  subtitle: Text(
                    widget.openAdPrivacy == null
                        ? 'No ad consent options available'
                        : 'Review consent choices',
                  ),
                  onTap: _busy || widget.openAdPrivacy == null
                      ? null
                      : () => _perform(() async {
                          if (!await widget.openAdPrivacy!()) {
                            throw StateError('No form');
                          }
                        }, 'No ad consent form is currently available.'),
                ),
                if (MobileTelemetry.available) ...[
                  SwitchListTile(
                    title: const Text('Gameplay analytics (QA)'),
                    value: MobileTelemetry.events.consent,
                    onChanged: _busy
                        ? null
                        : (on) => _perform(
                            () => MobileTelemetry.consent(
                              analytics: on,
                              crashes: _crashes,
                            ),
                            'Analytics unavailable.',
                          ),
                  ),
                  SwitchListTile(
                    title: const Text('Crash diagnostics (QA)'),
                    value: _crashes,
                    onChanged: _busy
                        ? null
                        : (on) => _perform(() async {
                            await MobileTelemetry.consent(
                              analytics: MobileTelemetry.events.consent,
                              crashes: on,
                            );
                            if (mounted) setState(() {});
                          }, 'Crash diagnostics unavailable.'),
                  ),
                ],
                if (widget.account.appleAvailable)
                  ListTile(
                    title: const Text('Link Sign in with Apple'),
                    onTap: _busy
                        ? null
                        : () => _perform(
                            () async {
                              await widget.account.linkApple();
                              if (mounted) {
                                setState(
                                  () => _status =
                                      'Apple linked to your mFlip account.',
                                );
                              }
                            },
                            'Apple linking unavailable. Your progress is safe.',
                          ),
                  ),
                const Divider(),
                ListTile(
                  title: Text(
                    widget.account.saves.deletionPending
                        ? 'Retry account deletion'
                        : 'Delete account',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                  subtitle: const Text(
                    'Permanently remove this account and its local save',
                  ),
                  onTap: _busy ? null : _delete,
                ),
                if (_busy) const LinearProgressIndicator(),
                if (_status case final message?)
                  Semantics(
                    liveRegion: true,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(message),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
