import 'dart:async';
import 'package:flutter/material.dart';
import '../models/vod.dart';
import '../services/channel_repo.dart';
import 'section_rail.dart';
import 'tv_widgets.dart';
import 'movie_detail_screen.dart';

class MoviesScreen extends StatefulWidget {
  const MoviesScreen({super.key});
  @override
  State<MoviesScreen> createState() => _MoviesScreenState();
}

class _MoviesScreenState extends State<MoviesScreen> {
  final _railFocus = FocusNode();
  final repo = ChannelRepo.I;
  bool loading = true;
  String? error;
  String? group;

  /// The movie the remote is on; drives the artwork behind the screen.
  final _focused = ValueNotifier<VodItem?>(null);
  final _art = ValueNotifier<String>('');
  final _artCache = <String, String>{};
  Timer? _debounce;

  /// Show [v]'s title right away, and its wide artwork once the remote rests
  /// on it (one info request per movie, not one per key press).
  void _highlight(VodItem v) {
    _focused.value = v;
    _debounce?.cancel();
    final cached = _artCache[v.id];
    if (cached != null) {
      _art.value = cached;
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 450), () async {
      var art = v.cover;
      try {
        final info = await repo.xtream?.vodInfo(v.id);
        if (info != null && info.backdrop.isNotEmpty) art = info.backdrop;
        _artCache[v.id] = art;
      } catch (_) {
        // Artwork is decoration; the poster will do.
      }
      if (mounted && _focused.value?.id == v.id) _art.value = art;
    });
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      loading = true;
      error = null;
    });
    try {
      if (!repo.supportsVod) {
        error = 'Movies need an Xtream login — not available for an M3U playlist source.';
      } else {
        if (repo.vodItems.isEmpty) await repo.loadVod();
        group = repo.vodGroups.isEmpty ? null : repo.vodGroups.first;
        if (mounted && group != null) {
          final items = repo.vodInGroup(group!);
          if (items.isNotEmpty) _highlight(items.first);
        }
      }
    } catch (e) {
      error = e.toString().replaceFirst('Exception: ', '');
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void _play(VodItem v) {
    Navigator.push(context, MaterialPageRoute(builder: (_) => MovieDetailScreen(item: v)));
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _focused.dispose();
    _art.dispose();
    _railFocus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Movies')),
      body: Stack(children: [
        // ---- highlighted movie's artwork, behind everything
        Positioned.fill(
          child: ValueListenableBuilder<String>(
            valueListenable: _art,
            builder: (_, url, __) => AnimatedSwitcher(
              duration: const Duration(milliseconds: 400),
              child: url.isEmpty
                  ? const SizedBox.shrink()
                  : SizedBox.expand(
                      key: ValueKey(url),
                      child: Image.network(url, fit: BoxFit.cover, alignment: Alignment.topCenter,
                          width: double.infinity, height: double.infinity, cacheWidth: 1280,
                          errorBuilder: (_, __, ___) => const SizedBox.shrink()),
                    ),
            ),
          ),
        ),
        // ---- darkened so the menus stay readable
        Positioned.fill(
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft, end: Alignment.centerRight,
                colors: [Colors.black.withOpacity(0.92), Colors.black.withOpacity(0.45)],
              ),
            ),
          ),
        ),
        Row(children: [
        SectionRail(current: AppSection.movies, railFocus: _railFocus),
        const VerticalDivider(width: 1),
        Expanded(child: loading
          ? const Center(child: CircularProgressIndicator())
          : error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(error!, textAlign: TextAlign.center, style: const TextStyle(fontSize: 16)),
                  ),
                )
              : repo.vodItems.isEmpty
                  ? const Center(child: Text('No movies found on this portal'))
                  : Row(children: [
                      SizedBox(
                        width: 260,
                        child: RailLeftEdge(railFocus: _railFocus, child: ListView.builder(
                          itemCount: repo.vodGroups.length,
                          itemBuilder: (_, i) {
                            final g = repo.vodGroups[i];
                            return TvTile(
                              autofocus: i == 0,
                              selected: g == group,
                              title: Text(g, maxLines: 1, overflow: TextOverflow.ellipsis),
                              trailing: Text('${repo.vodInGroup(g).length}', style: const TextStyle(color: Colors.white38)),
                              onSelect: () {
                                setState(() => group = g);
                                final items = repo.vodInGroup(g);
                                if (items.isNotEmpty) _highlight(items.first);
                              },
                            );
                          },
                        )),
                      ),
                      const VerticalDivider(width: 1),
                      Expanded(
                        child: group == null
                            ? const Center(child: Text('No movies found'))
                            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                // ---- title and rating over the artwork
                                SizedBox(
                                  height: 120,
                                  child: ValueListenableBuilder<VodItem?>(
                                    valueListenable: _focused,
                                    builder: (_, v, __) => v == null
                                        ? const SizedBox.shrink()
                                        : Padding(
                                            padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                              Text(v.name, maxLines: 2, overflow: TextOverflow.ellipsis,
                                                  style: const TextStyle(fontSize: 28, fontWeight: FontWeight.bold)),
                                              if (v.rating > 0)
                                                Text('★ ${v.rating.toStringAsFixed(1)}',
                                                    style: const TextStyle(color: Colors.amber)),
                                            ]),
                                          ),
                                  ),
                                ),
                                Expanded(child: GridView.builder(
                                padding: const EdgeInsets.all(16),
                                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                    crossAxisCount: 5, mainAxisSpacing: 16, crossAxisSpacing: 16, childAspectRatio: 0.62),
                                itemCount: repo.vodInGroup(group!).length,
                                itemBuilder: (_, i) {
                                  final v = repo.vodInGroup(group!)[i];
                                  return PosterTile(title: v.name, cover: v.cover, autofocus: i == 0, onSelect: () => _play(v),
                                      onFocusChange: (has) { if (has) _highlight(v); });
                                },
                              )),
                              ]),
                      ),
                    ]),
        ),
      ]),
      ]),
    );
  }
}
