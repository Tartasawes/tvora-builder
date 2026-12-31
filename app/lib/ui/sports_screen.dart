import 'dart:async';
import 'package:flutter/material.dart';
import '../services/sports_service.dart';
import 'live_channels_screen.dart';
import 'section_rail.dart';
import 'tv_widgets.dart';

/// Sports hub: pick a sport and a day, see games and scores, and jump to the
/// channels that might be carrying one.
class SportsScreen extends StatefulWidget {
  const SportsScreen({super.key});
  @override
  State<SportsScreen> createState() => _SportsScreenState();
}

class _SportsScreenState extends State<SportsScreen> {
  static const _liveNow = 'Live Now';
  final _railFocus = FocusNode();
  String sport = _liveNow;
  int dayOffset = 0;
  List<Game> games = [];
  bool loading = true;
  bool failed = false;
  int _request = 0;
  Timer? _refresh;

  List<String> get _sports => [_liveNow, ...{for (final l in kLeagues) l.sport}];

  DateTime get _day {
    final n = DateTime.now();
    return DateTime(n.year, n.month, n.day + dayOffset);
  }

  @override
  void initState() {
    super.initState();
    _load();
    _refresh = Timer.periodic(const Duration(minutes: 1), (_) => _load(quiet: true));
  }

  @override
  void dispose() {
    _refresh?.cancel();
    _railFocus.dispose();
    super.dispose();
  }

  Future<void> _load({bool quiet = false}) async {
    final request = ++_request;
    if (!quiet) setState(() { loading = true; games = []; });
    final live = sport == _liveNow;
    final day = live ? DateTime.now() : _day;
    var errors = 0;
    final wanted = kLeagues.where((l) => live || l.sport == sport).toList();
    final results = await Future.wait(wanted.map((l) async {
      try {
        return await SportsService.games(l, day);
      } catch (_) {
        errors++;
        return <Game>[];
      }
    }));
    // The viewer may have moved on while this was loading.
    if (!mounted || request != _request) return;
    setState(() {
      games = [for (final r in results) ...r.where((g) => !live || g.state == 'in')]
        ..sort((a, b) => a.start.compareTo(b.start));
      failed = errors == wanted.length;
      loading = false;
    });
  }

  void _channels(String? search) {
    Navigator.push(context, MaterialPageRoute(
        builder: (_) => search == null
            ? const LiveChannelsScreen(sportsOnly: true)
            : LiveChannelsScreen(initialSearch: search)));
  }

  Future<void> _watch(Game g) async {
    final options = <String>[...g.networks, g.home.name, g.away.name];
    await showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text('${g.away.name} at ${g.home.name}'),
        children: [
          for (var i = 0; i <= options.length; i++)
            SimpleDialogOption(
              child: TextButton(
                autofocus: i == 0,
                onPressed: () {
                  Navigator.pop(ctx);
                  _channels(i < options.length ? options[i] : null);
                },
                child: Text(i < options.length ? 'Find "${options[i]}" in my channels' : 'All sports channels'),
              ),
            ),
        ],
      ),
    );
  }

  String _dayLabel(int offset) {
    if (offset == -1) return 'Yesterday';
    if (offset == 0) return 'Today';
    if (offset == 1) return 'Tomorrow';
    final n = DateTime.now();
    final d = DateTime(n.year, n.month, n.day + offset);
    return '${d.month}/${d.day}';
  }

  Widget _team(Side s, bool showScore) => Row(children: [
        ChannelLogo(s.logo, size: 32),
        const SizedBox(width: 10),
        Expanded(child: Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis)),
        if (showScore) Text(s.score, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
      ]);

  Widget _gameTile(Game g) {
    final time = TimeOfDay.fromDateTime(g.start).format(context);
    return TvTile(
      onSelect: () => _watch(g),
      title: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(children: [
          SizedBox(
            width: 150,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(g.state == 'pre' ? time : g.detail,
                  style: TextStyle(color: g.state == 'in' ? Colors.redAccent : Colors.white70)),
              Text(g.league.name, style: const TextStyle(color: Colors.white38, fontSize: 13)),
              if (g.networks.isNotEmpty)
                Text(g.networks.join(', '), maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white38, fontSize: 13)),
            ]),
          ),
          Expanded(child: Column(children: [
            _team(g.away, g.state != 'pre'),
            const SizedBox(height: 4),
            _team(g.home, g.state != 'pre'),
          ])),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final sports = _sports;
    return Scaffold(
      appBar: AppBar(title: const Text('Sports')),
      body: Row(children: [
        SectionRail(current: AppSection.sports, railFocus: _railFocus),
        const VerticalDivider(width: 1),
        SizedBox(
          width: 240,
          child: RailLeftEdge(railFocus: _railFocus, child: ListView(children: [
            for (var i = 0; i < sports.length; i++)
              TvTile(
                autofocus: i == 0,
                selected: sports[i] == sport,
                title: Text(sports[i]),
                onSelect: () { sport = sports[i]; dayOffset = 0; _load(); },
              ),
            TvTile(title: const Text('Sports channels'), onSelect: () => _channels(null)),
          ])),
        ),
        const VerticalDivider(width: 1),
        Expanded(child: Column(children: [
          if (sport != _liveNow)
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                for (var o = -2; o <= 4; o++)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(_dayLabel(o)),
                      selected: o == dayOffset,
                      onSelected: (_) { dayOffset = o; _load(); },
                    ),
                  ),
              ]),
            ),
          Expanded(
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : games.isEmpty
                    ? Center(child: Text(failed
                        ? 'Could not load scores. Check the internet connection.'
                        : sport == _liveNow ? 'No games on right now' : 'No games this day'))
                    : ListView.builder(
                        itemCount: games.length,
                        itemBuilder: (_, i) => _gameTile(games[i]),
                      ),
          ),
        ])),
      ]),
    );
  }
}
