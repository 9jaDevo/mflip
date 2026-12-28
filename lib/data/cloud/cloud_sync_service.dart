import '../models/mflip_save_data.dart';

abstract interface class PlayerAuth {
  Future<PlayerIdentity?> authenticate();

  /// A provider-specific adapter supplies a credential to the auth implementation.
  /// Linking keeps the same UID. A credential owned by another UID is rejected.
  Future<PlayerIdentity> link(AccountLinkRequest request);
}

abstract interface class PlatformRecoveryAuth {
  Future<PlayerIdentity> recoverPlayGames(String serverCode);
  Future<bool> verifyPlayGamesOwner(String uid, String serverCode);
}

enum AccountProvider { playGames, apple }

final class AccountLinkRequest {
  const AccountLinkRequest(this.provider, this.token, {this.rawNonce});
  final AccountProvider provider;

  /// Server auth code for Play Games, identity token for Apple.
  final String token;
  final String? rawNonce;
}

abstract interface class CampaignCloudRepository {
  Future<CampaignData> merge(String uid, CampaignData local);
}

final class CloudSyncService {
  const CloudSyncService(this.auth, this.repository);
  final PlayerAuth auth;
  final CampaignCloudRepository repository;
}
