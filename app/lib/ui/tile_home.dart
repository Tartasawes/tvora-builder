import 'package:flutter/material.dart';
import '../config/branding.dart';
import '../services/library.dart';
import 'tv_widgets.dart';

/// Home screen made of big buttons, chosen with the builder's "layout" option.
class TileHome extends StatelessWidget {
  final Widget brandBar;
  final List<Saved> continuing;
  final ValueChanged<Saved> onResume;
  final VoidCallback onLive, onMovies, onSeries, onSports, onSearch, onMyList, onRecordings, onSettings;
  const TileHome({super.key, required this.brandBar, required this.continuing, required this.onResume,
      required this.onLive, required this.onMovies, required this.onSeries, required this.onSports,
      required this.onSearch, required this.onMyList, required this.onRecordings, required this.onSettings});

  @override
  Widget build(BuildContext context) {
    final live = !Branding.I.vodOnly;
    final main = <Widget>[
      if (live) _Tile('Live TV', Icons.live_tv, const Color(0xFF1565C0), onLive, autofocus: true),
      _Tile('Movies', Icons.movie, const Color(0xFFC62828), onMovies, autofocus: !live),
      _Tile('Series', Icons.video_library, const Color(0xFF6A1B9A), onSeries),
      _Tile('Sports Hub', Icons.emoji_events, const Color(0xFF2E7D32), onSports),
    ];
    return Scaffold(
      body: Column(children: [
        brandBar,
        Expanded(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(28, 8, 28, 20),
            child: Column(children: [
              Expanded(
                flex: 3,
                child: Row(children: [
                  for (final t in main)
                    Expanded(child: Padding(padding: const EdgeInsets.all(8), child: t)),
                ]),
              ),
              SizedBox(
                height: 84,
                child: Row(children: [
                  for (final t in <Widget>[
                    _Tile('Search', Icons.search, Colors.blueGrey.shade800, onSearch, small: true),
                    _Tile('My List', Icons.bookmark, Colors.blueGrey.shade800, onMyList, small: true),
                    if (live) _Tile('Recordings', Icons.fiber_manual_record, Colors.blueGrey.shade800, onRecordings, small: true),
                    _Tile('Settings', Icons.settings, Colors.blueGrey.shade800, onSettings, small: true),
                  ])
                    Expanded(child: Padding(padding: const EdgeInsets.all(8), child: t)),
                ]),
              ),
              if (continuing.isNotEmpty) ...[
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(8, 8, 8, 8),
                    child: Text('Continue Watching', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                  ),
                ),
                SizedBox(
                  height: 150,
                  child: ListView.builder(
                    scrollDirection: Axis.horizontal,
                    itemCount: continuing.length,
                    itemBuilder: (_, i) => Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: SizedBox(
                        width: 96,
                        child: PosterTile(title: continuing[i].name, cover: continuing[i].cover,
                            onSelect: () => onResume(continuing[i])),
                      ),
                    ),
                  ),
                ),
              ],
            ]),
          ),
        ),
      ]),
    );
  }
}

class _Tile extends StatefulWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onSelect;
  final bool autofocus, small;
  const _Tile(this.label, this.icon, this.color, this.onSelect, {this.autofocus = false, this.small = false});

  @override
  State<_Tile> createState() => _TileState();
}

class _TileState extends State<_Tile> {
  bool focused = false;

  @override
  Widget build(BuildContext context) {
    final label = Text(widget.label, maxLines: 1, overflow: TextOverflow.ellipsis,
        style: TextStyle(fontSize: widget.small ? 17 : 26, fontWeight: FontWeight.bold, color: Colors.white));
    final icon = Icon(widget.icon, size: widget.small ? 24 : 64, color: Colors.white);
    return AnimatedScale(
      scale: focused ? 1.05 : 1.0,
      duration: const Duration(milliseconds: 140),
      child: Material(
        color: widget.color.withOpacity(focused ? 1 : 0.75),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: focused ? Colors.white : Colors.white12, width: focused ? 3 : 1),
        ),
        child: InkWell(
          autofocus: widget.autofocus,
          onFocusChange: (has) => setState(() => focused = has),
          onTap: widget.onSelect,
          borderRadius: BorderRadius.circular(16),
          child: Center(
            child: widget.small
                ? Row(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(width: 10), Flexible(child: label)])
                : Column(mainAxisSize: MainAxisSize.min, children: [icon, const SizedBox(height: 16), label]),
          ),
        ),
      ),
    );
  }
}
