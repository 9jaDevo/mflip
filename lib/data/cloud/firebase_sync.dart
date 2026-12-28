import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../services/device_platform.dart';
import '../models/mflip_save_data.dart';
import 'cloud_sync_service.dart';
import 'http_campaign_repository.dart';

Future<String?> currentPlayerToken(String? uid) async {
  if (uid == null || Firebase.apps.isEmpty) return null;
  final user = FirebaseAuth.instance.currentUser;
  if (user == null || user.uid != uid) return null;
  return user.getIdToken();
}

CloudSyncService? _configured;
bool _authEmulatorConfigured = false;

/// Cloud support is opt-in through build configuration. Demo projects only
/// connect to the supplied local emulators.
Future<CloudSyncService?> configureFirebase({
  required DevicePlatform device,
}) async {
  if (_configured case final existing?) return existing;
  const host = String.fromEnvironment('MFLIP_FIREBASE_EMULATOR_HOST');
  const project = String.fromEnvironment('MFLIP_FIREBASE_PROJECT_ID');
  const apiKey = String.fromEnvironment('MFLIP_FIREBASE_API_KEY');
  const appId = String.fromEnvironment('MFLIP_FIREBASE_APP_ID');
  const sender = String.fromEnvironment('MFLIP_FIREBASE_SENDER_ID');
  if (host.isEmpty &&
      (project.isEmpty ||
          project.startsWith('demo-') ||
          apiKey.isEmpty ||
          appId.isEmpty ||
          sender.isEmpty)) {
    return null;
  }
  final app = Firebase.apps.isNotEmpty
      ? Firebase.app()
      : await Firebase.initializeApp(
          options: host.isNotEmpty
              ? const FirebaseOptions(
                  apiKey: 'demo-api-key',
                  appId: '1:1234567890:android:0000000000000000',
                  messagingSenderId: '1234567890',
                  projectId: 'demo-mflip-phase5b',
                )
              : const FirebaseOptions(
                  apiKey: apiKey,
                  appId: appId,
                  messagingSenderId: sender,
                  projectId: project,
                ),
        );
  final auth = FirebaseAuth.instanceFor(app: app);
  if (host.isNotEmpty && !_authEmulatorConfigured) {
    await auth.useAuthEmulator(host, 9099, automaticHostMapping: false);
    _authEmulatorConfigured = true;
  }
  final player = FirebasePlayerAuth(auth);
  const shared = String.fromEnvironment('MFLIP_CAMPAIGN_URL');
  const pc = String.fromEnvironment('MFLIP_PC_CAMPAIGN_URL');
  final url = device == DevicePlatform.pc && pc.isNotEmpty ? pc : shared;
  final endpoint = HttpCampaignRepository.parseEndpoint(
    url,
    localQa: host.isNotEmpty,
  );
  return _configured = CloudSyncService(
    player,
    HttpCampaignRepository(endpoint, (uid) async {
      final user = auth.currentUser;
      if (user?.uid != uid) return null;
      return user!.getIdToken();
    }, () => auth.currentUser?.uid),
  );
}

final class FirebasePlayerAuth implements PlayerAuth, PlatformRecoveryAuth {
  const FirebasePlayerAuth(this.auth);
  final FirebaseAuth auth;

  static PlayerIdentity _identity(User user) => (
    uid: user.uid,
    provider: user.isAnonymous
        ? 'anonymous'
        : user.providerData.firstOrNull?.providerId ?? 'linked',
  );

  @override
  Future<PlayerIdentity?> authenticate() async {
    final user = auth.currentUser ?? (await auth.signInAnonymously()).user;
    return user == null ? null : _identity(user);
  }

  @override
  Future<bool> verifyPlayGamesOwner(String uid, String serverCode) async {
    final user = auth.currentUser;
    if (user?.uid != uid) return false;
    final result = await user!.reauthenticateWithCredential(
      PlayGamesAuthProvider.credential(serverAuthCode: serverCode),
    );
    return result.user?.uid == uid && auth.currentUser?.uid == uid;
  }

  @override
  Future<PlayerIdentity> recoverPlayGames(String serverCode) async {
    if (auth.currentUser != null) throw StateError('Existing Firebase session');
    final result = await auth.signInWithCredential(
      PlayGamesAuthProvider.credential(serverAuthCode: serverCode),
    );
    if (result.additionalUserInfo?.isNewUser != false) {
      await auth.signOut();
      throw StateError('No previously linked mFlip account');
    }
    final user = result.user;
    if (user == null) throw StateError('No verified account');
    return _identity(user);
  }

  @override
  Future<PlayerIdentity> link(AccountLinkRequest request) async {
    final user = auth.currentUser;
    if (user == null) throw StateError('No authenticated player to link');
    final credential = switch (request.provider) {
      AccountProvider.playGames => PlayGamesAuthProvider.credential(
        serverAuthCode: request.token,
      ),
      AccountProvider.apple => OAuthProvider(
        'apple.com',
      ).credential(idToken: request.token, rawNonce: request.rawNonce),
    };
    final linked = (await user.linkWithCredential(credential)).user;
    if (linked == null ||
        linked.uid != user.uid ||
        auth.currentUser?.uid != user.uid) {
      throw StateError('Account link changed player identity');
    }
    return _identity(linked);
  }
}
