import '../../engine/models/level_config.dart';

bool _validReference(String token, bool practice) =>
    RegExp(r'^[a-zA-Z0-9_-]{32}$').hasMatch(token) ||
    (practice && RegExp(r'^[A-HJ-NP-Z2-9]{6}$').hasMatch(token));

final class WebChallenge {
  WebChallenge.fromJson(Map<String, dynamic> json)
    : practice = json['practice'] == true,
      name = json['name'] as String,
      seed = json['seed'] as int,
      points = json['points'] as int,
      token = json['token'] as String,
      level = LevelConfig.fromJson(
        json['config'] as Map<String, dynamic>,
      ).variant(mode: RunMode.challenge) {
    if (json['version'] != level.rules ||
        (level.rules == 2 && seed != level.canonicalSeed) ||
        level.timerSec != 60 ||
        seed < 0 ||
        seed >= 2147483646 ||
        points < 0 ||
        points > 4200 ||
        name.trim().isEmpty ||
        name.runes.length > 32 ||
        !_validReference(token, practice)) {
      throw const FormatException('Invalid challenge');
    }
  }
  final bool practice;
  final LevelConfig level;
  final String name, token;
  final int seed, points;
}

Uri? installLink(
  String platform,
  String destination,
  String token, {
  bool practice = false,
}) {
  final uri = Uri.tryParse(destination);
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.userInfo.isNotEmpty ||
      uri.hasFragment ||
      uri.hasPort ||
      !_validReference(token, practice)) {
    return null;
  }
  final valid = switch (platform) {
    'ios' =>
      uri.host == 'apps.apple.com' && RegExp(r'/id[0-9]+$').hasMatch(uri.path),
    'android' =>
      uri.host == 'play.google.com' &&
          uri.path == '/store/apps/details' &&
          uri.queryParameters['id'] == 'com.mflip.game',
    'windows' =>
      uri.host == 'play.google.com' && uri.path.startsWith('/googleplaygames'),
    _ => false,
  };
  if (!valid) return null;
  final campaign = {
    'utm_source': 'mflip',
    'utm_medium': practice ? 'invite' : 'challenge',
    'utm_campaign': 'friends',
    'ref': token,
  };
  return uri.replace(
    queryParameters: {
      ...uri.queryParameters,
      ...campaign,
      if (platform == 'android')
        'referrer': Uri(queryParameters: campaign).query,
    },
  );
}
