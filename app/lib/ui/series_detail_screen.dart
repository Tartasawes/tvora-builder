import 'package:flutter/material.dart';
import '../models/vod.dart';
import '../services/channel_repo.dart';
import '../services/library.dart';
import 'tv_widgets.dart';
import 'vod_player_screen.dart';

/// Episode list for one series. Episodes play in [VodPlayerScreen], which
/// remembers the position and starts the next one by itself.
class SeriesDetailScreen extends StatefulWidget {
  final SeriesItem series;
  const SeriesDetailScreen({super.key, required this.series});
  @override
  State<SeriesDetailScreen> createState() => _SeriesDetailScreenState();
}

class _SeriesDetailScreenState extends State<SeriesDetailScreen> {
  final repo = ChannelRepo.I;
  bool loading = true;
  String? error;
  List<SeriesEpisode> episodes = [];
  bool saved = false;

  @override
  void initState() {
    super.initState();
    Library.inMyList(Saved.series(widget.series)).then((v) { if (mounted) setState(() => saved = v); });
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final x = repo.xtream;
      episodes = x == null ? [] : await x.seriesEpisodes(widget.series.id);
      if (episodes.isEmpty) error = 'No episodes returned for this series.';
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _play(int index) => VodPlayerScreen.openEpisodes(context, widget.series, episodes, index);

  Future<void> _toggleSaved() async {
    final v = await Library.toggleMyList(Saved.series(widget.series));
    if (mounted) setState(() => saved = v);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(widget.series.name)),
      body: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(child: Padding(padding: const EdgeInsets.all(24), child: Text(error!, textAlign: TextAlign.center)))
              : ListView.builder(
                  itemCount: episodes.length + 1,
                  itemBuilder: (_, row) {
                    if (row == 0) {
                      return TvTile(
                        leading: Icon(saved ? Icons.bookmark : Icons.bookmark_border),
                        title: Text(saved ? 'Remove from My List' : 'Add to My List'),
                        onSelect: _toggleSaved,
                      );
                    }
                    final i = row - 1;
                    final e = episodes[i];
                    return TvTile(
                      autofocus: i == 0,
                      leading: SizedBox(
                        width: 56,
                        child: Text('S${e.season}E${e.episode}', style: const TextStyle(color: Colors.white54, fontSize: 13)),
                      ),
                      title: Text(e.title.isEmpty ? 'Episode ${e.episode}' : e.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                      onSelect: () => _play(i),
                    );
                  },
                ),
    );
  }
}
