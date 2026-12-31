import 'dart:convert';
import 'package:http/http.dart' as http;

/// Scores and schedules from ESPN's public scoreboard feed. No key needed, but
/// it's undocumented, so every field is treated as optional.
class League {
  final String sport, name, path;
  const League(this.sport, this.name, this.path);
}

const kLeagues = <League>[
  League('American Football', 'NFL', 'football/nfl'),
  League('American Football', 'College', 'football/college-football'),
  League('Basketball', 'NBA', 'basketball/nba'),
  League('Basketball', 'WNBA', 'basketball/wnba'),
  League('Basketball', 'College', 'basketball/mens-college-basketball'),
  League('Baseball', 'MLB', 'baseball/mlb'),
  League('Ice Hockey', 'NHL', 'hockey/nhl'),
  League('Soccer', 'Premier League', 'soccer/eng.1'),
  League('Soccer', 'MLS', 'soccer/usa.1'),
  League('Soccer', 'La Liga', 'soccer/esp.1'),
  League('Soccer', 'Champions League', 'soccer/uefa.champions'),
];

class Side {
  final String name, logo, score;
  const Side(this.name, this.logo, this.score);
}

class Game {
  final League league;
  final Side away, home;
  final DateTime start;
  final String state; // pre, in, post
  final String detail;
  final List<String> networks;
  const Game(this.league, this.away, this.home, this.start, this.state, this.detail, this.networks);
}

class SportsService {
  static Future<List<Game>> games(League league, DateTime day) async {
    String two(int n) => n.toString().padLeft(2, '0');
    final uri = Uri.https('site.api.espn.com', '/apis/site/v2/sports/${league.path}/scoreboard',
        {'dates': '${day.year}${two(day.month)}${two(day.day)}'});
    final res = await http.get(uri).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) throw Exception('Scores unavailable (${res.statusCode})');
    final json = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    final out = <Game>[];
    for (final e in (json['events'] as List?) ?? const []) {
      final comps = e['competitions'] as List?;
      if (comps == null || comps.isEmpty) continue;
      final c = comps.first;
      final teams = (c['competitors'] as List?) ?? const [];
      if (teams.length < 2) continue;
      Side side(dynamic t) => Side(
          '${t['team']?['shortDisplayName'] ?? t['team']?['displayName'] ?? '?'}',
          '${t['team']?['logo'] ?? ''}',
          '${t['score'] ?? ''}');
      final home = teams.firstWhere((t) => t['homeAway'] == 'home', orElse: () => teams[0]);
      final away = teams.firstWhere((t) => t['homeAway'] == 'away', orElse: () => teams[1]);
      final status = e['status']?['type'];
      out.add(Game(
        league,
        side(away),
        side(home),
        DateTime.tryParse('${e['date']}')?.toLocal() ?? day,
        '${status?['state'] ?? 'pre'}',
        '${status?['shortDetail'] ?? ''}',
        [
          for (final b in (c['broadcasts'] as List?) ?? const [])
            for (final n in (b['names'] as List?) ?? const []) '$n'
        ],
      ));
    }
    return out;
  }
}
