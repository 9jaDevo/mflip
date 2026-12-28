import '../models/seasonal_titles.dart';

export '../cloud/cloud_sync_service.dart'
    show
        PlayerAuth,
        CampaignCloudRepository,
        AccountLinkRequest,
        AccountProvider;
export '../models/seasonal_titles.dart';

typedef DailyTicket = ({String id, String date});
typedef DailyCrown = ({String date, int coins, int score, int stars});
typedef Standing = ({
  String player,
  int score,
  int elapsedMs,
  List<SeasonalAward> titles,
});

enum LeaderboardCategory { weekly, allTime, friends, cohort }

abstract interface class LeaderboardRepository {
  Future<List<Standing>> leaderboard(String uid, LeaderboardCategory category);
}

abstract interface class CompetitionGateway implements LeaderboardRepository {
  Future<DailyTicket> startDaily(String uid);
  Future<DailyCrown> submitDaily(String uid, String id, List<int> taps);
  @override
  Future<List<Standing>> leaderboard(String uid, LeaderboardCategory category);
}

typedef PlayerProfileData = ({
  DateTime serverNow,
  List<SeasonalAward> titles,
  bool humorousTitles,
});

abstract interface class ProfileRepository {
  Future<PlayerProfileData> profile();
  Future<PlayerProfileData> setHumorousTitles(bool enabled);
}

enum SponsorSlot { mystery, theme, tournament }

final class SponsorPlacement {
  const SponsorPlacement({
    required this.id,
    required this.slot,
    required this.business,
    required this.message,
    required this.starts,
    required this.ends,
    this.destination,
  });
  final String id, business, message;
  final SponsorSlot slot;
  final DateTime starts, ends;
  final Uri? destination;
  bool activeAt(DateTime now) => !now.isBefore(starts) && now.isBefore(ends);
}

typedef SponsorSnapshot = ({
  DateTime serverNow,
  List<SponsorPlacement> placements,
});

abstract interface class SponsorRepository {
  Future<SponsorSnapshot> placements();
  Future<List<int>> creative(String id);
  Future<void> record(String id, {required bool click, required bool consent});
}

/// An intrinsic provider must satisfy the same approved inventory contract.
typedef IntrinsicSponsorSource = SponsorRepository;

typedef ContestSummary = ({
  String id,
  String title,
  DateTime starts,
  DateTime ends,
});

abstract interface class BossReplayRepository {
  bool isBoss(String id);
  Future<String> startBoss(String id);
  Future<int> finishBoss(String id, String ticket, List<int> taps);
}

abstract interface class ContestRepository {
  Future<List<ContestSummary>> contests();
  Future<void> join(String id);
  Future<void> submitVerifiedDaily(String id);
  Future<List<Standing>> contestStandings(String id);
}

final class AccountFailure implements Exception {
  const AccountFailure(this.code);
  final String code;
}
