import '../models/mflip_save_data.dart';
import 'contracts.dart';

/// Provider-independent test doubles. Production never constructs these.
final class MemoryIdentity implements PlayerAuth {
  MemoryIdentity(this.identity);
  PlayerIdentity? identity;

  @override
  Future<PlayerIdentity?> authenticate() async => identity;
  @override
  Future<PlayerIdentity> link(AccountLinkRequest request) async {
    final owner = identity;
    if (owner == null) throw const AccountFailure('authentication-required');
    return identity = (uid: owner.uid, provider: request.provider.name);
  }
}

final class MemoryCampaignRepository implements CampaignCloudRepository {
  final _campaigns = <String, CampaignData>{};
  @override
  Future<CampaignData> merge(String uid, CampaignData local) async =>
      _campaigns[uid] = _campaigns[uid]?.merge(local) ?? local;
}

final class MemoryServices
    implements
        SponsorRepository,
        ContestRepository,
        ProfileRepository,
        LeaderboardRepository {
  MemoryServices(this.clock);
  final DateTime Function() clock;
  bool available = true, humor = true;
  List<SponsorPlacement> inventory = const [];
  List<SeasonalAward> awards = const [];
  List<Standing> standings = const [];
  List<ContestSummary> scheduled = const [];
  final artwork = <String, List<int>>{};
  final joined = <String>{};
  final verified = <String>{};
  final _metrics = <(String, bool, int)>{};
  int get metricCount => _metrics.length;

  void _online() {
    if (!available) throw const AccountFailure('offline');
  }

  @override
  Future<SponsorSnapshot> placements() async {
    _online();
    final now = clock();
    return (
      serverNow: now,
      placements: inventory
          .where((p) => p.activeAt(now))
          .toList(growable: false),
    );
  }

  @override
  Future<List<int>> creative(String id) async {
    if (!(await placements()).placements.any((p) => p.id == id)) {
      throw const AccountFailure('unavailable');
    }
    return List.unmodifiable(artwork[id] ?? const []);
  }

  @override
  Future<void> record(
    String id, {
    required bool click,
    required bool consent,
  }) async {
    if (!consent) return;
    if ((await placements()).placements.any(
      (p) => p.id == id && (!click || p.destination != null),
    )) {
      _metrics.add((id, click, clock().millisecondsSinceEpoch ~/ 86400000));
    }
  }

  @override
  Future<PlayerProfileData> profile() async {
    _online();
    final now = clock();
    return (
      serverNow: now,
      titles: awards
          .where((a) => a.visibleAt(now, humor: humor))
          .toList(growable: false),
      humorousTitles: humor,
    );
  }

  @override
  Future<PlayerProfileData> setHumorousTitles(bool enabled) async {
    _online();
    humor = enabled;
    return profile();
  }

  @override
  Future<List<ContestSummary>> contests() async {
    _online();
    final now = clock();
    return scheduled
        .where((e) => !now.isBefore(e.starts) && now.isBefore(e.ends))
        .toList(growable: false);
  }

  @override
  Future<void> join(String id) async {
    if (!(await contests()).any((c) => c.id == id)) {
      throw const AccountFailure('unavailable');
    }
    joined.add(id);
  }

  @override
  Future<void> submitVerifiedDaily(String id) async {
    _online();
    if (!joined.contains(id) || !verified.contains(id)) {
      throw const AccountFailure('not-verified');
    }
  }

  @override
  Future<List<Standing>> contestStandings(String id) async {
    _online();
    return List.unmodifiable(standings.take(50));
  }

  @override
  Future<List<Standing>> leaderboard(
    String uid,
    LeaderboardCategory category,
  ) async {
    _online();
    return List.unmodifiable(standings.take(50));
  }
}
